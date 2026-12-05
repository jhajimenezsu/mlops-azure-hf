terraform {
  required_version = ">= 1.5.0"

  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 4.0"
    }
  }
}

provider "azurerm" {
  # Null falls back to ARM_SUBSCRIPTION_ID / the Azure CLI default.
  subscription_id = var.subscription_id

  # Terraform registers only the providers this workshop needs, so a fresh
  # subscription works without manual `az provider register` steps.
  resource_provider_registrations = "none"
  resource_providers_to_register = [
    "Microsoft.Compute",
    "Microsoft.Consumption",
    "Microsoft.ContainerRegistry",
    "Microsoft.Insights",
    "Microsoft.KeyVault",
    "Microsoft.MachineLearningServices",
    "Microsoft.ManagedIdentity",
    "Microsoft.Network",
    "Microsoft.OperationalInsights",
    "Microsoft.Storage",
  ]

  features {
    # Without this, destroy leaves the workspace soft-deleted for 14 days and
    # blocks re-creating it with the same name.
    machine_learning {
      purge_soft_deleted_workspace_on_destroy = true
    }
    resource_group {
      prevent_deletion_if_contains_resources = false
    }
    key_vault {
      purge_soft_delete_on_destroy = true
    }
  }
}