# ⚡ Redis module — `redis.bicep` (Azure Managed Redis)

Creates an **Azure Managed Redis** cluster (`Microsoft.Cache/redisEnterprise`, the successor of Azure Cache for Redis) with its `default` database: Entra ID only (access keys off), TLS 1.2 on port 10000, optional **data access for managed identities**, optional **private endpoint** and **diagnostics**.

| | |
|---|---|
| **File** | [redis.bicep](redis.bicep) |
| **Azure resources** | `Microsoft.Cache/redisEnterprise` (+ `databases`, `databases/accessPolicyAssignments`) (`@2025-07-01`); `Microsoft.Network/privateEndpoints` (optional); `Microsoft.Insights/diagnosticSettings` (optional) |
| **Deployment scope** | Resource group `rg-<workload>-<env>` |
| **`input.json` key** | `resourceTargets.redis` |
| **Name** | `redis-pike-<purpose>-<env>-<suffix>` (globally unique, 6-character suffix) |
| **Reference** | Srinadh's eaas repository, `modules/redis.bicep` |

## 🔗 Deployment dependencies

Azure Managed Redis needs only the resource group.

```mermaid
flowchart LR
    RG["Resource group<br/>rg-&lt;workload&gt;-&lt;env&gt;"]
    RG --> R["redis.bicep<br/>redis-pike-&lt;purpose&gt;-&lt;env&gt;-&lt;suffix&gt;"]
    subgraph C["Created"]
      CL["Cluster"]
      DB["Database default<br/>(port 10000, Entra ID only)"]
    end
    R --> CL --> DB
    DB -.-> AP["Access policy assignments<br/>(REDIS.accessPrincipalIds)"]
    R -.-> PE["Private endpoint<br/>(existing subnet + DNS zone)"]
    R -.-> DIAG["Diagnostic settings<br/>cluster + database"]
    class RG pre
    class R main
    class CL,DB made
    class AP,PE,DIAG opt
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
| Product | Azure Managed Redis (`redisEnterprise`), not the classic `Microsoft.Cache/redis` |
| Security | `accessKeysAuthentication: Disabled`, `clientProtocol: Encrypted`, `minimumTlsVersion: 1.2` |
| Database | `default`, port 10000, OSS cluster policy, `VolatileLRU` eviction |
| Access | `default` access policy per managed identity (one at a time) |
| Network | Private endpoint `redisEnterprise` (`privatelink.redis.azure.net`) |
| Diagnostics | Cluster: metrics; database: connection logs |

Differences: Pike naming and tags; SKU, high availability, public access, eviction / clustering policy and access identities come from the `REDIS` variable.

## Resource targets

| `resourceTargets` key = `yes` | Plan entries (order) | Variables |
|---|---|---|
| `redis` | `resourceGroup` *(auto)* → **`redis`** | `RESOURCE_TAGS`, `REDIS` |

## GitHub Environment variable `REDIS` (one JSON object)

| Key | Required | Example `dev` | Notes |
|---|---|---|---|
| `sku` | Yes | `"Balanced_B0"` | e.g. `Balanced_B0`, `Balanced_B1`, `MemoryOptimized_M10`, `ComputeOptimized_X3` |
| `highAvailability` | Yes | `false` | Can be turned on later, never off |
| `publicNetworkAccess` | Yes | `"Enabled"` | No IP firewall in Azure Managed Redis; Entra ID always required |
| `evictionPolicy` | Optional | *(not set)* | Default `VolatileLRU` |
| `clusteringPolicy` | Optional | *(not set)* | `OSSCluster` (default) / `EnterpriseCluster`; fixed at creation |
| `accessPrincipalIds` | Optional | *(not set)* | `["<managed identity object id>"]` → `default` data access policy |
| `privateEndpointSubnetId` | Optional | *(not set)* | Subnet resource ID; creates `pe-<cluster>` |
| `privateDnsZoneId` | With a private endpoint | *(not set)* | `privatelink.redis.azure.net` zone ID |

`LOG_ANALYTICS_WORKSPACE_ID` (optional, shared) turns on diagnostics.

```json
{"sku":"Balanced_B0","highAvailability":false,"publicNetworkAccess":"Enabled"}
```

Azure Managed Redis is not offered in every region and some SKUs need quota; check the region in `input.json` (`target.location`).

## Outputs

| Output | Description |
|---|---|
| `deployedResourceId` / `deployedResourceName` | The cluster |
| `hostName` | `<name>.<region>.redis.azure.net`, port 10000 over TLS |
