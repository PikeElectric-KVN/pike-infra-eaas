# 🤖 Azure OpenAI module — `openai.bicep`

Creates an **Azure OpenAI account** (a Cognitive Services account of kind `OpenAI`) with a custom subdomain.

| | |
|---|---|
| **File** | [openai.bicep](openai.bicep) |
| **Azure resource** | `Microsoft.CognitiveServices/accounts@2023-05-01`, `kind: OpenAI` |
| **Deployment scope** | Resource group |
| **`input.json` key** | `resourceTargets.openAi` |
| **Name** | `oaipike<purpose><env><suffix>` → e.g. `oaipikeappdev` + 6 characters (all lowercase, no hyphens). See [Naming rules](#naming-rules) |
| **Endpoint** | `https://<name>.openai.azure.com/` (the custom subdomain uses the same name) |

---

## 🔗 Deployment dependencies

Azure OpenAI needs only the resource group.

```mermaid
flowchart LR
    RG["Resource group<br/>rg-&lt;workload&gt;-&lt;env&gt;"]
    RG --> OAI["openai.bicep<br/>oaipike&lt;purpose&gt;&lt;env&gt;&lt;suffix&gt;"]
    TAG["Name seed<br/>(resource group tag pikeNameSeed)"] -.-> OAI
    subgraph C["Created"]
      A["Azure OpenAI account<br/>+ custom subdomain"]
    end
    OAI --> A
    class RG pre
    class TAG ext
    class OAI main
    class A made
    classDef pre fill:#fef3c7,stroke:#d97706,color:#78350f
    classDef main fill:#dbeafe,stroke:#2563eb,color:#172554,stroke-width:2px
    classDef made fill:#dcfce7,stroke:#16a34a,color:#14532d
    classDef opt fill:#f3f4f6,stroke:#6b7280,color:#374151,stroke-dasharray:4 3
    classDef ext fill:#ede9fe,stroke:#7c3aed,color:#3b0764
```

**Key:** 🟨 prerequisite the workflow adds to the plan automatically (created only if it does not exist yet) · 🟦 this module · 🟩 created by this module · ⬜ dashed = optional, only when its variable is set · 🟪 must already exist (not deployed here). Solid arrow = must exist first; dashed arrow = optional, or ordering only (runs after it when both are in the plan).

---

## What is Azure OpenAI?

Azure OpenAI hosts OpenAI models (GPT, embeddings, …) inside Azure, with Entra authentication, private networking and regional data residency. The **account** created here is the container. Models only become usable after a **model deployment** (`Microsoft.CognitiveServices/accounts/deployments`) is created inside it.

> ℹ️ This module creates **only the account**. It deploys **no models**: no `AZURE_OPENAI_MODEL`, version or capacity is used. Models must be deployed separately, within the region's model availability and the subscription's quota.

---

## Dependencies

```mermaid
flowchart LR
    RG["Resource group"] --> OAI["oaipike&lt;purpose&gt;&lt;env&gt;&lt;suffix&gt;<br/>kind OpenAI · SKU S0"]
    OAI -. "not created by this module" .-> DEP["Model deployments<br/>(gpt-4o, embeddings, …)"]
    OAI -. "not created" .-> PE["Private endpoint"]

    classDef oai fill:#dbeafe,stroke:#2563eb,color:#172554
    class OAI oai
```

| Direction | Resource | Notes |
|---|---|---|
| **Needs** | Resource group | No network dependency |
| **Needs (subscription)** | Access to Azure OpenAI in the region | The subscription must be allowed to create `OpenAI` accounts in `target.location` |
| **Not created** | Model deployments, private endpoint, role assignments | |

---

## Naming rules

| Rule | Microsoft limit | Pike name |
|---|---|---|
| Account name (`Microsoft.CognitiveServices/accounts`) | Unique in the resource group · **2–64** characters · alphanumerics and hyphens · start and end with an alphanumeric | ✅ |
| Custom subdomain (`customSubDomainName`) | **Unique across Azure** (it is the endpoint host name) · **2–64** characters · alphanumerics and hyphens · cannot end with a hyphen · **cannot be changed after creation** | ✅ same value as the account name |
| Pike convention | All **lowercase**, **no spaces**, **no hyphens** | ✅ |

The name is `oaipike` + `purpose` + `env` + a **6-character suffix**, where `<suffix>` = first characters of `uniqueString(resourceGuid)`, where `resourceGuid` = `guid(<resource group ID>, 'Microsoft.CognitiveServices/accounts')` is the globally defined GUID declared in the module (with the resource group's name seed, `guid(<resource group ID>, 'Microsoft.CognitiveServices/accounts', <seed>)`, when the group has the tag `pikeNameSeed`; see the note below):

- **Unique:** the suffix is different for every subscription and resource group, so two environments or two clients can never ask for the same subdomain.
- **Stable:** the suffix is deterministic. Re-running the workflow in the same resource group produces the same name, so the existing account is updated and no duplicate is created.
- **Always valid:** the module lower-cases the name and strips spaces, `-`, `_` and `.`. Length: `oaipike` (7) + purpose (2–11) + env (2–4) + suffix (6) = **17–28** characters, well under 64.

The exact name is printed in the run summary and in the inventory CSV (`deployedResourceName`).

> 🔁 A deleted account is **soft-deleted for 48 hours** and its name cannot be reused in that time.
>
> **Name seed (Key Vault and Azure OpenAI):** their `resourceGuid` also includes the resource group tag `pikeNameSeed`, `guid(<resource group ID>, <resource type>, <seed>)`. The workflow (`context` job) creates a random seed when it creates the resource group and reads the same tag back on every later run, so re-runs keep the names. A **deleted and re-created** resource group gets a new seed and so new names, instead of colliding with a soft-deleted vault or account that still holds the old name. Resource groups that already held a Key Vault or Azure OpenAI account without the tag keep the original formula (no seed), so their names do not change. Do not remove or edit the `pikeNameSeed` tag: the next run would build new names.
>
> If only the account is deleted and the resource group is kept, the name stays the same: purge the deleted account first (`az cognitiveservices account purge`).

---

## Parameters

| Parameter | Source | `dev` value | Description |
|---|---|---|---|
| `skuName` | `AZURE_OPENAI_SKU` | `S0` | Account SKU |
| `publicNetworkAccess` | `AZURE_OPENAI_PUBLIC_NETWORK_ACCESS` | `Enabled` | `Enabled` / `Disabled` |
| `environmentName`, `workload`, `purpose`, `location`, `tags` | `input.json` / `RESOURCE_TAGS` | | `location` = `target.location` |

## Resource targets and what they trigger

Setting a key to `yes` in `input.json` → `resourceTargets` adds these entries to the deployment plan, in this order (computed from the plan job in [deploy.yml](../../.github/workflows/deploy.yml)). *(auto)* = prerequisite added automatically: it is created only if it does not exist yet (the resource group is always applied). **The variables of an auto-added prerequisite are still required**, because the pipeline validates its parameters and runs What-If before deciding to skip it. `RESOURCE_TAGS` is needed by every run.

| `resourceTargets` key = `yes` | Plan entries triggered (deployment order) | Variables and secrets needed |
|---|---|---|
| `openAi` | `resourceGroup` *(auto)* → **`openAi`** | `RESOURCE_TAGS`; `AZURE_OPENAI_SKU`, `AZURE_OPENAI_PUBLIC_NETWORK_ACCESS` |

---

## GitHub Environment variables

Set these in **GitHub → Settings → Environments → `<env>` → Environment variables**. Each environment (`dev`, `qa`, `uat`, `prod`) has its own values; JSON values go on a **single line**. Read only when `resourceTargets.openAi` = `yes`. A required variable that is missing fails the entry with the variable's name.

| Variable | Required | `dev` value | Notes |
|---|---|---|---|
| `AZURE_OPENAI_SKU` | Yes | `S0` | |
| `AZURE_OPENAI_PUBLIC_NETWORK_ACCESS` | Yes | `Enabled` | `Enabled` / `Disabled` |
| `RESOURCE_TAGS` | Yes | `{"owner":"<owner>","cost-center":"<cost-center>","data-class":"<data-class>","ManagedBy":"Bicep"}` | Must contain `owner`, `cost-center`, `data-class`; the module adds `env` and `workload` |

## Outputs

| Output | Description |
|---|---|
| `deployedResourceId` | Account resource ID |
| `deployedResourceName` | `oaipike<purpose><env><suffix>` |
| `resourceGuid` | Globally defined GUID (`guid(<resource group ID>, <resource type>)`) the name suffix is derived from |
| `endpoint` | The account endpoint URL |

---

## 📋 SKU details and region availability

### Account SKU

| SKU | Status | Notes |
|---|---|---|
| `S0` | ✅ Configured | The standard (and in practice the only) SKU for `kind: OpenAI` accounts. Billing is per token or per provisioned throughput on the **model deployments**, not on the account. |

### ⚠️ Known issue: deployment problems in `eastus`

The team hit **availability problems when deploying Azure OpenAI in `eastus`** (`target.location`). The cause is **region and subscription capacity**, not the template. Typical symptoms:

| Error you may see | Meaning | What to do |
|---|---|---|
| `InsufficientQuota` / quota exceeded | The subscription has no free quota for this resource or model in the region | Request quota, or use another region |
| `SkuNotAvailable` / `LocationNotAvailableForResourceType` | `OpenAI` accounts (or the SKU) are not offered to this subscription in the region | Choose a region where the `S0` SKU is listed (see the commands below) |
| `CustomDomainInUse` / subdomain already taken | The custom subdomain is unique across Azure and is still held by a soft-deleted account from an earlier run in the same resource group (the account was deleted, the resource group was kept) | Purge the soft-deleted account (`az cognitiveservices account purge`) |
| Model not available (when deploying models later) | Model availability differs **per region and per model version** | Check model availability for the region before choosing it |

> 🔁 A deleted Cognitive Services account is **soft-deleted** and keeps its name reserved. Purge it (`az cognitiveservices account purge`) before you re-create the same name.

### How to check availability before deploying

Run these against the target subscription (read-only):

```bash
# Is the OpenAI account SKU offered to this subscription in the region?
az cognitiveservices account list-skus --kind OpenAI --location eastus -o table

# Which models and versions can be deployed in the region? (needs a recent Azure CLI)
az cognitiveservices model list --location eastus -o table

# Current quota usage in the region (needs a recent Azure CLI)
az cognitiveservices usage list --location eastus -o table

# Soft-deleted accounts that still hold a name
az cognitiveservices account list-deleted -o table
```

If `eastus` is not possible, the region is set for **every** resource through `input.json` → `target.location`. This module has no separate region setting, so moving only OpenAI to another region would need a module/workflow change.
