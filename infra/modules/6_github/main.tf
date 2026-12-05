terraform {
  required_providers {
    azuread = {
      source  = "hashicorp/azuread"
      version = "~> 3.0"
    }
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 4.0"
    }
  }
}

# Make the account running Terraform the owner explicitly: in tenants where
# users may register apps but are not admins, an app without owners cannot
# get a service principal or federated credential, nor be destroyed later.
data "azuread_client_config" "current" {}

locals {
  oidc_repo = (
    var.github_owner_id != null && var.github_repo_id != null
    ? "${var.github_owner}@${var.github_owner_id}/${var.github_repo}@${var.github_repo_id}"
    : "${var.github_owner}/${var.github_repo}"
  )
  oidc_subject = "repo:${local.oidc_repo}:ref:refs/heads/${var.branch}"
}

resource "azuread_application" "github" {
  display_name = var.app_name
  owners       = [data.azuread_client_config.current.object_id]
}

resource "azuread_service_principal" "github" {
  client_id = azuread_application.github.client_id
  owners    = [data.azuread_client_config.current.object_id]
}

resource "azuread_application_federated_identity_credential" "branch" {
  application_id = azuread_application.github.id
  display_name   = "github-${var.branch}"
  description    = "GitHub Actions on ${var.github_owner}/${var.github_repo}, branch ${var.branch}"
  issuer         = "https://token.actions.githubusercontent.com"
  subject        = local.oidc_subject
  audiences      = ["api://AzureADTokenExchange"]
}

resource "azurerm_role_assignment" "github" {
  scope                = var.resource_group_id
  role_definition_name = var.role_name
  principal_id         = azuread_service_principal.github.object_id
}
