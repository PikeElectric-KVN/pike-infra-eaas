# 🧭 Drift Detection as a Service — `driftDetection.bicep` + `drift-detect.yml`

**Drift detection** compares what runs in Azure with what the PIKE modules and the GitHub Environment variables describe. It uses `az deployment … what-if`, which changes nothing. It has two parts:

1. **The workflow** [drift-detect.yml](../../.github/workflows/drift-detect.yml).
   - It calls [deploy.yml](../../.github/workflows/deploy.yml) with `operation: drift`. That is the same plan, variables, checks and modules as a deployment, but every entry is only previewed.
   - It writes a drift report artifact.
   - Optionally, it opens, updates or closes one GitHub issue.
2. **This module** (optional, recommended): a **read-only identity** `id-drift-pike-<env>`. It holds Reader plus a custom *What-If Operator* role and signs in from GitHub Actions with OIDC, with no secret. Until it exists, drift checks sign in with the existing `AZURE_CLIENT_ID`.

There is **no automatic remediation**: Joel's reference has none, so none is added. A person decides, per resource, whether Azure or the code is right. See [Reference analysis](#reference-analysis).

| | |
|---|---|
| **Files** | [driftDetection.bicep](driftDetection.bicep) (deployed by the workflow) → [driftDetectionSubscriptionAccess.bicep](driftDetectionSubscriptionAccess.bicep) (subscription scope); [drift-detect.yml](../../.github/workflows/drift-detect.yml) |
| **Azure resources** | `Microsoft.ManagedIdentity/userAssignedIdentities@2024-11-30` (+ `federatedIdentityCredentials`); `Microsoft.Authorization/roleDefinitions@2022-04-01` (optional); `Microsoft.Authorization/roleAssignments@2022-04-01` |
| **Deployment scope** | Resource group `rg-<workload>-<env>` + subscription (role definition and assignments) |
| **`input.json` key** | `resourceTargets.driftDetection` (the identity only; the drift check itself is the workflow) |
| **Names** | `id-drift-pike-<env>`, federated credential `github-<env>`, custom role `PIKE What-If Operator (<subscription name>)` |
| **References** | Joel's Pike-Platform `.github/workflows/drift-detect.yml` (ADR-0010) and modules `iac-whatif-operator-role`, `iac-plan-main-identity`, `iac-plan-read-grants` |
| **Status** | Builds and lints clean; workflow plan, action loop, report and issue logic simulated offline; not run against Azure in this task |

## 1. Overview

| Part | Behaviour |
|---|---|
| Trigger | Manual (`workflow_dispatch`, always allowed) or weekly, Mondays 04:00 UTC, only when the repository variable `DRIFT_DETECT_ENABLED` = `true` |
| What is checked | The entries `deploy.yml` would deploy for the `input.json` of the default branch (selected targets + automatic prerequisites), in that GitHub Environment |
| How | What-If per entry, in plan order. Nothing is deployed, no images are imported, no roles are assigned and no access is requested (RBAC / PIM requests are switched off) |
| Identity | `DRIFT_DETECTION.clientId` set: the read-only drift identity, What-If with `--validation-level ProviderNoRbac`. Empty: the existing `AZURE_CLIENT_ID` |
| Result | Per resource: **InSync**, **Drift** (changed properties), **Missing**, **NotCompared**, **Unverifiable**, **Failed** or **Skipped**. Run summary + artifact `PIKE-Drift-Report-<run id>` (`drift-report-<run id>.csv`). The run fails when anything drifted, is missing or could not be checked |
| Issue (optional) | Input `open-issue` or repository variable `DRIFT_DETECT_OPEN_ISSUE` = `true`: issue **"PIKE drift detected"** opened or commented on when the check fails, closed when a later check is clean |

### Statuses

| Status | Meaning |
|---|---|
| InSync | What-If predicts no change |
| Drift | A declared resource would be modified, or a child created or deleted. The changed property paths are listed (`~` modify, `+` add, `-` remove) |
| Missing | The module's own resource does not exist. Entries that need it are reported as not checked |
| NotCompared | The resource exists, but the entry is created only when missing and never re-applied (for example `vnet-pike-<env>`, Logic App, Databricks), so its settings are not compared |
| Unverifiable | What-If could not predict part of the result (nested deployments with runtime values) |
| Failed | The What-If call failed (permissions, invalid variables, provider error) |
| Skipped | Not checked: a prerequisite was missing or failed, or the entry was not needed in this run |

## 2. Architecture diagram

```mermaid
flowchart LR
    subgraph GH["GitHub · repository"]
      SCHED["drift-detect.yml<br/>weekly (DRIFT_DETECT_ENABLED) · manual"]
      DEP["deploy.yml<br/>operation = drift"]
      ACT["deploy-bicep action<br/>mode = whatif"]
      REP["Drift report artifact<br/>drift-report-&lt;run&gt;.csv"]
      ISS["Issue 'PIKE drift detected'<br/>(optional)"]
    end
    subgraph AZ["Azure subscription"]
      subgraph RG["rg-&lt;workload&gt;-&lt;env&gt;"]
        ID["id-drift-pike-&lt;env&gt;<br/>federated credential github-&lt;env&gt;"]
        RES["Resources deployed by PIKE"]
      end
      ROLE["PIKE What-If Operator<br/>whatIf + validate only"]
    end
    SCHED --> DEP --> ACT
    ACT -->|"OIDC sign-in (no secret)"| ID
    ID -->|Reader| RES
    ID -->|assigned at subscription| ROLE
    ACT -->|What-If, changes nothing| RES
    ACT --> REP
    SCHED -.-> ISS
    class SCHED,DEP,ACT gh
    class ID,ROLE main
    class RES made
    class REP,ISS opt
    classDef gh fill:#ede9fe,stroke:#7c3aed,color:#2e1065
    classDef main fill:#dbeafe,stroke:#2563eb,color:#172554,stroke-width:2px
    classDef made fill:#dcfce7,stroke:#16a34a,color:#14532d
    classDef opt fill:#f3f4f6,stroke:#6b7280,color:#374151,stroke-dasharray:4 3
```

**Key:** 🟪 GitHub workflows · 🟦 this module (identity and role) · 🟩 resources being compared · ⬜ dashed = outputs (artifact always, issue optional).

## 3. Resource types

| Resource | API version | Created when |
|---|---|---|
| `Microsoft.ManagedIdentity/userAssignedIdentities` | 2024-11-30 | Always |
| `Microsoft.ManagedIdentity/userAssignedIdentities/federatedIdentityCredentials` | 2024-11-30 | Always (`github-<env>`) |
| `Microsoft.Authorization/roleDefinitions` (custom, subscription) | 2022-04-01 | `whatIfRoleDefinitionId` empty. One per subscription, shared by every environment in it |
| `Microsoft.Authorization/roleAssignments` | 2022-04-01 | What-If Operator at the subscription. Reader on the resource group (default) or the subscription (`readerScope` = `subscription`) |

## 4. Supported features

| Feature | Detail |
|---|---|
| Read-only by construction | The identity holds Reader + `Microsoft.Resources/deployments/whatIf/action` + `validate/action` only. It cannot create, change or delete anything |
| No secret | GitHub OIDC federated credential, limited to this repository and this GitHub Environment |
| Same truth as deployments | The plan, variable expansion, checks and templates are exactly those of `deploy.yml` |
| Noise filter | `DRIFT_DETECTION.ignoredChanges` hides known What-If noise per resource type and property path; a reason is required, and ignored paths are still logged |
| Reporting | Run summary, CSV artifact (subscription ID redacted), optional single GitHub issue that closes itself |
| Safe schedule | Off until `DRIFT_DETECT_ENABLED` = `true`; one check at a time (concurrency group, never cancelled) |

## 5. Parameters

### `input.json`

| Key | Value |
|---|---|
| `resourceTargets.driftDetection` | `"yes"` deploys the identity (once); `"no"` (default) skips it. The drift check itself needs no key |

### GitHub Environment variable `DRIFT_DETECTION` (one JSON object)

| Key | Required | Default (dev proposal) | Notes |
|---|---|---|---|
| `clientId` | Optional | `""` | Client ID (GUID, checked) of `id-drift-pike-<env>`, copied from the module output. Empty: drift checks use `AZURE_CLIENT_ID` |
| `readerScope` | Optional | `"resourceGroup"` | `subscription` when modules read resources in other resource groups, or for VM / PostgreSQL SKU checks |
| `whatIfRoleDefinitionId` | Optional | `""` | Existing What-If role (`/providers/Microsoft.Authorization/roleDefinitions/<guid>`, format checked). Empty: the role is created (needs Owner / User Access Administrator) |
| `federatedSubject` | Optional | `""` | Only when the organization customizes the GitHub OIDC subject claim. Default `repo:<owner>/<repo>:environment:<env>` |
| `ignoredChanges` | Optional | `[]` | `[{"resourceType":"Microsoft.Network/publicIPAddresses","path":"properties.ipTags","reason":"…"}]`; `path` uses dots, array items as numbers and `*` wildcards; `resourceType` optional; `reason` required. Invalid JSON fails the check |

Shared: `RESOURCE_TAGS` (required). The workflow passes `environmentName`, `workload` and `location` from `input.json`, and `githubRepository` from the run context.

### Repository variables (Settings → Secrets and variables → Actions → **Variables**, repository level)

| Variable | Value | Effect |
|---|---|---|
| `DRIFT_DETECT_ENABLED` | `true` / unset | Turns the weekly schedule on |
| `DRIFT_DETECT_OPEN_ISSUE` | `true` / unset | Opens / updates / closes the drift issue on scheduled runs |

### To Add Now (GitHub Environment `dev`)

| S.No | GitHub Variable | Value |
|---|---|---|
| 1 | `AZURE_CONTEXT` | already in *To Add Now* (row 2) |
| 2 | `DRIFT_DETECTION` | row 44 of [Dev_Environment_Variables.md](../../docs/Dev_Environment_Variables.md). It is also read by every drift check |

No new secrets. The drift identity has no secret, and the fallback uses the existing `AZURE_CLIENT_ID`, `AZURE_TENANT_ID` and `AZURE_SUBSCRIPTION_ID`.

## 6. Outputs

| Output | Description |
|---|---|
| `deployedResourceId` / `deployedResourceName` | The identity |
| `clientId` | **Copy into `DRIFT_DETECTION.clientId`** |
| `principalId` | Principal ID of the identity |
| `federatedSubject` | Subject GitHub must present |
| `whatIfRoleDefinitionId` | Role definition assigned (created or passed in) |

Workflow outputs of `deploy.yml` (`operation: drift`): `drift-keys` (plan keys with Drift or Missing) and `failed-keys`.

## 7. Dependencies

| Dependency | Type | Detail |
|---|---|---|
| Resource group | Required, added automatically | `rg-<workload>-<env>` |
| GitHub Environment | Required | The jobs run in the environment named by `input.json`. That name is part of the federated subject |
| Resources to compare | Data | Only resources described by the plan of the default branch's `input.json` |

Nothing depends on the drift identity. A failed `driftDetection` entry blocks nothing.

## 8. Networking requirements

None in Azure. The runner (`[self-hosted, X64, Windows]`) needs outbound HTTPS to Entra ID, Azure Resource Manager and GitHub, as for deployments.

## 9. Security considerations

- **Least privilege:** the drift identity cannot change Azure. The deployment identity (`AZURE_CLIENT_ID`) is used only until the drift identity exists, and drift mode never deploys with it either.
- **No secret:**
  - The federated credential trusts only `repo:<owner>/<repo>:environment:<env>`, so jobs of other repositories, branches without that environment, or other environments cannot sign in.
  - Protect the GitHub Environment (required reviewers or branch rules) as for deployments.
- **Logs:**
  - The subscription ID is redacted in the report.
  - Secure parameters are passed as secrets and never printed.
  - What-If shows property values, so keep secrets out of plain variables (already enforced by the checks).
- **Issue content:** the issue lists plan keys and the run link only, not property values.
- **No remediation:** a drift check can never overwrite a manual emergency change. A person decides.

## 10. Managed identity requirements

| Identity | Created by | Grants |
|---|---|---|
| `id-drift-pike-<env>` (user-assigned, federated to GitHub) | This module | **Reader** on `rg-<workload>-<env>` (or the subscription) + **PIKE What-If Operator** at the subscription. The What-If of the resource group entry runs at subscription scope; the other entries inherit the role |

## 11. Azure permissions

| Who | Scope | Permission |
|---|---|---|
| Workflow identity (deploying this module) | `rg-<workload>-<env>` | Create the identity and its federated credential; role-assignment write (Reader) |
| Workflow identity | Subscription | `roleAssignments/write` (What-If Operator, optional Reader). `roleDefinitions/write` to create the custom role, which in practice means **Owner** or **User Access Administrator**. Avoid that by passing `whatIfRoleDefinitionId`: an admin creates the role once |
| Drift identity | Resource group / subscription | Reader + What-If Operator (granted above) |
| `drift-detect.yml` | GitHub | `id-token: write` (OIDC), `contents: read`; the report job `issues: write` |

## 12. Deployment sequence

**One-time setup:**
1. Optional: an admin creates the What-If role and gives you its ID for `DRIFT_DETECTION.whatIfRoleDefinitionId`. Otherwise the workflow identity needs Owner / User Access Administrator once.
2. Set `resourceTargets.driftDetection` = `"yes"` and run **deploy.yml**. Plan order: `resourceGroup` → … → `monitorAlerts` → **`driftDetection`** (last).
3. Copy the `clientId` output (run log or deployment outputs) into **`DRIFT_DETECTION.clientId`** in the GitHub Environment.
4. Set `driftDetection` back to `"no"` (re-running it is harmless).
5. Run **PIKE Drift Detection** manually (Actions → *PIKE Drift Detection* → *Run workflow*) and review the report. Add `ignoredChanges` entries, with reasons, for known noise.
6. Set the repository variable `DRIFT_DETECT_ENABLED` = `true`, and `DRIFT_DETECT_OPEN_ISSUE` = `true` if wanted.

**Each check:** plan (drift mode, RBAC / PIM off) → sign in (drift identity or `AZURE_CLIENT_ID`) → What-If per entry in plan order → drift report CSV → issue job (optional).

**Inside the module:**
1. The identity
2. The federated credential
3. Reader (resource group)
4. Subscription module: the role, if it is created, then its assignment, then Reader at the subscription when `readerScope` = `subscription`

## 13. Example configuration

`input.json` (one-time identity deployment):

```json
"resourceTargets": { "driftDetection": "yes" }
```

`DRIFT_DETECTION` for dev before the identity exists:

```json
{"clientId":"","readerScope":"resourceGroup","whatIfRoleDefinitionId":"","federatedSubject":"","ignoredChanges":[]}
```

After the first deployment, with an ignored change:

```json
{"clientId":"<client-id-output>","readerScope":"subscription","whatIfRoleDefinitionId":"","federatedSubject":"","ignoredChanges":[{"resourceType":"Microsoft.Web/sites","path":"properties.siteConfig.*","reason":"Platform-managed defaults reported by What-If"}]}
```

Manual check with an issue: **Actions → PIKE Drift Detection → Run workflow → Open or update a GitHub issue when drift is found = ✔**.

## 14. Limitations

- **Coverage:**
  - Only the resources in the plan of the default branch's `input.json` (one GitHub Environment per check) are compared.
  - Resources created outside PIKE are not reported, because What-If ignores them in incremental mode.
  - RBAC / PIM access requests are not checked.
- **What-If noise:** values Azure fills in or normalizes ("auto" SKUs, defaults, casing) can show as drift. Add them to `ignoredChanges` with a reason after review.
- **NotCompared:** entries created only when missing (`vnet-pike-<env>`, Logic App, Databricks) are checked for existence only.
- **Unverifiable:** nested deployments whose names or values are known only at run time cannot be fully predicted.
- **Secrets:** What-If cannot compare secret values (passwords, webhook URLs).
- **Custom OIDC subject claims:** set `federatedSubject` when the organization changes the subject template.
- **Role creation** needs Owner or User Access Administrator once (or an existing role ID).
- **Schedule:** weekly for every environment, because the default branch's `input.json` decides the environment. Joel's nightly-prod / weekly-nonprod split needs one input per environment (future work).
- **No automatic remediation** (by design).
- **Not run against Azure** in this task.

## 15. Troubleshooting

| Symptom | Cause and fix |
|---|---|
| `AADSTS70021` / no matching federated identity record | The subject differs: the job did not run in GitHub Environment `<env>`, the repository was renamed, or the organization uses a custom subject claim. Check the `federatedSubject` output and set `DRIFT_DETECTION.federatedSubject` |
| `AuthorizationFailed` for `deployments/whatIf/action` | The What-If Operator assignment is missing at the subscription. Re-deploy `driftDetection`, or check `whatIfRoleDefinitionId` |
| `AuthorizationFailed` reading another resource group | Set `readerScope` = `subscription` and re-deploy `driftDetection` |
| Role creation fails (`roleDefinitions/write`) | The workflow identity is not Owner / User Access Administrator. Ask an admin to create the role and set `whatIfRoleDefinitionId` |
| "DRIFT_DETECTION.ignoredChanges is invalid" | Not a JSON array, or an item without `path` / `reason` |
| Same property drifts on every run although nobody changed it | What-If noise. Add an `ignoredChanges` entry with a reason |
| Scheduled run never starts | `DRIFT_DETECT_ENABLED` is not `true`, or the workflow file is not on the default branch |
| Issue not created | Neither `open-issue` (manual) nor `DRIFT_DETECT_OPEN_ISSUE` = `true` (schedule) is set |
| Everything **Skipped** after a **Missing** entry | Expected: entries that need a missing prerequisite cannot be compared |

## Reference analysis

| Field | Value |
|---|---|
| **Repository** | `PikeElectric-KVN/Pike-Platform` (Joel; read-only clone, commit `92a8508`) |
| **Original paths** | `.github/workflows/drift-detect.yml`; `modules/iac-whatif-operator-role`, `modules/iac-plan-main-identity`, `modules/iac-plan-read-grants` |
| **Final paths** | `.github/workflows/drift-detect.yml` (new), drift mode in `.github/workflows/deploy.yml` and `.github/actions/deploy-bicep/action.yml`, `modules/drift-detection/driftDetection.bicep`, `modules/drift-detection/driftDetectionSubscriptionAccess.bicep` |

| Aspect | Joel | Final |
|---|---|---|
| Engine | `az deployment … what-if` per stack | What-If per plan entry, through the existing `deploy.yml` / `deploy-bicep` action (no second deployment mechanism) |
| Identity | `id-iac-plan-main`: Reader + "Pike IaC What-If Operator", OIDC, `AZURE_PLAN_CLIENT_ID` | `id-drift-pike-<env>`: Reader + "PIKE What-If Operator", OIDC, `DRIFT_DETECTION.clientId`; falls back to `AZURE_CLIENT_ID`; can reuse Joel's role by ID |
| Validation level | `ProviderNoRbac` | Same, with the drift identity |
| Schedule | Nightly prod, weekly nonprod; `DRIFT_DETECT_ENABLED` gate | Weekly, Mondays 04:00 UTC; same gate; manual runs |
| Result | Issue labelled `drift`, closed on a clean run | Run summary + CSV artifact; optional single issue, closed on a clean run (no label) |
| Noise handling | — | `ignoredChanges` with mandatory reasons |
| Remediation | None | None |
