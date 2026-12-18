# ⚙️ Logic App module — `logicApp.bicep`

Creates a **Logic App (Consumption)** workflow: a managed identity instead of keys, trigger callers limited by IP, run-history contents hidden by default, and optional **diagnostics**. The workflow is created **once**, so a definition the application team designs in the portal is never overwritten by a later run.

| | |
|---|---|
| **File** | [logicApp.bicep](logicApp.bicep) |
| **Azure resources** | `Microsoft.Logic/workflows@2019-05-01`; `Microsoft.Insights/diagnosticSettings` (optional) |
| **Deployment scope** | Resource group `rg-<workload>-<env>` |
| **`input.json` key** | `resourceTargets.logicApp` |
| **Name** | `logic-pike-<purpose>-<env>` (unique in the resource group, max 43 characters) |
| **Reference** | Srinadh's eaas repository, `modules/logic-app.bicep` |
| **Supported offering** | **Consumption only.** Logic Apps Standard is not provisioned (see section 12) |

## 1. Overview

**Consumption** and **Standard** Logic Apps are different Azure architectures, not two SKUs of one resource:

| | **Consumption** (this module) | **Standard** (not provided) |
|---|---|---|
| Resource type | `Microsoft.Logic/workflows` | `Microsoft.Web/sites` (kind `functionapp,workflowapp`) on a `Microsoft.Web/serverfarms` Workflow Standard plan (WS1-WS3) |
| Hosting | Multi-tenant, pay per action | Single-tenant runtime, pay for the plan |
| Workflows | One workflow per resource; the definition is an ARM property | Many workflows per app; definitions are files deployed with the app (zip deploy), not ARM properties |
| Extra resources | None | Storage account (runtime state), App Service plan, optional VNet integration subnet, private endpoints |
| Networking | Public endpoints; access control by caller IP and Entra ID authorization | VNet integration, private endpoints, built-in connectors |

Srinadh's reference module provides Consumption, and that is what this module supports. Standard would need its own module (plan, storage account, site, networking and an application-side workflow deployment), so it is listed as a limitation rather than built half-way here.

## 2. Architecture

```mermaid
flowchart LR
    RG["Resource group<br/>rg-&lt;workload&gt;-&lt;env&gt;"]
    RG --> LA["logicApp.bicep<br/>logic-pike-&lt;purpose&gt;-&lt;env&gt;"]
    subgraph C["Created (only while it does not exist)"]
      W["Consumption workflow<br/>(managed identity, IP-restricted triggers)"]
    end
    LA --> W
    UAI["User-assigned identity<br/>(LOGIC_APP.userAssignedIdentityId)"] -.-> LA
    IA["Integration account<br/>(LOGIC_APP.integrationAccountId)"] -.-> LA
    LA -.-> DIAG["Diagnostic setting<br/>diag-&lt;name&gt;"]
    class RG pre
    class LA main
    class W made
    class DIAG opt
    class UAI,IA ext
    classDef pre fill:#fef3c7,stroke:#d97706,color:#78350f
    classDef main fill:#dbeafe,stroke:#2563eb,color:#172554,stroke-width:2px
    classDef made fill:#dcfce7,stroke:#16a34a,color:#14532d
    classDef opt fill:#f3f4f6,stroke:#6b7280,color:#374151,stroke-dasharray:4 3
    classDef ext fill:#ede9fe,stroke:#7c3aed,color:#3b0764
```

**Key:** 🟨 prerequisite the workflow adds to the plan automatically (created only if it does not exist yet) · 🟦 this module · 🟩 created by this module · ⬜ dashed = optional, only when its variable is set · 🟪 must already exist (not deployed here). Solid arrow = must exist first; dashed arrow = optional, or ordering only (runs after it when both are in the plan).

## 3. Features

| Feature | Detail |
|---|---|
| Create once | The catalogue entry is `alwaysSkipIfExists`: the deploy step skips the entry when `logic-pike-<purpose>-<env>` already exists, so portal-designed workflows survive re-runs |
| Empty definition by default | A valid blank `workflowdefinition.json` for the team to design; or supply `LOGIC_APP.definition` |
| Managed identity | System-assigned (default) or one user-assigned identity, for outbound calls without keys |
| Trigger access control | `allowedCallerIpRanges`. Empty: only other Logic Apps can call the triggers |
| Run-history protection | Inputs and outputs are hidden (`0.0.0.0-0.0.0.0`) unless caller ranges are given |
| Integration account | Optional link for B2B, maps and schemas |
| Diagnostics | All logs (`WorkflowRuntime`) and metrics to Log Analytics |

## 4. Resource types

| Resource | API version | Created when |
|---|---|---|
| `Microsoft.Logic/workflows` | 2019-05-01 (latest) | The workflow does not exist yet |
| `Microsoft.Insights/diagnosticSettings` | 2021-05-01-preview | `LOG_ANALYTICS_WORKSPACE_ID` set |

API connections (`Microsoft.Web/connections`) are **not** created. They hold connector credentials and belong to the application that designs the workflow.

## 5. Input parameters

### `input.json`

| Key | Value |
|---|---|
| `resourceTargets.logicApp` | `"yes"` creates the workflow if it does not exist; `"no"` (default) skips it |

### GitHub Environment variable `LOGIC_APP` (one JSON object)

| Key | Required | Example `dev` | Notes |
|---|---|---|---|
| `state` | Yes | `"Enabled"` | `Enabled` / `Disabled` at creation |
| `identityType` | Optional | `"SystemAssigned"` | `None` / `SystemAssigned` / `UserAssigned` |
| `userAssignedIdentityId` | With `UserAssigned` | `""` | Resource ID of the identity |
| `allowedCallerIpRanges` | Optional | `[]` | IPs / CIDRs allowed to call triggers and read run history (a bare IP becomes /32) |
| `definition` | Optional | `{}` | Workflow definition JSON. Empty: blank workflow |
| `definitionParameters` | Optional | `{}` | `{"<name>":{"value":...}}`. **No secrets** (GitHub variables are not secret) |
| `integrationAccountId` | Optional | `""` | Integration account resource ID |

`LOG_ANALYTICS_WORKSPACE_ID` (optional, shared) turns on diagnostics. `RESOURCE_TAGS` (required, shared) supplies the tags.

### To Add Now (GitHub Environment `dev`)

Every GitHub variable this module needs, with the `dev` value to enter (single-line JSON):

| S.No | GitHub Variable | Value |
|---|---|---|
| 1 | `AZURE_CONTEXT` | `{"tags":{"owner":"<owner>","cost-center":"<cost-center>","data-class":"<data-class>","ManagedBy":"Bicep"}}` |
| 2 | `LOG_ANALYTICS` | `{"dailyQuotaGb":1,"retentionDays":30,"sku":"PerGB2018","disableLocalAuth":true,"publicNetworkAccessIngestion":"Enabled","publicNetworkAccessQuery":"Enabled","capacityReservationGb":0,"workspaceId":""}` |
| 3 | `LOGIC_APP` | `{"state":"Enabled","identityType":"SystemAssigned","userAssignedIdentityId":"","allowedCallerIpRanges":[],"definition":{},"definitionParameters":{},"integrationAccountId":""}` |

- `AZURE_CONTEXT` → `tags` gives `RESOURCE_TAGS` (required). `LOG_ANALYTICS` → `workspaceId` gives `LOG_ANALYTICS_WORKSPACE_ID` (`""` = no diagnostics). Both are shared and already in [Dev_Environment_Variables.md](../../docs/Dev_Environment_Variables.md) → *To Add Now* (rows 2 and 20).
- `LOGIC_APP` is new (row 36).
- No new secrets.

### Module parameters

| Parameter | Type | Default | Source |
|---|---|---|---|
| `environmentName`, `workload`, `location`, `purpose` | string | — | `input.json` |
| `state` | string | — | `LOGIC_APP.state` |
| `identityType` | string | `SystemAssigned` | `LOGIC_APP.identityType` |
| `userAssignedIdentityId`, `integrationAccountId` | string | `''` | `LOGIC_APP.*` |
| `allowedCallerIpRanges` | string[] | `[]` | `LOGIC_APP.allowedCallerIpRanges` |
| `definition`, `definitionParameters` | object | `{}` | `LOGIC_APP.*` |
| `diagnosticWorkspaceId` | string | `''` | `LOG_ANALYTICS_WORKSPACE_ID` |
| `tags` | object | — | `RESOURCE_TAGS` |

## 6. Outputs

| Output | Description |
|---|---|
| `deployedResourceId` / `deployedResourceName` | The workflow |
| `principalId` | Object ID of the system-assigned identity (empty otherwise). Use it in `SERVICE_BUS.grants`, `EVENT_GRID.grants`, `DATA_LAKE.grants` and so on |
| `accessEndpoint` | Workflow access endpoint (base of the trigger callback URLs; the SAS signature is not included) |

## 7. Dependencies

| Dependency | Type | Detail |
|---|---|---|
| Resource group | Required, added automatically | `rg-<workload>-<env>` |
| User-assigned identity | Optional, must exist | With `identityType` = `UserAssigned` |
| Integration account | Optional, must exist | Same region as the workflow |
| Log Analytics workspace | Optional | `LOG_ANALYTICS_WORKSPACE_ID` |

## 8. Deployment sequence

Plan order: `resourceGroup` *(auto)* → … → **`logicApp`**, after the messaging and data entries (`serviceBus`, `eventGrid`, `redis`). The workflow is often granted roles on those resources.

The deploy step checks whether `Microsoft.Logic/workflows` `logic-pike-<purpose>-<env>` exists:
- If it exists, the entry is reported as `Skipped` ("Already exists; template not re-applied.") and nothing changes.
- If not, the workflow and its diagnostic setting are created.

The pre-deployment check prints a notice explaining this.

## 9. Example input

`input.json`:

```json
"resourceTargets": { "logicApp": "yes" }
```

`LOGIC_APP` (dev):

```json
{"state":"Enabled","identityType":"SystemAssigned","userAssignedIdentityId":"","allowedCallerIpRanges":[],"definition":{},"definitionParameters":{},"integrationAccountId":""}
```

## 10. Security

- Use the managed identity for outbound calls to Azure services, and grant it data roles on the target resources (`principalId` output).
- Request triggers carry a SAS signature in their callback URL; treat that URL as a secret. Limit callers with `allowedCallerIpRanges`, and add Entra ID authorization policies (OAuth) in the workflow when callers have identities.
- Run-history inputs and outputs are hidden unless caller ranges are set. Use secure inputs/outputs on actions that handle secrets.
- `definitionParameters` come from a GitHub **variable**: never put secrets there. Read secrets at run time from Key Vault through the managed identity.
- Diagnostics capture trigger and action runs for audit.

## 11. Networking

- Consumption runs in the multi-tenant Logic Apps service. It has **no private endpoint and no VNet integration**; the integration service environment that offered this was retired on 31 August 2024.
- Inbound: trigger endpoints are public HTTPS, restricted by `allowedCallerIpRanges` and authorization policies.
- Outbound: calls leave from the Logic Apps service and managed-connector IP ranges of the region. Allow those ranges in target firewalls, or have targets trust the workflow's managed identity.
- When private networking is required, use Logic Apps Standard (not provided here; see section 12).

## 12. Limitations

- **Logic Apps Standard is not supported** (different resource types and deployment model; see section 1).
- The workflow is written only on creation. Later changes to `LOGIC_APP` (state, identity, callers, definition) do **not** reach an existing workflow. Change it in the portal or through the application pipeline, or delete it so the next run recreates it.
- API connections, integration accounts and user-assigned identities are not created here.
- Consumption allows one user-assigned identity per workflow; this module supports either system- or user-assigned, not both.

## 13. Troubleshooting

| Symptom | Cause and fix |
|---|---|
| Entry shows `Skipped` — "Already exists; template not re-applied." — and changes did not apply | By design (create once). Update the existing workflow directly, or delete it and re-run |
| Plan fails: "LOGIC_APP.userAssignedIdentityId … is required" | `identityType` is `UserAssigned` without an identity ID |
| `InvalidTemplate` / `WorkflowDefinitionInvalid` (or a similar definition error) | `LOGIC_APP.definition` does not follow the `workflowdefinition.json` schema. Validate it in the portal code view first |
| Trigger returns 401/403 from a caller | The caller IP is not in `allowedCallerIpRanges`, or an authorization policy rejects it |
| Run history shows "content hidden" | Expected with no caller ranges. Add your IP range to read inputs and outputs |
| Name check fails (over 43 characters) | Shorten `target.purpose` |

## Reference analysis

| Field | Detail |
|---|---|
| **Source Repository** | Srinadh — `PikeElectric-KVN/eaas` (read-only clone, commit `ec22931`) |
| **Original Module Path** | `modules/logic-app.bicep` |
| **Source Architecture** | Consumption `Microsoft.Logic/workflows@2019-05-01`, created only if it does not exist; a user-assigned workload identity; empty definition; triggers limited to allowed caller IPs, contents hidden with `0.0.0.0-0.0.0.0` when there are none; all logs and metrics |
| **Dependencies** | Srinadh's identity module (user-assigned identity), Log Analytics |
| **Parameters** | name, location, identity ID, allowed caller IPs, exists flag, tags, diagnostics |
| **Outputs** | Workflow ID / name |
| **Improvements** | Uses the Pike workflow's `skipIfExists` (no exists flag passed in). System- or user-assigned identity. Optional definition, definition parameters and integration account. Bare IPs become /32. `principalId` and `accessEndpoint` outputs. Consumption vs Standard documented. Pike naming, tags and workflow checks |
| **Final Target Path** | `modules/logic-app/logicApp.bicep` |
