terraform {
  required_providers {
    azuread = {
      source  = "hashicorp/azuread"
      version = "~> 3.0"
    }
  }
}

provider "azuread" {}

data "azuread_client_config" "current" {}

variable "webapp_url" {
  type = string
}

locals {
  scope_id = "b87a7dd4-8188-4dc0-a2cd-4d9d3e578c94"
}

resource "azuread_application_registration" "api" {
  display_name                   = "Cloud Photo Gallery API"
  sign_in_audience               = "AzureADMyOrg"
  requested_access_token_version = 2
}

resource "azuread_application_permission_scope" "gallery" {
  application_id             = azuread_application_registration.api.id
  scope_id                   = local.scope_id
  value                      = "access_as_user"
  type                       = "User"
  admin_consent_display_name = "Access Photo Gallery"
  admin_consent_description  = "Access the Photo Gallery API"
  user_consent_display_name  = "Access Photo Gallery"
  user_consent_description   = "Access your photos"
}

resource "azuread_application_identifier_uri" "api" {
  application_id = azuread_application_registration.api.id
  identifier_uri = "api://${azuread_application_registration.api.client_id}"

  depends_on = [
    azuread_application_permission_scope.gallery
  ]
}

resource "azuread_service_principal" "api" {
  client_id = azuread_application_registration.api.client_id

  depends_on = [
    azuread_application_identifier_uri.api
  ]
}

resource "azuread_application_registration" "frontend" {
  display_name     = "Cloud Photo Gallery Web"
  sign_in_audience = "AzureADMyOrg"
}

resource "azuread_application_redirect_uris" "frontend" {
  application_id = azuread_application_registration.frontend.id
  type           = "SPA"

  redirect_uris = [
    "${trimsuffix(var.webapp_url, "/")}/",
    "http://localhost:5000/"
  ]
}

resource "azuread_application_api_access" "frontend" {
  application_id = azuread_application_registration.frontend.id
  api_client_id  = azuread_application_registration.api.client_id
  scope_ids      = [local.scope_id]

  depends_on = [
    azuread_service_principal.api,
    azuread_application_redirect_uris.frontend
  ]
}

resource "azuread_service_principal" "frontend" {
  client_id = azuread_application_registration.frontend.client_id

  depends_on = [
    azuread_application_api_access.frontend
  ]
}

resource "azuread_application_pre_authorized" "frontend" {
  application_id       = azuread_application_registration.api.id
  authorized_client_id = azuread_application_registration.frontend.client_id
  permission_ids       = [local.scope_id]

  depends_on = [
    azuread_service_principal.frontend
  ]
}

output "tenant_id" {
  value = data.azuread_client_config.current.tenant_id
}

output "api_client_id" {
  value = azuread_application_registration.api.client_id
}

output "frontend_client_id" {
  value = azuread_application_registration.frontend.client_id
}

output "api_scope" {
  value = "${azuread_application_identifier_uri.api.identifier_uri}/access_as_user"
}
