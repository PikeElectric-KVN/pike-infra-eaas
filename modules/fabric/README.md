# 🧵 Microsoft Fabric capacity module — `fabricCapacity.bicep`

Creates a **Microsoft Fabric capacity** (F SKU) in the target region with its **Fabric capacity administrators**, tags and optional **Azure RBAC grants** for operators. It provisions the **Azure infrastructure only**. Workspaces, Lakehouses, Warehouses, pipelines and other Fabric items are created in Fabric, not by Azure Resource Manager (see section 1).

| | |
|---|---|
| **File** | [fabricCapacity.bicep](fabricCapacity.bicep) |
| **Azure resources** | `Microsoft.Fabric/capacities@2023-11-01`; `Microsoft.Authorization/roleAssignments` (optional) |
| **Deployment scope** | Resource group `rg-<workload>-<env>` |
| **`input.json` key** | `resourceTargets.fabricCapacity` |
| **Name** | `fcpike<purpose><env><suffix>` (unique in the region, 3-63 lowercase letters and digits starting with a letter, 6-character suffix) |
| **Reference** | New module; no reference implementation in Srinadh's or Joel's repositories. Built from the `Microsoft.Fabric` resource schema and Microsoft Learn |

## 1. Overview — infrastructure vs Fabric items

| Layer | Objects | Provisioned by | This module |
|---|---|---|---|
| **Azure (ARM)** | Fabric capacity `Microsoft.Fabric/capacities`: SKU, region, capacity admins, tags, RBAC | Bicep / ARM | ✅ Yes |
| **Fabric workspace layer** | Workspaces, workspace-to-capacity assignment, workspace roles, workspace identity, Git integration | Fabric REST API, Fabric Terraform provider, Fabric CLI or portal, by an identity the Fabric admin allows | ❌ No |
| **Fabric items** | Lakehouses, Warehouses, notebooks, pipelines, semantic models, reports, Eventhouses, shortcuts | Same as above | ❌ No |
| **Fabric tenant** | Tenant settings ("Users can create Fabric items", service principal API access), private link, licences, domains | Fabric admin portal | ❌ No |

A capacity on its own creates no workspace. Fabric items run only in workspaces assigned to a capacity.

**API version.** `2023-11-01` is the only generally available version of `Microsoft.Fabric/capacities`. The preview versions (`2025-01-15-preview` and later) add capacity overage settings. Those settings are not offered, so the module stays on GA.

## 2. Architecture

```mermaid
flowchart LR
    RG["Resource group<br/>rg-&lt;workload&gt;-&lt;env&gt;"]
    RG --> FC["fabricCapacity.bicep<br/>fcpike&lt;purpose&gt;&lt;env&gt;&lt;suffix&gt;"]
    subgraph C["Created (Azure)"]
      CAP["Fabric capacity<br/>(F SKU, capacity admins)"]
    end
    FC --> CAP
    FC -.-> G["Azure Contributor on the capacity<br/>(FABRIC_CAPACITY.grants)"]
    subgraph S["Fabric (not deployed here)"]
      WS["Workspaces, Lakehouses, Warehouses,<br/>pipelines, notebooks, tenant settings"]
    end
    CAP -. "assigned later by a capacity admin" .-> WS
    class RG pre
    class FC main
    class CAP made
    class G opt
    class WS ext
    classDef pre fill:#fef3c7,stroke:#d97706,color:#78350f
    classDef main fill:#dbeafe,stroke:#2563eb,color:#172554,stroke-width:2px
    classDef made fill:#dcfce7,stroke:#16a34a,color:#14532d
    classDef opt fill:#f3f4f6,stroke:#6b7280,color:#374151,stroke-dasharray:4 3
    classDef ext fill:#ede9fe,stroke:#7c3aed,color:#3b0764
```

**Key:** 🟨 prerequisite the workflow adds to the plan automatically (created only if it does not exist yet) · 🟦 this module · 🟩 created by this module · ⬜ dashed = optional, only when its variable is set · 🟪 not deployed here (Fabric objects). Solid arrow = must exist first; dashed arrow = optional, or ordering only.

## 3. Features

| Feature | Detail |
|---|---|
| Capacity | `F2` … `F2048`, tier `Fabric`, in the target region (`target.location`) |
| Capacity administrators | Users by UPN, service principals by object ID, in the subscription's tenant; at least one |
| Operator RBAC | Optional Azure **Contributor** on the capacity resource only, for scale, pause and resume |
| Tags | `RESOURCE_TAGS` plus `env` and `workload` |
| Validation | The workflow rejects empty or malformed `administrators` before deployment |

## 4. Resource types

| Resource | API version | Created when |
|---|---|---|
| `Microsoft.Fabric/capacities` | 2023-11-01 (GA) | Always |
| `Microsoft.Authorization/roleAssignments` | 2022-04-01 | One per `grants` entry |

The capacity resource has **no managed identity, no network properties and no Azure Monitor diagnostic settings**. Monitoring is done with the Fabric Capacity Metrics app.

## 5. Input parameters

### `input.json`

| Key | Value |
|---|---|
| `resourceTargets.fabricCapacity` | `"yes"` deploys the capacity; `"no"` (default) skips it |

### GitHub Environment variable `FABRIC_CAPACITY` (one JSON object)

| Key | Required | Example `dev` | Notes |
|---|---|---|---|
| `sku` | Yes | `"F2"` | `F2`, `F4`, `F8`, `F16`, `F32`, `F64`, `F128`, `F256`, `F512`, `F1024`, `F2048` |
| `administrators` | Yes | `["SKumarMunis-Hex-adm@pike.com"]` | At least one; same tenant, no B2B guests |
| `grants` | Optional | `[]` | `[{"principalId":"<object id>","principalType":"Group"}]` → Azure Contributor on the capacity |

`RESOURCE_TAGS` (required, shared) supplies the tags. `LOG_ANALYTICS_WORKSPACE_ID` is **not** used (not supported by the resource).

### To Add Now (GitHub Environment `dev`)

Every GitHub variable this module needs, with the `dev` value to enter (single-line JSON):

| S.No | GitHub Variable | Value |
|---|---|---|
| 1 | `AZURE_CONTEXT` | `{"tags":{"owner":"<owner>","cost-center":"<cost-center>","data-class":"<data-class>","ManagedBy":"Bicep"}}` |
| 2 | `FABRIC_CAPACITY` | `{"sku":"F2","administrators":["SKumarMunis-Hex-adm@pike.com"],"grants":[]}` |

- `AZURE_CONTEXT` → `tags` gives `RESOURCE_TAGS` (required); it is shared and already in [Dev_Environment_Variables.md](../../docs/Dev_Environment_Variables.md) → *To Add Now* (row 2).
- `FABRIC_CAPACITY` is new (row 40). `administrators` is `SKumarMunis-Hex-adm@pike.com` for now (interim, until the owner confirms). Add or replace user principal names or service principal object IDs as needed; each must be a Member of the subscription's tenant, not a guest.
- `LOG_ANALYTICS` is not needed: Fabric capacities have no Azure diagnostic settings.
- No new secrets.

### Module parameters

| Parameter | Type | Default | Source |
|---|---|---|---|
| `environmentName`, `workload`, `location`, `purpose` | string | — | `input.json` |
| `skuName` | string (`F2`-`F2048`) | — | `FABRIC_CAPACITY.sku` |
| `administrators` | string[] (min 1) | — | `FABRIC_CAPACITY.administrators` |
| `grants` | `{principalId, principalType}[]` | `[]` | `FABRIC_CAPACITY.grants` |
| `tags` | object | — | `RESOURCE_TAGS` |

## 6. Outputs

| Output | Description |
|---|---|
| `deployedResourceId` / `deployedResourceName` | The capacity |
| `resourceGuid` | Seed of the name suffix |
| `state` | Capacity state after deployment (for example `Active`, `Paused`) |

## 7. Dependencies

| Dependency | Type | Detail |
|---|---|---|
| Resource group | Required, added automatically | `rg-<workload>-<env>` |
| Resource provider | Required | `Microsoft.Fabric` registered in the subscription |
| Region and quota | Required | The region must offer Fabric, and the subscription needs enough Fabric capacity-unit (CU) quota there (request an increase in Azure quotas) |
| Fabric tenant | Required | Fabric enabled for the tenant; capacity admins are members of the subscription's tenant |
| Permissions | With `grants` | The deployment identity needs `Microsoft.Authorization/roleAssignments/write` on the resource group |

## 8. Deployment sequence

Plan order: `resourceGroup` *(auto)* → … → `powerBiEmbedded` *(when `yes`)* → **`fabricCapacity`**.

Inside the module: capacity → role grants.

**After deployment (Fabric side, outside this pipeline):**
1. Fabric admin: enable "Users can create Fabric items" (and service principal API access if automation uses one) for the right security groups.
2. Capacity admin: create or assign workspaces to the capacity (Fabric portal, Fabric REST API, Fabric Terraform provider).
3. Workspace admins: create Lakehouses, Warehouses and pipelines, and grant workspace roles.

## 9. Example input

`input.json`:

```json
"resourceTargets": { "fabricCapacity": "yes" }
```

`FABRIC_CAPACITY` (dev):

```json
{"sku":"F2","administrators":["SKumarMunis-Hex-adm@pike.com"],"grants":[]}
```

`SKumarMunis-Hex-adm@pike.com` is the interim capacity administrator. Use user principal names or service principal object IDs; the workflow rejects an empty list or a placeholder.

## 10. Security

- **Two permission systems:**
  - *Fabric capacity administrators* (`administrators`) manage the capacity inside Fabric: assignment, settings, delegation.
  - *Azure RBAC* (`grants`) controls the Azure resource: scale, pause, resume, delete.
  - Keep both lists small; use groups for RBAC.
- **Admins:** guest (B2B) accounts cannot be capacity admins. Service principals must be in the same tenant.
- **Data access:** data inside Fabric is governed by workspace roles, item permissions, OneLake security and tenant settings, which this module does not manage.
- **Data residency:** the capacity region decides where the data of assigned workspaces is stored.

## 11. Networking

- The capacity resource has **no network settings**. Users reach Fabric through the Fabric and Power BI service endpoints.
- Fabric private link (tenant-level, and workspace-level where available) is configured by the Fabric admin, not on the capacity resource.
- Data sources in private networks are reached through Fabric managed private endpoints, the VNet data gateway or the on-premises data gateway, all configured in Fabric.

## 12. Limitations

- **Not provisioned:** workspaces, items, workspace assignment, tenant settings, private link, licences.
- **Capacity overage** (preview API) is not offered; the module stays on the GA API.
- **No Azure Monitor diagnostic settings** (not supported); use the Fabric Capacity Metrics app.
- **Billing:** the capacity bills while active. Pause and resume are actions (portal, `az fabric capacity suspend/resume`, REST API), not template properties; re-applying the template does not resume a paused capacity.
- **Viewer licences:** below F64, every Power BI content viewer needs a Pro or Premium Per User licence. From F64, viewers with a free licence can read Power BI content.
- **Quota:** a new subscription may have little or no Fabric CU quota in a region.

## 13. Troubleshooting

| Symptom | Cause and fix |
|---|---|
| Plan fails: "administrators must be a JSON array…" / "is not a user principal name…" | Provide at least one UPN (`user@domain`) or service principal object ID; remove placeholders |
| Deployment error that an administrator is not valid | Not in the subscription's tenant, a guest, or a misspelled UPN; for service principals use the object ID |
| Quota error for Fabric capacity units | Request a Fabric CU quota increase for the subscription and region, or use a smaller SKU |
| `MissingSubscriptionRegistration` | Register `Microsoft.Fabric` |
| `LocationNotAvailableForResourceType` | Fabric is not offered in `target.location`; choose a supported region |
| Workspace cannot be assigned | The user is not a capacity admin or contributor in Fabric, or the tenant setting blocks Fabric item creation |
| Capacity shows `Paused` | Resume it; the template does not resume it |

## Reference analysis

| Field | Detail |
|---|---|
| **Source Repository** | None — new module (no Fabric implementation in Srinadh's `eaas` or Joel's `Pike-Platform`) |
| **Original Module Path** | — |
| **Source Architecture** | Designed from the `Microsoft.Fabric/capacities` schema (GA `2023-11-01`; previews `2025-01-15-preview` and later reviewed and not used) in the local Bicep type index and Microsoft Learn (name rule, F SKUs, tier `Fabric`, `administration.members`) |
| **Dependencies** | Resource group; `Microsoft.Fabric` provider; CU quota; Fabric-enabled tenant |
| **Parameters** | SKU, administrators, grants, tags |
| **Outputs** | `deployedResourceId`, `deployedResourceName`, `resourceGuid`, `state` |
| **Improvements** | Clear separation of the Azure capacity from Fabric workspaces and items. Workflow validation of admins. Operator RBAC on the capacity only. Pike naming, tags and outputs |
| **Final Target Path** | `modules/fabric/fabricCapacity.bicep` |
