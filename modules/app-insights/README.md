# 📈 Application Insights module — `appInsights.bicep`

Creates **workspace-based Application Insights** and connects the **App Service** of the same run to it: the App Service monitoring recommendation of the eaas repository, without its hard-coded values.

| | |
|---|---|
| **File** | [appInsights.bicep](appInsights.bicep) |
| **Azure resources** | `Microsoft.Insights/components` (`@2020-02-02`), `Microsoft.Insights/diagnosticSettings`; with App Service also `Microsoft.Web/sites/config` (appsettings) and `Microsoft.Authorization/roleAssignments` |
| **Deployment scope** | Resource group |
| **`input.json` key** | `resourceTargets.applicationInsights` |
| **Name** | `appi-<workload>-<env>` ([naming standard](../../docs/resource-naming-standard.md)) |
| **Workspace** | `LOG_ANALYTICS_WORKSPACE_ID` when set, otherwise `log-pike-<env>` ([../log-analytics](../log-analytics/README.md)) |

---

## 🔗 Deployment dependencies

Application Insights needs the Log Analytics workspace (added automatically, created only if missing). When `appService` is also `yes` it runs after it and connects the web app.

```mermaid
flowchart LR
    RG["Resource group<br/>rg-&lt;workload&gt;-&lt;env&gt;"]
    RG --> LA["Log Analytics workspace<br/>log-pike-&lt;env&gt;"]
    LA --> AI["appInsights.bicep<br/>appi-&lt;workload&gt;-&lt;env&gt;"]
    APP["App Service<br/>(when appService = yes)"] -.-> AI
    subgraph C["Created"]
      A["Application Insights component<br/>(workspace-based)"]
      D["Diagnostic setting"]
    end
    AI --> A
    AI --> D
    subgraph W["Only with App Service"]
      S["Web app settings<br/>(connection string, Entra auth)"]
      R["Monitoring Metrics Publisher<br/>for the web app identity"]
      WD["Diagnostics for web app + plan"]
    end
    AI -.-> S
    AI -.-> R
    AI -.-> WD
    class RG,LA pre
    class APP opt
    class AI main
    class A,D made
    class S,R,WD opt
    classDef pre fill:#fef3c7,stroke:#d97706,color:#78350f
    classDef main fill:#dbeafe,stroke:#2563eb,color:#172554,stroke-width:2px
    classDef made fill:#dcfce7,stroke:#16a34a,color:#14532d
    classDef opt fill:#f3f4f6,stroke:#6b7280,color:#374151,stroke-dasharray:4 3
    classDef ext fill:#ede9fe,stroke:#7c3aed,color:#3b0764
```

**Key:** 🟨 prerequisite the workflow adds to the plan automatically (created only if it does not exist yet) · 🟦 this module · 🟩 created by this module · ⬜ dashed = optional, only when its variable is set · 🟪 must already exist (not deployed here). Solid arrow = must exist first; dashed arrow = optional, or ordering only (runs after it when both are in the plan).

`LOG_ANALYTICS_WORKSPACE_ID`, when set, points App Insights at that workspace instead of `log-pike-<env>`.

---

## Dependencies

| Direction | Resource | Notes |
|---|---|---|
| **Needs** | Log Analytics workspace `log-pike-<env>` | Hard prerequisite: added automatically, created only if missing |
| **After** | App Service | When `appService` is also `yes`, deployed right after it (a failed App Service blocks it) |

## App Service connection (`appService` and `applicationInsights` both `yes`)

The web app and plan are the ones [appService.bicep](../appservice/appService.bicep) creates. Their names are rebuilt with the same formula, so nothing is typed by hand.

| What | Detail |
|---|---|
| App settings (merged into the existing ones) | `APPLICATIONINSIGHTS_CONNECTION_STRING`, `ApplicationInsightsAgent_EXTENSION_VERSION`, and `APPLICATIONINSIGHTS_AUTHENTICATION_STRING=Authorization=AAD` when local auth is off |
| Role | Web app system-assigned identity → **Monitoring Metrics Publisher** on the component (when local auth is off) |
| Diagnostic settings | Web app: all logs + metrics; plan: metrics; both to the workspace |

`appService.bicep` replaces **all** app settings with `APP_SERVICE_APP_SETTINGS` on every run. Because App Insights runs right after App Service in the same plan, the telemetry settings are written back each time. **Keep `applicationInsights` = `yes` whenever `appService` = `yes`.**

With `appService` = `no`, only the component is deployed (no App Service connection).

---

## Parameters

| Parameter | Source | Description |
|---|---|---|
| `applicationType` | `APP_INSIGHTS_APPLICATION_TYPE` | `web` / `other` |
| `disableLocalAuth` | `APP_INSIGHTS_DISABLE_LOCAL_AUTH` | `true` = Entra ID only |
| `publicNetworkAccessForIngestion` | `APP_INSIGHTS_PUBLIC_NETWORK_ACCESS_INGESTION` | `Enabled` / `Disabled` |
| `publicNetworkAccessForQuery` | `APP_INSIGHTS_PUBLIC_NETWORK_ACCESS_QUERY` | `Enabled` / `Disabled` |
| `samplingPercentage` | `APP_INSIGHTS_SAMPLING_PERCENTAGE` | 1–100 |
| `agentExtensionVersion` | `APP_INSIGHTS_AGENT_EXTENSION_VERSION` | Required only when `appService` = `yes`, e.g. `~3` |
| `workspaceResourceId` | `LOG_ANALYTICS_WORKSPACE_ID` *(optional)* | Empty = `log-pike-<env>` in the resource group |
| `connectAppService` | workflow (`appService` = `yes`) | |
| `environmentName`, `workload`, `purpose`, `location`, `tags` | `input.json` / `RESOURCE_TAGS` | |

---

## Resource targets and what they trigger

| `resourceTargets` keys = `yes` | Plan entries triggered (deployment order) | Variables needed |
|---|---|---|
| `applicationInsights` | `resourceGroup` *(auto)* → `logAnalyticsWorkspace` *(auto, created only if missing)* → **`applicationInsights`** | `RESOURCE_TAGS`; `LOG_ANALYTICS_*`; `APP_INSIGHTS_*` (5) |
| `appService` + `applicationInsights` (+ `logAnalyticsWorkspace`) | `resourceGroup` → `logAnalyticsWorkspace` → `virtualNetwork` *(auto)* → `appService` → **`applicationInsights`** | as above, plus `APP_SERVICE_*` and `APP_INSIGHTS_AGENT_EXTENSION_VERSION` |

The `LOG_ANALYTICS_*` variables are needed even when the workspace already exists, because the pipeline validates the prerequisite's parameters and runs What-If before skipping it.

---

## GitHub Environment variables

| Variable | Required | Example | Notes |
|---|---|---|---|
| `APP_INSIGHTS_APPLICATION_TYPE` | Yes | `web` | |
| `APP_INSIGHTS_DISABLE_LOCAL_AUTH` | Yes | `true` | |
| `APP_INSIGHTS_PUBLIC_NETWORK_ACCESS_INGESTION` | Yes | `Enabled` | |
| `APP_INSIGHTS_PUBLIC_NETWORK_ACCESS_QUERY` | Yes | `Enabled` | |
| `APP_INSIGHTS_SAMPLING_PERCENTAGE` | Yes | `100` | |
| `APP_INSIGHTS_AGENT_EXTENSION_VERSION` | When `appService` = `yes` | `~3` | Linux auto-instrumentation |
| `LOG_ANALYTICS_WORKSPACE_ID` | Optional | `/subscriptions/<sub>/resourceGroups/<rg>/providers/Microsoft.OperationalInsights/workspaces/<name>` | Existing variable |
| `RESOURCE_TAGS` | Yes | `{"owner":"…","cost-center":"…","data-class":"…"}` | Existing variable |

The deployment identity needs `Microsoft.Authorization/roleAssignments/write` on the resource group (User Access Administrator or RBAC Administrator) for the Monitoring Metrics Publisher assignment.

## Outputs

| Output | Description |
|---|---|
| `deployedResourceId` / `deployedResourceName` | The component |
| `workspaceResourceId` | Workspace the component writes to |
| `connectedWebAppName` | Connected web app; empty when not connected |
