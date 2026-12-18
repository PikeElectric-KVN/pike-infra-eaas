# 🔐 RBAC modules — Azure role assignments

Three Bicep templates that grant an **Azure RBAC role** to a Microsoft Entra **user** at one of three scopes. One template is used per run, chosen by the `RBAC_SCOPE` GitHub Environment variable.

| `RBAC_SCOPE` | Template | Deployment scope | Role is granted on |
|---|---|---|---|
| `subscription` | [RBAC_subscription.bicep](RBAC_subscription.bicep) | Subscription (`az deployment sub`) | The whole subscription of the GitHub Environment |
| `resourceGroup` | [RBAC_resource_group.bicep](RBAC_resource_group.bicep) | Resource group (`az deployment group`) | `rg-<workload>-<env>` |
| `storageAccount` | [RBAC_resource.bicep](RBAC_resource.bicep) | Resource group | One storage account (`RBAC_STORAGE_ACCOUNT_NAME`) in `rg-<workload>-<env>` |

**Azure resource:** `Microsoft.Authorization/roleAssignments@2022-04-01`
**`input.json` key:** `accessRequests.rbac` → `{ "request": "yes", "requestorEmail": "<user email>" }`

---

## 🔗 Deployment dependencies

RBAC is not a plan entry. It runs in the access-management job after the deploy job, and only when the resource group entry did not fail.

```mermaid
flowchart LR
    IN["input.json<br/>accessRequests.rbac.request = yes"] --> J
    DEP["Deploy job finished<br/>(resource group entry OK)"] --> J["Access management job → access.yml rbac job"]
    U["Entra user<br/>requestorEmail"] --> J
    J --> SC{"RBAC_SCOPE"}
    SC -- subscription --> S1["RBAC_subscription.bicep"]
    SC -- resourceGroup --> S2["RBAC_resource_group.bicep<br/>rg-&lt;workload&gt;-&lt;env&gt;"]
    SC -- storageAccount --> S3["RBAC_resource.bicep<br/>(storage account must exist)"]
    S1 --> RA["Role assignment"]
    S2 --> RA
    S3 --> RA
    class IN,U ext
    class DEP pre
    class J,S1,S2,S3 main
    class RA made
    classDef pre fill:#fef3c7,stroke:#d97706,color:#78350f
    classDef main fill:#dbeafe,stroke:#2563eb,color:#172554,stroke-width:2px
    classDef made fill:#dcfce7,stroke:#16a34a,color:#14532d
    classDef opt fill:#f3f4f6,stroke:#6b7280,color:#374151,stroke-dasharray:4 3
    classDef ext fill:#ede9fe,stroke:#7c3aed,color:#3b0764
```

**Key:** 🟨 prerequisite the workflow adds to the plan automatically (created only if it does not exist yet) · 🟦 this module · 🟩 created by this module · ⬜ dashed = optional, only when its variable is set · 🟪 must already exist (not deployed here). Solid arrow = must exist first; dashed arrow = optional, or ordering only (runs after it when both are in the plan).

---

## What is an RBAC role assignment?

Azure role-based access control (RBAC) grants access by attaching three things together:

| Part | In this repository |
|---|---|
| **Who** (security principal) | The Entra user in `requestorEmail` (resolved to an object ID) |
| **What** (role definition) | `RBAC_READER_ROLE_DEFINITION_ID`, by default the built-in **Reader** `acdd72a7-3385-48ef-bd42-f606fba81ae7` |
| **Where** (scope) | Subscription, resource group or storage account (`RBAC_SCOPE`) |

The assignment is **active and permanent** until it is removed. For time-bound, approve-on-activation access, use **PIM** instead ([../pim/README.md](../pim/README.md)). RBAC and PIM are separate: PIM does not replace RBAC, and neither is a managed identity.

---

## How a request flows

```mermaid
flowchart TD
    IN[/"input.json<br/>accessRequests.rbac.request = yes<br/>requestorEmail"/] --> DEP["deploy.yml<br/>access-management job"]
    DEP -->|"after the resource deployment;<br/>blocked if the RG failed"| JOB["access.yml → rbac job<br/>GitHub Environment = input.json environment"]
    JOB --> LOGIN["azure/login (OIDC)"]
    LOGIN --> VAL{"RBAC_SCOPE valid?<br/>subscription / resourceGroup / storageAccount"}
    VAL -- "no" --> F1["Failed"]
    VAL -- "yes" --> RES["az ad user show --id &lt;email&gt;<br/>→ Entra object ID (not printed)"]
    RES -- "not found" --> F2["Failed"]
    RES --> PICK{"RBAC_SCOPE"}
    PICK -- "subscription" --> T1["RBAC_subscription.bicep<br/>az deployment sub"]
    PICK -- "resourceGroup" --> T2["RBAC_resource_group.bicep<br/>az deployment group"]
    PICK -- "storageAccount" --> T3["RBAC_resource.bicep<br/>az deployment group"]
    T1 & T2 & T3 --> WI["What-If → create<br/>(deploy-bicep action)"]
    WI --> CSV[/"Row in the inventory CSV"/]

    classDef io fill:#ccfbf1,stroke:#0f766e,color:#134e4a
    classDef step fill:#dbeafe,stroke:#2563eb,color:#172554
    classDef bad fill:#ffe4e6,stroke:#e11d48,color:#881337
    class IN,CSV io
    class DEP,JOB,LOGIN,RES,T1,T2,T3,WI step
    class F1,F2 bad
```

---

## Input key and what it triggers

This is **not** a `resourceTargets` key: it adds no entry to the deployment plan. `accessRequests.rbac.request` = `yes` starts the **Access management** job ([deploy.yml](../../../.github/workflows/deploy.yml) → [access.yml](../../../.github/workflows/access.yml)) after the deploy job. It is skipped only when the resource group entry (`rg-<workload>-<env>`) failed. With every `resourceTargets` key `no`, the plan still contains the resource group, so the job can run on its own.

| `input.json` | Triggers | Variables needed |
|---|---|---|
| `accessRequests.rbac.request` = `yes` + `requestorEmail` | Access management job → `RBAC_resource_group.bicep`, `RBAC_subscription.bicep` or `RBAC_resource.bicep` (chosen by `RBAC_SCOPE`) | `RBAC_SCOPE`, `RBAC_READER_ROLE_DEFINITION_ID`; `RBAC_STORAGE_ACCOUNT_NAME` when `RBAC_SCOPE` = `storageAccount` (the storage account must exist: set `storageAccount` = yes in the same or an earlier run) |
| `accessRequests.rbac.request` = `no` | Nothing | — |

---

## Dependencies

| `RBAC_SCOPE` | Must already exist | How to make sure |
|---|---|---|
| `subscription` | The subscription (GitHub Environment) | Always true |
| `resourceGroup` | `rg-<workload>-<env>` | Set `resourceGroup: "yes"` in the same run, or create it earlier |
| `storageAccount` | `rg-<workload>-<env>` **and** the storage account `RBAC_STORAGE_ACCOUNT_NAME` | Set `storageAccount: "yes"` in the same run, or create it earlier. The template looks it up as `existing`. |
| All scopes | The Entra **user** in `requestorEmail` | The workflow only resolves **users** (`az ad user show`); groups and service principals are not supported by the workflow |

Access requests are **not** added to the deployment plan automatically. The `access-management` job runs after `deploy`, and is skipped if the resource group entry failed.

---

## Access GitHub needs

The workflow signs in as the app registration behind `AZURE_CLIENT_ID`. To give a role to someone else, that identity needs **all** of this:

| Access | Where | Why |
|---|---|---|
| Federated credential for this repository and GitHub Environment | App registration | OIDC sign-in, no client secret |
| **Contributor** | Subscription | Run the deployment that carries the role assignment |
| **Role Based Access Control Administrator** (includes `Microsoft.Authorization/roleAssignments/write`) | The scope in `RBAC_SCOPE`, or above it: subscription, or `rg-<workload>-<env>` | Create the role assignment. Contributor cannot |
| Microsoft Graph **application** permission `User.Read.All`, with admin consent | App registration | Find the user behind `requestorEmail` |

The person who **receives** the role needs nothing beforehand, only an Entra user account.

### How to give it

A **subscription Owner** adds the role in the portal:

1. Subscription (or the resource group) → **Access control (IAM)** → **Add role assignment**.
2. **Privileged administrator roles** → **Role Based Access Control Administrator**.
3. **Members** → **User, group, or service principal** → select the app registration.
4. **Conditions** → **Allow user to only assign selected roles to selected principals** → **Constrain roles and principal types**. Roles: the one in `RBAC_READER_ROLE_DEFINITION_ID`, plus those the [other modules](../../../README.md#access-github-needs) assign. Principal types: **Users**, plus **Service principals** for the other modules.
5. **Review + assign**, wait 5–10 minutes, then start a new run.

> ⚠️ Do not skip step 4. Without the condition, the workflow can make anyone **Owner**.

A **Privileged Role Administrator** adds the Graph permission: Entra ID → App registrations → the app → **API permissions** → **Microsoft Graph** → **Application permissions** → `User.Read.All` → **Grant admin consent**.

### Check it

```bash
az role assignment list --assignee <AZURE_CLIENT_ID> --scope /subscriptions/<subscription ID> \
  --include-inherited --query "[].{role:roleDefinitionName, scope:scope}" -o table
```

| Error | Missing |
|---|---|
| `AuthorizationFailed` on `roleAssignments/write` | Role Based Access Control Administrator, or the role is not in its condition |
| `AuthorizationFailed` on `deployments/write` or `deployments/whatIf/action` | Contributor at that scope |
| `Could not resolve the requestor user in Microsoft Entra ID` | `User.Read.All` or its admin consent, or the email is wrong |

---

## Parameters

### Common to all three templates

| Parameter | Source | Description |
|---|---|---|
| `principalId` | Computed: object ID of `requestorEmail` | Never printed in logs |
| `roleDefinitionGuid` | `RBAC_READER_ROLE_DEFINITION_ID` | Role GUID; the template builds the full ID with `subscriptionResourceId()` |
| `principalType` | Fixed `User` by the workflow | Templates also allow `Group` and `ServicePrincipal` |

### Template-specific

| Template | Extra parameter | Source |
|---|---|---|
| `RBAC_subscription.bicep` | `assignmentSeed` (optional) | Not set by the workflow (default `''`) |
| `RBAC_resource.bicep` | `storageAccountName` | `RBAC_STORAGE_ACCOUNT_NAME` |
| `RBAC_resource_group.bicep` | — | The target RG is the deployment's resource group |

### GitHub Environment variables

| Variable | `dev` value | Required |
|---|---|---|
| `RBAC_SCOPE` | `resourceGroup` | Yes |
| `RBAC_READER_ROLE_DEFINITION_ID` | `acdd72a7-3385-48ef-bd42-f606fba81ae7` (Reader) | Yes |
| `RBAC_STORAGE_ACCOUNT_NAME` | — | Only when `RBAC_SCOPE = storageAccount` |

---

## Assignment name and idempotency

Role assignment names must be GUIDs. Each template builds a **deterministic** GUID:

| Template | Name |
|---|---|
| Subscription | `guid(subscription().id, principalId, roleDefinitionId[, assignmentSeed])` |
| Resource group | `guid(resourceGroup().id, principalId, roleDefinitionId)` |
| Storage account | `guid(storageAccount.id, principalId, roleDefinitionId)` |

Re-running the same request produces the **same** assignment name, so a second run is a no-op rather than a duplicate. If the same user/role/scope was assigned earlier **outside** this workflow (with a different name), Azure returns `RoleAssignmentExists`.

---

## Outputs

| Output | Templates | Description |
|---|---|---|
| `deployedResourceId` / `deployedResourceName` | all | Role assignment ID and GUID name (written to the inventory CSV) |
| `roleAssignmentId` | all | Same as `deployedResourceId` |
| `assignedResourceGroupId` | resource group | The RG that received the role |
| `assignedResourceId` | storage account | The storage account that received the role |

---

## Manual test

```bash
# Resource-group scope (Reader)
az deployment group what-if \
  --resource-group rg-platform-svc-dev \
  --template-file modules/access/rbac/RBAC_resource_group.bicep \
  --parameters principalId=<OBJECT_ID> roleDefinitionGuid=acdd72a7-3385-48ef-bd42-f606fba81ae7 principalType=User

# Subscription scope
az deployment sub what-if --location eastus \
  --template-file modules/access/rbac/RBAC_subscription.bicep \
  --parameters principalId=<OBJECT_ID> roleDefinitionGuid=acdd72a7-3385-48ef-bd42-f606fba81ae7
```

---

## Limitations

- One role, one user and one scope per run.
- `RBAC_resource.bicep` supports **Storage Accounts only**. Other resource types would need their own typed `existing` reference.
- Only users are resolved by the workflow. Groups and service principals are not.
- Removing access is not automated. Delete the role assignment manually.
