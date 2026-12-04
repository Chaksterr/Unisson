# Unisson

> **Plusieurs profils, une seule identité.**
> Un moteur Customer 360 sur **Azure Databricks**, démontré sur les données publiques **Airbnb Paris**.

Une même conciergerie peut gérer des dizaines de logements avec **plusieurs comptes Airbnb**.
Unisson **retrouve l'opérateur réel derrière ces comptes** (résolution d'identité), **classe hôtes et voyageurs en segments**,
et permet d'**interroger les données en français** avec un assistant IA.

![Architecture d'Unisson](assets/architecture.png)

<sub>Schéma modifiable : [`assets/architecture.excalidraw`](assets/architecture.excalidraw) (à ouvrir sur [excalidraw.com](https://excalidraw.com)).</sub>

---

## Stack

| Outil | Rôle |
|---|---|
| **Terraform** | Crée toute l'infrastructure Azure et Databricks, et la supprime à la fin |
| **Azure Databricks** (Premium) | Plateforme : notebooks, cluster, Unity Catalog |
| **ADLS Gen2** | Mon propre stockage : toutes les tables y sont rangées |
| **PySpark + Delta Lake** | Ingestion, couches Bronze / Silver, contraintes, MERGE, historique |
| **dbt** · **MLflow** · **LiteLLM** | Modèle client Gold · suivi du clustering · assistant IA *(à venir)* |

## Avancement

| Étape | État |
|---|---|
| Infrastructure (Terraform) : workspace, cluster, ADLS, catalogue `unisson` | ✅ |
| Ingestion des fichiers Inside Airbnb + empreintes SHA-256 | ✅ |
| Bronze : tables brutes | ✅ |
| Silver : nettoyage, quarantaine, contraintes, RGPD | ✅ |
| Gold : modèle client avec dbt | ⏳ |
| Résolution d'identité · segmentation · assistant IA | ⏳ |

## Organisation

```
unisson/
├── terraform/                Terraform (main.tf, variables.tf, outputs.tf)
├── notebooks/
│   ├── ingestion/            download_airbnb_sources
│   ├── bronze/               load_raw_files
│   └── silver/               clean_listings · clean_reviews · clean_neighbourhoods
├── dbt/                      modèle client Gold (à venir)
├── assets/                   schéma d'architecture (PNG + Excalidraw)
└── TODO.md                   avancement détaillé
```

---

## Reproduire le projet

### 0. Prérequis (une seule fois)

Un compte **Azure for Students**, et sur le PC :

```bash
curl -sL https://aka.ms/InstallAzureCLIDeb | sudo bash
```
```bash
wget -O - https://apt.releases.hashicorp.com/gpg | sudo gpg --dearmor -o /usr/share/keyrings/hashicorp-archive-keyring.gpg
echo "deb [arch=$(dpkg --print-architecture) signed-by=/usr/share/keyrings/hashicorp-archive-keyring.gpg] https://apt.releases.hashicorp.com $(lsb_release -cs) main" | sudo tee /etc/apt/sources.list.d/hashicorp.list
sudo apt update && sudo apt install -y terraform
```
```bash
curl -fsSL https://raw.githubusercontent.com/databricks/setup-cli/main/install.sh | sudo sh
```

### 1. Se connecter à Azure

```bash
az login
```
```bash
az account set --subscription "Azure for Students"
```
```bash
az provider register --namespace Microsoft.Databricks
```

### 2. Créer l'infrastructure (Terraform)

```bash
cd terraform
cp terraform.tfvars.example terraform.tfvars    # puis remplir subscription_id et alert_email
terraform init
terraform validate
```
Le workspace doit exister avant que le provider Databricks puisse créer le reste, d'où 2 `apply` au premier lancement :
```bash
terraform apply -target=azurerm_databricks_workspace.ws
```
```bash
terraform apply
```
```bash
terraform output    # affiche workspace_url, catalog, storage_account, cluster_id
```

### 3. Connecter la Databricks CLI

```bash
databricks auth login --host <workspace_url> --profile unisson
```
```bash
databricks current-user me -p unisson
```

### 4. Envoyer les notebooks dans Databricks

```bash
databricks workspace import-dir notebooks /Users/<ton-email>/unisson --overwrite -p unisson
```

### 5. Lancer les notebooks, dans cet ordre

Dans Databricks : ouvrir le notebook → **Connect** → `cl-unisson` → **Run all**.

| # | Notebook | Résultat |
|---|---|---|
| 1 | `ingestion/download_airbnb_sources` | Fichiers dans `unisson.bronze.raw` + table `bronze.manifest` |
| 2 | `bronze/load_raw_files` | `bronze.listings` · `bronze.reviews` · `bronze.neighbourhoods` |
| 3 | `silver/clean_listings` | `silver.listings` + `silver.listings_quarantine` |
| 4 | `silver/clean_reviews` | `silver.reviews` (sans données personnelles) |
| 5 | `silver/clean_neighbourhoods` | `silver.neighbourhoods` (20 arrondissements) |

### 6. Arrêter et nettoyer

Après chaque session : **Compute → `cl-unisson` → Terminate** (sinon arrêt automatique après 20 min).
À la fin du projet, sauvegarder les notebooks puis tout supprimer :
```bash
databricks workspace export-dir /Users/<ton-email>/unisson notebooks --overwrite -p unisson
```
```bash
cd terraform && terraform destroy
```

---

## Résultats

| Indicateur | Valeur |
|---|---|
| Annonces chargées (instantané du 16/09/2026) | 77 149 |
| Annonces valides / en quarantaine | 77 118 / 31 (0,04 %) |
| Règle à l'origine des rejets | R3 : prix supérieur à 10 000 € (31 annonces) |
| Annonces avec un prix | 56,4 % |
| Avis chargés → avis uniques en Silver | 2 503 875 → 2 474 769 (29 106 écartés, 1,16 %) |
| Voyageurs distincts | 2 184 218 |
| Arrondissements | 20 |

## Données

[Inside Airbnb](https://insideairbnb.com/get-the-data/), Paris, licence **CC BY 4.0**.
Les noms et commentaires des voyageurs ne dépassent pas la couche Bronze (minimisation RGPD).
