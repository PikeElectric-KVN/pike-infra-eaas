# 🌐 Azure Front Door module — `frontDoor.bicep`

## 1. Overview

A reusable **Azure Front Door Standard/Premium** module for the PIKE EaaS flow. It deploys the profile, one endpoint, any number of origin groups, origins, routes, rule sets and custom domains, an optional WAF policy, and diagnostics.

The module contains no client- or environment-specific values. Every setting is data:

- `input.json` holds only **yes/no deploy flags** (`resourceTargets.azureFrontDoor`), like every other PIKE resource.
- All settings (SKU, origins, routes, domains, WAF) are **GitHub Environment variables** (`FRONT_DOOR_*`), so `dev`, `qa`, `uat` and `prod` each have their own configuration and the Bicep never changes.

| | |
|---|---|
| **Entry module** | [frontDoor.bicep](frontDoor.bicep) |
| **Deployment scope** | Resource group (Front Door itself is a global resource) |
| **Azure resources** | `Microsoft.Cdn/profiles` + `afdEndpoints`, `originGroups`, `origins`, `routes`, `ruleSets`, `rules`, `customDomains`, `secrets`, `securityPolicies` (`2026-10-01`); `Microsoft.Network/FrontDoorWebApplicationFirewallPolicies` (`2026-04-01`); `Microsoft.Network/dnsZones` records (`2018-05-01`, optional); `Microsoft.Insights/diagnosticSettings` |
| **`input.json` keys** | `resourceTargets.azureFrontDoor.deploy`, `resourceTargets.azureFrontDoor.endpoint.deploy`, `resourceTargets.azureFrontDoor.waf.deploy` |
| **Plan entry** | `frontDoor` in [.github/workflows/deploy.yml](../../../.github/workflows/deploy.yml) |
| **Validation** | [.github/scripts/validate-front-door.js](../../../.github/scripts/validate-front-door.js), run by the deploy action before What-If, and locally |

API versions are the newest GA versions that have Bicep types, checked with Bicep CLI 0.49.2. The reference implementation (Srinadh's EaaS) uses Microsoft.Cdn `2026-07-01`; this module uses the newer `2026-10-01`. Newer Microsoft.Cdn and WAF versions (`2026-11-01`, `2026-05-01`) have no Bicep types yet.

## 2. Features and supported SKUs

| Feature | Standard | Premium | Where it is configured |
|---|---|---|---|
| Profile, response timeout, tags | ✅ | ✅ | `FRONT_DOOR_SKU`, `FRONT_DOOR_RESPONSE_TIMEOUT_SECONDS`, `RESOURCE_TAGS` |
| Endpoint (default `*.azurefd.net` host) | ✅ | ✅ | `resourceTargets.azureFrontDoor.endpoint.deploy` |
| Multiple origin groups, health probes, load balancing, session affinity | ✅ | ✅ | `FRONT_DOOR_ORIGIN_GROUPS` |
| Multiple origins: priority, weight, ports, host header, certificate name check | ✅ | ✅ | `FRONT_DOOR_ORIGIN_GROUPS[].origins` |
| Origins over **Private Link** | ❌ | ✅ | `origins[].privateLink` |
| Multiple routes: patterns, protocols, HTTPS redirect, forwarding protocol, caching, compression, query strings | ✅ | ✅ | `FRONT_DOOR_ROUTES` |
| Rule sets (header, redirect, rewrite, cache rules) | ✅ | ✅ | `FRONT_DOOR_RULE_SETS` |
| Custom domains, managed certificates, Key Vault certificates, TLS 1.2/1.3 | ✅ | ✅ | `FRONT_DOOR_CUSTOM_DOMAINS` |
| Azure DNS records (TXT validation, CNAME, apex alias) | ✅ | ✅ | `customDomains[].dnsZoneId` |
| WAF custom rules: IP allow/block, geo allow/block, rate limiting, custom match rules | ✅ | ✅ | `FRONT_DOOR_WAF_POLICY` |
| WAF managed rule sets: Microsoft Default Rule Set, Bot Manager, exclusions, rule overrides | ❌ | ✅ | `FRONT_DOOR_WAF_POLICY.managedRuleSets` |
| Diagnostics: access, health probe and WAF logs, metrics | ✅ | ✅ | `LOG_ANALYTICS_WORKSPACE_ID` |

The validator rejects Premium-only features on a Standard profile, so an incompatible combination fails before anything reaches Azure. Classic Front Door (`Microsoft.Network/frontDoors`) is not supported.

## 3. Directory structure

```text
modules/networking/azure-front-door/
├── frontDoor.bicep               entry module: profile, endpoint, origin groups, origins, rule sets, routes,
│                                 security policy, diagnostics
├── frontDoorWaf.bicep            WAF policy (managed + custom rules, IP / geo / rate-limit helpers)
├── frontDoorCustomDomain.bicep   one custom domain + certificate secret (called once per domain)
├── frontDoorDnsRecords.bicep     TXT / CNAME / apex alias records in an Azure DNS zone (zone's resource group)
├── examples/
│   ├── dev.variables.json        complete Standard example (public origins, Detection-mode WAF)
│   └── prod.variables.json       complete Premium example (Private Link, custom domains, rule sets, managed WAF)
└── README.md
.github/scripts/validate-front-door.js   configuration checks (deploy action + local CLI)
```

The module sits under `modules/networking/`, next to the other edge and network modules (Application Gateway, load balancer).

## 4. Architecture

```mermaid
flowchart LR
    U(("Clients")) -->|"HTTPS<br/>www.contoso.com<br/>fde-pike-&lt;purpose&gt;-&lt;env&gt;-&lt;hash&gt;.azurefd.net"| EP
    subgraph AFD["afd-pike-&lt;env&gt; (global)"]
      EP["Endpoint<br/>fde-pike-&lt;purpose&gt;-&lt;env&gt;"]
      CD["Custom domains<br/>managed or Key Vault certificate"]
      SP["Security policy<br/>sp-fdfppike&lt;purpose&gt;&lt;env&gt;"]
      WAF["WAF policy<br/>fdfppike&lt;purpose&gt;&lt;env&gt;<br/>managed + custom rules"]
      RT["Routes<br/>/api/* · /*<br/>cache · compression · rule sets"]
      RS["Rule sets"]
      OG1["Origin group og-backend<br/>health probe · load balancing"]
      OG2["Origin group og-static"]
      CD --> RT
      EP --> RT
      SP -.-> WAF
      SP -.->|"protects"| EP & CD
      RT --> RS
      RT --> OG1 & OG2
    end
    OG1 -->|"public"| APP["App Service / Functions"]
    OG1 -->|"Private Link (Premium)"| APP2["App Service (DR region)"]
    OG2 -->|"public or Private Link"| ST["Storage static website"]
    RT -.-> CA["Container Apps · API Management · custom hosts"]
    DNS[("Azure DNS zone (optional)<br/>_dnsauth TXT · CNAME · apex alias")] -.-> CD
    AFD -.->|"diag-afd-pike-&lt;env&gt;"| LAW[("Log Analytics<br/>LOG_ANALYTICS_WORKSPACE_ID")]

    classDef opt fill:#fef9c3,stroke:#ca8a04,color:#713f12
    class WAF,SP,DNS,LAW opt
```

## 5. Bicep module dependencies

```mermaid
flowchart TD
    P["profile"] --> RS["ruleSets"] --> R["rules (serial)"]
    P --> OG["originGroups"] --> O["origins (serial)"]
    P --> EP["endpoint (if endpoint.deploy)"]
    P --> CD["frontDoorCustomDomain.bicep (per domain)<br/>secret → customDomain"]
    EP --> CD
    CD --> DNS["frontDoorDnsRecords.bicep<br/>(zone resource group, if dnsZoneId)"]
    W["frontDoorWaf.bicep (if waf.deploy)"] --> SP["securityPolicy (if WAF and a domain to protect)"]
    EP --> SP
    CD --> SP
    O --> RT["routes (if endpoint.deploy, serial)"]
    R --> RT
    CD --> RT
    SP --> RT
    P --> DG["diagnosticSettings (if workspace)"]
```

Routes come last: Azure needs an origin in the route's group, and the WAF is linked before any route carries traffic. Routes, origins and rules are written one at a time (`@batchSize(1)`), because concurrent writes to the same endpoint or rule set conflict.

**Parent / child flags:**

| `resourceTargets.azureFrontDoor.deploy` | `endpoint.deploy` | `waf.deploy` | Deployed |
|---|---|---|---|
| `no` | any | any | Nothing; children are ignored |
| `yes` | `yes` | `yes` | Everything; WAF on the endpoint and all custom domains |
| `yes` | `yes` | `no` | Everything except WAF policy and security policy |
| `yes` | `no` | `yes` | Profile, origin groups, origins, rule sets, custom domains (TXT record only), WAF linked to the custom domains. **No endpoint, no routes, no CNAME** |
| `yes` | `no` | `no` | Profile, origin groups, origins, rule sets, custom domains |

Inside the variables, every origin group, origin, route, custom domain and rule set accepts an optional `"deploy": "yes" \| "no"` (default `yes`). An item set to `no` is left out; a route pointing to a disabled origin group, domain or rule set is rejected.

## 6. Parameters

`frontDoor.bicep` parameters and where the workflow takes them from:

| Parameter | Type | Required | Default | Source |
|---|---|---|---|---|
| `environmentName` | string | ✅ | — | `input.json` → `environment` (`dev`, `qa`, `uat`, `prod`; the module also accepts `stg`) |
| `workload` | string | ✅ | — | `input.json` → `target.workload` (tag) |
| `purpose` | string | ✅ | — | `input.json` → `target.purpose` (endpoint and WAF names) |
| `tags` | object | ✅ | — | `RESOURCE_TAGS` (existing) |
| `skuName` | string | ✅ | — | `FRONT_DOOR_SKU` |
| `originResponseTimeoutSeconds` | int | | `60` | `FRONT_DOOR_RESPONSE_TIMEOUT_SECONDS` (16–240) |
| `deployEndpoint` | bool | | `true` | `input.json` → `resourceTargets.azureFrontDoor.endpoint.deploy` |
| `deployWaf` | bool | | `false` | `input.json` → `resourceTargets.azureFrontDoor.waf.deploy` |
| `originGroups` | array | | `[]` | `FRONT_DOOR_ORIGIN_GROUPS` |
| `routes` | array | | `[]` | `FRONT_DOOR_ROUTES` |
| `customDomains` | array | | `[]` | `FRONT_DOOR_CUSTOM_DOMAINS` |
| `ruleSets` | array | | `[]` | `FRONT_DOOR_RULE_SETS` |
| `wafPolicy` | object | | `{}` | `FRONT_DOOR_WAF_POLICY` |
| `diagnosticWorkspaceId` | string | | `''` | `LOG_ANALYTICS_WORKSPACE_ID` (existing) |

| Output | Description |
|---|---|
| `deployedResourceId` / `deployedResourceName` | Profile ID and name (inventory CSV) |
| `frontDoorId` | Front Door ID (GUID) for origin lock-down: App Service access restrictions with the `AzureFrontDoor.Backend` service tag **and** the `X-Azure-FDID` header |
| `endpointHostName` | `fde-pike-<purpose>-<env>-<hash>.<zone>.azurefd.net`, the CNAME target |
| `wafPolicyId` | WAF policy ID (empty without WAF) |
| `customDomainDns` | Per domain: the `_dnsauth` TXT record and the CNAME / alias record to create |

**Names** (built in the module; the `plan` job checks them before deployment):

| Resource | Pattern | Example (`purpose=app`, `env=dev`) | Rule |
|---|---|---|---|
| Profile | `afd-pike-<env>` (PIKE naming sheet) | `afd-pike-dev` | 1–260, letters, digits, hyphens |
| Endpoint | `fde-pike-<purpose>-<env>` | `fde-pike-app-dev` | 2–46, letters, digits, hyphens |
| WAF policy | `fdfppike<purpose><env>` | `fdfppikeappdev` | letters and digits, starting with a letter |
| Security policy | `sp-<WAF policy name>` | `sp-fdfppikeappdev` | |
| Diagnostic setting | `diag-<profile>` | `diag-afd-pike-dev` | |
| Customer certificate secret | `cert-<custom domain name>` | `cert-api-contoso-com` | |
| Origin groups, origins, routes, custom domains, rule sets | from the variables | `og-backend`, `route-api` | checked by the validator |

The profile follows the naming sheet (`afd-pike-<env>`), so **one profile per resource group and environment** is shared by every purpose deployed there; each purpose adds its own endpoint (`fde-pike-<purpose>-<env>`) and WAF policy. This is the "one profile, one endpoint per app" layout the EaaS cost review recommends. Different clients (workloads) get different resource groups and therefore separate profiles.

## 7. Required and optional settings

**Required:** `FRONT_DOOR_SKU`, plus the existing `RESOURCE_TAGS`. Everything else is optional: a profile with only a SKU is valid, and endpoint routes are added when `FRONT_DOOR_ROUTES` is set.

### `FRONT_DOOR_ORIGIN_GROUPS` (JSON array)

| Key | Required | Default | Allowed |
|---|---|---|---|
| `name` | ✅ | — | 1–90 letters, digits, hyphens |
| `deploy` | | `yes` | `yes` / `no` |
| `healthProbe.enabled` | | `true` | `false` only for a group with one origin |
| `healthProbe.protocol` | | `Https` | `Http`, `Https` |
| `healthProbe.path` | | `/` | starts with `/` |
| `healthProbe.requestType` | | `HEAD` | `GET`, `HEAD` |
| `healthProbe.intervalInSeconds` | | `100` | 1–255 |
| `loadBalancing.sampleSize` | | `4` | 1–255 |
| `loadBalancing.successfulSamplesRequired` | | `3` | ≤ `sampleSize` |
| `loadBalancing.additionalLatencyInMilliseconds` | | `50` | 0–1000 |
| `sessionAffinity` | | `Disabled` | `Enabled`, `Disabled` |
| `origins` | | `[]` | see below; a route needs at least one enabled origin |

**`origins[]`:**

| Key | Required | Default | Allowed / notes |
|---|---|---|---|
| `name` | ✅ | — | unique in the group |
| `hostName` | ✅ | — | host name or IPv4, no scheme or path |
| `hostHeader` | | `hostName` | Host header sent to the origin. Keep it equal to the origin's own host name for App Service and Container Apps |
| `httpPort` / `httpsPort` | | `80` / `443` | 1–65535 |
| `priority` | | `1` | 1–5 (lower = preferred; higher priorities are failover) |
| `weight` | | `1000` | 1–1000 (traffic split between origins of equal priority) |
| `certificateNameCheck` | | `true` | `false` accepts any origin certificate (a warning is logged) |
| `enabled` | | `true` | |
| `deploy` | | `yes` | |
| `privateLink` | | none | Premium only: `{ resourceId, groupId, location, requestMessage }` (see section 15) |

**Origin types** (host names are never hard-coded; take them from the origin resource's outputs or the portal):

| Origin | `hostName` example | Private Link `groupId` |
|---|---|---|
| App Service / Function App | `app-pike-app-dev-abc123.azurewebsites.net` | `sites` (slot: `sites-<slot>`) |
| Container Apps | `<app>.<env-domain>.<region>.azurecontainerapps.io` (external ingress) | `managedEnvironments` (environment resource ID) |
| Storage blob | `<account>.blob.core.windows.net` | `blob` |
| Storage static website | `<account>.z13.web.core.windows.net` | `web` |
| API Management | `<apim>.azure-api.net` | `Gateway` |
| Internal load balancer / VM | IP or host behind a **Private Link service** | none (`resourceId` = the Private Link service) |
| Custom / external | any public host name | not supported |

### `FRONT_DOOR_ROUTES` (JSON array)

| Key | Required | Default | Allowed / notes |
|---|---|---|---|
| `name` | ✅ | — | unique |
| `originGroup` | ✅ | — | an active origin group with at least one enabled origin |
| `deploy` | | `yes` | |
| `patternsToMatch` | | `["/*"]` | each starts with `/`; one pattern may not be used twice on the same domain |
| `supportedProtocols` | | `["Http","Https"]` | |
| `httpsRedirect` | | `Enabled` | needs `Https` in `supportedProtocols` |
| `forwardingProtocol` | | `HttpsOnly` | `HttpOnly`, `HttpsOnly`, `MatchRequest` |
| `linkToDefaultDomain` | | `Enabled` | `Disabled` requires at least one custom domain |
| `customDomains` | | `[]` | names from `FRONT_DOOR_CUSTOM_DOMAINS` |
| `ruleSets` | | `[]` | names from `FRONT_DOOR_RULE_SETS` |
| `originPath` | | none | path prefix added on the way to the origin, e.g. `/v1` |
| `enabled` | | `true` | |
| `cache.enabled` | | `false` | caching and compression are off unless `true` |
| `cache.queryStringCachingBehavior` | | `IgnoreQueryString` | `UseQueryString`, `IgnoreSpecifiedQueryStrings`, `IncludeSpecifiedQueryStrings` |
| `cache.queryParameters` | with *Specified* | — | array of query string names |
| `cache.compression.enabled` | | `true` | |
| `cache.compression.contentTypes` | | text, JSON, JavaScript, XML, SVG types | MIME types |

### `FRONT_DOOR_CUSTOM_DOMAINS` (JSON array)

| Key | Required | Default | Allowed / notes |
|---|---|---|---|
| `name` | ✅ | — | resource name, e.g. `www-contoso-com` |
| `hostName` | ✅ | — | FQDN, e.g. `www.contoso.com` (not `*.azurefd.net`) |
| `deploy` | | `yes` | |
| `certificateType` | | `ManagedCertificate` | `ManagedCertificate`, `CustomerCertificate` |
| `minimumTlsVersion` | | `TLS12` | `TLS12`, `TLS13` (TLS 1.0 is refused) |
| `keyVaultSecretId` | with `CustomerCertificate` | — | resource ID of the Key Vault **secret** (`…/vaults/<kv>/secrets/<name>`) |
| `secretVersion` | | latest | pin a version; empty = Front Door follows new versions |
| `dnsZoneId` | | none | resource ID of the public Azure DNS zone that contains `hostName` |
| `createDnsRecords` | | `true` | with `dnsZoneId`: write the TXT and CNAME / alias records |
| `dnsTtl` | | `3600` | 60–86400 |

### `FRONT_DOOR_RULE_SETS` (JSON array)

`[{ "name": "SecurityHeaders", "deploy": "yes", "rules": [{ "name": "AddHsts", "order": 1, "conditions": [], "actions": [...], "matchProcessingBehavior": "Continue" }] }]`. Names are letters and digits starting with a letter; orders are unique per rule set. `conditions` and `actions` use the Azure Front Door rule schema unchanged (`name` + `parameters` with `typeName`), so every condition and action Azure supports can be used.

### `FRONT_DOOR_WAF_POLICY` (JSON object)

| Key | Default | Allowed / notes |
|---|---|---|
| `mode` | `Prevention` | `Detection` logs matches only; `Prevention` blocks |
| `enabledState` | `Enabled` | |
| `requestBodyCheck` | `Enabled` | |
| `redirectUrl` | none | target of `Redirect` actions |
| `customBlockResponseStatusCode` | Azure default (403) | `200`, `403`, `405`, `406`, `429` |
| `customBlockResponseBody` | none | **base64-encoded** body |
| `managedRuleSets` | Premium: `Microsoft_DefaultRuleSet` 2.1 (Block) + `Microsoft_BotManagerRuleSet` 1.0; Standard: none | Azure schema, with `exclusions` and `ruleGroupOverrides`. Premium only. An explicit `[]` turns them off |
| `blockedIpRanges` | none | IPs / CIDRs to block (rule `BlockIpRanges`, priority 10) |
| `allowedIpRanges` | none | only these clients get through (rule `AllowIpRangesOnly`, priority 20) |
| `blockedCountries` / `allowedCountries` | none | ISO codes, e.g. `["KP"]` / `["US","CA"]` (priorities 30 / 31) |
| `ipMatchVariable` | `SocketAddr` | `SocketAddr` (connecting IP) or `RemoteAddr` (client IP from `X-Forwarded-For`) |
| `rateLimit` | none | `{ "threshold": 1000, "durationInMinutes": 1, "pathPrefix": "/" }`: requests per client IP per 1 or 5 minutes (priority 40) |
| `customRules` | `[]` | Azure custom-rule schema; **priority 100 or higher** (1–99 are used by the rules above) |

## 8. Complete examples

### `input.json`

Only the flags. The rest of the file is unchanged; the `azureFrontDoor` object sits **inside `resourceTargets`** and is optional (missing = no Front Door). A top-level `azureFrontDoor` section (the earlier layout) fails the `plan` job with a message to move it into `resourceTargets`.

```json
{
  "environment": "prod",
  "target": { "workload": "platform-svc", "system": "sap", "purpose": "app", "location": "eastus" },
  "resourceTargets": {
    "resourceGroup": "yes",
    "appService": "yes",
    "...": "no",
    "azureFrontDoor": {
      "deploy": "yes",
      "endpoint": { "deploy": "yes" },
      "waf": { "deploy": "yes" }
    }
  },
  "accessRequests": { "rbac": { "request": "no", "requestorEmail": "<requestor email>" }, "pim": { "request": "no", "requestorEmail": "<requestor email>" } }
}
```

| Request | Flags |
|---|---|
| Front Door off | `"azureFrontDoor": { "deploy": "no" }` or no `azureFrontDoor` key in `resourceTargets` |
| Profile + endpoint, no WAF (dev) | `{ "deploy": "yes", "endpoint": { "deploy": "yes" }, "waf": { "deploy": "no" } }` |
| Full edge with WAF (uat/prod) | `{ "deploy": "yes", "endpoint": { "deploy": "yes" }, "waf": { "deploy": "yes" } }` |
| Prepare profile, origins and domains before go-live | `{ "deploy": "yes", "endpoint": { "deploy": "no" } }` |

Any other key under `resourceTargets.azureFrontDoor` (for example `profile` or `originGroups`) fails the `plan` job with a pointer to the `FRONT_DOOR_*` variables.

### GitHub Environment variables

GitHub variables are strings: JSON values are stored as **single-line JSON**. Two complete, validated sets are in [examples/](examples/):

- [examples/dev.variables.json](examples/dev.variables.json): Standard SKU, App Service API origin + Container Apps frontend origin, `/api/*` without caching, `/*` cached, Detection-mode WAF with a rate limit.
- [examples/prod.variables.json](examples/prod.variables.json): Premium SKU, two regions over Private Link (priority failover), storage static website over Private Link, HSTS rule set, managed-certificate domain with Azure DNS records, Key Vault-certificate domain, Default Rule Set + Bot Manager, geo block, rate limit on `/api/`, a custom rule, diagnostics.

The `dev` `FRONT_DOOR_ROUTES` value, as stored in GitHub:

```json
[{"name":"route-api","originGroup":"og-backend","patternsToMatch":["/api/*"],"supportedProtocols":["Http","Https"],"httpsRedirect":"Enabled","forwardingProtocol":"HttpsOnly","cache":{"enabled":false}},{"name":"route-web","originGroup":"og-frontend","patternsToMatch":["/*"],"cache":{"enabled":true,"queryStringCachingBehavior":"IgnoreQueryString"}}]
```

Readable form of the `prod` origin group with Private Link failover:

```json
[
  {
    "name": "og-backend",
    "healthProbe": { "protocol": "Https", "path": "/health", "requestType": "GET", "intervalInSeconds": 30 },
    "loadBalancing": { "sampleSize": 4, "successfulSamplesRequired": 3, "additionalLatencyInMilliseconds": 50 },
    "origins": [
      { "name": "backend-eastus", "hostName": "app-pike-app-prod-abc123.azurewebsites.net", "priority": 1, "weight": 1000,
        "privateLink": { "resourceId": "/subscriptions/<subscription-id>/resourceGroups/rg-platform-svc-prod/providers/Microsoft.Web/sites/app-pike-app-prod-abc123", "groupId": "sites", "location": "eastus" } },
      { "name": "backend-westus", "hostName": "app-pike-app-prod-def456.azurewebsites.net", "priority": 2, "weight": 1000,
        "privateLink": { "resourceId": "/subscriptions/<subscription-id>/resourceGroups/rg-platform-svc-prod-dr/providers/Microsoft.Web/sites/app-pike-app-prod-def456", "groupId": "sites", "location": "westus" } }
    ]
  }
]
```

Validate a variable set locally before saving it in GitHub (no Azure access needed):

```bash
node .github/scripts/validate-front-door.js modules/networking/azure-front-door/examples/prod.variables.json --endpoint yes --waf yes --report front-door-report.md
```

## 9. Deployment flags

| Flag | Values | Default | Effect |
|---|---|---|---|
| `resourceTargets.azureFrontDoor.deploy` | `yes` / `no` | `no` (key missing) | Adds the `frontDoor` plan entry. `no` skips Front Door and ignores the child flags |
| `resourceTargets.azureFrontDoor.endpoint.deploy` | `yes` / `no` | `yes` | Endpoint, routes, endpoint CNAME records, WAF on the endpoint |
| `resourceTargets.azureFrontDoor.waf.deploy` | `yes` / `no` | `no` | WAF policy and security policy |
| `"deploy"` on items inside the variables | `yes` / `no` | `yes` | Leaves single origin groups, origins, routes, domains or rule sets out |

Front Door needs only the resource group (added automatically). When App Service, storage or Container Apps are in the same run, Front Door is deployed **after** them, so their origins exist first. A failed origin resource does **not** block Front Door: an origin is only a host name, so Front Door is deployed anyway, the run shows a warning (*deployed although … did not succeed*), and that origin is reported unhealthy until it answers. The run itself still fails because of the failed resource.

### Resource targets and what they trigger

Setting a key to `yes` in `input.json` → `resourceTargets` adds these entries to the deployment plan, in this order (computed from the plan job in [deploy.yml](../../../.github/workflows/deploy.yml)). *(auto)* = prerequisite added automatically: it is created only if it does not exist yet (the resource group is always applied). **The variables of an auto-added prerequisite are still required**, because the pipeline validates its parameters and runs What-If before deciding to skip it. `RESOURCE_TAGS` is needed by every run.

| `resourceTargets` key = `yes` | Plan entries triggered (deployment order) | Variables and secrets needed |
|---|---|---|
| `azureFrontDoor` | `resourceGroup` *(auto)* → **`frontDoor`** | `RESOURCE_TAGS`; `FRONT_DOOR_SKU` (other `FRONT_DOOR_*` optional) |

- `resourceTargets.azureFrontDoor` is an object: `deploy` adds the entry; `endpoint.deploy` and `waf.deploy` only change what the module creates.
- Ordered after `storageAccount`, `appService` and the Container Apps when they are in the same run, but **not blocked** by their failure (see section 9).

## 10. Environment variables actually consumed

**New variables introduced by this module** (Settings → Environments → `<env>` → Environment variables):

| Variable Name | Purpose | Required | Example | Configuration Location |
|---|---|---|---|---|
| `FRONT_DOOR_SKU` | Profile SKU (and WAF policy SKU) | **Yes** (when `resourceTargets.azureFrontDoor.deploy` = `yes`) | `Standard_AzureFrontDoor` (dev), `Premium_AzureFrontDoor` (prod) | GitHub Environment variable |
| `FRONT_DOOR_RESPONSE_TIMEOUT_SECONDS` | Origin response timeout | No (default `60`) | `60` | GitHub Environment variable |
| `FRONT_DOOR_ORIGIN_GROUPS` | Origin groups, health probes, load balancing, origins, Private Link | No (needed for routes) | see [examples/](examples/) | GitHub Environment variable (single-line JSON) |
| `FRONT_DOOR_ROUTES` | Routes, caching, compression, domain and rule set links | No | see above | GitHub Environment variable (single-line JSON) |
| `FRONT_DOOR_CUSTOM_DOMAINS` | Custom domains, certificates, DNS zone | No | `[{"name":"www-contoso-com","hostName":"www.contoso.com"}]` | GitHub Environment variable (single-line JSON) |
| `FRONT_DOOR_RULE_SETS` | Rule sets and rules | No | see [examples/prod.variables.json](examples/prod.variables.json) | GitHub Environment variable (single-line JSON) |
| `FRONT_DOOR_WAF_POLICY` | WAF mode, managed rules, custom rules, IP / geo / rate limits | No (secure defaults) | `{"mode":"Prevention","rateLimit":{"threshold":1000,"durationInMinutes":1}}` | GitHub Environment variable (single-line JSON) |

**Existing variables reused** (already defined for other modules; nothing new to create):

| Variable Name | Purpose | Required | Example | Configuration Location |
|---|---|---|---|---|
| `RESOURCE_TAGS` | Tags (`owner`, `cost-center`, `data-class`; the module adds `env`, `workload`) | Yes | `{"owner":"platform-team","cost-center":"cc-0000","data-class":"internal"}` | GitHub Environment variable (existing) |
| `LOG_ANALYTICS_WORKSPACE_ID` | Diagnostic setting target | No | `/subscriptions/<subscription-id>/resourceGroups/<rg>/providers/Microsoft.OperationalInsights/workspaces/log-pike-prod` | GitHub Environment variable (existing) |

**Values that come from `input.json`, not variables:** environment, workload, purpose (names, tags) and the three deploy flags. No location variable is needed: Front Door is global, and each Private Link origin carries its own `location`.

**No new secrets.** Certificates stay in Key Vault (`keyVaultSecretId` is a resource ID, not a secret value). Origin resource IDs and DNS zone IDs are configuration, not credentials.

## 11. Existing authentication secrets and how they are reused

These secrets already exist in every GitHub Environment. **They are not new requirements of this module and must not be recreated:**

| Existing secret | How Front Door uses it |
|---|---|
| `AZURE_CLIENT_ID`, `AZURE_TENANT_ID`, `AZURE_SUBSCRIPTION_ID` | The existing `context` and `deploy` jobs sign in with `azure/login@v2` (OIDC) and verify the subscription. The Front Door entry runs in that same session; no other sign-in, no credentials in Bicep or `input.json` |

## 12. GitHub Actions deployment process

No new workflow: Front Door is one more entry in the existing [deploy.yml](../../../.github/workflows/deploy.yml).

```mermaid
sequenceDiagram
    autonumber
    participant J as plan job
    participant C as context job
    participant D as deploy job (deploy-bicep action)
    participant V as validate-front-door.js
    participant A as Azure Resource Manager
    J->>J: read input.json, check resourceTargets.azureFrontDoor flags (only flags allowed)
    J->>J: check names afd-pike-{env}, fde-pike-{purpose}-{env}, fdfppike{purpose}{env}
    J->>J: add frontDoor entry (after App Service / storage / Container Apps when they are in the plan)
    C->>A: OIDC login with the existing secrets, verify subscription
    D->>D: read FRONT_DOOR_* variables, convert JSON / int / bool, check @allowed values
    D->>V: validate references, SKU compatibility, ranges
    V-->>D: errors (entry fails before What-If) / warnings (logged)
    D->>A: What-If
    D->>A: deploy frontDoor.bicep (profile → … → routes)
    D-->>J: result → run summary + inventory CSV row
```

## 13. DNS and custom domain configuration

Every custom domain needs **two DNS records**, created by the zone owner, or by the module when `dnsZoneId` points to an Azure DNS zone:

| Record | Name | Value | Purpose |
|---|---|---|---|
| TXT | `_dnsauth.<host>` (apex: `_dnsauth.<zone>`) | the domain's validation token (output `customDomainDns`, or the portal) | Proves ownership; Front Door validates the domain and, for managed certificates, issues the certificate |
| CNAME | `<host>` → `fde-pike-<purpose>-<env>-<hash>.<zone>.azurefd.net` | output `endpointHostName` | Sends traffic to Front Door |
| A (alias), apex only | `@` → the endpoint resource | Azure DNS alias record | CNAMEs are not allowed at the zone apex; outside Azure DNS use the provider's ALIAS/ANAME/CNAME-flattening |

Process:

1. Deploy with the domain in `FRONT_DOOR_CUSTOM_DOMAINS`. The domain is created in state *Pending*.
2. Create the TXT record (automatic with `dnsZoneId`). Validation usually completes within minutes. The token is valid for a limited time (7 days); regenerate it in the portal if it expires.
3. Associate the domain with a route (`routes[].customDomains`) and create the CNAME (automatic with `dnsZoneId`). Lower the TTL first when moving a live domain.
4. **Managed certificate:** issued and renewed by Front Door after validation; nothing to store.
5. **Customer certificate:** upload a PFX (or a certificate from a supported CA) to Key Vault, set `keyVaultSecretId` to the secret's resource ID and grant Front Door read access (section 17). Without `secretVersion`, Front Door rotates to new versions automatically.

The DNS zone may be in another resource group or subscription; the zone resource group is taken from `dnsZoneId`. Only public Azure DNS zones are automated.

## 14. WAF configuration

- **Mode:** start new environments in `Detection`, review the WAF log (`FrontDoorWebApplicationFirewallLog`), add exclusions for false positives, then switch to `Prevention`. Production should run in `Prevention`.
- **Managed rules (Premium):** default Microsoft Default Rule Set 2.1 + Bot Manager 1.0. Newer versions (the EaaS reference uses DRS 2.2 and Bot Manager 1.1) can be selected through `managedRuleSets` after checking availability in Azure.
- **Standard SKU:** custom rules only (IP, geo, rate limit, match rules); the validator rejects managed rule sets.
- **Rule order:** generated rules use priorities 10–40 (`BlockIpRanges` 10, `AllowIpRangesOnly` 20, `BlockCountries` 30, `AllowCountriesOnly` 31, `RateLimit` 40); your `customRules` must use 100+.
- **Security policy:** one policy (`sp-<WAF name>`) links the WAF to the endpoint's default domain and all custom domains for `/*`. A domain can be in only one security policy.
- **SKU match:** the WAF policy SKU is always the profile SKU.

## 15. Private Link configuration (Premium)

With Private Link, Front Door reaches the origin through a managed private endpoint in the origin's region, so the origin can disable public access.

| Setting | Meaning |
|---|---|
| `privateLink.resourceId` | Resource ID of the origin (App Service, Storage account, API Management, Container Apps environment) or of a Private Link service (internal load balancer) |
| `privateLink.groupId` | Target sub-resource (table in section 7); not used for a Private Link service |
| `privateLink.location` | Region of the origin, e.g. `eastus` |
| `privateLink.requestMessage` | Shown to the approver; default `Azure Front Door afd-pike-<env> (<purpose>)` |

**Approval:** every new connection is created as **Pending** on the origin resource and carries no traffic until it is approved. Approval is a deliberate manual step (the origin owner decides):

```bash
# List connections on the origin and their status (Pending / Approved / Rejected / Disconnected)
az network private-endpoint-connection list --id <origin resource ID> -o table
# Approve the Front Door connection (check the description = request message)
az network private-endpoint-connection approve --id <connection ID> --description "Approved for Front Door"
```

**Limitations:** Premium only; keep Private Link and public origins in separate origin groups (the validator warns about mixing); the hostName must still be the origin's own host name; external/custom origins and origins in another cloud cannot use Private Link. The EaaS reference automates approval in its deploy script. This module leaves it manual, so the pipeline identity needs no rights on the origin resource.

## 16. Diagnostics and monitoring

With `LOG_ANALYTICS_WORKSPACE_ID` set (the variable the other PIKE modules already use), the diagnostic setting `diag-afd-pike-<env>` sends:

| Category | Content |
|---|---|
| `FrontDoorAccessLog` | Every request: client IP, host, path, status, cache status, latency, origin |
| `FrontDoorHealthProbeLog` | Failed health probes per origin |
| `FrontDoorWebApplicationFirewallLog` | WAF matches and actions |
| `AllMetrics` | Request count, latency, origin health %, WAF request count, bytes |

Useful alerts (create in Azure Monitor): origin health percentage below 100 %, 5xx percentage, WAF blocked requests spike. Example query:

```kusto
AzureDiagnostics
| where Category == "FrontDoorAccessLog"
| summarize requests = count() by bin(TimeGenerated, 5m)
```

## 17. Azure RBAC permissions

For the existing OIDC deployment identity. **Contributor on the resource group** covers the Front Door rows; the other rows are on other scopes.

| Operation | Scope | Built-in role (least privilege) |
|---|---|---|
| Create / update profile, endpoint, origin groups, origins, routes, rule sets, custom domains, secrets, security policy | Front Door resource group | CDN Profile Contributor, or Contributor |
| Create / update the WAF policy and link it | Front Door resource group | Network Contributor or Contributor |
| Diagnostic setting | Profile + Log Analytics workspace | Monitoring Contributor (or Contributor) and access to the workspace |
| DNS records (`dnsZoneId`) | DNS zone | DNS Zone Contributor |
| Use a Key Vault certificate | Key Vault | Front Door (service principal *Microsoft.AzureFrontDoor-Cdn*, registered once per tenant) needs **Key Vault Secrets User** (RBAC vault) or *Get* on secrets and certificates (access-policy vault) |
| Approve Private Link connections | Origin resource | Contributor on the origin, or its private-endpoint-connection approval action. Done by the origin owner, not the pipeline |
| Read status | Profile | CDN Profile Reader / Reader |

## 18. Security considerations

- **No credentials in code or `input.json`:** authentication uses the existing OIDC secrets; certificates stay in Key Vault; the module holds no keys.
- **HTTPS by default:** routes default to HTTPS redirect and `HttpsOnly` forwarding; minimum TLS 1.2 (1.0 refused); certificate name check on.
- **WAF before traffic:** the security policy is deployed before the routes.
- **Origin lock-down:** origins should accept only Front Door traffic: Private Link (Premium) with public access disabled, or App Service access restrictions with the `AzureFrontDoor.Backend` service tag **and** the `X-Azure-FDID` header = output `frontDoorId`. Configure this on the origin resource; this module does not change origins.
- **Request body inspection** on by default; `Detection` mode raises a warning so it is not left on by accident.
- **IP allow-listing** uses `SocketAddr` by default (cannot be spoofed with `X-Forwarded-For`).

## 19. Known limitations

| Limitation | Detail / workaround |
|---|---|
| Incremental deployments | Removing an origin, route, rule set or domain from the variables does **not** delete it in Azure (ARM incremental mode). Delete it in the portal/CLI, removing route associations before the domain |
| One endpoint per purpose | Additional endpoints = additional purposes (separate deployments) sharing the profile |
| Shared profile per resource group | Purposes in the same resource group and environment share `afd-pike-<env>`; they must agree on `FRONT_DOOR_SKU` and the response timeout. Standard → Premium is an in-place upgrade; Premium → Standard is not |
| STG environment | The module accepts `stg`, but the PIKE workflow and the other modules support `dev`, `qa`, `uat`, `prod` only. STG needs a `stg` GitHub Environment, the workflow's `ENVIRONMENTS` list and the other modules' allowed values. Not changed here |
| Private Link approval | Manual (section 15) |
| Rule set conditions / actions | Passed to Azure unchanged; the validator checks structure, Azure checks the content (What-If) |
| DNS automation | Public Azure DNS zones only; other providers: create the records from output `customDomainDns` |
| Managed rule set versions | Defaults are DRS 2.1 / Bot Manager 1.0; select newer versions explicitly |
| Origin lock-down | Not configured on the origins by this module |
| Classic Front Door | Not supported (retired product) |

## 20. Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `plan` fails: `"resourceTargets.azureFrontDoor.<key>" is not supported in input.json` | A setting was put in `input.json` | Move it to the matching `FRONT_DOOR_*` variable; keep only the deploy flags |
| `plan` fails: `"azureFrontDoor" has moved` | `input.json` still has `azureFrontDoor` at the top level | Move the `azureFrontDoor` object inside `resourceTargets` |
| Entry fails: `GitHub Environment variable 'FRONT_DOOR_SKU' … is not defined` | Required variable missing | Add it to the GitHub Environment |
| Entry fails: `… is invalid: …JSON…` | A JSON variable is not valid JSON | Store single-line JSON; validate locally with the script in section 8 |
| Entry fails with a validator message (`originGroup … is not defined`, `privateLink requires … Premium`, `priority must be 100 or higher`, …) | Configuration error | Fix the named key; nothing reached Azure |
| Warning: `routes … are not deployed` | `endpoint.deploy` = `no` | Expected; set it to `yes` to publish routes |
| Warning: *Azure Front Door: deployed although … did not succeed* | An origin resource in the same run (App Service, storage, Container Apps) failed; Front Door was deployed anyway | Fix that resource and re-run; the origin turns healthy once it answers |
| Front Door entry *blocked* | The resource group failed (its only hard prerequisite) | Fix the resource group error |
| `Conflict` / `another operation is in progress` | Parallel changes to the same profile (another purpose or a portal change) | Re-run; the module already serializes routes, origins and rules |
| Endpoint returns 404 | No route matches, or the route's domain is not associated | Check `patternsToMatch`, `linkToDefaultDomain` and `customDomains` |
| 502 / 503 from Front Door | Origin unhealthy, wrong host header, certificate name mismatch, Private Link pending | Check `FrontDoorHealthProbeLog`, `hostHeader`, approve the Private Link connection |
| Custom domain stays *Pending* | TXT record missing or token expired (7 days) | Create `_dnsauth.<host>` with the current token; regenerate it in the portal if expired |
| Certificate stays *Pending* / *Failed* (customer certificate) | Front Door cannot read the Key Vault secret | Grant the Front Door service principal access (section 17); check the secret is a PFX with the full chain |
| WAF blocks legitimate traffic | False positive in a managed rule | Switch to `Detection`, find the rule ID in the WAF log, add an exclusion or rule override in `managedRuleSets` |

Read-only checks:

```bash
az afd profile show -g <rg> --profile-name afd-pike-<env> -o table
az afd endpoint list -g <rg> --profile-name afd-pike-<env> -o table
az afd origin-group list -g <rg> --profile-name afd-pike-<env> -o table
az afd route list -g <rg> --profile-name afd-pike-<env> --endpoint-name fde-pike-<purpose>-<env> -o table
az afd custom-domain list -g <rg> --profile-name afd-pike-<env> --query "[].{host:hostName,validation:domainValidationState,state:deploymentStatus}" -o table
```

## Comparison with the reference implementation (Srinadh EaaS)

| Feature | Srinadh EaaS | PIKE Implementation |
|---|---|---|
| Front Door Profile | `front-door-profile.bicep`, `afd-<app>-<env>`, Cdn `2026-07-01` | `frontDoor.bicep`, `afd-pike-<env>`, Cdn `2026-10-01`, configurable response timeout |
| Standard SKU | ✅ (uat) | ✅ (`FRONT_DOOR_SKU`) |
| Premium SKU | ✅ (prod) | ✅ (`FRONT_DOOR_SKU`) |
| Endpoints | One fixed endpoint | One endpoint per purpose, optional (`endpoint.deploy`) |
| Origin Groups | Fixed `og-app`, `og-func`, `og-override`, fixed probe (`/`, HEAD, 100 s) | Any number, configurable probe and load balancing, session affinity |
| Multiple Origins | One per group (web app, function app, override host) | Any number per group, priority / weight failover, ports, host header |
| Health Probes | Fixed | Configurable protocol, path, request type, interval; can be disabled for single-origin groups |
| Routing Rules | Two fixed routes (`/*`, `/api/*`) | Any number: patterns, protocols, redirect, forwarding, caching, compression, query strings, origin path, rule sets |
| Custom Domains | ❌ | ✅ multiple, with Azure DNS records |
| Managed Certificates | ❌ | ✅ (and Key Vault certificates) |
| WAF | ✅ always deployed, Prevention | ✅ optional (`waf.deploy`), Detection or Prevention |
| Managed Rules | DRS 2.2 + Bot Manager 1.1 (Premium) | Default DRS 2.1 + Bot Manager 1.0 (Premium), any versions / exclusions / overrides through the variable |
| Custom Rules | IP allow-list (or block-all) + fixed rate limit | IP allow/block, geo allow/block, configurable rate limit, any custom rules |
| Private Link | ✅ App Service (`sites`), approved automatically by the deploy script | ✅ any supported origin type and sub-resource; approval manual by the origin owner |
| Diagnostics | `allLogs` + metrics, always | Access, health probe, WAF logs + metrics; optional (`LOG_ANALYTICS_WORKSPACE_ID`) |
| input.json Integration | — (per-environment Bicep files) | ✅ `resourceTargets.azureFrontDoor` flags (deploy / endpoint / waf), validated, optional |
| Environment Variables | Workflow inputs (origin host override), values in environment Bicep files | `FRONT_DOOR_*` per GitHub Environment; reuses `RESOURCE_TAGS`, `LOG_ANALYTICS_WORKSPACE_ID` |
| Existing Authentication Reuse | Own deploy script with OIDC | ✅ the existing PIKE OIDC login; no new secrets |
| Multi-Environment Support | Bicep file per environment (uat / prod) | Same Bicep for every environment; per-environment variables; `stg` accepted by the module (workflow support pending) |
