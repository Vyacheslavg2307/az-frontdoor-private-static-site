locals {
  # Common tags applied to all resources
  common_tags = merge(
    {
      Environment = var.environment
      Owner       = var.owner
      ManagedBy   = "Terraform"
    },
    var.tags
  )

  # Generate unique names for resources
  # Azure Storage Account names: 3-24 chars, lowercase alphanumeric only
  # NOTE: plain truncation, no collision guard — two environment/owner
  # combinations sharing a long common prefix (>24 chars after stripping
  # non-alphanumerics) would truncate to the same name, which must be
  # globally unique across all of Azure. Not a risk for this single
  # deployment; would need a hash suffix (e.g. sha1(...) substr) if this
  # ever becomes a reusable module deployed more than once.
  storage_account_name = lower(replace("sa${var.environment}${var.owner}static", "/[^a-z0-9]/", ""))
  storage_account_name_truncated = substr(
    local.storage_account_name,
    0,
    min(24, length(local.storage_account_name))
  )

  # Front Door Profile name
  frontdoor_profile_name = "fd-${var.environment}-${var.owner}"

  # Front Door Endpoint name
  frontdoor_endpoint_name = "fde-${var.environment}-${var.owner}"

  # Origin Group name
  origin_group_name = "og-storage-${var.environment}"

  # Origin name
  origin_name = "origin-storage-${var.environment}"

  # Route name
  route_name = "route-default"

  # WAF Policy name
  waf_policy_name = "wafpolicy${var.environment}${replace(var.owner, "-", "")}"

  # Cache duration in Front Door rule format (d.HH:MM:SS)
  cache_duration_string = format("%d.00:00:00", var.cache_duration_days)

  # Premium is required: managed WAF rule sets and Private Link origin lockdown are Premium-only features
  frontdoor_sku = "Premium_AzureFrontDoor"
}
