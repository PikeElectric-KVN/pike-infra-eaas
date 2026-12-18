# 🛡️ PIM module — `pim.bicep`

Submits an **Azure resource PIM eligibility request**. It makes a Microsoft Entra **user eligible** for an Azure role at **subscription** scope for a limited time. The user must then *activate* the role (just-in-time) when they need it.

| | |
|---|---|
| **File** | [pim.bicep](pim.bicep) |
| **Azure resource** | `Microsoft.Authorization/roleEligibilityScheduleRequests@2024-09-01-preview` |
| **Deployment scope** | **Subscription** (`az deployment sub`) |
| **`input.json` key** | `accessRequests.pim` → `{ "request": "yes", "requestorEmail": "<user email>" }` |
| **Name** | A GUID: `guid(subscription().id, principalId, roleDefinitionId, startDateTime)` |
| **Step-by-step guide** | [docs/PIM/PIM_GUIDE.md](../../../docs/PIM/PIM_GUIDE.md): prerequisites, `RBAC_CONFIG` values, running a request, checking it in the portal, troubleshooting |

---

## 🔗 Deployment dependencies

PIM is not a plan entry. It runs in the access-management job after the deploy job (and after the RBAC job), and only when the resource group entry did not fail.

```mermaid
flowchart LR
    IN["input.json<br/>accessRequests.pim.request = yes"] --> J
    DEP["Deploy job finished<br/>(resource group entry OK)"] --> J["Access management job → access.yml"]
    J --> RB["rbac job<br/>(when requested)"]
    RB --> P["pim job → pim.bicep"]
    U["Entra user<br/>requestorEmail"] --> P
    CFG["RBAC_CONFIG pim* keys"] --> P
    P --> E["Eligibility schedule request<br/>(subscription scope)"]
    E -.-> A(["User activates the role<br/>in the Azure portal"])
    class IN,U,CFG ext
    class DEP pre
    class J,RB,P main
    class E made
    class A opt
    classDef pre fill:#fef3c7,stroke:#d97706,color:#78350f
    classDef main fill:#dbeafe,stroke:#2563eb,color:#172554,stroke-width:2px
    classDef made fill:#dcfce7,stroke:#16a34a,color:#14532d
    classDef opt fill:#f3f4f6,stroke:#6b7280,color:#374151,stroke-dasharray:4 3
    classDef ext fill:#ede9fe,stroke:#7c3aed,color:#3b0764
```

**Key:** 🟨 prerequisite the workflow adds to the plan automatically (created only if it does not exist yet) · 🟦 this module · 🟩 created by this module · ⬜ dashed = optional, only when its variable is set · 🟪 must already exist (not deployed here). Solid arrow = must exist first; dashed arrow = optional, or ordering only (runs after it when both are in the plan).

---

## 🔑 PIM identity — who submits the request

Submitting a request needs `Microsoft.Authorization/roleEligibilityScheduleRequests/write` at the subscription. **Creating a managed identity grants nothing by itself**, so [pimIdentity.bicep](pimIdentity.bicep) creates the identity *and* its access:

| Created | Name |
|---|---|
| User-assigned managed identity | `id-pim-pike-<env>` |
| GitHub OIDC federated credential (no client secret) | `github-<env>` |
| Custom role, limited to PIM eligibility requests and the deployment that carries them | `PIKE PIM Operator (<subscription name>)` |
| **Active** assignment of that role at the subscription | GUID |

The assignment is active because Azure does not allow *eligible* assignments for managed identities: they cannot perform the activation step.

```mermaid
flowchart LR
    O["Subscription Owner<br/>(once, by hand)"] --> M["pimIdentity.bicep"]
    M --> I["id-pim-pike-&lt;env&gt;"]
    M --> R["PIKE PIM Operator<br/>at the subscription"]
    I --> R
    C["RBAC_CONFIG.pimClientId"] --> J["access.yml → pim job"]
    I -. "clientId output" .-> C
    J -->|"OIDC sign-in"| E["Eligibility request<br/>for the user"]
```

**Set it up (once per environment).** A subscription Owner runs this, not the workflow: it creates a role, and a pipeline that can create roles would not need a restricted identity.

```bash
az deployment group create --resource-group <resource group> --name pike-pim-identity \
  --template-file modules/access/pim/pimIdentity.bicep \
  --parameters environmentName=<env> workload=<workload> githubRepository=<owner>/<repository> \
               tags='{"owner":"<owner>","cost-center":"<cost-center>","data-class":"<data-class>"}'

az deployment group show --resource-group <resource group> --name pike-pim-identity \
  --query properties.outputs.clientId.value -o tsv
```

Put the client ID in `RBAC_CONFIG` as `pimClientId`. While it is empty, the job signs in with `AZURE_CLIENT_ID` as before, and that identity then needs User Access Administrator in addition to Contributor (or Owner).

| Parameter | Required | Notes |
|---|---|---|
| `environmentName`, `workload`, `githubRepository`, `tags` | Yes | |
| `location` | No | Default: region of the resource group |
| `federatedSubject` | No | Only when the organization customizes the GitHub OIDC subject |
| `pimOperatorRoleDefinitionId` | No | Use an existing role instead of creating one |

> ⚠️ **Remaining risk.** The role can make anyone eligible for any role in the subscription, Owner included; Azure offers no condition to limit this. Any job that runs in the GitHub Environment can sign in as the identity. Use required reviewers and restrict the deployment branches.

### Access GitHub needs

Two identities take part. **With the PIM identity (recommended):**

| Identity | Access | Where | Given by |
|---|---|---|---|
| PIM identity (`pimClientId`) | Role *PIKE PIM Operator* | Subscription | `pimIdentity.bicep`, automatically |
| PIM identity | Federated credential for this repository and GitHub Environment | The identity | `pimIdentity.bicep`, automatically |
| `AZURE_CLIENT_ID` | Microsoft Graph **application** permission `User.Read.All`, with admin consent: finds the user behind `requestorEmail` | App registration | Privileged Role Administrator |
| `AZURE_CLIENT_ID` | Contributor and its own federated credential: the deploy job runs before the PIM job | Subscription, app registration | Already needed by every run |

**Without the PIM identity**, `AZURE_CLIENT_ID` submits the request itself and also needs **User Access Administrator** on the subscription, *in addition to* Contributor. *Role Based Access Control Administrator* is **not** enough: it covers role assignments, not PIM eligibility requests.

**People:**

| Who | Needs | For |
|---|---|---|
| The person who deploys `pimIdentity.bicep` | **Owner** on the subscription | Once: create the identity, the custom role and its assignment |
| The user who receives the eligible role | An Entra user account and a licence that covers PIM (Entra ID P2 or ID Governance) | Activate the role |
| Approvers | Named in the PIM settings of the role | Only when the role needs approval |

Check the PIM identity:

```bash
az role assignment list --assignee <pimClientId> --scope /subscriptions/<subscription ID> \
  --query "[].{role:roleDefinitionName, scope:scope}" -o table
```

Exactly one row is expected: *PIKE PIM Operator*.

### Compared with Joel's `Pike-Platform`

| Area | Joel | Before | Now |
|---|---|---|---|
| Identity | Dedicated `id-iac-pim` | None: the shared `AZURE_CLIENT_ID` | Dedicated `id-pim-pike-<env>` |
| Principal ID | Module output, copied into a parameter file | — | Read from the identity inside the deployment |
| Role | Custom role: eligibility and activation policy | Nothing assigned; Owner or User Access Administrator assumed | Custom role: eligibility only |
| Scope | One assignment per subscription | Subscription (request only) | One assignment per subscription |
| Who is made eligible | Groups, permanently | Users, for a limited time | Unchanged |
| Repeated request | Reads the live state first | Failed with `RoleAssignmentExists` | Reads the live state first |
| PIM role settings | Written by a script | Not written | Not written; set them in the portal |

---

## What is PIM?

Privileged Identity Management (PIM) controls **privileged access**:

| | RBAC ([../rbac](../rbac/README.md)) | PIM (this module) |
|---|---|---|
| Access type | **Active**: always on | **Eligible**: the user must activate it |
| Duration | Permanent until removed | Eligibility expires after `duration`; each activation is time-boxed |
| Approval / MFA / justification | No | Configurable per role, in the PIM role settings |

PIM is **not** a managed identity, and it does not replace RBAC. It governs *when* a role assignment becomes active.

---

## How a request flows

```mermaid
flowchart TD
    IN[/"input.json<br/>accessRequests.pim.request = yes<br/>requestorEmail"/] --> DEP["deploy.yml → access-management"]
    DEP --> JOB["access.yml → pim job<br/>(runs after the rbac job, never in parallel)"]
    JOB --> LOGIN["azure/login (OIDC)"]
    LOGIN --> CHK{"PIM_JUSTIFICATION set?"}
    CHK -- "no" --> F1["Failed"]
    CHK -- "yes" --> RES["az ad user show → Entra object ID"]
    RES --> POL{"Per-role rules met?<br/>(RBAC_CONFIG.pimRolePolicies)"}
    POL -- "no" --> F1
    POL -- "yes" --> ID["Sign in as the PIM identity<br/>(when RBAC_CONFIG.pimClientId is set)"]
    ID --> LIVE{"AdminAssign and<br/>already eligible?"}
    LIVE -- "yes" --> SKIP["Skipped, nothing submitted"]
    LIVE -- "no" --> DEPLOY["deploy-bicep: check requestType / duration<br/>against pim.bicep allowed values → What-If → create"]
    DEPLOY --> ELIG["Role eligibility schedule<br/>(subscription scope)"]
    ELIG --> USER(["User activates the role<br/>in the Azure portal when needed"])

    classDef io fill:#ccfbf1,stroke:#0f766e,color:#134e4a
    classDef step fill:#dbeafe,stroke:#2563eb,color:#172554
    classDef bad fill:#ffe4e6,stroke:#e11d48,color:#881337
    class IN io
    class DEP,JOB,LOGIN,RES,ID,DEPLOY,ELIG,SKIP step
    class F1 bad
```

---

## Input key and what it triggers

This is **not** a `resourceTargets` key: it adds no entry to the deployment plan. `accessRequests.pim.request` = `yes` starts the **Access management** job ([deploy.yml](../../../.github/workflows/deploy.yml) → [access.yml](../../../.github/workflows/access.yml)) after the deploy job. It is skipped only when the resource group entry (`rg-<workload>-<env>`) failed. With every `resourceTargets` key `no`, the plan still contains the resource group, so the job can run on its own.

| `input.json` | Triggers | Variables needed |
|---|---|---|
| `accessRequests.pim.request` = `yes` + `requestorEmail` | Access management job → PIM eligibility request at **subscription** scope (`pim.bicep`) | `PIM_READER_ROLE_DEFINITION_ID`, `PIM_REQUEST_TYPE`, `PIM_MAX_DURATION`, `PIM_JUSTIFICATION` |
| `accessRequests.pim.request` = `no` | Nothing | — |

---

## Dependencies

| Needs | Notes |
|---|---|
| Subscription (GitHub Environment) | Scope of the eligibility |
| Entra **user** in `requestorEmail` | Resolved with `az ad user show`; only users are supported |
| Identity that submits the request | The PIM identity (role *PIKE PIM Operator*), or `AZURE_CLIENT_ID` when `pimClientId` is empty. See [Access GitHub needs](#access-github-needs) |
| `AZURE_CLIENT_ID` | Microsoft Graph user read, to resolve the email. The PIM identity needs no Graph permission |
| Microsoft Entra ID P2 (or Governance) licence | Required for PIM |

PIM does **not** depend on any resource from the deployment plan.

---

## Parameters

| Parameter | Source | Description |
|---|---|---|
| `principalId` | Computed: object ID of `requestorEmail` | |
| `roleDefinitionGuid` | `PIM_READER_ROLE_DEFINITION_ID` | Role GUID (proposed default: Reader `acdd72a7-3385-48ef-bd42-f606fba81ae7`) |
| `requestType` | `PIM_REQUEST_TYPE` | `AdminAssign` (new), `AdminUpdate`, `AdminRemove`, `AdminExtend`, `AdminRenew` |
| `duration` | `PIM_MAX_DURATION` | ISO 8601 duration from the module's allowed list: `PT1H` … `PT24H`, `P1D` … `P365D`, `P1W` … `P4W`, `P1M` … `P12M`, `P1Y`, `P2Y` |
| `justification` | `PIM_JUSTIFICATION` | Required; the job fails if it is empty |
| `requestPolicyValidated` | Set to `true` by the workflow | Guardrail: `@allowed([true])`, so a direct deployment without it is rejected |
| `startDateTime` | Default `utcNow()` | Start of the eligibility |

## Per-role rules

`RBAC_CONFIG.pimRolePolicies` limits what can be requested. The `pim` job checks it before it signs in as the PIM identity, so a refused request never reaches Azure PIM. It is a JSON object with one entry per allowed role; the key is the role definition GUID:

```json
"pimRolePolicies": {
  "acdd72a7-3385-48ef-bd42-f606fba81ae7": { "name": "Reader", "maxDuration": "P90D", "ticketPattern": "[A-Z][A-Z0-9]+-[0-9]+" }
}
```

| Key | Required | Rule |
|---|---|---|
| *(role GUID)* | Yes | A role without an entry cannot be requested |
| `name` | No | Shown in the messages |
| `maxDuration` | Yes | `PIM_MAX_DURATION` must not be longer. Same format: `PT8H`, `P90D`, `P2W`, `P3M`, `P1Y`. A month counts as 1/12 year, so `P3M` is longer than `P90D` |
| `ticketPattern` | No | Regular expression that `PIM_JUSTIFICATION` must contain, for example a Jira number. The job does not check that the ticket exists |

- **Not set:** the rules are not checked; the job shows a warning and continues as before.
- **Invalid entry** (unknown key, wrong duration, invalid pattern): the job fails.
- **`AdminRemove`** is not checked, so access can always be taken away.
- MFA, approval and activation duration are not part of these rules. Set them in the PIM settings of the role in Azure.

## GitHub Environment variables

Set these in **GitHub → Settings → Environments → `<env>` → Environment variables**. Read only when `input.json` → `accessRequests.pim.request` = `yes`; the person receiving the role is `accessRequests.pim.requestorEmail`.

| Variable | Required | `dev` value | Notes |
|---|---|---|---|
| `PIM_READER_ROLE_DEFINITION_ID` | Yes | `acdd72a7-3385-48ef-bd42-f606fba81ae7` (Reader, proposed) | Role definition GUID |
| `PIM_REQUEST_TYPE` | Yes | owner to provide | `AdminAssign`, `AdminUpdate`, `AdminRemove`, `AdminExtend`, `AdminRenew` |
| `PIM_MAX_DURATION` | Yes | owner to provide | ISO 8601 duration from the module's allowed list, e.g. `P90D` |
| `PIM_JUSTIFICATION` | Yes | owner to provide | The job fails if it is empty |
| `PIM_CLIENT_ID` | No | `""` | `RBAC_CONFIG.pimClientId`: client ID of the PIM identity. Empty = `AZURE_CLIENT_ID` |
| `PIM_ROLE_POLICIES` | No, but recommended | one rule for Reader (proposed) | `RBAC_CONFIG.pimRolePolicies`: see [Per-role rules](#per-role-rules) |

Secrets: `AZURE_CLIENT_ID`, `AZURE_TENANT_ID`, `AZURE_SUBSCRIPTION_ID` (OIDC login, shared with every job).

## Outputs

| Output | Description |
|---|---|
| `deployedResourceId` / `deployedResourceName` | Request ID and GUID name (written to the inventory CSV) |
| `eligibilityRequestId` / `eligibilityRequestName` | Same values |

---

## Files in this directory

| File | Status |
|---|---|
| [pim.bicep](pim.bicep) | ✅ Used by `access.yml` |
| [pimIdentity.bicep](pimIdentity.bicep) | ✅ Run once by a subscription Owner: the PIM identity |
| [pimIdentitySubscriptionAccess.bicep](pimIdentitySubscriptionAccess.bicep) | ✅ Called by `pimIdentity.bicep`: role and role assignment |

---

## Behaviour notes

- **Re-runs:** the request name includes `startDateTime` (`utcNow()`), so `pim.bicep` itself always submits a **new** request. The workflow reads the live eligibility first: with `AdminAssign`, a user who is already eligible is reported as `Skipped`. Use `AdminExtend` or `AdminRenew` to change the end date. A direct deployment of `pim.bicep` has no such check and fails with `RoleAssignmentExists`.
- **Role settings** (activation duration, MFA, approval, ticket info) are **not** configured by this module. They come from the PIM settings of the role in the subscription.
- `pim.bicep` only deploys with `requestPolicyValidated=true`. `access.yml` sets it after checking the justification and the [per-role rules](#per-role-rules).

## Manual test

```bash
az deployment sub what-if --location eastus \
  --template-file modules/access/pim/pim.bicep \
  --parameters principalId=<OBJECT_ID> roleDefinitionGuid=acdd72a7-3385-48ef-bd42-f606fba81ae7 \
               requestType=AdminAssign duration=P90D justification="<reason>" requestPolicyValidated=true
```

Full guide (current workflow method): [docs/PIM/PIM_GUIDE.md](../../../docs/PIM/PIM_GUIDE.md).
