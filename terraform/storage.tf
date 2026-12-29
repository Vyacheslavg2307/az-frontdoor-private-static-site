# Storage Account for Static Website Hosting
resource "azurerm_storage_account" "static_site" {
  name                     = local.storage_account_name_truncated
  resource_group_name      = azurerm_resource_group.main.name
  location                 = azurerm_resource_group.main.location
  account_tier             = var.storage_account_tier
  account_replication_type = var.storage_account_replication_type
  account_kind             = "StorageV2"

  # Enable static website hosting
  static_website {
    index_document     = "index.html"
    error_404_document = "index.html" # SPA fallback for 404s
  }

  # Front Door reaches the blob endpoint via Private Link, independent of these
  # settings. Public access stays enabled only so this one allowlisted IP (the
  # machine running `terraform apply` / publishing site content) can reach the
  # data plane directly — every other public request is denied by default.
  # Production would replace this static IP allowlist with a CI/CD runner
  # inside a VNet reaching storage over a private endpoint instead.
  public_network_access_enabled = true

  network_rules {
    default_action = "Deny"
    bypass         = ["AzureServices"]
    ip_rules       = var.management_ip_allowlist
  }

  # Enable HTTPS only
  https_traffic_only_enabled = true

  # Minimum TLS version
  min_tls_version = "TLS1_2"

  # Enable blob versioning for better data protection
  blob_properties {
    versioning_enabled = true

    delete_retention_policy {
      days = var.blob_retention_days
    }

    container_delete_retention_policy {
      days = var.blob_retention_days
    }
  }

  tags = local.common_tags
}

# $web is auto-created by Azure the moment static_website is enabled above,
# so it has to be imported into state (see README, Installation) rather than
# created here. container_access_type = "blob" (anonymous blob read) is
# required because Front Door's requests to the origin are unauthenticated
# HTTP GETs — Private Link only grants network reachability, not auth. Public
# internet traffic never reaches this point at all; that's blocked at the
# storage account's network_rules layer, which is the actual security boundary.
resource "azurerm_storage_container" "web" {
  name                  = "$web"
  storage_account_id    = azurerm_storage_account.static_site.id
  container_access_type = "blob"
}

# Real site content is published out-of-band via
# `az storage blob upload-batch --source ./site` (see README, Installation),
# not managed here — a Terraform-owned index.html would fight that upload on
# every apply, reverting to whatever content is hardcoded in this file.
