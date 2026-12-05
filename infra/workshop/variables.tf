variable "subscription_id" {
  description = "Azure subscription ID. Null uses ARM_SUBSCRIPTION_ID or the Azure CLI default."
  type        = string
  default     = null
}

variable "location" {
  description = "Azure region for all resources."
  type        = string
  default     = "eastus"
}

variable "project" {
  description = "Short project name, used as the base name for resources."
  type        = string
}

variable "alert_email" {
  type        = string
  description = "Email address that receives budget alerts."
}

variable "storage_prefix" {
  type        = string
  description = "Prefix for the storage account name."
}

variable "security_prefix" {
  type        = string
  description = "Prefix for the security account name."
}

variable "github_owner_id" {
  type        = number
  description = "Numeric GitHub owner ID. Set with github_repo_id when Actions presents the immutable OIDC subject (owner@id/repo@id)."
  default     = null
}

variable "github_repo_id" {
  type        = number
  description = "Numeric GitHub repository ID. See github_owner_id."
  default     = null
}

variable "github_owner" {
  type        = string
  description = "GitHub owner."
}

variable "github_repo" {
  type        = string
  description = "GitHub repository."
}