# Azure Front Door Profile
resource "azurerm_cdn_frontdoor_profile" "main" {
  name                = local.frontdoor_profile_name
  resource_group_name = azurerm_resource_group.main.name
  sku_name            = local.frontdoor_sku

  tags = local.common_tags

  lifecycle {
    prevent_destroy = true
  }
}

# Front Door Endpoint
resource "azurerm_cdn_frontdoor_endpoint" "main" {
  name                     = local.frontdoor_endpoint_name
  cdn_frontdoor_profile_id = azurerm_cdn_frontdoor_profile.main.id

  tags = local.common_tags
}

# Front Door Origin Group
resource "azurerm_cdn_frontdoor_origin_group" "storage" {
  name                     = local.origin_group_name
  cdn_frontdoor_profile_id = azurerm_cdn_frontdoor_profile.main.id

  # Session affinity not needed for static content
  session_affinity_enabled = false

  # Health probe configuration
  health_probe {
    protocol            = "Https"
    path                = var.health_probe_path
    request_type        = "GET"
    interval_in_seconds = var.health_probe_interval_in_seconds
  }

  # Load balancing configuration
  load_balancing {
    sample_size                        = 4
    successful_samples_required        = 3
    additional_latency_in_milliseconds = 50
  }
}

# Front Door Origin - Storage Account
resource "azurerm_cdn_frontdoor_origin" "storage" {
  name                          = local.origin_name
  cdn_frontdoor_origin_group_id = azurerm_cdn_frontdoor_origin_group.storage.id
  enabled                       = true

  # Certificate validation
  certificate_name_check_enabled = true

  # Private Link connects to the blob endpoint; the static website endpoint does not support Private Link
  host_name          = azurerm_storage_account.static_site.primary_blob_host
  origin_host_header = azurerm_storage_account.static_site.primary_blob_host

  # HTTP port (not used since we enforce HTTPS)
  http_port = 80

  # HTTPS port
  https_port = 443

  # Priority and weight for load balancing (single origin)
  priority = 1
  weight   = 1000

  private_link {
    request_message        = "Private Link request from Front Door"
    target_type            = "blob"
    location               = azurerm_resource_group.main.location
    private_link_target_id = azurerm_storage_account.static_site.id
  }
}

# Front Door Route - Main routing configuration
resource "azurerm_cdn_frontdoor_route" "main" {
  name                          = local.route_name
  cdn_frontdoor_endpoint_id     = azurerm_cdn_frontdoor_endpoint.main.id
  cdn_frontdoor_origin_group_id = azurerm_cdn_frontdoor_origin_group.storage.id
  cdn_frontdoor_origin_ids      = [azurerm_cdn_frontdoor_origin.storage.id]

  # Origin is the blob endpoint, not the web endpoint — every request needs
  # this prefix to land on the real blob path (e.g. /assets/app.css only
  # exists at /$web/assets/app.css). Applies to all forwarded requests
  # uniformly; rewrite rules below only need to handle SPA fallback.
  cdn_frontdoor_origin_path = "/$web"

  # Enable the route
  enabled = true

  # Forward all traffic to origin
  forwarding_protocol = "HttpsOnly"

  # HTTPS redirect configuration
  https_redirect_enabled = true

  # Supported protocols
  supported_protocols = ["Http", "Https"]

  # Pattern matching - match all paths
  patterns_to_match = ["/*"]

  # Associate with custom domains (will be added after domain is created)
  cdn_frontdoor_custom_domain_ids = [azurerm_cdn_frontdoor_custom_domain.main.id]

  # Link Front Door Standard/Premium routes to WAF policies via security policy
  link_to_default_domain = true

  # Cache configuration
  cache {
    query_string_caching_behavior = "IgnoreQueryString"
    compression_enabled           = var.enable_compression
    content_types_to_compress = [
      "application/javascript",
      "application/json",
      "application/x-javascript",
      "application/xml",
      "text/css",
      "text/html",
      "text/javascript",
      "text/plain",
      "text/xml"
    ]
  }

  # Reference to rule set for SPA routing
  cdn_frontdoor_rule_set_ids = [azurerm_cdn_frontdoor_rule_set.spa_routing.id]

  depends_on = [
    azurerm_cdn_frontdoor_origin.storage
  ]
}

# Front Door Custom Domain
resource "azurerm_cdn_frontdoor_custom_domain" "main" {
  name                     = replace(var.custom_domain_name, ".", "-")
  cdn_frontdoor_profile_id = azurerm_cdn_frontdoor_profile.main.id
  host_name                = var.custom_domain_name

  tls {
    certificate_type = "ManagedCertificate"
  }
}

# Front Door Custom Domain Association
# This creates the HTTPS endpoint for the custom domain
resource "azurerm_cdn_frontdoor_custom_domain_association" "main" {
  cdn_frontdoor_custom_domain_id = azurerm_cdn_frontdoor_custom_domain.main.id
  cdn_frontdoor_route_ids        = [azurerm_cdn_frontdoor_route.main.id]
}

# Front Door Rule Set for SPA Routing
# Extensionless paths are rewritten to index.html and returned with HTTP 200
resource "azurerm_cdn_frontdoor_rule_set" "spa_routing" {
  name                     = "SpaRouting"
  cdn_frontdoor_profile_id = azurerm_cdn_frontdoor_profile.main.id
}

# Rule: SPA Fallback - Rewrite URLs to index.html for client-side routing
# This rule ensures that paths like /about, /profile, /settings/account all return index.html
resource "azurerm_cdn_frontdoor_rule" "spa_fallback" {
  name                      = "SpaFallback"
  cdn_frontdoor_rule_set_id = azurerm_cdn_frontdoor_rule_set.spa_routing.id
  order                     = 1
  behavior_on_match         = "Continue"

  # Conditions: Match requests that are NOT for actual files
  # We assume files have extensions, SPA routes do not
  conditions {
    url_file_extension_condition {
      operator         = "LessThan"
      negate_condition = false
      match_values     = ["1"]
      transforms       = ["Lowercase"]
    }
  }

  # Actions: Rewrite the path to /index.html. The route's
  # cdn_frontdoor_origin_path ("/$web") is prepended automatically on top of
  # this for every request, so no container prefix needed here.
  actions {
    url_rewrite_action {
      source_pattern          = "/"
      destination             = "/index.html"
      preserve_unmatched_path = false
    }
  }
}

# Rule: Set explicit cache TTL for versioned static assets (files with extensions)
resource "azurerm_cdn_frontdoor_rule" "cache_static" {
  name                      = "CacheStaticAssets"
  cdn_frontdoor_rule_set_id = azurerm_cdn_frontdoor_rule_set.spa_routing.id
  order                     = 2
  behavior_on_match         = "Continue"

  conditions {
    url_file_extension_condition {
      operator         = "Any"
      negate_condition = false
      match_values     = []
    }

    # Excludes .html specifically — without this, the SPA-fallback rewrite
    # above (order 1, behavior_on_match = "Continue") turns /about into
    # /index.html *before* this rule evaluates, so the ever-changing SPA
    # shell would otherwise match "has any extension" too and inherit this
    # multi-day cache meant only for versioned assets like app.js/app.css.
    url_file_extension_condition {
      operator         = "Equal"
      negate_condition = true
      match_values     = ["html"]
      transforms       = ["Lowercase"]
    }
  }

  actions {
    route_configuration_override_action {
      cache_behavior                = "OverrideAlways"
      cache_duration                = local.cache_duration_string
      query_string_caching_behavior = "IgnoreQueryString"
    }
  }
}

# Security Policy - Associate WAF with Front Door domains
resource "azurerm_cdn_frontdoor_security_policy" "main" {
  name                     = "SecurityPolicy"
  cdn_frontdoor_profile_id = azurerm_cdn_frontdoor_profile.main.id

  security_policies {
    firewall {
      cdn_frontdoor_firewall_policy_id = azurerm_cdn_frontdoor_firewall_policy.main.id

      association {
        # Associate WAF with custom domain
        domain {
          cdn_frontdoor_domain_id = azurerm_cdn_frontdoor_custom_domain.main.id
        }

        # Also protect the default Front Door endpoint
        domain {
          cdn_frontdoor_domain_id = azurerm_cdn_frontdoor_endpoint.main.id
        }

        patterns_to_match = ["/*"]
      }
    }
  }
}
