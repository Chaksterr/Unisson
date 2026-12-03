# Les "réglages" du projet. Les valeurs personnelles vont dans terraform.tfvars
# (non versionné). Les autres ont une valeur par défaut.

variable "subscription_id" {
  description = "ID de l'abonnement Azure for Students (az account show --query id -o tsv)"
  type        = string
}

variable "alert_email" {
  description = "E-mail qui reçoit les alertes budget"
  type        = string
}

variable "project" {
  description = "Nom court du projet, utilisé dans le nom des ressources"
  type        = string
  default     = "unisson"
}

variable "location" {
  description = "Région Azure"
  type        = string
  default     = "francecentral"
}

variable "node_type" {
  description = "Type de VM du cluster (4 vCPU : compatible avec le quota étudiant de 6 vCPU)"
  type        = string
  default     = "Standard_DS3_v2"
}

variable "autotermination_minutes" {
  description = "Arrêt automatique du cluster après X minutes d'inactivité"
  type        = number
  default     = 20
}

variable "enable_budget" {
  description = "Créer l'alerte budget (mettre false si l'abonnement la refuse)"
  type        = bool
  default     = true
}

variable "budget_amount" {
  description = "Budget mensuel en dollars"
  type        = number
  default     = 15
}
