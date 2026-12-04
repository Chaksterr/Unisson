# =============================================================================
# Unisson : infrastructure Azure + Databricks
# Explication ligne par ligne : terraform/README.md
# =============================================================================

# -----------------------------------------------------------------------------
# 0. Les plugins (providers) dont Terraform a besoin
# -----------------------------------------------------------------------------
terraform {
  required_version = ">= 1.6"

  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm" # parle à l'API Azure
      version = "~> 4.0"
    }
    databricks = {
      source  = "databricks/databricks" # parle à l'API Databricks
      version = "~> 1.0"
    }
  }
}

provider "azurerm" {
  features {}
  subscription_id = var.subscription_id # Azure for Students UNIQUEMENT
}

# -----------------------------------------------------------------------------
# 1. Le groupe de ressources : la "boîte" qui contient tout le projet
# -----------------------------------------------------------------------------
resource "azurerm_resource_group" "rg" {
  name     = "rg-${var.project}"
  location = var.location
  tags     = local.tags
}

# -----------------------------------------------------------------------------
# 2. Le workspace Azure Databricks
# -----------------------------------------------------------------------------
resource "azurerm_databricks_workspace" "ws" {
  name                = "dbw-${var.project}"
  resource_group_name = azurerm_resource_group.rg.name
  location            = azurerm_resource_group.rg.location
  sku                 = "premium" # "trial" est refusé sur Azure for Students
  tags                = local.tags

  custom_parameters {
    no_public_ip = false # pas de NAT Gateway : évite ~1 $/jour de coût caché
  }
}

# -----------------------------------------------------------------------------
# 3. L'alerte budget (sur tout l'abonnement, car les VM du cluster sont
#    facturées dans le groupe géré "databricks-rg-...", pas dans rg-unisson)
# -----------------------------------------------------------------------------
resource "azurerm_consumption_budget_subscription" "budget" {
  count = var.enable_budget ? 1 : 0

  name            = "budget-${var.project}"
  subscription_id = "/subscriptions/${var.subscription_id}"
  amount          = var.budget_amount
  time_grain      = "Monthly"

  time_period {
    start_date = formatdate("YYYY-MM-01'T'00:00:00Z", timestamp()) # 1er jour du mois en cours
  }

  notification {
    enabled        = true
    threshold      = 50 # e-mail à 50 % du budget (5 $)
    operator       = "GreaterThan"
    contact_emails = [var.alert_email]
  }

  notification {
    enabled        = true
    threshold      = 100 # e-mail à 100 % du budget (10 $)
    operator       = "GreaterThan"
    contact_emails = [var.alert_email]
  }

  lifecycle {
    ignore_changes = [time_period] # timestamp() change à chaque plan : on l'ignore ensuite
  }
}

# -----------------------------------------------------------------------------
# 4. Le provider Databricks : il se connecte au workspace créé à l'étape 2
#    (authentification automatique grâce à "az login")
# -----------------------------------------------------------------------------
provider "databricks" {
  host                        = azurerm_databricks_workspace.ws.workspace_url
  azure_workspace_resource_id = azurerm_databricks_workspace.ws.id
}

data "databricks_spark_version" "lts" {
  long_term_support = true # dernière version stable (LTS) de Spark
}

data "databricks_current_user" "me" {}

# -----------------------------------------------------------------------------
# 5. Le cluster : une seule VM, qui s'arrête toute seule
# -----------------------------------------------------------------------------
resource "databricks_cluster" "single" {
  cluster_name            = "cl-${var.project}"
  spark_version           = data.databricks_spark_version.lts.id
  node_type_id            = var.node_type
  num_workers             = 0                           # Single node : driver + executors sur la même VM
  autotermination_minutes = var.autotermination_minutes # LE réglage qui protège le budget

  data_security_mode = "SINGLE_USER" # compatible Unity Catalog
  single_user_name   = data.databricks_current_user.me.user_name

  spark_conf = {
    "spark.databricks.cluster.profile" = "singleNode"
    "spark.master"                     = "local[*]"
  }

  custom_tags = {
    "ResourceClass" = "SingleNode"
    "projet"        = var.project
  }
}

# =============================================================================
# 6. MON PROPRE STOCKAGE (ADLS Gen2) : les données m'appartiennent
#    Sans ce bloc, les tables iraient dans le stockage verrouillé créé
#    automatiquement par Databricks (et seraient supprimées avec lui).
# =============================================================================

# 6.1 Le compte de stockage (le "disque dur" du projet)
resource "azurerm_storage_account" "lake" {
  name                     = local.storage_name # ex. "stunisson2fdd51" (unique au monde)
  resource_group_name      = azurerm_resource_group.rg.name
  location                 = azurerm_resource_group.rg.location
  account_tier             = "Standard" # le moins cher
  account_replication_type = "LRS"      # 3 copies dans le même datacenter : suffisant
  account_kind             = "StorageV2"
  is_hns_enabled           = true # = ADLS Gen2 : de vrais dossiers, comme un disque

  min_tls_version                 = "TLS1_2"
  allow_nested_items_to_be_public = false # rien n'est public sur Internet
  tags                            = local.tags
}

# 6.2 Le conteneur (= le "bucket" de SeaweedFS dans le projet de classe)
resource "azurerm_storage_container" "lake" {
  name                  = "lake"
  storage_account_id    = azurerm_storage_account.lake.id
  container_access_type = "private"
}

# 6.3 Le connecteur : une identité Azure que Databricks utilise pour accéder au stockage
resource "azurerm_databricks_access_connector" "ac" {
  name                = "ac-${var.project}"
  resource_group_name = azurerm_resource_group.rg.name
  location            = azurerm_resource_group.rg.location
  identity {
    type = "SystemAssigned"
  }
  tags = local.tags
}

# 6.4 La permission : le connecteur a le droit de lire et écrire dans le stockage
resource "azurerm_role_assignment" "ac_storage" {
  scope                = azurerm_storage_account.lake.id
  role_definition_name = "Storage Blob Data Contributor"
  principal_id         = azurerm_databricks_access_connector.ac.identity[0].principal_id
}

# =============================================================================
# 7. RELIER MON STOCKAGE À UNITY CATALOG (côté Databricks)
# =============================================================================

# 7.1 La "clé" : Unity Catalog utilisera le connecteur pour accéder au stockage
resource "databricks_storage_credential" "lake" {
  name = "cred-${var.project}"
  azure_managed_identity {
    access_connector_id = azurerm_databricks_access_connector.ac.id
  }
  comment    = "Accès au stockage ADLS du projet"
  depends_on = [azurerm_role_assignment.ac_storage]
}

# 7.2 L'emplacement : "ce dossier du stockage appartient au projet"
resource "databricks_external_location" "lake" {
  name            = "loc-${var.project}"
  url             = local.lake_url
  credential_name = databricks_storage_credential.lake.name
  comment         = "Conteneur lake du projet"
  depends_on      = [azurerm_storage_container.lake]
}

# 7.3 Le catalogue "unisson" : toutes ses tables sont rangées dans MON stockage
resource "databricks_catalog" "unisson" {
  name          = var.project
  storage_root  = "${local.lake_url}catalog"
  comment       = "Catalogue du projet Unisson"
  force_destroy = true # permet "terraform destroy" même s'il contient des tables
  depends_on    = [databricks_external_location.lake]
}

# 7.4 Les 3 couches du médaillon
resource "databricks_schema" "layer" {
  for_each      = toset(["bronze", "silver", "gold"])
  catalog_name  = databricks_catalog.unisson.name
  name          = each.key
  force_destroy = true
}

# 7.5 Le dossier des fichiers bruts téléchargés (Volume)
resource "databricks_volume" "raw" {
  name         = "raw"
  catalog_name = databricks_catalog.unisson.name
  schema_name  = databricks_schema.layer["bronze"].name
  volume_type  = "MANAGED"
  comment      = "Fichiers bruts Inside Airbnb (.csv.gz)"
}

# -----------------------------------------------------------------------------
locals {
  tags = {
    projet = var.project
    owner  = "etudiant"
  }
  # Nom du stockage : unique au monde, 24 caractères max, minuscules et chiffres seulement
  storage_name = substr("st${var.project}${substr(replace(var.subscription_id, "-", ""), 0, 6)}", 0, 24)
  lake_url     = "abfss://lake@${local.storage_name}.dfs.core.windows.net/"
}
