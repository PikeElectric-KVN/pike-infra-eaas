# 🧱 Databricks module — `databricks.bicep`

Creates an **Azure Databricks workspace** (Hybrid compute, Unity Catalog default catalog, secure cluster connectivity). With the two subnet prefixes set it also creates an **NSG** and two **delegated subnets** in `vnet-pike-<env>` for **VNet injection**. Optional **diagnostics**.

| | |
|---|---|
| **File** | [databricks.bicep](databricks.bicep) |
| **Azure resources** | `Microsoft.Databricks/workspaces@2026-01-01`; `Microsoft.Network/networkSecurityGroups` + `virtualNetworks/subnets` with the NAT gateway attached (VNet injection); `Microsoft.Insights/diagnosticSettings` (optional) |
| **Deployment scope** | Resource group `rg-<workload>-<env>` |
| **`input.json` key** | `resourceTargets.databricks` |
| **Names** | Workspace `dbw-pike-<purpose>-<env>`; managed RG `rg-<workload>-<env>-dbw-managed`; NSG `nsg-pike-<purpose>-dbw-<env>`; subnets `snet-<purpose>-dbw-host`, `snet-<purpose>-dbw-container` |
| **Reference** | Srinadh's eaas repository, `modules/databricks.bicep` (+ the Databricks subnets/NSG of his `network.bicep`) |

## 🔗 Deployment dependencies

Databricks needs the VNet and the NAT gateway; both are added automatically and created only if missing.

```mermaid
flowchart LR
    RG["Resource group<br/>rg-&lt;workload&gt;-&lt;env&gt;"]
    RG --> VNET["Virtual network<br/>vnet-pike-&lt;env&gt;"]
    RG --> NG["NAT gateway<br/>ng-pike-&lt;env&gt;"]
    VNET --> DBW["databricks.bicep<br/>dbw-pike-&lt;purpose&gt;-&lt;env&gt;"]
    NG --> DBW
    subgraph C["Created (VNet injection: both subnet prefixes set)"]
      NSG["NSG nsg-pike-&lt;purpose&gt;-dbw-&lt;env&gt;"]
      H["Host subnet snet-&lt;purpose&gt;-dbw-host"]
      K["Container subnet snet-&lt;purpose&gt;-dbw-container"]
    end
    DBW --> NSG
    NSG --> H
    NSG --> K
    NG -. "attached" .-> H
    NG -. "attached" .-> K
    H --> WS["Databricks workspace"]
    K --> WS
    DBW --> WS
    WS --> MRG["Managed resource group<br/>rg-&lt;workload&gt;-&lt;env&gt;-dbw-managed<br/>(created by Databricks)"]
    class RG,VNET,NG pre
    class DBW main
    class NSG,H,K,WS,MRG made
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
| Workspace | `computeMode: Hybrid`, `defaultCatalog: UnityCatalog`, managed resource group `rg-…-dbw-managed` |
| Network | VNet injection into host + container subnets delegated to `Microsoft.Databricks/workspaces`, one shared NSG, `requiredNsgRules: AllRules`, no public IP on cluster nodes |
| Diagnostics | All logs (the workspace has no exportable metrics) |

Differences: Pike naming and tags; SKU, public access, no-public-IP and subnet ranges come from the `DATABRICKS` variable; this module creates the NSG and subnets itself (like App Service). Without the subnet prefixes Databricks uses its own managed VNet.

## Resource targets

| `resourceTargets` key = `yes` | Plan entries (order) | Variables |
|---|---|---|
| `databricks` | `resourceGroup`, `natGateway`, `virtualNetwork` *(auto, created only if missing)* → **`databricks`** | `RESOURCE_TAGS`, `DATABRICKS`, `NAT_GATEWAY` |

The workspace is deployed **only while it does not exist** (`created only if missing`): VNet injection and the managed resource group are fixed at creation, and Databricks maintains the NSG rules afterwards, so a re-run never overwrites them.

## GitHub Environment variable `DATABRICKS` (one JSON object)

| Key | Required | Example `dev` | Notes |
|---|---|---|---|
| `sku` | Yes | `"premium"` | `premium` / `standard` / `trial`; Unity Catalog needs `premium` |
| `publicNetworkAccess` | Yes | `"Enabled"` | `Disabled` needs a front-end private endpoint (not created here) |
| `noPublicIp` | Optional | `true` | Default `true` (secure cluster connectivity) |
| `hostSubnetAddressPrefix` | Optional | `"10.40.5.0/24"` | Set both prefixes for VNet injection; /26 or larger; free range in `vnet-pike-<env>` |
| `containerSubnetAddressPrefix` | Optional | `"10.40.6.0/24"` | |

`LOG_ANALYTICS_WORKSPACE_ID` (optional, shared) turns on diagnostics.

```json
{"sku":"premium","publicNetworkAccess":"Enabled","noPublicIp":true,"hostSubnetAddressPrefix":"10.40.5.0/24","containerSubnetAddressPrefix":"10.40.6.0/24"}
```

The pipeline checks: both prefixes set together, different, /26 or larger.

## Notes

- **NAT gateway:** with VNet injection and no public IP, clusters need an outbound path or they fail to start. The workflow therefore deploys the NAT gateway `ng-pike-<env>` ([networking/natGateway.bicep](../networking/natGateway.bicep)) first (created only if missing) and this module attaches it to both subnets. It is added even when the subnet prefixes are left out; it is then unused.
- The managed resource group must not exist before the first deployment; Databricks creates and locks it.

## Outputs

| Output | Description |
|---|---|
| `deployedResourceId` / `deployedResourceName` | The workspace |
| `workspaceUrl` | `adb-<id>.<n>.azuredatabricks.net` |
| `managedResourceGroupName` | Databricks-owned resource group |
