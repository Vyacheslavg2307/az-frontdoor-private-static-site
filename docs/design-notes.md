# Design notes

Constraints found while deploying this stack, and how the configuration deals with them.

## Origin and routing

**The origin is the blob endpoint, not the static website endpoint.** Only the blob endpoint supports Private Link. Site files therefore live under `/$web`, which has two effects:

- The route sets `cdn_frontdoor_origin_path = "/$web"`, which prefixes every forwarded request. A URL rewrite rule is a poor substitute: Azure strips the trailing slash from the rewrite destination, and the provider rejects an empty `source_pattern`.
- `health_probe_path` must be `/$web/index.html`. With a wrong path the origin is marked unhealthy and every request fails with a generic error page that looks like a routing problem. Check the `OriginHealthPercentage` metric first.

**`$web` must allow anonymous blob reads.** Private Link provides network reachability only. Front Door's origin requests are unauthenticated, so `container_access_type` is `blob`, and the storage firewall blocks the public internet.

**Azure creates `$web` automatically** when static website hosting is enabled, so Terraform may need to import it.

**`public_network_access_enabled = false` also blocks the publisher.** It overrides `ip_rules`. The configuration keeps public access enabled with `default_action = "Deny"` and an explicit allowlist.

**HTML is excluded from the asset cache rule.** The SPA fallback rewrites `/about` to `/index.html` before the cache rule is evaluated. Without the exclusion, the application shell would be cached for days.

## WAF

**Default Rule Set 1.1 is used instead of 2.x.** Azure requires `action = "AnomalyScoring"` for version 2.0 and later, and the provider version used for the deployment accepted only `Allow`, `Log`, `Block` and `Redirect`. Rule overrides must match the rule set version, because rule IDs differ between them.

## Provider

**`azurerm` is pinned to `~> 4.0`.** Version 5 changes the storage blob arguments, removes the `static_website` block and renames Front Door rule attributes.

**Rule priorities cannot be swapped in one step.** Azure rejects an update in which two rules briefly share a priority. Add `depends_on` between the rules, or split the change into two applies.

## Private Link approval

Front Door's connection arrives on the storage account as `Pending`, and Azure has no automatic approval for it. `private_link.tf` polls for up to three minutes and approves it with the Azure CLI. If it times out, a plain `terraform apply` does not retry; run:

```bash
terraform apply -replace="null_resource.approve_frontdoor_private_link"
```

## Subscription and propagation

- Free Trial and Student subscriptions cannot create Front Door in any tier.
- New subscriptions can be refused in some regions (`RequestDisallowedByAzure`). Try another region.
- `domainValidationState: Approved` does not mean the certificate has reached every edge location. Compare with the default endpoint before suspecting the configuration.
