# Azure Front Door Static Site with a Private Origin

Terraform for a single-page application served through Azure Front Door Premium, with a web application firewall at the edge and a Blob Storage origin reached over Private Link.

![Site served through Front Door with its live verification panel](docs/screenshots/01-home-live-verification.png)

## Overview

The goal is a static site that is fast, uses HTTPS on a custom domain, and cannot be reached by bypassing the CDN. Front Door terminates TLS, applies the WAF and the caching rules, and connects to the storage account through a private endpoint it manages itself. The storage firewall denies all other traffic except an allowlisted publishing IP.

## Key features

- **Private origin**: Front Door reaches the blob endpoint over Private Link; no customer VNet is needed
- **WAF in Prevention mode**: Microsoft Default Rule Set 1.1, Bot Manager 1.0 and a per-IP rate limit
- **Custom domain** with an Azure-managed certificate and HTTP to HTTPS redirect
- **SPA fallback at the edge**: extensionless paths return `index.html` with HTTP 200
- **Caching**: long TTL for static assets, with HTML excluded from it
- **Azure DNS zone** in its own resource group, protected with `prevent_destroy`
- **Self-checking demo page** that tests HTTPS, Front Door headers, asset delivery, SPA fallback and WAF blocking from the browser

## Technology stack

| Area | Technology |
|---|---|
| Infrastructure as code | Terraform >= 1.6, `azurerm` ~> 4.0, `null` >= 3.0 |
| Edge | Azure Front Door Premium, Front Door WAF |
| Origin | Azure Blob Storage (`$web` container), Private Link |
| DNS | Azure DNS |
| Site | HTML, CSS and JavaScript, no build step |

## Architecture

```mermaid
flowchart LR
  U[Browser] -- HTTPS --> FD
  subgraph FD["Azure Front Door Premium"]
    WAF["WAF policy"] --> R["Route and rule set<br/>SPA fallback, caching"]
  end
  R -- "Private Link" --> ST["Storage account<br/>blob endpoint, $web"]
  OP["Publisher<br/>allowlisted IP"] -- "az storage blob upload-batch" --> ST
  DNS["Azure DNS zone"] -. "CNAME, TXT" .-> FD
```

### Project structure

```
.
├── terraform/
│   ├── frontdoor.tf         # Profile, endpoint, origin, route, rules, custom domain
│   ├── waf.tf               # WAF policy
│   ├── storage.tf           # Storage account and $web container
│   ├── private_link.tf      # Approves the Front Door private endpoint connection
│   ├── dns.tf               # DNS zone and records
│   ├── role-assignments.tf  # Blob publishing rights for the deployer
│   ├── main.tf, providers.tf, variables.tf, locals.tf, outputs.tf
│   ├── terraform.tfvars.example
│   └── backend.hcl.example
├── site/                    # Static content uploaded to $web
└── docs/
    ├── design-notes.md      # Provider and platform constraints behind the design
    └── screenshots/
```

## Prerequisites

- A **pay-as-you-go** Azure subscription. Front Door cannot be created on Free Trial or Student subscriptions
- Permission to create resources and role assignments
- A domain whose **nameservers** you can change at the registrar
- An existing storage account and container for Terraform state
- Terraform >= 1.6 and Azure CLI, logged in (`az login`) in the shell that runs Terraform

> **Cost:** Front Door Premium has a fixed fee of roughly 330 USD per month while it exists.

## Installation

### 1. Configure

```bash
az login
export ARM_SUBSCRIPTION_ID=$(az account show --query id -o tsv)

cd terraform
cp terraform.tfvars.example terraform.tfvars
cp backend.hcl.example backend.hcl
```

Edit both files. They are git-ignored.

### 2. Provision

```bash
terraform init -backend-config=backend.hcl
terraform apply
```

Azure creates the `$web` container itself when static website hosting is enabled. If the first apply stops with "a resource with the ID ... already exists" for `azurerm_storage_container.web`, import it and apply again:

```bash
STORAGE_ID=$(az storage account show \
  --name "$(terraform output -raw storage_account_name)" --query id -o tsv)
terraform import azurerm_storage_container.web \
  "$STORAGE_ID/blobServices/default/containers/\$web"
terraform apply
```

### 3. Delegate the domain

```bash
terraform output dns_zone_name_servers
```

Set these four values as the domain's nameservers at your registrar. This moves DNS for the whole domain, so recreate any existing records in the zone first. Validation and certificate rollout can take over an hour; the default endpoint (`terraform output frontdoor_endpoint_url`) does not depend on DNS.

### 4. Publish the site

```bash
az storage blob upload-batch \
  --account-name "$(terraform output -raw storage_account_name)" \
  --destination '$web' --source ../site \
  --auth-mode login --overwrite
```

The role assignment can take one or two minutes to propagate after the first apply. Later content updates need only this command, followed by a cache purge.

## Configuration

| Variable | Example | Description |
|---|---|---|
| `environment`, `owner` | `dev`, `example-team` | Used in resource names and tags. The storage account name is built from both and cut to 24 characters |
| `location` | `northeurope` | Must be a region that supports Front Door Private Link |
| `resource_group_name` | `rg-dev-static-website` | Resource group for the site |
| `dns_zone_name`, `custom_domain_name` | `example.com`, `app.example.com` | The custom domain must be a subdomain of the zone |
| `dns_zone_resource_group_name` | `rg-dev-dns` | Separate resource group for the zone |
| `management_ip_allowlist` | `["203.0.113.10"]` | Public IPs allowed to publish content |
| `deployer_principal_id` | unset | Principal that may publish. Defaults to the identity running Terraform |
| `storage_account_tier`, `storage_account_replication_type` | `Standard`, `GRS` | Storage settings |
| `blob_retention_days` | `7` | Soft-delete retention |
| `health_probe_path` | `/$web/index.html` | Must include `/$web` |
| `health_probe_interval_in_seconds` | `120` | 5 to 255 |
| `enable_compression`, `cache_duration_days` | `true`, `7` | Delivery settings for static assets |
| `waf_mode` | `Prevention` | `Prevention` or `Detection` |
| `waf_rate_limit_threshold`, `waf_rate_limit_duration_in_minutes` | `100`, `1` | Requests per IP per window (1 or 5 minutes) |
| `waf_drs_version`, `waf_bot_manager_version` | `1.1`, `1.0` | Managed rule set versions. See the design notes before changing them |
| `tags` | map | Extra tags |

## Usage examples

```bash
HOST=$(terraform output -raw custom_domain_name)

curl -sI "https://$HOST/"                      # 200
curl -sI "http://$HOST/"                       # 307 to https
curl -sI "https://$HOST/any/client/route"      # 200, SPA fallback
curl -sI "https://$HOST/?id=1%27%20OR%20%271%27%3D%271"   # 403, blocked by the WAF
```

Check that the origin is locked down:

```bash
az storage account show --name "$(terraform output -raw storage_account_name)" \
  --query "networkRuleSet.{default:defaultAction, allowed:ipRules[].ipAddressOrRange}"
```

Purge the cache after publishing:

```bash
az afd endpoint purge \
  --resource-group "$(terraform output -raw resource_group_name)" \
  --profile-name "$(terraform output -raw frontdoor_profile_name)" \
  --endpoint-name <endpoint-name> --content-paths '/*'
```

### Example output

The WAF rejecting a SQL-injection pattern. The `x-azure-ref` header shows that the response came from Front Door:

![WAF returning 403](docs/screenshots/03-waf-block-request-details.png)

A path that does not exist on the origin still returns the application:

![SPA fallback](docs/screenshots/04-spa-fallback-full-navigation.png)

The screenshots are from the original deployment in August 2026, which is no longer online.

## Cleanup

The DNS resource group, the DNS zone and the Front Door profile have `prevent_destroy`, so `terraform destroy` is refused by default. To remove everything, delete those three `lifecycle` blocks and run `terraform destroy`. Point the domain's nameservers elsewhere first.

## Validation status

- `terraform fmt` and `terraform validate` pass, with one deprecation warning for the `static_website` block (removed in `azurerm` 5.0).
- The site was served locally and its assets and element references were checked.
- The stack was deployed and verified on Azure in August 2026. Later cleanup (configurable DNS resource group, external backend settings) has been validated but not re-applied to a live subscription.

## Known limitations

- `$web` allows anonymous blob reads, because Private Link gives Front Door a network path but no identity. The storage firewall is the access boundary.
- Publishing depends on a static IP allowlist.
- Private Link approval runs through `local-exec` and needs an authenticated Azure CLI.

## Roadmap

- Publish from a CI runner inside a VNet and remove the IP allowlist
- Move to the `azurerm_storage_account_static_website` resource and `azurerm` 5.x
- Default Rule Set 2.x once the provider version in use accepts anomaly scoring
- Front Door access and WAF logs in Log Analytics
