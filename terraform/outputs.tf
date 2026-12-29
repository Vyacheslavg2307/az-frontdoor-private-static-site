# Resource Group
output "resource_group_name" {
  description = "Name of the resource group"
  value       = azurerm_resource_group.main.name
}

output "resource_group_location" {
  description = "Location of the resource group"
  value       = azurerm_resource_group.main.location
}

# Storage Account
output "storage_account_name" {
  description = "Name of the storage account"
  value       = azurerm_storage_account.static_site.name
}

output "storage_account_primary_web_endpoint" {
  description = "Primary static website endpoint"
  value       = azurerm_storage_account.static_site.primary_web_endpoint
}

output "storage_account_primary_blob_endpoint" {
  description = "Primary blob endpoint"
  value       = azurerm_storage_account.static_site.primary_blob_endpoint
}

# Front Door
output "frontdoor_profile_name" {
  description = "Name of the Front Door profile"
  value       = azurerm_cdn_frontdoor_profile.main.name
}

output "frontdoor_endpoint_hostname" {
  description = "Front Door default endpoint hostname"
  value       = azurerm_cdn_frontdoor_endpoint.main.host_name
}

output "frontdoor_endpoint_url" {
  description = "Front Door default endpoint URL"
  value       = "https://${azurerm_cdn_frontdoor_endpoint.main.host_name}"
}

# DNS Zone
output "dns_zone_name" {
  description = "Root DNS zone hosted in Azure DNS"
  value       = azurerm_dns_zone.main.name
}

output "dns_zone_name_servers" {
  description = "Azure-assigned nameservers — delegate the domain to these at the registrar"
  value       = azurerm_dns_zone.main.name_servers
}

# Custom Domain
output "custom_domain_name" {
  description = "Custom domain name configured in Front Door"
  value       = var.custom_domain_name
}

output "custom_domain_url" {
  description = "Custom domain URL"
  value       = "https://${var.custom_domain_name}"
}

output "custom_domain_validation_token" {
  description = "Validation token for custom domain (for DNS TXT record)"
  value       = azurerm_cdn_frontdoor_custom_domain.main.validation_token
  sensitive   = true
}

# WAF
output "waf_policy_id" {
  description = "ID of the WAF policy"
  value       = azurerm_cdn_frontdoor_firewall_policy.main.id
}

output "waf_policy_name" {
  description = "Name of the WAF policy"
  value       = azurerm_cdn_frontdoor_firewall_policy.main.name
}

output "waf_mode" {
  description = "WAF mode (Detection or Prevention)"
  value       = var.waf_mode
}

# Front Door SKU
output "frontdoor_sku" {
  description = "Front Door SKU being used"
  value       = local.frontdoor_sku
}
