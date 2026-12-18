# 🧾 Subscription module — create and configure an Azure subscription

Creates a **new Azure subscription** and gives it its management group, tags and first role assignments.

| | |
|---|---|
| **Workflow** | [subscription.yml](../../.github/workflows/subscription.yml) — *PIKE Azure Subscription Creation* (manual run) |
| **`input.json` key** | `subscriptionRequest` → `{ "request": "yes", "ownerEmail": "<user email>" }` |
| **Name** | `sub-pike-<workload>-<env>` (also the alias name) |
| **Status** | Built, linted and tested with a mocked Azure CLI. **Not yet deployed to Azure.** |

> ⚠️ A subscription cannot be deleted at once, only cancelled, and it is billed to the invoice section you configure. Put required reviewers on the GitHub Environment before the first run.

---

## Files

| File | Stage | Deployment scope | Creates |
|---|---|---|---|
| [subscription.bicep](subscription.bicep) | 1 | Management group (the alias itself is a tenant resource) | `Microsoft.Subscription/aliases@2021-10-01` |
| [subscriptionConfig.bicep](subscriptionConfig.bicep) | 2 | The new subscription | Management group association, tags, role assignments through [RBAC_subscription.bicep](../access/rbac/RBAC_subscription.bicep) |

There are two stages because Azure needs two scopes, and because a new subscription can take many minutes before it accepts a deployment.

```mermaid
flowchart TD
    IN[/"input.json<br/>subscriptionRequest = yes"/] --> CHK["Check settings, resolve the owner,<br/>look for the alias"]
    CHK -- "invalid, or name in use" --> F["Failed<br/>nothing created"]
    CHK -- "alias exists" --> W
    CHK -- "new" --> S1["Stage 1: subscription.bicep<br/>management group scope"]
    S1 --> W["Wait until the subscription is usable<br/>(at most 30 minutes)"]
    W --> L["OIDC login to the new subscription"]
    L --> S2["Stage 2: subscriptionConfig.bicep"]
    S2 --> MG["Management group"]
    S2 --> T["Tags"]
    MG --> R["Owner and other roles"]

    classDef io fill:#ccfbf1,stroke:#0f766e,color:#134e4a
    classDef step fill:#dbeafe,stroke:#2563eb,color:#172554
    classDef bad fill:#ffe4e6,stroke:#e11d48,color:#881337
    class IN io
    class CHK,S1,W,L,S2,MG,T,R step
    class F bad
```

---

## Access GitHub needs

The workflow signs in with `AZURE_CLIENT_ID`, or with a separate identity when `SUBSCRIPTION.clientId` is set. A separate identity is recommended, so the normal deployment identity never holds billing rights. Whichever one is used needs **all** of this:

| Access | Where | Why | Who can give it |
|---|---|---|---|
| Federated credential for this repository and GitHub Environment | The identity | OIDC sign-in, no client secret | Owner of the identity |
| **Azure subscription creator** (a billing role, not in Azure IAM) | MCA **invoice section** | Create the subscription | Owner of the invoice section, billing profile or billing account |
| **Tag Contributor** (includes `Microsoft.Resources/deployments/*`) | Target management group | Run the stage 1 deployment there | Management group Owner |
| **Management Group Contributor** | Target management group, and the group new subscriptions start in unless that is the root | Place the subscription | Management group Owner |
| **Owner** on the new subscription | The new subscription | Stage 2: deployment, tags and giving roles to others | Azure normally gives it to the creator. **Confirm this in the first test** |
| Microsoft Graph **application** permission `User.Read.All`, with admin consent | The identity | Find the user behind `ownerEmail` | Privileged Role Administrator |

The **owner** and the people in `roleAssignments` need nothing beforehand. They receive their role in stage 2.

### How to give it

**Billing role:** Cost Management + Billing → the billing account → the invoice section → **Access control (IAM)** → **Add** → *Azure subscription creator* → select the identity.

**Management group roles:**

```bash
OBJECT_ID=$(az ad sp show --id <client ID> --query id -o tsv)
for ROLE in "Management Group Contributor" "Tag Contributor"; do
  az role assignment create --role "$ROLE" \
    --assignee-object-id "$OBJECT_ID" --assignee-principal-type ServicePrincipal \
    --scope /providers/Microsoft.Management/managementGroups/<management group ID>
done
```

**Graph permission** (app registration): Entra ID → App registrations → the app → **API permissions** → **Microsoft Graph** → **Application permissions** → `User.Read.All` → **Grant admin consent**.

If the creator does **not** become Owner, stage 2 fails with `AuthorizationFailed`. Someone with rights on the new subscription then gives the identity Owner there, and the workflow is run again: it continues with stage 2.

---

## Inputs

**`input.json`** (`environment`, `target.workload` and `target.location` are used as well):

```json
"subscriptionRequest": {
  "request": "yes",
  "ownerEmail": "user@example.com"
}
```

**GitHub Environment variable `SUBSCRIPTION`** (one line):

```json
{"managementGroupId":"<management group ID>","workloadType":"DevTest","ownerRoleDefinitionId":"<role GUID>","displayName":"","roleAssignments":[],"clientId":""}
```

| Key | Required | Notes |
|---|---|---|
| `managementGroupId` | Yes | The ID (name), not the display name. Also the scope of the stage 1 deployment |
| `workloadType` | Yes | `DevTest` or `Production` |
| `ownerRoleDefinitionId` | Yes | Role GUID for `ownerEmail`. Find it under IAM → Roles → role → JSON |
| `displayName` | No | Overrides `sub-pike-<workload>-<env>`. The alias name does not change |
| `roleAssignments` | No | `[{"principalId":"<object ID>","principalType":"Group","roleDefinitionGuid":"<GUID>"}]` |
| `clientId` | No | Client ID of a separate identity. Empty = `AZURE_CLIENT_ID` |

Tags come from `AZURE_CONTEXT.tags`; `env` and `workload` are added.

**GitHub Environment secrets:** `AZURE_TENANT_ID`, `AZURE_CLIENT_ID` and `AZURE_BILLING_SCOPE`. Billing IDs belong only in the secret:

```text
/providers/Microsoft.Billing/billingAccounts/<account>/billingProfiles/<profile>/invoiceSections/<section>
```

---

## Run it

1. Set the variable and the secret in the GitHub Environment.
2. In `input.json`, set `target.workload`, `subscriptionRequest.request` = `yes` and `ownerEmail`.
3. Actions → **PIKE Azure Subscription Creation** → Run workflow.
4. Read the run summary. Set `request` back to `no`.

**Re-running is safe.** The alias is found, stage 1 is skipped and stage 2 is applied again. Changing `workload` or `environment` gives a new alias, and so a **second subscription**.

| Output | Template | Value |
|---|---|---|
| `subscriptionId` | stage 1 | ID of the new subscription |
| `managementGroupId`, `ownerRoleAssignmentId` | stage 2 | What was applied |
| `deployedResourceId` / `deployedResourceName` | both | Standard outputs of this repository |

The workflow never prints the subscription ID. Find it in the portal, or in the deployment outputs. To deploy resources into the new subscription, set its ID as `AZURE_SUBSCRIPTION_ID` in a GitHub Environment.

---

## Compared with Joel's `Pike-Platform`

| Topic | Joel | Here | Why |
|---|---|---|---|
| Creation API | `Microsoft.Subscription/aliases` | Same | |
| Deployment scope | Tenant | Management group | Tenant deployments need rights at `/`. Microsoft documents the management group pattern |
| Billing scope | Repository variable, and written in a demo script | Secret | Billing IDs stay out of source control and logs |
| Management group | Fixed names chosen by subscription type | `SUBSCRIPTION.managementGroupId` | No organization-specific values in code |
| Roles | Fixed Owner / Contributor for a group | Role GUID and list from variables | |
| Delay after creation | Polls up to 30 minutes | Same, and a re-run continues | His measurements: 13 to more than 29 minutes |
| Existing name | Checked in the demo script only | Checked before every creation | Azure accepts duplicate names |
| Policy, budget, expiry tag | Included | Not included | They depend on his policy definitions and action groups |

---

## Troubleshooting

| Error | Cause | Fix |
|---|---|---|
| Settings are invalid | A `SUBSCRIPTION` key or `AZURE_BILLING_SCOPE` is missing or malformed | The message lists every problem |
| Not authorized on the billing scope | No billing role on the invoice section | Grant *Azure subscription creator* there |
| `AuthorizationFailed` in stage 1 | No deployment rights at the management group | See [Access GitHub needs](#access-github-needs) |
| The alias could not be checked | The identity cannot read the alias, for example because another identity created it | Use the identity that created it |
| A subscription with that name already exists | It was created outside this workflow | Change `target.workload` or `displayName` |
| Created but not usable yet | Azure delay | Run the workflow again later |
| `AuthorizationFailed` in stage 2 | No write access to the old or new management group, or no rights on the new subscription | See [Access GitHub needs](#access-github-needs) |

## Limitations

- The owner must be an Entra **user**. Add groups and service principals through `roleAssignments`.
- The creating identity keeps the role Azure gives it on the new subscription. Remove it by hand if it is not needed.
- Roles removed from the variable are not removed in Azure. Cancelling or renaming a subscription is not automated.
- A subscription created without this alias cannot be adopted.
- No drift detection: it covers `deploy.yml` resources only.
