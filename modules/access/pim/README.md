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
    RES --> DEPLOY["deploy-bicep: check requestType / duration<br/>against pim.bicep allowed values → What-If → create"]
    DEPLOY --> ELIG["Role eligibility schedule<br/>(subscription scope)"]
    ELIG --> USER(["User activates the role<br/>in the Azure portal when needed"])

    classDef io fill:#ccfbf1,stroke:#0f766e,color:#134e4a
    classDef step fill:#dbeafe,stroke:#2563eb,color:#172554
    classDef bad fill:#ffe4e6,stroke:#e11d48,color:#881337
    class IN io
    class DEP,JOB,LOGIN,RES,DEPLOY,ELIG step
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
| Workflow identity permissions | Must be allowed to create role eligibility schedule requests at subscription scope (e.g. *User Access Administrator* / *Owner*), plus Microsoft Graph user read |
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
| `azureResourcePimPolicy`, `entraRolePimPolicy`, `groupPimPolicy`, `pimAssignmentDefaults` | Default `{}` | Accepted for traceability only; **not applied** to Azure |

## GitHub Environment variables

Set these in **GitHub → Settings → Environments → `<env>` → Environment variables**. Read only when `input.json` → `accessRequests.pim.request` = `yes`; the person receiving the role is `accessRequests.pim.requestorEmail`.

| Variable | Required | `dev` value | Notes |
|---|---|---|---|
| `PIM_READER_ROLE_DEFINITION_ID` | Yes | `acdd72a7-3385-48ef-bd42-f606fba81ae7` (Reader, proposed) | Role definition GUID |
| `PIM_REQUEST_TYPE` | Yes | owner to provide | `AdminAssign`, `AdminUpdate`, `AdminRemove`, `AdminExtend`, `AdminRenew` |
| `PIM_MAX_DURATION` | Yes | owner to provide | ISO 8601 duration from the module's allowed list, e.g. `P90D` |
| `PIM_JUSTIFICATION` | Yes | owner to provide | The job fails if it is empty |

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
| [pim-policy-settings.bicepparam](pim-policy-settings.bicepparam) | 📝 Policy *intent* (Owner / User Access Administrator, Entra roles, PIM for Groups). **Not used by the workflow** and not written to Azure. |
| [pim.json](pim.json) | ⚠️ An older compiled ARM template. Its parameters (e.g. `roleDefinitionId`) no longer match `pim.bicep` (`roleDefinitionGuid`). The workflow deploys the `.bicep` file, not this one. |

---

## Behaviour notes

- **Not idempotent:** the request name includes `startDateTime` (`utcNow()`), so every run submits a **new** request. Submitting `AdminAssign` for a user who is already eligible for the same role and scope fails with `RoleAssignmentExists`. Use `AdminExtend` or `AdminRenew` for that case.
- **Role settings** (activation duration, MFA, approval, ticket info) are **not** configured by this module. They come from the PIM settings of the role in the subscription.
- The comments in `pim.bicep` mention a "PowerShell runner" that validates the policy. In the current workflow, `access.yml` sets `requestPolicyValidated=true` itself, after checking the justification and the allowed values. No PowerShell is run.

## Manual test

```bash
az deployment sub what-if --location eastus \
  --template-file modules/access/pim/pim.bicep \
  --parameters principalId=<OBJECT_ID> roleDefinitionGuid=acdd72a7-3385-48ef-bd42-f606fba81ae7 \
               requestType=AdminAssign duration=P90D justification="<reason>" requestPolicyValidated=true
```

Full guide (current workflow method): [docs/PIM/PIM_GUIDE.md](../../../docs/PIM/PIM_GUIDE.md).
