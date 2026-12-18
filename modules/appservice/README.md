# 🌍 App Service module — `appService.bicep`

Creates a **Linux App Service plan** and a **web app** with VNet integration through its own delegated subnet.

| | |
|---|---|
| **File** | [appService.bicep](appService.bicep) |
| **Azure resources** | `Microsoft.Web/serverfarms`, `Microsoft.Web/sites`, `…/basicPublishingCredentialsPolicies` (`@2023-12-01`); `Microsoft.Network/virtualNetworks/subnets` (`@2023-09-01`) |
| **Deployment scope** | Resource group |
| **`input.json` key** | `resourceTargets.appService` |
| **Names** | Plan `asp-pike-<purpose>-<env>`; web app `app-pike-<purpose>-<env>-<suffix>` (globally unique, 6-character suffix); subnet `snet-<purpose>-app` |

---

## 🔗 Deployment dependencies

App Service needs the VNet (added automatically) and creates its own integration subnet. Application Insights, when also `yes`, runs right after it and connects to it.

```mermaid
flowchart LR
    RG["Resource group<br/>rg-&lt;workload&gt;-&lt;env&gt;"]
    RG --> VNET["Virtual network<br/>vnet-pike-&lt;env&gt;"]
    VNET --> APP["appService.bicep<br/>app-pike-&lt;purpose&gt;-&lt;env&gt;-&lt;suffix&gt;"]
    subgraph C["Created"]
      S["Integration subnet<br/>snet-&lt;purpose&gt;-app"]
      P["App Service plan<br/>asp-pike-&lt;purpose&gt;-&lt;env&gt;"]
      W["Web app<br/>(FTP / SCM basic auth off)"]
    end
    APP --> S
    APP --> P
    P --> W
    S --> W
    W -.-> AI["Application Insights<br/>(runs after, connects)"]
    class RG,VNET pre
    class APP main
    class S,P,W made
    class AI opt
    classDef pre fill:#fef3c7,stroke:#d97706,color:#78350f
    classDef main fill:#dbeafe,stroke:#2563eb,color:#172554,stroke-width:2px
    classDef made fill:#dcfce7,stroke:#16a34a,color:#14532d
    classDef opt fill:#f3f4f6,stroke:#6b7280,color:#374151,stroke-dasharray:4 3
    classDef ext fill:#ede9fe,stroke:#7c3aed,color:#3b0764
```

**Key:** 🟨 prerequisite the workflow adds to the plan automatically (created only if it does not exist yet) · 🟦 this module · 🟩 created by this module · ⬜ dashed = optional, only when its variable is set · 🟪 must already exist (not deployed here). Solid arrow = must exist first; dashed arrow = optional, or ordering only (runs after it when both are in the plan).

---

## Dependencies

| Direction | Resource | Notes |
|---|---|---|
| **Needs** | VNet `vnet-pike-<env>` | Looked up as `existing`. The plan adds RG → VNet automatically when `appService` is `yes` |
| **Creates** | Subnet `snet-<purpose>-app` | Delegated to `Microsoft.Web/serverFarms`; CIDR from `APP_SERVICE_SUBNET_ADDRESS_PREFIX` |
| **Needed by** | Azure Front Door (optional) | Front Door is deployed after App Service when both are in the run |

---

## Fixed security baseline

These are not configurable: HTTPS only, FTP and basic-auth (publishing profile) deployments off, remote debugging off, HTTP/2 on, a system-assigned managed identity, and access restrictions that deny by default (the SCM site uses the same rules as the app).

---

## Parameters

| Parameter | Source | Description |
|---|---|---|
| `skuName` | `APP_SERVICE_PLAN_SKU` | Plan SKU, e.g. `B1`, `S1`, `P0v3`, `P1v3` |
| `capacity` | `APP_SERVICE_PLAN_CAPACITY` | Number of instances (1–30; at least 2 when zone-redundant) |
| `zoneRedundant` | `APP_SERVICE_ZONE_REDUNDANT` | Premium v2/v3 only; fixed at creation |
| `linuxFxVersion` | `APP_SERVICE_RUNTIME` | Runtime stack, e.g. `DOTNETCORE\|8.0`, `NODE\|20-lts`, `PYTHON\|3.12` |
| `alwaysOn` | `APP_SERVICE_ALWAYS_ON` | Not supported on F1 / D1 |
| `minTlsVersion` | `APP_SERVICE_MIN_TLS_VERSION` | `1.2` / `1.3` (app and SCM site) |
| `publicNetworkAccess` | `APP_SERVICE_PUBLIC_NETWORK_ACCESS` | `Enabled` / `Disabled` |
| `allowedIpRanges` | `APP_SERVICE_ALLOWED_IP_RANGES` | IPs / CIDRs allowed while public; everything else is denied |
| `routeAllTraffic` | `APP_SERVICE_ROUTE_ALL_TRAFFIC` | All outbound through the subnet (`true`) or only private traffic (`false`) |
| `subnetAddressPrefix` | `APP_SERVICE_SUBNET_ADDRESS_PREFIX` | `/28` or larger (`/26` recommended) |
| `appSettings` | `APP_SERVICE_APP_SETTINGS` | JSON object of name/value pairs; a deployment replaces all app settings |
| `environmentName`, `workload`, `purpose`, `location`, `tags` | `input.json` / `RESOURCE_TAGS` | |

---

## Resource targets and what they trigger

Setting a key to `yes` in `input.json` → `resourceTargets` adds these entries to the deployment plan, in this order (computed from the plan job in [deploy.yml](../../.github/workflows/deploy.yml)). *(auto)* = prerequisite added automatically: it is created only if it does not exist yet (the resource group is always applied). **The variables of an auto-added prerequisite are still required**, because the pipeline validates its parameters and runs What-If before deciding to skip it. `RESOURCE_TAGS` is needed by every run.

| `resourceTargets` key = `yes` | Plan entries triggered (deployment order) | Variables and secrets needed |
|---|---|---|
| `appService` | `resourceGroup` *(auto)* → `virtualNetwork` *(auto)* → **`appService`** | `RESOURCE_TAGS`; `VNET_ADDRESS_PREFIXES`, `VNET_DNS_SERVERS`; `APP_SERVICE_*` (11) |

The module creates its own delegated subnet `snet-<purpose>-app`; the main subnet is not needed. When Front Door is in the same run it is deployed after App Service.

---

## GitHub Environment variables

Set these in **GitHub → Settings → Environments → `<env>` → Environment variables**. Each environment (`dev`, `qa`, `uat`, `prod`) has its own values; JSON values go on a **single line**. Read only when `resourceTargets.appService` = `yes`. All of them are required: a missing variable fails the entry with the variable's name.

| Variable | Required | Example | Notes |
|---|---|---|---|
| `APP_SERVICE_PLAN_SKU` | Yes | `B1` | `B1`, `S1`, `P0v3`, `P1v3`, … |
| `APP_SERVICE_PLAN_CAPACITY` | Yes | `1` | 1–30 |
| `APP_SERVICE_ZONE_REDUNDANT` | Yes | `false` | `true` needs Premium v2/v3 and capacity ≥ 2 |
| `APP_SERVICE_RUNTIME` | Yes | `DOTNETCORE\|8.0` | `linuxFxVersion` |
| `APP_SERVICE_ALWAYS_ON` | Yes | `true` | Must be `false` on F1 / D1 |
| `APP_SERVICE_MIN_TLS_VERSION` | Yes | `1.2` | `1.2` / `1.3` |
| `APP_SERVICE_PUBLIC_NETWORK_ACCESS` | Yes | `Enabled` | `Enabled` / `Disabled` |
| `APP_SERVICE_ALLOWED_IP_RANGES` | Yes | `["203.0.113.10","198.51.100.0/24"]` | JSON array; `[]` = no public source allowed |
| `APP_SERVICE_ROUTE_ALL_TRAFFIC` | Yes | `true` | |
| `APP_SERVICE_SUBNET_ADDRESS_PREFIX` | Yes | `10.40.4.0/26` | Must fall inside `VNET_ADDRESS_PREFIXES` and not overlap other subnets |
| `APP_SERVICE_APP_SETTINGS` | Yes | `{"WEBSITE_RUN_FROM_PACKAGE":"1"}` | JSON object; `{}` for none. No secrets: use Key Vault references |
| `RESOURCE_TAGS` | Yes | `{"owner":"<owner>","cost-center":"<cost-center>","data-class":"<data-class>","ManagedBy":"Bicep"}` | Must contain `owner`, `cost-center`, `data-class`; the module adds `env` and `workload` |

No secret is needed by this module.

---

## Outputs

| Output | Description |
|---|---|
| `deployedResourceId` / `deployedResourceName` | Web app resource ID and final name |
| `resourceGuid` | Globally defined GUID the name suffix is derived from |
| `appServicePlanId` / `appServicePlanName` | Plan resource ID and name |
| `defaultHostName` | `<name>.azurewebsites.net` |
| `principalId` | Object ID of the web app's system-assigned identity |
| `integrationSubnetId` | Resource ID of `snet-<purpose>-app` |
