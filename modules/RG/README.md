# 📦 Resource Group module — `resourcegroup.bicep`

Creates the **Azure resource group** that holds every other resource in a deployment. It is the first entry in every deployment plan.

| | |
|---|---|
| **File** | [resourcegroup.bicep](resourcegroup.bicep) |
| **Azure resource** | `Microsoft.Resources/resourceGroups@2021-04-01` |
| **Deployment scope** | **Subscription** (`targetScope = 'subscription'`, deployed with `az deployment sub`) |
| **`input.json` key** | `resourceTargets.resourceGroup` |
| **Name** | `rg-<workload>-<env>` → e.g. `rg-platform-svc-dev` |

---

## What is a resource group?

A resource group is a logical container in an Azure subscription. Resources inside it share a lifecycle, access control (RBAC can be granted on the whole group) and a region for the group's metadata. Deleting the group deletes everything inside it.

---

## Dependencies

```mermaid
flowchart LR
    SUB{{"Azure subscription<br/>(from the GitHub Environment)"}} --> RG["rg-&lt;workload&gt;-&lt;env&gt;"]
    RG --> NSG["NSG"] & RT["Route table"] & VNET["VNet"] & KV["Key Vault"] & ST["Storage"] & SQL["Azure SQL"] & OAI["OpenAI"]
    VNET --> MORE["Subnets, VMs, LB, App Gateway, PostgreSQL"]
    RG -.-> RBAC["RBAC (scope = resourceGroup)"]

    classDef rg fill:#fef3c7,stroke:#d97706,color:#78350f
    class RG rg
```

| Direction | Resource | Notes |
|---|---|---|
| **Needs** | Azure subscription | Selected by the `AZURE_SUBSCRIPTION_ID` secret of the GitHub Environment |
| **Needed by** | **Every** other module | The workflow adds the resource group to the plan automatically whenever anything else is `yes` |
| **Needed by** | RBAC with `RBAC_SCOPE=resourceGroup` or `storageAccount` | The access job is blocked if the resource group failed |

**Behaviour in the workflow:** the resource group is **always applied**, even when it already exists. This is safe because the deployment is idempotent: same name, location and tags. The `context` job works out the same name independently, and the deploy action fails if the name the module produces does not match.

---

## Parameters

| Parameter | Type | Source | Description |
|---|---|---|---|
| `environmentName` | string (`dev`/`qa`/`uat`/`prod`) | `input.json` → `environment` | Environment token |
| `workload` | string (3–60) | `input.json` → `target.workload` | `platform-svc`, `shared-infra`, `app-<name>` or `int-<system>-<entity>` |
| `location` | string | `input.json` → `target.location` | Azure region, e.g. `eastus` |
| `tags` | object | GitHub variable `RESOURCE_TAGS` | Must contain `owner`, `cost-center`, `data-class`; the module adds `env` and `workload` |

## Resource targets and what they trigger

Setting a key to `yes` in `input.json` → `resourceTargets` adds these entries to the deployment plan, in this order (computed from the plan job in [deploy.yml](../../.github/workflows/deploy.yml)). *(auto)* = prerequisite added automatically: it is created only if it does not exist yet (the resource group is always applied). **The variables of an auto-added prerequisite are still required**, because the pipeline validates its parameters and runs What-If before deciding to skip it. `RESOURCE_TAGS` is needed by every run.

| `resourceTargets` key = `yes` | Plan entries triggered (deployment order) | Variables and secrets needed |
|---|---|---|
| `resourceGroup` | **`resourceGroup`** | `RESOURCE_TAGS` |

The resource group is also added to every plan as the first entry, whatever else is `yes`.

---

## GitHub Environment variables

Set these in **GitHub → Settings → Environments → `<env>` → Environment variables**. Each environment (`dev`, `qa`, `uat`, `prod`) has its own values; JSON values go on a **single line**. The resource group is always in the plan, so these are always read. A required variable that is missing fails the entry with the variable's name.

| Variable | Required | `dev` value | Notes |
|---|---|---|---|
| `RESOURCE_TAGS` | Yes | `{"owner":"<owner>","cost-center":"<cost-center>","data-class":"<data-class>","ManagedBy":"Bicep"}` | Must contain `owner`, `cost-center`, `data-class`; the module adds `env` and `workload` |

Secrets used by every job (not module parameters): `AZURE_CLIENT_ID`, `AZURE_TENANT_ID`, `AZURE_SUBSCRIPTION_ID`.

## Outputs

| Output | Description |
|---|---|
| `deployedResourceId` | Full resource ID of the resource group |
| `deployedResourceName` | `rg-<workload>-<env>` |

---

## Notes

- Changing `target.workload` or `environment` produces a **different** resource group name, and therefore a new resource group. Existing resources are not moved.
- The region of the resource group only stores its metadata. Each resource can still choose its own region (see the PostgreSQL module, which has a fixed region).
