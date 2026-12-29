# Front Door WAF Policy
resource "azurerm_cdn_frontdoor_firewall_policy" "main" {
  name                = local.waf_policy_name
  resource_group_name = azurerm_resource_group.main.name
  sku_name            = local.frontdoor_sku
  mode                = var.waf_mode

  # Enable request body inspection for enhanced security
  request_body_check_enabled = true

  # Custom Rules - Example: Rate limiting
  custom_rule {
    name                           = "RateLimitRule"
    enabled                        = true
    priority                       = 100
    type                           = "RateLimitRule"
    rate_limit_duration_in_minutes = var.waf_rate_limit_duration_in_minutes
    rate_limit_threshold           = var.waf_rate_limit_threshold
    action                         = "Block"

    match_condition {
      # "/" matches every request path — intentional. This is a global
      # per-IP rate limit meant to apply site-wide, not a filter for a
      # specific route.
      match_variable     = "RequestUri"
      operator           = "Contains"
      negation_condition = false
      match_values       = ["/"]
    }
  }

  # Custom Rule - Block specific regions (example)
  custom_rule {
    name     = "GeoFilterRule"
    enabled  = false # Disabled by default, enable if needed
    priority = 200
    type     = "MatchRule"
    action   = "Block"

    match_condition {
      match_variable     = "RemoteAddr"
      operator           = "GeoMatch"
      negation_condition = false
      match_values       = ["CN", "RU"] # Example: Block China and Russia
    }
  }

  # Managed Rule Set: Microsoft Default Rule Set (DRS)
  # Provides OWASP protection against common vulnerabilities
  managed_rule {
    type    = "Microsoft_DefaultRuleSet"
    version = var.waf_drs_version
    action  = "Block"
  }

  # Managed Rule Set: Microsoft Bot Manager Rule Set
  # Protects against malicious bots
  managed_rule {
    type    = "Microsoft_BotManagerRuleSet"
    version = var.waf_bot_manager_version
    action  = "Block"
  }

  tags = local.common_tags
}
