# 🌊 Data Lake module — `dataLake.bicep`

Creates an **Azure Data Lake Storage Gen2** account: a storage account with **hierarchical namespace**, Entra ID-only access, a **deny-by-default firewall**, **file systems**, **soft delete**, optional **Storage Blob Data role grants**, optional **blob + dfs private endpoints** and optional **diagnostics**.

| | |
|---|---|
| **File** | [dataLake.bicep](dataLake.bicep) |
| **Azure resources** | `Microsoft.Storage/storageAccounts@2025-06-01` (+ `blobServices`, `containers`); `Microsoft.Authorization/roleAssignments` (optional); `Microsoft.Network/privateEndpoints` ×2 through [privateEndpoint.bicep](../networking/private-endpoint/privateEndpoint.bicep) (optional); `Microsoft.Insights/diagnosticSettings` (optional) |
| **Deployment scope** | Resource group `rg-<workload>-<env>` |
| **`input.json` key** | `resourceTargets.dataLake` |
| **Name** | `dlspike<purpose><env><suffix>` (globally unique, 3-24 lowercase letters and digits; suffix up to 6 characters) |
| **Reference** | Hexaware `modules/storage/storageAccount.bicep` (naming, suffix, tags, outputs) + Srinadh's eaas `modules/storage-account.bicep` (the `dls` row with `isHnsEnabled: true`) |

## 1. Overview

The Data Lake is a **separate module** from the general storage account ([modules/storage](../storage/README.md)):

| | `storageAccount` (Hexaware, unchanged) | `dataLake` (this module) |
|---|---|---|
| Purpose | General blob storage | Analytics lake (Data Factory, Databricks, Synapse, Fabric shortcuts) |
| Hierarchical namespace | Off; its README says HNS is not supported | **On** (fixed at creation) |
| Name | `stpike<purpose><env><suffix>` | `dlspike<purpose><env><suffix>` |
| Access | Configurable | Entra ID only by default (shared key off) |
| Network | Public access setting | Firewall (IP + subnet rules, trusted services), private endpoints blob + dfs |
| Grants / diagnostics | — | Storage Blob Data roles, logs and metrics |

Extending the existing module would have changed a working implementation (the standing rule is not to modify existing modules), and HNS cannot be switched on later without a migration. Both accounts can live in one resource group: their names and `resourceGuid` seeds differ.

## 2. Architecture

```mermaid
flowchart LR
    RG["Resource group<br/>rg-&lt;workload&gt;-&lt;env&gt;"]
    SUB["Subnet (snet-&lt;purpose&gt;)<br/>for private endpoints"]
    RG --> DL["dataLake.bicep<br/>dlspike&lt;purpose&gt;&lt;env&gt;&lt;suffix&gt;"]
    SUB -.-> DL
    subgraph C["Created"]
      SA["ADLS Gen2 account<br/>(HNS, Entra ID only, firewall)"]
      FS["File systems<br/>(DATA_LAKE.fileSystems)"]
      SD["Blob + container soft delete"]
    end
    DL --> SA
    DL --> FS
    DL --> SD
    DL -.-> G["Storage Blob Data grants<br/>(DATA_LAKE.grants)"]
    DL -.-> PE["Private endpoints blob + dfs<br/>(existing subnet + DNS zones)"]
    DL -.-> DIAG["Diagnostic settings<br/>diag-&lt;name&gt;, diag-&lt;name&gt;-blob"]
    DL -.-> ADF["dataFactory runs after<br/>(DATA_FACTORY.dataLakeStorageAccountName)"]
    class RG pre
    class SUB ext
    class DL main
    class SA,FS,SD made
    class G,PE,DIAG,ADF opt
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
| ADLS Gen2 | `isHnsEnabled: true`; `StorageV2` (Standard SKUs) or `BlockBlobStorage` (Premium SKUs, premium Data Lake) |
| Entra ID only | Shared key off (`allowSharedKeyAccess: false`), OAuth default in the portal, no anonymous blob access, no cross-tenant replication |
| Transport | TLS 1.2 minimum, HTTPS only |
| Encryption | Microsoft-managed keys, plus **infrastructure (double) encryption** by default |
| Firewall | Default `Deny`; allowed IP ranges (a /32 is sent as a bare address), allowed subnets, trusted Azure services bypass |
| File systems | Created from `fileSystems`, private (`publicAccess: None`) |
| Data protection | Blob and container soft delete (default 7 days; 0 = off). Versioning stays off (not supported with HNS) |
| Grants | `StorageBlobDataReader` / `Contributor` / `Owner` on the account to managed identities, groups or users |
| Private endpoints | `blob` and `dfs`, created one after the other, registered in the two private DNS zones |
| Diagnostics | Account transaction metrics; blob service all logs + transaction metrics |

## 4. Resource types

| Resource | API version | Created when |
|---|---|---|
| `Microsoft.Storage/storageAccounts` | 2025-06-01 | Always |
| `Microsoft.Storage/storageAccounts/blobServices` (`default`) | 2025-06-01 | Always |
| `Microsoft.Storage/storageAccounts/blobServices/containers` | 2025-06-01 | One per `fileSystems` entry |
| `Microsoft.Authorization/roleAssignments` | 2022-04-01 | One per `grants` entry |
| `Microsoft.Network/privateEndpoints` + `privateDnsZoneGroups` | via the shared private endpoint module | `privateEndpointSubnetId` set |
| `Microsoft.Insights/diagnosticSettings` | 2021-05-01-preview | `LOG_ANALYTICS_WORKSPACE_ID` set |

## 5. Input parameters

### `input.json`

| Key | Value |
|---|---|
| `resourceTargets.dataLake` | `"yes"` deploys the account; `"no"` (default) skips it |
| `resourceTargets.subnet` | Optional; when `yes` in the same run, the Data Lake runs after it so its private endpoints can use it |

### GitHub Environment variable `DATA_LAKE` (one JSON object)

| Key | Required | Example `dev` | Notes |
|---|---|---|---|
| `sku` | Yes | `"Standard_LRS"` | `Standard_LRS/ZRS/GRS/RAGRS/GZRS/RAGZRS`, `Premium_LRS/ZRS` |
| `publicNetworkAccess` | Yes | `"Enabled"` | `Enabled` (the firewall decides) / `Disabled` (private endpoints only) |
| `accessTier` | Optional | `"Hot"` | `Hot` / `Cool` / `Cold` (Standard SKUs) |
| `fileSystems` | Optional | `["raw","curated"]` | 3-63 lowercase letters, digits and hyphens |
| `networkDefaultAction` | Optional | `"Deny"` | `Deny` / `Allow` |
| `networkBypass` | Optional | `"AzureServices"` | `None`, or a combination of `AzureServices`, `Logging`, `Metrics` |
| `allowedIpRanges` | Optional | `[]` | Public IPs or CIDRs; **no /31** |
| `allowedSubnetIds` | Optional | `[]` | Subnet IDs with the `Microsoft.Storage` service endpoint |
| `allowSharedKeyAccess` | Optional | `false` | `true` re-enables account keys and SAS |
| `infrastructureEncryption` | Optional | `true` | Fixed at creation |
| `softDeleteRetentionDays` | Optional | `7` | 0-365 (0 = off) |
| `grants` | Optional | `[]` | `[{"principalId":"<object id>","role":"StorageBlobDataContributor","principalType":"ServicePrincipal"}]` |
| `privateEndpointSubnetId` | Optional | `""` | Subnet ID; creates `pe-<account>-blob` and `pe-<account>-dfs` |
| `blobPrivateDnsZoneId` | With a private endpoint | `""` | `privatelink.blob.core.windows.net` zone ID |
| `dfsPrivateDnsZoneId` | With a private endpoint | `""` | `privatelink.dfs.core.windows.net` zone ID |

`LOG_ANALYTICS_WORKSPACE_ID` (optional, shared) turns on diagnostics. `RESOURCE_TAGS` (required, shared) supplies the tags.

### To Add Now (GitHub Environment `dev`)

Every GitHub variable this module needs, with the `dev` value to enter (single-line JSON):

| S.No | GitHub Variable | Value |
|---|---|---|
| 1 | `AZURE_CONTEXT` | `{"tags":{"owner":"<owner>","cost-center":"<cost-center>","data-class":"<data-class>","ManagedBy":"Bicep"}}` |
| 2 | `LOG_ANALYTICS` | `{"dailyQuotaGb":1,"retentionDays":30,"sku":"PerGB2018","disableLocalAuth":true,"publicNetworkAccessIngestion":"Enabled","publicNetworkAccessQuery":"Enabled","capacityReservationGb":0,"workspaceId":""}` |
| 3 | `DATA_LAKE` | `{"sku":"Standard_LRS","publicNetworkAccess":"Enabled","accessTier":"Hot","fileSystems":["raw","curated"],"networkDefaultAction":"Deny","networkBypass":"AzureServices","allowedIpRanges":[],"allowedSubnetIds":[],"allowSharedKeyAccess":false,"infrastructureEncryption":true,"softDeleteRetentionDays":7,"grants":[],"privateEndpointSubnetId":"","blobPrivateDnsZoneId":"","dfsPrivateDnsZoneId":""}` |

- `AZURE_CONTEXT` → `tags` gives `RESOURCE_TAGS` (required). `LOG_ANALYTICS` → `workspaceId` gives `LOG_ANALYTICS_WORKSPACE_ID` (`""` = no diagnostics). Both are shared and already in [Dev_Environment_Variables.md](../../docs/Dev_Environment_Variables.md) → *To Add Now* (rows 2 and 20).
- `DATA_LAKE` is new (row 37).
- No new secrets: the account uses Entra ID only.

### Module parameters

| Parameter | Type | Default | Source |
|---|---|---|---|
| `environmentName`, `workload`, `location`, `purpose` | string | — | `input.json` |
| `skuName`, `publicNetworkAccess` | string | — | `DATA_LAKE.sku`, `DATA_LAKE.publicNetworkAccess` |
| `accessTier` | string | `Hot` | `DATA_LAKE.accessTier` |
| `fileSystems`, `allowedIpRanges`, `allowedSubnetIds` | string[] | `[]` | `DATA_LAKE.*` |
| `networkDefaultAction` / `networkBypass` | string | `Deny` / `AzureServices` | `DATA_LAKE.*` |
| `allowSharedKeyAccess` / `infrastructureEncryption` | bool | `false` / `true` | `DATA_LAKE.*` |
| `softDeleteRetentionDays` | int (0-365) | `7` | `DATA_LAKE.softDeleteRetentionDays` |
| `grants` | `{principalId, role, principalType?}[]` | `[]` | `DATA_LAKE.grants` |
| `privateEndpointSubnetId`, `blobPrivateDnsZoneId`, `dfsPrivateDnsZoneId` | string | `''` | `DATA_LAKE.*` |
| `diagnosticWorkspaceId` | string | `''` | `LOG_ANALYTICS_WORKSPACE_ID` |
| `tags` | object | — | `RESOURCE_TAGS` |

## 6. Outputs

| Output | Description |
|---|---|
| `deployedResourceId` / `deployedResourceName` | The storage account |
| `resourceGuid` | Seed of the name suffix (deterministic per resource group) |
| `dfsEndpoint` | `https://<name>.dfs.core.windows.net/` (Data Lake API, `abfss://<fs>@<name>.dfs.core.windows.net`) |
| `blobEndpoint` | `https://<name>.blob.core.windows.net/` |
| `fileSystemNames` | File systems created by this run |

## 7. Dependencies

| Dependency | Type | Detail |
|---|---|---|
| Resource group | Required, added automatically | `rg-<workload>-<env>` |
| Private endpoint subnet | Optional, must exist (or `subnet` = `yes` in the same run) | Ordering only (`after: subnet`) |
| Private DNS zones `privatelink.blob.core.windows.net` and `privatelink.dfs.core.windows.net` | Required with a private endpoint, must exist | Usually central (hub) zones |
| Log Analytics workspace | Optional | `LOG_ANALYTICS_WORKSPACE_ID` |
| Permissions | With `grants` | The deployment identity needs `Microsoft.Authorization/roleAssignments/write` on the resource group |
| Consumers | — | `dataFactory` runs **after** `dataLake` when both are planned; set `DATA_FACTORY.dataLakeStorageAccountName` to this account's name |

## 8. Deployment sequence

Plan order: `resourceGroup` *(auto)* → `subnet` *(when `yes`)* → `storageAccount` *(when `yes`)* → **`dataLake`** → … → `dataFactory` *(when `yes`)*.

Inside the module:
1. Account
2. Blob service (soft delete)
3. File systems and role grants
4. Private endpoint `blob`, then private endpoint `dfs` (one at a time, as Azure requires)
5. Diagnostic settings

## 9. Example input

`input.json`:

```json
"resourceTargets": { "dataLake": "yes" }
```

`DATA_LAKE` (dev, public endpoint behind a deny-by-default firewall that trusts Azure services):

```json
{"sku":"Standard_LRS","publicNetworkAccess":"Enabled","accessTier":"Hot","fileSystems":["raw","curated"],"networkDefaultAction":"Deny","networkBypass":"AzureServices","allowedIpRanges":[],"allowedSubnetIds":[],"allowSharedKeyAccess":false,"infrastructureEncryption":true,"softDeleteRetentionDays":7,"grants":[],"privateEndpointSubnetId":"","blobPrivateDnsZoneId":"","dfsPrivateDnsZoneId":""}
```

Private only (prod-like), with a grant to Data Factory's identity:

```json
{"sku":"Standard_ZRS","publicNetworkAccess":"Disabled","fileSystems":["raw","curated"],"softDeleteRetentionDays":30,"grants":[{"principalId":"<data factory principal id>","role":"StorageBlobDataContributor"}],"privateEndpointSubnetId":"<subnet id>","blobPrivateDnsZoneId":"<blob zone id>","dfsPrivateDnsZoneId":"<dfs zone id>"}
```

## 10. Security

- **Entra ID only:**
  - Shared key and SAS are off.
  - Every caller needs a Storage Blob Data role: use `grants` for managed identities and groups.
  - The deployment itself uses Azure Resource Manager only, so it works with shared key off.
- No anonymous access: `allowBlobPublicAccess: false`, and every file system is created with `publicAccess: None`.
- TLS 1.2, HTTPS only, infrastructure (double) encryption with Microsoft-managed keys.
- Cross-tenant object replication is off.
- Deleted blobs, directories and file systems can be recovered within the soft delete window.
- Fine-grained POSIX ACLs on directories are data-plane settings. Apply them with the application or `az storage fs access`; they are not ARM resources.
- Blob service logs (reads, writes, deletes) go to Log Analytics when diagnostics are on.

## 11. Networking

| Mode | Settings | Who can reach the lake |
|---|---|---|
| Firewall (default) | `publicNetworkAccess` = `Enabled`, `networkDefaultAction` = `Deny` | `allowedIpRanges`, `allowedSubnetIds` (service endpoint), trusted Azure services (`networkBypass`), private endpoints |
| Private only | `publicNetworkAccess` = `Disabled` + private endpoints | Private endpoints. Per Microsoft's firewall guidance, trusted-service exceptions (`networkBypass`) and resource-instance rules stay in effect, so set `networkBypass` to `None` for a strict private-only lake |
| Open (not recommended) | `networkDefaultAction` = `Allow` | Any network; Entra ID is still required |

- Create **both** private endpoints. `dfs` serves the Data Lake API (ABFS); `blob` serves the Blob API that tools and SDKs also use.
- Data Factory's managed private endpoints (`mpe-<account>-blob/-dfs`) reach the lake through a firewall that denies by default once approved on the account.

## 12. Limitations

- **Name length:** `dlspike` + purpose + environment may be at most 21 characters, so that at least 3 suffix characters fit in 24. In practice purpose + environment ≤ 14 characters, for example an 11-character purpose fails with `prod`. The plan job reports this before deploying.
- Hierarchical namespace, infrastructure encryption and the account kind are fixed at creation.
- Customer-managed keys, immutability policies, lifecycle management rules, SFTP and NFS v3 are not configured.
- Directory structure and POSIX ACLs are not created (data plane).
- Blob versioning and point-in-time restore are not available with hierarchical namespace.
- `/31` IP ranges are not accepted by the storage firewall; the workflow rejects them.

## 13. Troubleshooting

| Symptom | Cause and fix |
|---|---|
| Plan fails: "not enough room left for the unique suffix" | Purpose + environment too long; shorten `target.purpose` |
| `StorageAccountAlreadyTaken` | The global name is in use (extremely unlikely with the suffix). Use a different purpose |
| `403 AuthorizationPermissionMismatch` when reading data | The caller has no Storage Blob Data role. Add it to `grants`; role assignments take a few minutes to apply |
| `403 AuthorizationFailure` / "This request is not authorized" from a network | The caller's IP or subnet is not allowed. Add it to `allowedIpRanges` / `allowedSubnetIds`, or use a private endpoint |
| `KeyBasedAuthenticationNotPermitted` | A tool uses an account key or SAS. Switch it to Entra ID, or set `allowSharedKeyAccess` to `true` (not recommended) |
| Plan fails: blob/dfs DNS zone IDs required | `privateEndpointSubnetId` set without both private DNS zone IDs |
| Private endpoint deployment conflict | Two private endpoint operations on one account at the same time; the module serialises blob → dfs. Re-run if another pipeline touched the account |
| Error when turning on blob versioning or point-in-time restore | Microsoft does not support those features on accounts with hierarchical namespace; the module keeps versioning off |

## Reference analysis

| Field | Detail |
|---|---|
| **Source Repository** | Hexaware — `pike-infra-eaas` (this repo) and Srinadh — `PikeElectric-KVN/eaas` (read-only clone, commit `ec22931`) |
| **Original Module Path** | Hexaware `modules/storage/storageAccount.bicep`; Srinadh `modules/storage-account.bicep` (the `dls` row in `environments/prod.bicep`, name `dls${app}${env}${id}` in `environments/naming.bicep`) |
| **Source Architecture** | Hexaware: general-purpose StorageV2, `stpike<purpose><env><suffix>`, no HNS / firewall / private endpoints / grants / diagnostics. Srinadh: one storage module for `st`, `stfunc` and `dls`; `dls` = HNS, shared key off, OAuth default, no public blob access, TLS 1.2, infrastructure encryption, firewall Deny + AzureServices + IP/VNet rules, blob and container soft delete, versioning off with HNS, Storage Blob Data grants from `roles.json`, private endpoints blob + dfs (`peGroups`), diagnostics |
| **Dependencies** | Srinadh: network module (subnets), central DNS zones, identities, Log Analytics. Hexaware: resource group only |
| **Parameters** | Srinadh: name, kind/SKU, `isHnsEnabled`, network rules, containers, soft delete, grants, `peGroups`, diagnostics. Hexaware: purpose, SKU, kind, tier, TLS, public access, containers |
| **Outputs** | Srinadh: ID / name. Hexaware: `deployedResourceId`, `deployedResourceName`, `resourceGuid` |
| **Improvements** | A dedicated module, so the working Hexaware storage module is untouched and there are no duplicate settings. Hexaware naming, suffix and outputs. Srinadh's lake hardening. Grants by role name with principal type. Premium (BlockBlobStorage) SKUs. /32 handling and /31 rejection. dfs/blob endpoint outputs. Ordering before Data Factory. Workflow checks for private endpoint DNS zones and firewall combinations |
| **Final Target Path** | `modules/data-lake/dataLake.bicep` |
