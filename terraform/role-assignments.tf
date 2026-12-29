# Lets the identity running Terraform/az CLI publish blobs into $web via
# Azure AD auth (--auth-mode login) instead of falling back to account keys.
resource "azurerm_role_assignment" "deployer_blob_contributor" {
  scope                = azurerm_storage_account.static_site.id
  role_definition_name = "Storage Blob Data Contributor"
  principal_id         = coalesce(var.deployer_principal_id, data.azurerm_client_config.current.object_id)
}
