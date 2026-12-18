# 🗄️ Storage Account module — `storageAccount.bicep`

Creates a **general-purpose Storage Account** with its blob service and a list of blob containers.

| | |
|---|---|
| **File** | [storageAccount.bicep](storageAccount.bicep) |
| **Azure resources** | `Microsoft.Storage/storageAccounts`, `…/blobServices`, `…/blobServices/containers` (`@2023-05-01`) |
| **Deployment scope** | Resource group |
| **`input.json` key** | `resourceTargets.storageAccount` |
| **Name** | `stpike<purpose><env><suffix>` → e.g. `stpikeappdev` + 6 characters (all lowercase, no hyphens, max 24). See [Naming rules](#naming-rules) |

---

## 🔗 Deployment dependencies

The storage account needs only the resource group. Data Factory and Front Door run after it when they are in the same plan.

```mermaid
flowchart LR
    RG["Resource group<br/>rg-&lt;workload&gt;-&lt;env&gt;"]
    RG --> ST["storageAccount.bicep<br/>stpike&lt;purpose&gt;&lt;env&gt;&lt;suffix&gt;"]
    subgraph C["Created"]
      A["Storage account"]
      B["Blob service + containers"]
    end
    ST --> A
    ST --> B
    A -.-> ADF["Data Factory / Front Door<br/>(run after it)"]
    class RG pre
    class ST main
    class A,B made
    class ADF opt
    classDef pre fill:#fef3c7,stroke:#d97706,color:#78350f
    classDef main fill:#dbeafe,stroke:#2563eb,color:#172554,stroke-width:2px
    classDef made fill:#dcfce7,stroke:#16a34a,color:#14532d
    classDef opt fill:#f3f4f6,stroke:#6b7280,color:#374151,stroke-dasharray:4 3
    classDef ext fill:#ede9fe,stroke:#7c3aed,color:#3b0764
```

**Key:** 🟨 prerequisite the workflow adds to the plan automatically (created only if it does not exist yet) · 🟦 this module · 🟩 created by this module · ⬜ dashed = optional, only when its variable is set · 🟪 must already exist (not deployed here). Solid arrow = must exist first; dashed arrow = optional, or ordering only (runs after it when both are in the plan).

---

## What is a Storage Account?

It is a container for Azure Storage data services: blobs, files, queues and tables. This module enables the **blob** service and creates the containers listed in `STORAGE_ACCOUNT_CONTAINER_NAMES`.

---

## Dependencies

```mermaid
flowchart LR
    RG["Resource group"] --> ST["stpike&lt;purpose&gt;&lt;env&gt;&lt;suffix&gt;"]
    ST --> BS["blobServices/default"] --> C["containers<br/>(STORAGE_ACCOUNT_CONTAINER_NAMES)"]
    ST -. "RBAC_SCOPE = storageAccount" .-> RBAC["RBAC role assignment"]

    classDef st fill:#dbeafe,stroke:#2563eb,color:#172554
    class ST,BS,C st
```

| Direction | Resource | Notes |
|---|---|---|
| **Needs** | Resource group | No network dependency; public network access is controlled by a variable |
| **Needed by** | RBAC with `RBAC_SCOPE=storageAccount` | `RBAC_resource.bicep` looks the account up by `RBAC_STORAGE_ACCOUNT_NAME`. Set it to the full name, including the suffix, from the run summary |

---

## Naming rules

| Rule | Microsoft limit (`Microsoft.Storage/storageAccounts`) | Pike name |
|---|---|---|
| Uniqueness | **Unique across all of Azure** (the name becomes `https://<name>.blob.core.windows.net`) | ✅ unique suffix |
| Length | **3–24** characters | ✅ always 13–24 |
| Characters | **Lowercase letters and numbers only**: no spaces, no hyphens, no underscores, no periods | ✅ |

The name is `stpike` + `purpose` + `env` + a suffix, where `<suffix>` = first characters of `uniqueString(resourceGuid)`, where `resourceGuid` = `guid(<resource group ID>, 'Microsoft.Storage/storageAccounts')` is the globally defined GUID declared in the module:

| Part | Length |
|---|---|
| `stpike` | 6 |
| `purpose` (validated by the pipeline: 2–11 lowercase letters/digits) | 2–11 |
| `env` (`dev`, `qa`, `uat`, `prod`) | 2–4 |
| Suffix: **6** characters, shortened only when needed to stay at 24 (never fewer than 3) | 3–6 |
| **Total** | **13–24** |

- **Unique:** the suffix differs for every subscription and resource group, so the deployment does not fail with `StorageAccountAlreadyTaken` because someone else already owns `stpikeappdev`.
- **Stable:** the suffix is deterministic. Re-running the workflow in the same resource group produces the same name and updates the existing account.
- **Always valid:** the module removes spaces, `-`, `_` and `.` and lower-cases the result, so a non-compliant name can never be produced.

The exact name is printed in the run summary and in the inventory CSV (`deployedResourceName`). Use that value for `RBAC_STORAGE_ACCOUNT_NAME` when `RBAC_SCOPE=storageAccount`.

---

## Parameters

| Parameter | Source | `dev` value | Description |
|---|---|---|---|
| `skuName` | `STORAGE_ACCOUNT_SKU` | `Standard_LRS` | Redundancy: `Standard_LRS`, `Standard_ZRS`, `Standard_GRS`, `Standard_RAGRS`, `Premium_LRS`, … |
| `kind` | `STORAGE_ACCOUNT_KIND` | `StorageV2` | |
| `accessTier` | `STORAGE_ACCOUNT_ACCESS_TIER` | `Hot` | `Hot` / `Cool` |
| `minimumTlsVersion` | `STORAGE_ACCOUNT_MIN_TLS_VERSION` | `TLS1_2` | |
| `supportsHttpsTrafficOnly` | `STORAGE_ACCOUNT_HTTPS_ONLY` | `true` | |
| `allowBlobPublicAccess` | `STORAGE_ACCOUNT_ALLOW_BLOB_PUBLIC_ACCESS` | `false` | |
| `allowSharedKeyAccess` | `STORAGE_ACCOUNT_ALLOW_SHARED_KEY_ACCESS` | `true` | |
| `publicNetworkAccess` | `STORAGE_ACCOUNT_PUBLIC_NETWORK_ACCESS` | `Enabled` | `Enabled` / `Disabled` |
| `containerNames` | `STORAGE_ACCOUNT_CONTAINER_NAMES` | `["appdata"]` | JSON array |
| `blobServiceName` | `STORAGE_ACCOUNT_BLOB_SERVICE_NAME` | `default` | Must be `default` |
| `containerPublicAccess` | `STORAGE_ACCOUNT_CONTAINER_PUBLIC_ACCESS` | `None` | `None` / `Blob` / `Container` |
| `environmentName`, `workload`, `purpose`, `location`, `tags` | `input.json` / `RESOURCE_TAGS` | | |

## Resource targets and what they trigger

Setting a key to `yes` in `input.json` → `resourceTargets` adds these entries to the deployment plan, in this order (computed from the plan job in [deploy.yml](../../.github/workflows/deploy.yml)). *(auto)* = prerequisite added automatically: it is created only if it does not exist yet (the resource group is always applied). **The variables of an auto-added prerequisite are still required**, because the pipeline validates its parameters and runs What-If before deciding to skip it. `RESOURCE_TAGS` is needed by every run.

| `resourceTargets` key = `yes` | Plan entries triggered (deployment order) | Variables and secrets needed |
|---|---|---|
| `storageAccount` | `resourceGroup` *(auto)* → **`storageAccount`** | `RESOURCE_TAGS`; `STORAGE_ACCOUNT_*` (11) |

---

## GitHub Environment variables

Set these in **GitHub → Settings → Environments → `<env>` → Environment variables**. Each environment (`dev`, `qa`, `uat`, `prod`) has its own values; JSON values go on a **single line**. Read only when `resourceTargets.storageAccount` = `yes`. A required variable that is missing fails the entry with the variable's name.

| Variable | Required | `dev` value | Notes |
|---|---|---|---|
| `STORAGE_ACCOUNT_SKU` | Yes | `Standard_LRS` | |
| `STORAGE_ACCOUNT_KIND` | Yes | `StorageV2` | |
| `STORAGE_ACCOUNT_ACCESS_TIER` | Yes | `Hot` | `Hot` / `Cool` |
| `STORAGE_ACCOUNT_MIN_TLS_VERSION` | Yes | `TLS1_2` | |
| `STORAGE_ACCOUNT_HTTPS_ONLY` | Yes | `true` | |
| `STORAGE_ACCOUNT_ALLOW_BLOB_PUBLIC_ACCESS` | Yes | `false` | |
| `STORAGE_ACCOUNT_ALLOW_SHARED_KEY_ACCESS` | Yes | `true` | |
| `STORAGE_ACCOUNT_PUBLIC_NETWORK_ACCESS` | Yes | `Enabled` | `Enabled` / `Disabled` |
| `STORAGE_ACCOUNT_CONTAINER_NAMES` | Yes | `["appdata"]` | JSON array |
| `STORAGE_ACCOUNT_BLOB_SERVICE_NAME` | Yes | `default` | Must be `default` |
| `STORAGE_ACCOUNT_CONTAINER_PUBLIC_ACCESS` | Yes | `None` | `None` / `Blob` / `Container` |
| `RESOURCE_TAGS` | Yes | `{"owner":"<owner>","cost-center":"<cost-center>","data-class":"<data-class>","ManagedBy":"Bicep"}` | Must contain `owner`, `cost-center`, `data-class`; the module adds `env` and `workload` |

## Outputs

| Output | Description |
|---|---|
| `deployedResourceId` | Storage account resource ID |
| `deployedResourceName` | Final account name |
| `resourceGuid` | Globally defined GUID (`guid(<resource group ID>, <resource type>)`) the name suffix is derived from |
| `containerNamesOut` | The containers that were created |

---

## Notes

- Blob soft delete is **disabled** (`deleteRetentionPolicy.enabled: false`).
- A Data Lake Gen2 account (hierarchical namespace) is **not** supported by this module.
- Changing `skuName` between some redundancy types (for example to or from `Premium_LRS`) is not an in-place update in Azure.
