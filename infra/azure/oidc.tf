locals {
  github_subject = "repo:ceyda-demir@131596688/cloud-photo-gallery@1492583224"

  github_identities = {
    plan = {
      subject = "${local.github_subject}:pull_request"
      role    = "Reader"
      scope   = azurerm_resource_group.main.id
    }

    deploy = {
      subject = "${local.github_subject}:ref:refs/heads/main"
      role    = "Website Contributor"
      scope   = azurerm_linux_web_app.main.id
    }
  }
}

resource "azurerm_user_assigned_identity" "github" {
  for_each = local.github_identities

  name                = "cpg-github-${each.key}"
  resource_group_name = azurerm_resource_group.main.name
  location            = azurerm_resource_group.main.location
}

resource "azurerm_federated_identity_credential" "github" {
  for_each = local.github_identities

  name                = "github-${each.key}"
  resource_group_name = azurerm_resource_group.main.name
  parent_id           = azurerm_user_assigned_identity.github[each.key].id

  audience = ["api://AzureADTokenExchange"]
  issuer   = "https://token.actions.githubusercontent.com"
  subject  = each.value.subject
}

resource "azurerm_role_assignment" "github" {
  for_each = local.github_identities

  scope                            = each.value.scope
  role_definition_name             = each.value.role
  principal_id                     = azurerm_user_assigned_identity.github[each.key].principal_id
  skip_service_principal_aad_check = true
}

output "github_plan_client_id" {
  value = azurerm_user_assigned_identity.github["plan"].client_id
}

output "github_deploy_client_id" {
  value = azurerm_user_assigned_identity.github["deploy"].client_id
}
