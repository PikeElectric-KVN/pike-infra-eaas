# 📊 Log Analytics module — `logAnalytics.bicep`

Creates the **shared Log Analytics workspace** of an environment. It is the destination of Application Insights ([../app-insights](../app-insights/README.md)) and of the App Service diagnostic settings, and its resource ID is the value of the `LOG_ANALYTICS_WORKSPACE_ID` variable that the other Pike modules already read.

| | |
|---|---|
| **File** | [logAnalytics.bicep](logAnalytics.bicep) |
| **Azure resources** | `Microsoft.OperationalInsights/workspaces` (`@2023-09-01`), `Microsoft.Insights/diagnosticSettings` |
| **Deployment scope** | Resource group |
| **`input.json` key** | `resourceTargets.logAnalyticsWorkspace` |
| **Name** | `log-pike-<env>` ([naming standard](../../docs/resource-naming-standard.md)) |

Based on `modules/monitoring.bicep` of the eaas repository, which fixes retention (30 / 90 days), daily cap (1 GB / none), SKU and public access per environment in code. Here every one of those is a GitHub Environment variable.

---

## 🔗 Deployment dependencies

The workspace needs only the resource group. Application Insights needs it, so it is added automatically when App Insights is `yes`.

```mermaid
flowchart LR
    RG["Resource group<br/>rg-&lt;workload&gt;-&lt;env&gt;"]
    RG --> LA["logAnalytics.bicep<br/>log-pike-&lt;env&gt;"]
    subgraph C["Created"]
      W["Log Analytics workspace"]
      D["Workspace diagnostics<br/>(audit)"]
    end
    LA --> W
    LA --> D
    W --> AI["Application Insights"]
    class RG pre
    class LA main
    class W,D made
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
| **Needs** | Resource group `rg-<workload>-<env>` | Added to the plan automatically |
| **Needed by** | Application Insights | When `applicationInsights` is `yes` and this target is `no`, the workspace is added automatically and **created only if missing** |
| **Used by** | Key Vault backup, Container Registry, Container Apps, Front Door diagnostics | Through `LOG_ANALYTICS_WORKSPACE_ID` (set it to this workspace's resource ID after the first deployment) |

## Fixed baseline

Not configurable: resource-context log access only (`enableLogAccessUsingOnlyResourcePermissions`), and a diagnostic setting `diag-log-pike-<env>` that keeps the workspace's own audit logs and metrics.

---

## Parameters

| Parameter | Source | Description |
|---|---|---|
| `skuName` | `LOG_ANALYTICS_SKU` | `PerGB2018` or `CapacityReservation` |
| `capacityReservationLevel` | `LOG_ANALYTICS_CAPACITY_RESERVATION_GB` *(optional)* | Commitment tier in GB/day; only with `CapacityReservation` |
| `retentionInDays` | `LOG_ANALYTICS_RETENTION_DAYS` | 30–730 |
| `dailyQuotaGb` | `LOG_ANALYTICS_DAILY_QUOTA_GB` | `-1` = no cap |
| `disableLocalAuth` | `LOG_ANALYTICS_DISABLE_LOCAL_AUTH` | `true` = Entra ID only, no shared keys |
| `publicNetworkAccessForIngestion` | `LOG_ANALYTICS_PUBLIC_NETWORK_ACCESS_INGESTION` | `Enabled` / `Disabled` |
| `publicNetworkAccessForQuery` | `LOG_ANALYTICS_PUBLIC_NETWORK_ACCESS_QUERY` | `Enabled` / `Disabled` |
| `environmentName`, `workload`, `location`, `tags` | `input.json` / `RESOURCE_TAGS` | |

---

## Resource targets and what they trigger

| `resourceTargets` key = `yes` | Plan entries triggered (deployment order) | Variables needed |
|---|---|---|
| `logAnalyticsWorkspace` | `resourceGroup` *(auto)* → **`logAnalyticsWorkspace`** | `RESOURCE_TAGS`; `LOG_ANALYTICS_*` (6 + 1 optional) |
| `applicationInsights` (this target `no`) | `resourceGroup` *(auto)* → `logAnalyticsWorkspace` *(auto, created only if missing)* → `applicationInsights` | as above, plus `APP_INSIGHTS_*` |

---

## GitHub Environment variables

Set in **GitHub → Settings → Environments → `<env>` → Environment variables**. Each environment has its own values.

| Variable | Required | Example (dev · prod) | Notes |
|---|---|---|---|
| `LOG_ANALYTICS_SKU` | Yes | `PerGB2018` | `PerGB2018` / `CapacityReservation` |
| `LOG_ANALYTICS_CAPACITY_RESERVATION_GB` | Only with `CapacityReservation` | `100` | 100, 200, 300, 400, 500, 1000, 2000, 5000, … |
| `LOG_ANALYTICS_RETENTION_DAYS` | Yes | `30` · `90` | 30–730 |
| `LOG_ANALYTICS_DAILY_QUOTA_GB` | Yes | `1` · `-1` | `-1` = no cap |
| `LOG_ANALYTICS_DISABLE_LOCAL_AUTH` | Yes | `true` | |
| `LOG_ANALYTICS_PUBLIC_NETWORK_ACCESS_INGESTION` | Yes | `Enabled` | `Disabled` needs an Azure Monitor Private Link Scope |
| `LOG_ANALYTICS_PUBLIC_NETWORK_ACCESS_QUERY` | Yes | `Enabled` | |
| `RESOURCE_TAGS` | Yes | `{"owner":"…","cost-center":"…","data-class":"…"}` | Existing variable |

## Outputs

| Output | Description |
|---|---|
| `deployedResourceId` | Workspace resource ID → value for `LOG_ANALYTICS_WORKSPACE_ID` |
| `deployedResourceName` | `log-pike-<env>` |
| `customerId` | Workspace ID used by agents and queries (not a secret) |
