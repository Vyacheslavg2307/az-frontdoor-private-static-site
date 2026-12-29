resource "azurerm_resource_group" "dns" {
  name     = var.dns_zone_resource_group_name
  location = var.location
  tags     = local.common_tags

  lifecycle {
    prevent_destroy = true
  }
}

resource "azurerm_dns_zone" "main" {
  name                = var.dns_zone_name
  resource_group_name = azurerm_resource_group.dns.name
  tags                = local.common_tags

  lifecycle {
    prevent_destroy = true
  }
}

# Relative record name under the zone, e.g. "app" from "app.example.com"
locals {
  dns_record_subdomain = trimsuffix(var.custom_domain_name, ".${var.dns_zone_name}")
}

resource "azurerm_dns_cname_record" "custom_domain" {
  name                = local.dns_record_subdomain
  zone_name           = azurerm_dns_zone.main.name
  resource_group_name = azurerm_resource_group.dns.name
  ttl                 = 3600
  record              = azurerm_cdn_frontdoor_endpoint.main.host_name
}

# Front Door domain-ownership validation. Only needed until the custom
# domain's validation_state reaches "Approved" — safe to remove afterward,
# but harmless to leave in place.
resource "azurerm_dns_txt_record" "validation" {
  name                = "_dnsauth.${local.dns_record_subdomain}"
  zone_name           = azurerm_dns_zone.main.name
  resource_group_name = azurerm_resource_group.dns.name
  ttl                 = 3600

  record {
    value = azurerm_cdn_frontdoor_custom_domain.main.validation_token
  }
}
