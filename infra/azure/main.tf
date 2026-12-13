terraform {
  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 4.0"
    }
  }
}

provider "azurerm" {
  features {}
}

data "azurerm_client_config" "current" {}

locals {
  suffix = substr(replace(data.azurerm_client_config.current.subscription_id, "-", ""), 0, 10)
}

resource "azurerm_resource_group" "main" {
  name     = "cloud-photo-gallery-rg"
  location = "Sweden Central"
}

resource "azurerm_service_plan" "main" {
  name                = "cloud-photo-gallery-plan"
  resource_group_name = azurerm_resource_group.main.name
  location            = azurerm_resource_group.main.location
  os_type             = "Linux"
  sku_name            = "F1"
}

resource "azurerm_key_vault" "main" {
  name                       = "cpg-kv-${local.suffix}"
  resource_group_name        = azurerm_resource_group.main.name
  location                   = azurerm_resource_group.main.location
  tenant_id                  = data.azurerm_client_config.current.tenant_id
  sku_name                   = "standard"
  soft_delete_retention_days = 7
  purge_protection_enabled   = false
  rbac_authorization_enabled = true
}

resource "azurerm_linux_web_app" "main" {
  name                = "cloud-photo-gallery-${local.suffix}"
  resource_group_name = azurerm_resource_group.main.name
  location            = azurerm_resource_group.main.location
  service_plan_id     = azurerm_service_plan.main.id
  https_only          = true

  identity {
    type = "SystemAssigned"
  }

  site_config {
    always_on  = false
    ftps_state = "Disabled"

    application_stack {
      python_version = "3.12"
    }

    app_command_line = "gunicorn --bind=0.0.0.0:8000 app:app"
  }

  app_settings = {
    PHOTO_BUCKET                   = var.photo_bucket
    ENTRA_TENANT_ID                = var.entra_tenant_id
    ENTRA_API_CLIENT_ID            = var.entra_api_client_id
    ENTRA_FRONTEND_CLIENT_ID       = var.entra_frontend_client_id
    ENTRA_API_SCOPE                = var.entra_api_scope
    GA_MEASUREMENT_ID              = var.ga_measurement_id
    SCM_DO_BUILD_DURING_DEPLOYMENT = "true"
    AWS_DEFAULT_REGION             = "eu-north-1"
    TABLE_NAME                     = "cloud-photo-gallery"
    KEY_VAULT_URL                  = azurerm_key_vault.main.vault_uri
  }
}

resource "azurerm_role_assignment" "app_secrets" {
  scope                = azurerm_key_vault.main.id
  role_definition_name = "Key Vault Secrets User"
  principal_id         = azurerm_linux_web_app.main.identity[0].principal_id
}

resource "azurerm_role_assignment" "admin_secrets" {
  scope                = azurerm_key_vault.main.id
  role_definition_name = "Key Vault Secrets Officer"
  principal_id         = var.admin_object_id
}

output "webapp_name" {
  value = azurerm_linux_web_app.main.name
}

output "webapp_url" {
  value = "https://${azurerm_linux_web_app.main.default_hostname}"
}

output "key_vault_name" {
  value = azurerm_key_vault.main.name
}

output "resource_group_name" {
  value = azurerm_resource_group.main.name
}


