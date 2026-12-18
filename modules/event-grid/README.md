# 📣 Event Grid module — `eventGrid.bicep`

Creates an **Event Grid custom topic** with Entra ID publishing (local auth off), TLS 1.2, optional **IP rules**, optional **EventGrid Data Sender grants** to managed identities, optional **private endpoint** and **diagnostics**.

| | |
|---|---|
| **File** | [eventGrid.bicep](eventGrid.bicep) |
| **Azure resources** | `Microsoft.EventGrid/topics@2025-02-15`; `Microsoft.Authorization/roleAssignments` (optional); `Microsoft.Network/privateEndpoints` (optional); `Microsoft.Insights/diagnosticSettings` (optional) |
| **Deployment scope** | Resource group `rg-<workload>-<env>` |
| **`input.json` key** | `resourceTargets.eventGrid` |
| **Name** | `evgt-pike-<purpose>-<env>-<suffix>` (unique in the region, 6-character suffix) |
| **Reference** | Srinadh's eaas repository, `modules/event-grid.bicep` |

## 🔗 Deployment dependencies

The topic needs only the resource group.

```mermaid
flowchart LR
    RG["Resource group<br/>rg-&lt;workload&gt;-&lt;env&gt;"]
    RG --> EG["eventGrid.bicep<br/>evgt-pike-&lt;purpose&gt;-&lt;env&gt;-&lt;suffix&gt;"]
    subgraph C["Created"]
      T["Custom topic<br/>(Entra ID only, TLS 1.2)"]
    end
    EG --> T
    EG -.-> G["EventGrid Data Sender grants<br/>(EVENT_GRID.grants)"]
    EG -.-> PE["Private endpoint<br/>(existing subnet + DNS zone)"]
    EG -.-> DIAG["Diagnostic setting<br/>diag-&lt;name&gt;"]
    class RG pre
    class EG main
    class T made
    class G,PE,DIAG opt
    classDef pre fill:#fef3c7,stroke:#d97706,color:#78350f
    classDef main fill:#dbeafe,stroke:#2563eb,color:#172554,stroke-width:2px
    classDef made fill:#dcfce7,stroke:#16a34a,color:#14532d
    classDef opt fill:#f3f4f6,stroke:#6b7280,color:#374151,stroke-dasharray:4 3
    classDef ext fill:#ede9fe,stroke:#7c3aed,color:#3b0764
```

**Key:** 🟨 prerequisite the workflow adds to the plan automatically (created only if it does not exist yet) · 🟦 this module · 🟩 created by this module · ⬜ dashed = optional, only when its variable is set · 🟪 must already exist (not deployed here). Solid arrow = must exist first; dashed arrow = optional, or ordering only (runs after it when both are in the plan).

---

## Taken from Srinadh's module

| Item | Detail |
|---|---|
| Security | `disableLocalAuth: true`, `minimumTlsVersionAllowed: 1.2` |
| Network | Inbound IP rules (a bare IP becomes /32) or private endpoint `topic` (`privatelink.eventgrid.azure.net`) |
| Grants | EventGrid Data Sender to managed identities, name `guid(topic, principal, role)` |
| Diagnostics | All logs + all metrics |

Differences: Pike naming and tags; public access, IP rules, schema, local auth, grants and private endpoint come from the `EVENT_GRID` variable.

## Resource targets

| `resourceTargets` key = `yes` | Plan entries (order) | Variables |
|---|---|---|
| `eventGrid` | `resourceGroup` *(auto)* → **`eventGrid`** | `RESOURCE_TAGS`, `EVENT_GRID` |

## GitHub Environment variable `EVENT_GRID` (one JSON object)

| Key | Required | Example `dev` | Notes |
|---|---|---|---|
| `publicNetworkAccess` | Yes | `"Enabled"` | `Enabled` / `Disabled` |
| `allowedIpRanges` | Optional | `[]` | IPs / CIDRs allowed to publish; empty = every address (Entra ID still required) |
| `inputSchema` | Optional | *(not set)* | `EventGridSchema` (default) / `CloudEventSchemaV1_0` / `CustomEventSchema`; fixed at creation |
| `disableLocalAuth` | Optional | *(not set)* | Default `true` (Entra ID only) |
| `grants` | Optional | *(not set)* | `[{"principalId":"<managed identity object id>"}]` → EventGrid Data Sender |
| `privateEndpointSubnetId` | Optional | *(not set)* | Subnet resource ID; creates `pe-<topic>` |
| `privateDnsZoneId` | With a private endpoint | *(not set)* | `privatelink.eventgrid.azure.net` zone ID |

`LOG_ANALYTICS_WORKSPACE_ID` (optional, shared) turns on diagnostics.

```json
{"publicNetworkAccess":"Enabled","allowedIpRanges":[]}
```

The deployment identity needs `Microsoft.Authorization/roleAssignments/write` on the resource group when `grants` is set. Event subscriptions (where events go) belong to the consuming application and are not created here.

## Outputs

| Output | Description |
|---|---|
| `deployedResourceId` / `deployedResourceName` | The topic |
| `endpoint` | Publishing endpoint `https://<name>.<region>-1.eventgrid.azure.net/api/events` |
