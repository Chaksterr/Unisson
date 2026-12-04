# Ce que Terraform affiche à la fin de "terraform apply"

output "workspace_url" {
  description = "Adresse du workspace Databricks (à ouvrir dans le navigateur)"
  value       = "https://${azurerm_databricks_workspace.ws.workspace_url}"
}

output "cluster_id" {
  description = "Identifiant du cluster"
  value       = databricks_cluster.single.id
}

output "storage_account" {
  description = "Mon propre stockage ADLS Gen2"
  value       = azurerm_storage_account.lake.name
}

output "catalog" {
  description = "Catalogue Unity Catalog du projet (tables rangées dans MON stockage)"
  value       = databricks_catalog.unisson.name
}

output "managed_resource_group" {
  description = "Groupe de ressources géré par Databricks (VM, stockage, réseau)"
  value       = azurerm_databricks_workspace.ws.managed_resource_group_name
}
