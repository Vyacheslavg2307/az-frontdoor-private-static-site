# Required

variable "environment" {
  type        = string
  description = "Environment name (e.g., dev, staging, prod)"
}

variable "owner" {
  type        = string
  description = "Owner or team responsible for the resources"
}

variable "location" {
  type        = string
  description = "Azure region for resource deployment (e.g., westeurope, eastus2)"
}

variable "resource_group_name" {
  type        = string
  description = "Name of the resource group"
}

variable "management_ip_allowlist" {
  type        = list(string)
  description = "Public IPs allowed to reach the storage account data plane directly (for `terraform apply` / publishing site content). Everything else is denied; Front Door reaches the origin via Private Link regardless of this list."
}

variable "deployer_principal_id" {
  type        = string
  default     = null
  description = "Object ID of the principal granted Storage Blob Data Contributor for publishing site content. Defaults to whoever is currently signed in to az/Terraform if left unset — set this explicitly once more than one person or a CI identity runs apply, otherwise each apply silently re-grants the role to whoever ran it last and revokes the previous grant."
}

variable "dns_zone_name" {
  type        = string
  description = "Root DNS zone to host in Azure DNS (e.g., example.com). custom_domain_name must be a subdomain of this zone."
}

variable "dns_zone_resource_group_name" {
  type        = string
  description = "Dedicated resource group for the DNS zone, kept separate from resource_group_name so the zone outlives the site stack."
}

variable "custom_domain_name" {
  type        = string
  description = "Custom domain name for Front Door (e.g., app.example.com)"
}

# Storage

variable "storage_account_tier" {
  type        = string
  description = "Storage account performance tier (Standard or Premium)"
  validation {
    condition     = contains(["Standard", "Premium"], var.storage_account_tier)
    error_message = "Must be Standard or Premium."
  }
}

variable "storage_account_replication_type" {
  type        = string
  description = "Storage account replication type (LRS, GRS, RAGRS, ZRS, GZRS, RAGZRS)"
  validation {
    condition     = contains(["LRS", "GRS", "RAGRS", "ZRS", "GZRS", "RAGZRS"], var.storage_account_replication_type)
    error_message = "Must be one of: LRS, GRS, RAGRS, ZRS, GZRS, RAGZRS."
  }
}

variable "blob_retention_days" {
  type        = number
  description = "Number of days to retain deleted blobs and containers"
}

# Front Door

variable "health_probe_path" {
  type        = string
  description = "Path used by the Front Door health probe"
}

variable "health_probe_interval_in_seconds" {
  type        = number
  description = "Interval between Front Door health probe requests (Azure limit: 5–255)"
  validation {
    condition     = var.health_probe_interval_in_seconds >= 5 && var.health_probe_interval_in_seconds <= 255
    error_message = "Azure requires a value between 5 and 255 seconds."
  }
}

variable "enable_compression" {
  type        = bool
  description = "Enable response compression for content delivery"
}

variable "cache_duration_days" {
  type        = number
  description = "Cache TTL in days applied to static assets (files with extensions)"
}

# WAF

variable "waf_mode" {
  type        = string
  description = "WAF mode: Detection (log only) or Prevention (block)"
  validation {
    condition     = contains(["Detection", "Prevention"], var.waf_mode)
    error_message = "Must be Detection or Prevention."
  }
}

variable "waf_rate_limit_threshold" {
  type        = number
  description = "Maximum requests per IP per rate-limit window before blocking"
}

variable "waf_rate_limit_duration_in_minutes" {
  type        = number
  description = "Rate-limit window duration in minutes (Azure supports 1 or 5 only)"
  validation {
    condition     = contains([1, 5], var.waf_rate_limit_duration_in_minutes)
    error_message = "Azure only supports 1 or 5 minutes."
  }
}

variable "waf_drs_version" {
  type        = string
  description = "Azure Front Door Default Rule Set (DRS) version"
}

variable "waf_bot_manager_version" {
  type        = string
  description = "Azure Front Door Bot Manager Rule Set version"
}

# Tags

variable "tags" {
  type        = map(string)
  description = "Additional tags to apply to all resources"
  default     = {}
}
