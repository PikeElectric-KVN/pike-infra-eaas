# 🛡️ PIM Guide — Eligible Access Requests through the Deployment Workflow

How to make a Microsoft Entra user **eligible** for an Azure role with Privileged Identity Management (PIM), using this repository's GitHub workflow. This guide replaces the earlier documents in this folder, which described a local PowerShell runner and a different `input.json` layout.

Module reference: [modules/access/pim/README.md](../../modules/access/pim/README.md).

---

## 1. What the workflow does

| | |
|---|---|
| **Result** | A PIM **eligible** assignment: the user can *activate* the role when needed, for a limited time |
| **Scope** | The subscription of the GitHub Environment (subscription scope only) |
| **Who receives it** | The Entra **user** in `input.json` → `accessRequests.pim.requestorEmail` |
| **Which role, how long, why** | GitHub Environment variable `RBAC_CONFIG` (role GUID, request type, duration, justification) |
| **Azure resource** | `Microsoft.Authorization/roleEligibilityScheduleRequests`, created by [pim.bicep](../../modules/access/pim/pim.bicep) |

**Eligible is not active.** Nothing is granted until the user activates the role in the Azure portal. Activation follows the role's PIM settings in Azure (activation duration, MFA, approval, justification).

| | RBAC (`accessRequests.rbac`) | PIM (`accessRequests.pim`) |
|---|---|---|
| Access | Active, always on | Eligible, must be activated |
| Duration | Until removed | Eligibility expires after the duration; each activation is time-boxed |
| Approval / MFA | No | Configured per role in Azure PIM settings |

---

## 2. How a request flows

```mermaid
flowchart TD
    IN[/"input.json<br/>accessRequests.pim.request = yes<br/>requestorEmail"/] --> PLAN["deploy.yml: plan job<br/>validates yes/no and the email format"]
    PLAN --> DEP["deploy.yml: deploy job<br/>(resource group and any other plan entries)"]
    DEP --> AM["deploy.yml: access-management job → access.yml"]
    AM --> RBAC["rbac job (only if rbac = yes)"]
    RBAC --> PIM["pim job (always after rbac, never in parallel)"]
    PIM --> LOGIN["Azure login (OIDC)"]
    LOGIN --> EXP["Expand RBAC_CONFIG into PIM_* variables"]
    EXP --> CHK{"PIM_JUSTIFICATION set<br/>and user found in Entra ID?"}
    CHK -- no --> F["Failed (nothing submitted)"]
    CHK -- yes --> POL{"Role listed, duration within the<br/>maximum, ticket number present?<br/>(pimRolePolicies)"}
    POL -- no --> F
    POL -- yes --> ID["Sign in as the PIM identity<br/>(pimClientId), read the live eligibility"]
    ID -- already eligible --> SK["Skipped (nothing submitted)"]
    ID --> VAL["deploy-bicep: check role GUID, request type and<br/>duration against pim.bicep → What-If → create"]
    VAL --> ELIG["Eligible assignment<br/>(subscription scope)"]
    ELIG --> INV["Inventory CSV row (PIM)"]
    ELIG --> USER(["User activates the role<br/>in the Azure portal when needed"])

    classDef io fill:#ccfbf1,stroke:#0f766e,color:#134e4a
    classDef step fill:#dbeafe,stroke:#2563eb,color:#172554
    classDef bad fill:#ffe4e6,stroke:#e11d48,color:#881337
    class IN io
    class PLAN,DEP,AM,RBAC,PIM,LOGIN,EXP,ID,SK,VAL,ELIG,INV step
    class F bad
```

- PIM adds **no entry to the deployment plan**. It runs in the access-management job after the deploy job.
- The access-management job is skipped only when the resource group entry failed. With every `resourceTargets` key set to `no`, the plan still holds the resource group, so a PIM-only run works.
- The requestor's object ID is resolved with `az ad user show` and is never printed in the log.

---

## 3. One-time prerequisites

| # | Prerequisite | Where / how |
|---|---|---|
| 1 | **Microsoft Entra ID P2** (or Entra ID Governance) licence | Required for PIM in the tenant |
| 2 | **Subscription visible in PIM** | Azure portal → Privileged Identity Management → Azure resources. If the subscription is missing, an administrator onboards it (Discover resources) |
| 3 | **Role settings** for the role being granted | PIM → Azure resources → subscription → Settings → role. Set activation duration, MFA, justification, approval and approvers here. The workflow does **not** set them |
| 4 | **PIM identity** (recommended) | A subscription Owner deploys [pimIdentity.bicep](../../modules/access/pim/pimIdentity.bicep) once and puts its client ID in `RBAC_CONFIG.pimClientId`. Commands: [module README](../../modules/access/pim/README.md#-pim-identity--who-submits-the-request). Without it, the app behind `AZURE_CLIENT_ID` needs User Access Administrator on the subscription in addition to Contributor (or Owner). Full list: [Access GitHub needs](../../modules/access/pim/README.md#access-github-needs) |
| 4b | **Microsoft Graph** permission for the app behind `AZURE_CLIENT_ID` | `User.Read.All`, so `az ad user show` works |
| 5 | **Federated credential** for the GitHub Environment | App registration → Certificates & secrets → Federated credentials → this repository, environment `dev` |
| 6 | **The recipient exists as an Entra user** | Entra ID → Users. Only users are supported (not groups or service principals). If you need a new test user: Users → New user → Create new user, then use their UPN as `requestorEmail` |

Secrets used: `AZURE_CLIENT_ID`, `AZURE_TENANT_ID`, `AZURE_SUBSCRIPTION_ID` (shared with every job).

---

## 4. GitHub Environment variable `RBAC_CONFIG`

PIM settings are keys in the grouped variable `RBAC_CONFIG` (GitHub → Settings → Environments → `dev` → Variables). The workflow expands them into the flat names the job reads:

| `RBAC_CONFIG` key | Flat name | Required | Allowed values / notes |
|---|---|---|---|
| `pimReaderRoleDefinitionId` | `PIM_READER_ROLE_DEFINITION_ID` | Yes | Role definition **GUID**, for example Reader `acdd72a7-3385-48ef-bd42-f606fba81ae7`. Find it under subscription → Access control (IAM) → Roles → role → JSON |
| `pimRequestType` | `PIM_REQUEST_TYPE` | Yes | `AdminAssign` (new eligibility), `AdminExtend`, `AdminRenew`, `AdminUpdate`, `AdminRemove` |
| `pimMaxDuration` | `PIM_MAX_DURATION` | Yes | ISO 8601 from the allowed list: `PT1H`–`PT24H`, `P1D`–`P365D`, `P1W`–`P4W`, `P1M`–`P12M`, `P1Y`, `P2Y` (for example `P90D`) |
| `pimJustification` | `PIM_JUSTIFICATION` | Yes | Free text. The job fails if it is empty |
| `pimClientId` | `PIM_CLIENT_ID` | No | Client ID of the PIM identity. Empty = the request is submitted with `AZURE_CLIENT_ID` |
| `pimRolePolicies` | `PIM_ROLE_POLICIES` | No, but recommended | Per-role rules: which roles can be requested, the maximum duration and the ticket number. Not set = not checked. See [Per-role rules](../../modules/access/pim/README.md#per-role-rules) |

Example: the existing RBAC keys plus the PIM keys, on one line:

```json
{"pimReaderRoleDefinitionId":"acdd72a7-3385-48ef-bd42-f606fba81ae7","readerRoleDefinitionId":"acdd72a7-3385-48ef-bd42-f606fba81ae7","scope":"resourceGroup","pimRequestType":"AdminAssign","pimMaxDuration":"P90D","pimJustification":"<business reason / ticket number>","pimRolePolicies":{"acdd72a7-3385-48ef-bd42-f606fba81ae7":{"name":"Reader","maxDuration":"P90D","ticketPattern":"[A-Z][A-Z0-9]+-[0-9]+"}}}
```

The values of `pimRequestType`, `pimMaxDuration` and `pimJustification` are for the access owner to decide. A value outside the allowed list fails the job before anything is submitted.

---

## 5. Request access in `input.json`

```json
"accessRequests": {
  "rbac": { "request": "no",  "requestorEmail": "user@pike.com" },
  "pim":  { "request": "yes", "requestorEmail": "user@pike.com" }
}
```

| Key | Rule |
|---|---|
| `pim.request` | `yes` or `no` |
| `pim.requestorEmail` | The recipient's UPN / email. It must be a valid address when `request` = `yes` |

Then run **Actions → PIKE Modular Azure Infrastructure Deployment → Run workflow** on your branch (see [DEPLOYMENT-GUIDE.md](../DEPLOYMENT-GUIDE.md)).

---

## 6. Check the result

1. **Run summary / inventory CSV** (`PIKE-Deployment-Inventory-<run id>`): the PIM row shows `Succeeded` or `Failed` with the error, and the request's GUID name.
2. **Azure portal:** Privileged Identity Management → Azure resources → the subscription → **Assignments → Eligible assignments**. Find the user, then check the role, the scope and the end date.
3. **The user activates:** Privileged Identity Management → My roles → Azure resources → **Activate**, following the role settings.

---

## 7. Which request type to use

| Situation | `pimRequestType` |
|---|---|
| User is not eligible yet | `AdminAssign` |
| User is eligible and the end date should move | `AdminExtend` (before expiry) or `AdminRenew` (after expiry) |
| Change an existing eligibility | `AdminUpdate` |
| Remove the eligibility | `AdminRemove` |

Re-running `AdminAssign` for a user who is already eligible for the same role submits nothing: the job reads the live eligibility first and reports `Skipped`. Switch to `AdminExtend` / `AdminRenew` to change the end date.

---

## 8. Troubleshooting

| Error | Cause | Fix |
|---|---|---|
| `PIM_JUSTIFICATION must be set` | `RBAC_CONFIG.pimJustification` missing or empty | Add it |
| `PIM policy: role … is not listed` | The role has no entry in `RBAC_CONFIG.pimRolePolicies` | Request a listed role, or have the access owner add the role |
| `PIM policy: … is longer than the maximum` | `pimMaxDuration` exceeds the role's `maxDuration` | Use a shorter duration |
| `PIM policy: … needs a ticket number` | `pimJustification` has no text matching the role's `ticketPattern` | Add the ticket number |
| `input.json accessRequests.pim.requestorEmail is empty` | No email with `request` = `yes` | Fill in the email |
| `Could not resolve the requestor user in Microsoft Entra ID` | Email is not a user in this tenant, or the workflow identity cannot read users | Check the UPN; grant Graph `User.Read.All` to the app |
| `GitHub Environment variable 'PIM_…' … is not defined` | A PIM key is missing in `RBAC_CONFIG` | Add the key |
| Value not allowed (`requestType` / `duration`) | Value outside the list in `pim.bicep` | Use a value from section 4 |
| `Skipped`: already eligible | User already eligible for that role | Nothing to do, or use `AdminExtend` / `AdminRenew` |
| `AuthorizationFailed` | The identity that submits the request lacks rights at subscription scope | Deploy the PIM identity and set `pimClientId` (section 3) |
| PIM identity sign-in fails (`AADSTS70021`) | The federated subject does not match | Compare it with the module output `federatedSubject`; set that parameter if the organization customizes the OIDC subject |
| Subscription not found in PIM | Subscription not onboarded to PIM | Onboard it (section 3) |
| PIM job skipped | The resource group entry failed, or `pim.request` is `no` | Fix the resource group error first |

---

## 9. What is not implemented

- **Role settings** (activation duration, MFA, approval, notifications) are **not** written by the workflow. Set them in Azure PIM.
- **Scope:** subscription only. Resource group and resource scope are not implemented.
- **Entra directory roles and PIM for Groups** are not covered. They need Microsoft Graph, not this Bicep module.
- **Approval / ticketing (Jira) integration** is not implemented. The per-role rules check that a ticket number is present, not that the ticket exists.

---

## 10. Manual test (optional, local)

Preview without creating anything, after `az login` to the right tenant and subscription:

```bash
az deployment sub what-if --location centralus \
  --template-file modules/access/pim/pim.bicep \
  --parameters principalId=<USER_OBJECT_ID> roleDefinitionGuid=acdd72a7-3385-48ef-bd42-f606fba81ae7 \
               requestType=AdminAssign duration=P90D justification="<reason>" requestPolicyValidated=true
```

Get the object ID with `az ad user show --id <upn> --query id -o tsv`. Never commit real object IDs, subscription IDs or secrets.

---

## Security reminders

- Test with a dedicated test user in a non-production subscription first.
- Grant the least powerful role that does the job. Reader is the proposed default.
- Keep `RBAC_CONFIG` changes reviewed: it decides which role every PIM request grants, and it holds the per-role rules. Anyone who can edit it can change both.
