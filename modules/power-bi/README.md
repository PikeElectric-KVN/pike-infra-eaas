# 📊 Power BI Embedded module — `powerBiEmbedded.bicep`

Creates a **Power BI Embedded capacity** (A SKU, Gen2) with its **capacity administrators**, optional **Azure RBAC grants** for operators, and optional **diagnostics**. It provisions the **Azure capacity only**. Workspaces, reports, semantic models and tenant settings are Power BI service objects, not Azure resources, and this module does not create them (see section 1).

| | |
|---|---|
| **File** | [powerBiEmbedded.bicep](powerBiEmbedded.bicep) |
| **Azure resources** | `Microsoft.PowerBIDedicated/capacities@2021-01-01`; `Microsoft.Authorization/roleAssignments` (optional); `Microsoft.Insights/diagnosticSettings` (optional) |
| **Deployment scope** | Resource group `rg-<workload>-<env>` |
| **`input.json` key** | `resourceTargets.powerBiEmbedded` |
| **Name** | `pbipike<purpose><env><suffix>` (unique in the region, 3-63 lowercase letters and digits starting with a letter, 6-character suffix) |
| **Reference** | New module; no reference implementation in Srinadh's or Joel's repositories. Built from the `Microsoft.PowerBIDedicated` resource schema and Microsoft Learn |

## 1. Overview — what is Azure and what is Power BI

| Layer | Objects | Provisioned by | This module |
|---|---|---|---|
| **Azure (ARM)** | Power BI Embedded capacity `Microsoft.PowerBIDedicated/capacities`: SKU, region, capacity admins, tags, RBAC, diagnostics | Bicep / ARM | ✅ Yes |
| Azure (ARM) | Gen2 autoscale `Microsoft.PowerBIDedicated/autoScaleVCores` | Bicep / ARM | ❌ Not provided |
| **Power BI service** | Workspaces, workspace-to-capacity assignment, reports, semantic models (datasets), dataflows, embed tokens, workspace access | Power BI REST API / portal, by a Power BI admin or an allowed service principal | ❌ No (not ARM resources) |
| **Power BI tenant** | Tenant settings (for example "Service principals can use Power BI APIs"), Power BI private link, licences | Power BI / Fabric admin portal, Microsoft 365 licensing | ❌ No (tenant-level, not ARM) |

A capacity on its own does nothing until a workspace is assigned to it. Assigning a workspace is a Power BI service operation done by a capacity administrator (or someone with capacity assignment permission) who is also a workspace admin.

**A SKU or F SKU?** Microsoft recommends **Fabric F SKUs** ([modules/fabric](../fabric/README.md)) for new capacity purchases. A SKUs remain the Azure option for *embed for your customers* (app owns data) and **do not run Fabric items**. This module is for teams that specifically need Power BI Embedded.

## 2. Architecture

```mermaid
flowchart LR
    RG["Resource group<br/>rg-&lt;workload&gt;-&lt;env&gt;"]
    RG --> PBI["powerBiEmbedded.bicep<br/>pbipike&lt;purpose&gt;&lt;env&gt;&lt;suffix&gt;"]
    subgraph C["Created (Azure)"]
      CAP["Power BI Embedded capacity<br/>(A SKU, Gen2, admins)"]
    end
    PBI --> CAP
    PBI -.-> G["Azure Contributor on the capacity<br/>(POWER_BI_EMBEDDED.grants)"]
    PBI -.-> DIAG["Diagnostic setting<br/>diag-&lt;name&gt; (Engine + metrics)"]
    subgraph S["Power BI service (not deployed here)"]
      WS["Workspaces, reports,<br/>semantic models, tenant settings"]
    end
    CAP -. "assigned later by a capacity admin" .-> WS
    class RG pre
    class PBI main
    class CAP made
    class G,DIAG opt
    class WS ext
    classDef pre fill:#fef3c7,stroke:#d97706,color:#78350f
    classDef main fill:#dbeafe,stroke:#2563eb,color:#172554,stroke-width:2px
    classDef made fill:#dcfce7,stroke:#16a34a,color:#14532d
    classDef opt fill:#f3f4f6,stroke:#6b7280,color:#374151,stroke-dasharray:4 3
    classDef ext fill:#ede9fe,stroke:#7c3aed,color:#3b0764
```

**Key:** 🟨 prerequisite the workflow adds to the plan automatically (created only if it does not exist yet) · 🟦 this module · 🟩 created by this module · ⬜ dashed = optional, only when its variable is set · 🟪 not deployed here (Power BI service objects). Solid arrow = must exist first; dashed arrow = optional, or ordering only.

## 3. Features

| Feature | Detail |
|---|---|
| Capacity | A1-A8, tier `PBIE_Azure`, mode `Gen2` |
| Capacity administrators | Users (UPN) or service principals (object ID) in the subscription's tenant; at least one |
| Operator RBAC | Optional Azure **Contributor** on the capacity resource only, for those who scale, pause and resume it |
| Diagnostics | `Engine` log category and `AllMetrics` to Log Analytics |
| Validation | The workflow rejects empty or malformed `administrators` before deployment |

## 4. Resource types

| Resource | API version | Created when |
|---|---|---|
| `Microsoft.PowerBIDedicated/capacities` | 2021-01-01 (latest) | Always |
| `Microsoft.Authorization/roleAssignments` | 2022-04-01 | One per `grants` entry |
| `Microsoft.Insights/diagnosticSettings` | 2021-05-01-preview | `LOG_ANALYTICS_WORKSPACE_ID` set |

## 5. Input parameters

### `input.json`

| Key | Value |
|---|---|
| `resourceTargets.powerBiEmbedded` | `"yes"` deploys the capacity; `"no"` (default) skips it |

### GitHub Environment variable `POWER_BI_EMBEDDED` (one JSON object)

| Key | Required | Example `dev` | Notes |
|---|---|---|---|
| `sku` | Yes | `"A1"` | `A1` (1 v-core / 3 GB) … `A8` (128 v-cores / 400 GB); availability varies by region |
| `administrators` | Yes | `["SKumarMunis-Hex-adm@pike.com"]` | At least one; same tenant, no B2B guests |
| `grants` | Optional | `[]` | `[{"principalId":"<object id>","principalType":"Group"}]` → Azure Contributor on the capacity |

`LOG_ANALYTICS_WORKSPACE_ID` (optional, shared) turns on diagnostics. `RESOURCE_TAGS` (required, shared) supplies the tags.

### To Add Now (GitHub Environment `dev`)

Every GitHub variable this module needs, with the `dev` value to enter (single-line JSON):

| S.No | GitHub Variable | Value |
|---|---|---|
| 1 | `AZURE_CONTEXT` | `{"tags":{"owner":"<owner>","cost-center":"<cost-center>","data-class":"<data-class>","ManagedBy":"Bicep"}}` |
| 2 | `LOG_ANALYTICS` | `{"dailyQuotaGb":1,"retentionDays":30,"sku":"PerGB2018","disableLocalAuth":true,"publicNetworkAccessIngestion":"Enabled","publicNetworkAccessQuery":"Enabled","capacityReservationGb":0,"workspaceId":""}` |
| 3 | `POWER_BI_EMBEDDED` | `{"sku":"A1","administrators":["SKumarMunis-Hex-adm@pike.com"],"grants":[]}` |

- `AZURE_CONTEXT` → `tags` gives `RESOURCE_TAGS` (required). `LOG_ANALYTICS` → `workspaceId` gives `LOG_ANALYTICS_WORKSPACE_ID` (`""` = no diagnostics). Both are shared and already in [Dev_Environment_Variables.md](../../docs/Dev_Environment_Variables.md) → *To Add Now* (rows 2 and 20).
- `POWER_BI_EMBEDDED` is new (row 39). `administrators` is `SKumarMunis-Hex-adm@pike.com` for now (interim, until the owner confirms). Add or replace user principal names or service principal object IDs as needed; each must be a Member of the subscription's tenant, not a guest.
- No new secrets.

### Module parameters

| Parameter | Type | Default | Source |
|---|---|---|---|
| `environmentName`, `workload`, `location`, `purpose` | string | — | `input.json` |
| `skuName` | string (`A1`-`A8`) | — | `POWER_BI_EMBEDDED.sku` |
| `administrators` | string[] (min 1) | — | `POWER_BI_EMBEDDED.administrators` |
| `grants` | `{principalId, principalType}[]` | `[]` | `POWER_BI_EMBEDDED.grants` |
| `diagnosticWorkspaceId` | string | `''` | `LOG_ANALYTICS_WORKSPACE_ID` |
| `tags` | object | — | `RESOURCE_TAGS` |

## 6. Outputs

| Output | Description |
|---|---|
| `deployedResourceId` / `deployedResourceName` | The capacity |
| `resourceGuid` | Seed of the name suffix |
| `state` | Capacity state after deployment (for example `Succeeded`, `Paused`) |

## 7. Dependencies

| Dependency | Type | Detail |
|---|---|---|
| Resource group | Required, added automatically | `rg-<workload>-<env>` |
| Resource provider | Required | `Microsoft.PowerBIDedicated` registered in the subscription |
| Power BI tenant | Required | The subscription's Entra tenant must have Power BI; capacity admins must be members of that tenant |
| Log Analytics workspace | Optional | `LOG_ANALYTICS_WORKSPACE_ID` |
| Permissions | With `grants` | The deployment identity needs `Microsoft.Authorization/roleAssignments/write` on the resource group |

## 8. Deployment sequence

Plan order: `resourceGroup` *(auto)* → … → **`powerBiEmbedded`** (with the other analytics capacity, before the container platform).

Inside the module:
1. Capacity
2. Role grants
3. Diagnostic setting

**After deployment (Power BI side, outside this pipeline):**
1. A capacity admin assigns workspaces to the capacity: the Power BI admin portal, or the Power BI REST API `Groups - AssignToCapacity`.
2. The application registers for embedding (service principal profile or master user).
3. The Power BI admin allows service principals in the tenant settings if needed.

## 9. Example input

`input.json`:

```json
"resourceTargets": { "powerBiEmbedded": "yes" }
```

`POWER_BI_EMBEDDED` (dev):

```json
{"sku":"A1","administrators":["SKumarMunis-Hex-adm@pike.com"],"grants":[]}
```

`SKumarMunis-Hex-adm@pike.com` is the interim capacity administrator. Use user principal names or service principal object IDs; the workflow rejects an empty list or a placeholder.

## 10. Security

- **Two separate permission systems:**
  - *Capacity administrators* (`administrators`) manage the capacity inside Power BI.
  - *Azure RBAC* (`grants`) controls the Azure resource: scale, pause, resume, delete.
  - Keep both lists small.
- **Admins:** use groups for RBAC grants and named admin accounts or service principals for capacity admin. Guest (B2B) accounts are not accepted as capacity admins.
- **Data access:** report data is governed by Power BI workspace roles and row-level security, not by this module.
- **Audit:** engine activity goes to Log Analytics when diagnostics are on.

## 11. Networking

- The capacity has **no Azure network settings**. Users and applications reach it through the Power BI service endpoints (`*.powerbi.com`, `*.analysis.windows.net`).
- Power BI private link is a **tenant-level** setting configured by the Power BI admin, not part of this resource.
- Data sources behind private networks are reached with an on-premises data gateway or a VNet data gateway (Power BI service configuration).

## 12. Limitations

- **Not provisioned** (not ARM resources): workspaces, workspace assignment, reports, semantic models, dataflows, tenant settings, private link, licences.
- **Autoscale** (`autoScaleVCores`) is not provided.
- **Billing:** the capacity bills while it is running. Pause and resume are actions (portal, REST API), not template properties, and re-applying the template does not resume a paused capacity.
- **A SKUs do not run Fabric items.** For Fabric, or for Microsoft's recommended capacity model, use the Fabric module.
- **One region per capacity:** semantic models assigned to it are stored in that region.

## 13. Troubleshooting

| Symptom | Cause and fix |
|---|---|
| Plan fails: "administrators must be a JSON array…" / "is not a user principal name…" | Provide at least one UPN (`user@domain`) or service principal object ID; remove placeholders |
| Deployment error that an administrator is not found or not valid | The admin is not in the subscription's tenant, is a guest, or the UPN is misspelled |
| `MissingSubscriptionRegistration` | Register `Microsoft.PowerBIDedicated` |
| SKU not available in the region | Choose another A SKU or region |
| Capacity shows `Paused` | Resume it in the portal or with the REST API; the template does not resume it |
| Workspace cannot be assigned | The user is not a capacity admin (or lacks assignment permission) or not a workspace admin |

## Reference analysis

| Field | Detail |
|---|---|
| **Source Repository** | None — new module (no Power BI implementation in Srinadh's `eaas` or Joel's `Pike-Platform`) |
| **Original Module Path** | — |
| **Source Architecture** | Designed from the `Microsoft.PowerBIDedicated/capacities@2021-01-01` schema in the local Bicep type index and Microsoft Learn (name rule, SKU tiers, `administration.members`, Gen2 mode, diagnostic categories) |
| **Dependencies** | Resource group; `Microsoft.PowerBIDedicated` provider; Power BI tenant |
| **Parameters** | SKU, administrators, grants, diagnostics, tags |
| **Outputs** | `deployedResourceId`, `deployedResourceName`, `resourceGuid`, `state` |
| **Improvements** | Clear separation of the Azure capacity from Power BI service objects. Workflow validation of admins. Operator RBAC on the capacity only. Pike naming, tags and outputs |
| **Final Target Path** | `modules/power-bi/powerBiEmbedded.bicep` |
