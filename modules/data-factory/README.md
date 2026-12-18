# 🏭 Data Factory module — `dataFactory.bicep`

Creates an **Azure Data Factory (V2)** with a system-assigned identity, an optional **managed virtual network** with the `AutoResolveIntegrationRuntime`, optional **managed private endpoints to a Data Lake** (blob + dfs) with **Storage Blob Data Contributor** for the factory, optional **private endpoints** (`dataFactory` + `portal`) and **diagnostics**.

| | |
|---|---|
| **File** | [dataFactory.bicep](dataFactory.bicep) |
| **Azure resources** | `Microsoft.DataFactory/factories` (+ `managedVirtualNetworks`, `integrationRuntimes`, `managedPrivateEndpoints`) (`@2018-06-01`); `Microsoft.Authorization/roleAssignments` (optional); `Microsoft.Network/privateEndpoints` (optional); `Microsoft.Insights/diagnosticSettings` (optional) |
| **Deployment scope** | Resource group `rg-<workload>-<env>` |
| **`input.json` key** | `resourceTargets.dataFactory` |
| **Name** | `adf-pike-<purpose>-<env>-<suffix>` (globally unique, 6-character suffix) |
| **Reference** | Srinadh's eaas repository, `modules/data-factory.bicep` |

## 🔗 Deployment dependencies

Data Factory needs only the resource group. It runs after the storage account and the Data Lake ([modules/data-lake](../data-lake/README.md)) when they are also in the plan, because `dataLakeStorageAccountName` may point at either.

```mermaid
flowchart LR
    RG["Resource group<br/>rg-&lt;workload&gt;-&lt;env&gt;"]
    RG --> ADF["dataFactory.bicep<br/>adf-pike-&lt;purpose&gt;-&lt;env&gt;-&lt;suffix&gt;"]
    ST["Storage account (Data Lake)"] -.-> ADF
    subgraph C["Created"]
      F["Data factory<br/>(system identity)"]
      MV["Managed VNet + AutoResolve runtime"]
    end
    ADF --> F
    ADF --> MV
    MV -.-> MPE["Managed private endpoints blob + dfs<br/>(Pending: approve on the storage account)"]
    ADF -.-> RA["Storage Blob Data Contributor<br/>on the Data Lake"]
    ADF -.-> PE["Private endpoints dataFactory + portal"]
    ADF -.-> DIAG["Diagnostic setting<br/>diag-&lt;name&gt;"]
    class RG pre
    class ST opt
    class ADF main
    class F,MV made
    class MPE,RA,PE,DIAG opt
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
| Identity | System-assigned managed identity |
| Managed VNet | `default` managed VNet + `AutoResolveIntegrationRuntime` (Managed, AutoResolve region) |
| Data Lake | Managed private endpoints `blob` and `dfs` (one at a time) + Storage Blob Data Contributor for the factory |
| Private endpoints | `dataFactory` (`privatelink.datafactory.azure.net`) and `portal` (`privatelink.adf.azure.com`) |
| Diagnostics | All logs + all metrics, resource-specific (`Dedicated`) tables |

Differences: Pike naming and tags; every part is switched on by a `DATA_FACTORY` variable instead of per-environment code.

## Resource targets

| `resourceTargets` key = `yes` | Plan entries (order) | Variables |
|---|---|---|
| `dataFactory` | `resourceGroup` *(auto)* → (`storageAccount` if also `yes`) → **`dataFactory`** | `RESOURCE_TAGS`, `DATA_FACTORY` |

## GitHub Environment variable `DATA_FACTORY` (one JSON object)

| Key | Required | Example `dev` | Notes |
|---|---|---|---|
| `publicNetworkAccess` | Yes | `"Enabled"` | `Enabled` / `Disabled` |
| `managedVirtualNetwork` | Optional | `true` | Default `true`; fixed once a runtime uses it |
| `dataLakeStorageAccountName` | Optional | *(not set)* | Storage account (HNS on) in the same resource group; needs the managed VNet |
| `privateEndpointSubnetId` | Optional | *(not set)* | Subnet resource ID; creates `pe-<factory>-datafactory` and `pe-<factory>-portal` |
| `privateDnsZoneId` | With a private endpoint | *(not set)* | `privatelink.datafactory.azure.net` zone ID |
| `portalPrivateDnsZoneId` | With a private endpoint | *(not set)* | `privatelink.adf.azure.com` zone ID |

`LOG_ANALYTICS_WORKSPACE_ID` (optional, shared) turns on diagnostics.

```json
{"publicNetworkAccess":"Enabled","managedVirtualNetwork":true}
```

## Notes

- **Managed private endpoints are created `Pending`.** Approve them once on the storage account (Networking → Private endpoint connections). The pipeline prints a warning when `dataLakeStorageAccountName` is set.
- The deployment identity needs `Microsoft.Authorization/roleAssignments/write` on the resource group when `dataLakeStorageAccountName` is set.
- Pipelines, datasets, linked services and Git integration are not part of this module.

## Outputs

| Output | Description |
|---|---|
| `deployedResourceId` / `deployedResourceName` | The factory |
| `principalId` | Object ID of the factory identity |
| `managedPrivateEndpointNames` | Data Lake managed private endpoints to approve |
