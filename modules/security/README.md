# 🔑 Key Vault module — `keyvault.bicep`

Creates an **Azure Key Vault** for storing secrets, keys and certificates.

| | |
|---|---|
| **File** | [keyvault.bicep](keyvault.bicep) |
| **Azure resource** | `Microsoft.KeyVault/vaults@2023-07-01` |
| **Deployment scope** | Resource group |
| **`input.json` key** | `resourceTargets.keyVault` |
| **Name** | `kvpike<purpose><env><suffix>` → e.g. `kvpikeappdev` + 6 characters (all lowercase, no hyphens, max 24). See [Naming rules](#naming-rules) |

---

## 🔗 Deployment dependencies

Key Vault needs only the resource group. Container Apps need it, so it is added automatically when an app is `yes`.

```mermaid
flowchart LR
    RG["Resource group<br/>rg-&lt;workload&gt;-&lt;env&gt;"]
    RG --> KV["keyvault.bicep<br/>kvpike&lt;purpose&gt;&lt;env&gt;&lt;suffix&gt;"]
    TAG["Name seed<br/>(resource group tag pikeNameSeed)"] -.-> KV
    subgraph C["Created"]
      V["Key Vault<br/>RBAC authorization, purge protection"]
    end
    KV --> V
    V --> CA["Container Apps<br/>(read secrets)"]
    class RG pre
    class TAG ext
    class KV main
    class V made
    class CA opt
    classDef pre fill:#fef3c7,stroke:#d97706,color:#78350f
    classDef main fill:#dbeafe,stroke:#2563eb,color:#172554,stroke-width:2px
    classDef made fill:#dcfce7,stroke:#16a34a,color:#14532d
    classDef opt fill:#f3f4f6,stroke:#6b7280,color:#374151,stroke-dasharray:4 3
    classDef ext fill:#ede9fe,stroke:#7c3aed,color:#3b0764
```

**Key:** 🟨 prerequisite the workflow adds to the plan automatically (created only if it does not exist yet) · 🟦 this module · 🟩 created by this module · ⬜ dashed = optional, only when its variable is set · 🟪 must already exist (not deployed here). Solid arrow = must exist first; dashed arrow = optional, or ordering only (runs after it when both are in the plan).

---

## What is Key Vault?

Key Vault is a managed store for secrets (passwords, connection strings), cryptographic keys and certificates. Applications read from it through Microsoft Entra authentication, so secrets do not have to live in code or configuration.

---

## Dependencies

```mermaid
flowchart LR
    SUB{{"Tenant of the deployment<br/>(tenant().tenantId)"}} -.-> KV
    RG["Resource group"] --> KV["kvpike&lt;purpose&gt;&lt;env&gt;&lt;suffix&gt;"]
    KV -. "data-plane access via RBAC<br/>(not created by this module)" .-> APPS["Apps / identities"]

    classDef kv fill:#dbeafe,stroke:#2563eb,color:#172554
    class KV kv
```

| Direction | Resource | Notes |
|---|---|---|
| **Needs** | Resource group | No network dependency |
| **Needed by** | Every Container App | Added to the plan automatically (created only if missing) when any `containerApp*` target is `yes`, even with `keyVault` = `no` |
| **Uses** | Entra tenant | `tenantId` defaults to the tenant of the deployment |
| **Creates (optional)** | Key Vault secrets | One secret per name in the GitHub secret `KEY_VAULT_SECRETS`, written in the same deployment as the vault |
| **Not created** | Role assignments / access policies, private endpoint | With `enableRbacAuthorization: true`, nobody can read secrets until a data-plane role such as *Key Vault Secrets User* is assigned |

---

## Naming rules

| Rule | Microsoft limit (`Microsoft.KeyVault/vaults`) | Pike name |
|---|---|---|
| Uniqueness | **Global** (the name becomes `https://<name>.vault.azure.net`) | ✅ unique suffix |
| Length | **3–24** characters | ✅ always 13–24 |
| Characters | Alphanumerics and hyphens · start with a letter · end with a letter or digit · no consecutive hyphens | ✅ starts with `k`, letters/digits only |
| Pike convention | All **lowercase**, **no spaces**, **no hyphens** | ✅ |

The name is `kvpike` + `purpose` + `env` + a suffix, where `<suffix>` = first characters of `uniqueString(resourceGuid)`, where `resourceGuid` = `guid(<resource group ID>, 'Microsoft.KeyVault/vaults')` is the globally defined GUID declared in the module (with the resource group's name seed, `guid(<resource group ID>, 'Microsoft.KeyVault/vaults', <seed>)`, when the group has the tag `pikeNameSeed`; see the note below):

| Part | Length |
|---|---|
| `kvpike` | 6 |
| `purpose` (validated by the pipeline: 2–11 lowercase letters/digits) | 2–11 |
| `env` (`dev`, `qa`, `uat`, `prod`) | 2–4 |
| Suffix: **6** characters, shortened only when needed to stay at 24 (never fewer than 3) | 3–6 |
| **Total** | **13–24** |

- **Unique:** the suffix differs for every subscription and resource group, so two environments or two clients can never collide on the global name.
- **Stable:** the suffix is deterministic. Re-running the workflow in the same resource group produces the same name and updates the existing vault instead of creating a second one.
- **Always valid:** the module lower-cases the name and strips spaces, `-`, `_` and `.`.

The exact name is printed in the run summary and in the inventory CSV (`deployedResourceName`).

> ⚠️ **Soft delete and purge protection:** a deleted vault keeps its name reserved for the retention period. With purge protection on, the vault **cannot be purged** early.
>
> **Name seed (Key Vault and Azure OpenAI):** their `resourceGuid` also includes the resource group tag `pikeNameSeed`, `guid(<resource group ID>, <resource type>, <seed>)`. The workflow (`context` job) creates a random seed when it creates the resource group and reads the same tag back on every later run, so re-runs keep the names. A **deleted and re-created** resource group gets a new seed and so new names, instead of colliding with a soft-deleted vault or account that still holds the old name. Resource groups that already held a Key Vault or Azure OpenAI account without the tag keep the original formula (no seed), so their names do not change. Do not remove or edit the `pikeNameSeed` tag: the next run would build new names.
>
> If only the vault is deleted and the resource group is kept, the name stays the same and the next run fails until the retention period ends.

---

## Parameters

| Parameter | Source | `dev` value | Description |
|---|---|---|---|
| `skuName` | `KEY_VAULT_SKU` | `standard` | `standard` or `premium` (HSM-backed keys) |
| `skuFamily` | `KEY_VAULT_SKU_FAMILY` | `A` | Only `A` |
| `enableRbacAuthorization` | `KEY_VAULT_RBAC_AUTHORIZATION` | `true` | Use Azure RBAC instead of access policies |
| `enablePurgeProtection` | `KEY_VAULT_PURGE_PROTECTION` | `true` | Cannot be turned off once enabled |
| `softDeleteRetentionInDays` | `KEY_VAULT_SOFT_DELETE_RETENTION_DAYS` | `7` | 7–90; cannot be changed after creation |
| `publicNetworkAccess` | `KEY_VAULT_PUBLIC_NETWORK_ACCESS` | `Enabled` | `Enabled` / `Disabled` |
| `tenantId` | default `tenant().tenantId` | | |
| `secretValues` | GitHub secret `KEY_VAULT_SECRETS` (optional) | | Secure object `{"<name>":"<value>"}`. Each pair becomes a Key Vault secret. Default `{}`: no secrets written |
| `environmentName`, `workload`, `purpose`, `location`, `tags` | `input.json` / `RESOURCE_TAGS` | | |

## Resource targets and what they trigger

Setting a key to `yes` in `input.json` → `resourceTargets` adds these entries to the deployment plan, in this order (computed from the plan job in [deploy.yml](../../.github/workflows/deploy.yml)). *(auto)* = prerequisite added automatically: it is created only if it does not exist yet (the resource group is always applied). **The variables of an auto-added prerequisite are still required**, because the pipeline validates its parameters and runs What-If before deciding to skip it. `RESOURCE_TAGS` is needed by every run.

| `resourceTargets` key = `yes` | Plan entries triggered (deployment order) | Variables and secrets needed |
|---|---|---|
| `keyVault` | `resourceGroup` *(auto)* → **`keyVault`** | `RESOURCE_TAGS`; `KEY_VAULT_*` (6) |

The Key Vault is also added automatically *(auto)* whenever any Container App (`containerAppPostgresql`, `containerAppBackend`, `containerAppFrontend`, `containerAppRuntime`) is `yes`, so the `KEY_VAULT_*` variables are needed for Container Apps too.

### Secrets: `KEY_VAULT_SECRETS`

Optional GitHub **secret** (not a variable), a one-line JSON object of secret name → value, for example `{"runtime-key":"<value>","database-url":"<connection string>"}`.

- Each pair is written as a Key Vault secret in the same deployment as the vault, so it exists before any Container App reads it (`keyVaultUrl: "{keyVault}/secrets/<name>"`).
- Written through Azure Resource Manager (`Microsoft.KeyVault/vaults/secrets`): the workflow identity needs no Key Vault data role, and the vault firewall does not apply.
- Checked before What-If: names are 1-127 letters, digits and hyphens; values are non-empty text. The log shows the names only, never the values.
- When the vault already exists and was added only as a Container App prerequisite, it is still applied while `KEY_VAULT_SECRETS` is set, so the secrets are written. Without the secret, an existing vault is left untouched.
- Each run writes a new version of every secret. A name removed from the JSON is not deleted from the vault.

---

## GitHub Environment variables

Set these in **GitHub → Settings → Environments → `<env>` → Environment variables**. Each environment (`dev`, `qa`, `uat`, `prod`) has its own values; JSON values go on a **single line**. Read only when `resourceTargets.keyVault` = `yes`. A required variable that is missing fails the entry with the variable's name.

| Variable | Required | `dev` value | Notes |
|---|---|---|---|
| `KEY_VAULT_SKU` | Yes | `standard` | `standard` / `premium` |
| `KEY_VAULT_SKU_FAMILY` | Yes | `A` | Always `A` |
| `KEY_VAULT_RBAC_AUTHORIZATION` | Yes | `true` | |
| `KEY_VAULT_PURGE_PROTECTION` | Yes | `true` | Cannot be turned off once on |
| `KEY_VAULT_SOFT_DELETE_RETENTION_DAYS` | Yes | `7` | 7–90 |
| `KEY_VAULT_PUBLIC_NETWORK_ACCESS` | Yes | `Enabled` | `Enabled` / `Disabled` |
| `RESOURCE_TAGS` | Yes | `{"owner":"<owner>","cost-center":"<cost-center>","data-class":"<data-class>","ManagedBy":"Bicep"}` | Must contain `owner`, `cost-center`, `data-class`; the module adds `env` and `workload` |

## Outputs

| Output | Description |
|---|---|
| `deployedResourceId` | Vault resource ID |
| `deployedResourceName` | `kvpike<purpose><env><suffix>` |
| `resourceGuid` | Globally defined GUID (`guid(<resource group ID>, <resource type>)`) the name suffix is derived from |

---

## SKU notes

| SKU | Use |
|---|---|
| `standard` | Software-protected keys, secrets and certificates. This is the default. |
| `premium` | Adds HSM-protected keys. Costs more per key operation. |
