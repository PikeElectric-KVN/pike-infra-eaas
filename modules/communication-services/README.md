# ✉️ Azure Communication Services module — `communicationServices.bicep`

Creates an **Azure Communication Services** resource with Entra ID-only access (local auth off), optional **sender grants**, an optional **managed identity** and optional **diagnostics**. **Email Communication Services is optional and off by default.** It is created only when `COMMUNICATION_SERVICES.deployEmailService` is `true`, with the Azure-managed domain and/or a custom domain.

| | |
|---|---|
| **File** | [communicationServices.bicep](communicationServices.bicep) |
| **Azure resources** | `Microsoft.Communication/communicationServices@2026-03-18`; `Microsoft.Communication/emailServices@2026-03-18` + `emailServices/domains` (optional); `Microsoft.Authorization/roleAssignments` (optional); `Microsoft.Insights/diagnosticSettings` (optional) |
| **Deployment scope** | Resource group `rg-<workload>-<env>`; resource location `global` (data at rest in `dataLocation`) |
| **`input.json` key** | `resourceTargets.communicationServices` |
| **Names** | `acs-pike-<purpose>-<env>-<suffix>`, `ecs-pike-<purpose>-<env>-<suffix>` (6-character deterministic suffix), domain `AzureManagedDomain` (fixed by Azure) / `<customDomainName>` |
| **Reference** | Joel's Pike-Platform repository, `modules/communication-services/main.bicep` |

## 1. Overview

Communication Services is the single endpoint applications use to send email, SMS and chat, and to make calls. This module provisions the resource and, optionally, the email side:

| `deployEmailService` | `azureManagedDomain` | `customDomainName` / `linkCustomDomain` | Result |
|---|---|---|---|
| `false` (default) | — | — | Communication Services only; no email resources |
| `true` | `true` (default) | — | + Email service + `AzureManagedDomain` (`DoNotReply@<guid>.azurecomm.net`), linked |
| `true` | any | `notify.example.com` / `false` | + custom domain created **unverified**, not linked |
| `true` | any | `notify.example.com` / `true` | + custom domain linked (after DNS verification) |

## 2. Architecture

```mermaid
flowchart LR
    RG["Resource group<br/>rg-&lt;workload&gt;-&lt;env&gt;"]
    RG --> ACS["communicationServices.bicep<br/>acs-pike-&lt;purpose&gt;-&lt;env&gt;-&lt;suffix&gt;"]
    subgraph C["Created"]
      CS["Communication Services<br/>(global, Entra ID only)"]
    end
    ACS --> CS
    ACS -.-> ECS["Email Communication Service<br/>ecs-pike-… (deployEmailService)"]
    ECS -.-> AMD["AzureManagedDomain<br/>(linked)"]
    ECS -.-> CD["Custom domain<br/>(linked after DNS verification)"]
    ACS -.-> G["Communication and Email Service Owner<br/>(COMMUNICATION_SERVICES.grants)"]
    ACS -.-> DIAG["Diagnostic setting<br/>diag-&lt;name&gt;"]
    class RG pre
    class ACS main
    class CS made
    class ECS,AMD,CD,G,DIAG opt
    classDef pre fill:#fef3c7,stroke:#d97706,color:#78350f
    classDef main fill:#dbeafe,stroke:#2563eb,color:#172554,stroke-width:2px
    classDef made fill:#dcfce7,stroke:#16a34a,color:#14532d
    classDef opt fill:#f3f4f6,stroke:#6b7280,color:#374151,stroke-dasharray:4 3
    classDef ext fill:#ede9fe,stroke:#7c3aed,color:#3b0764
```

**Key:** 🟨 prerequisite the workflow adds to the plan automatically (created only if it does not exist yet) · 🟦 this module · 🟩 created by this module · ⬜ dashed = optional, only when its variable is set · 🟪 must already exist (not deployed here). Solid arrow = must exist first; dashed arrow = optional, or ordering only (runs after it when both are in the plan).

## 3. Features

| Feature | Detail |
|---|---|
| Entra ID only | `disableLocalAuth: true` by default: no connection strings or access keys; senders authenticate with their managed identity |
| Data residency | `dataLocation` (for example `United States`); the email service uses the same value, because domains link only within one geography |
| Optional email | Email service, Azure-managed domain, custom domain, link control, engagement tracking (off by default) |
| Sender grants | Communication and Email Service Owner (`09976791-48a7-449e-bb21-39d1a415f350`) on this resource only |
| Managed identity | `None` (default), `SystemAssigned`, `UserAssigned` or both |
| Public network access | Not set by default; `Enabled` / `Disabled` / `SecuredByPerimeter` when needed |
| Diagnostics | All logs (for example email send and delivery logs) and metrics to Log Analytics |
| Native resources | No public AVM registry modules: the self-hosted runner builds templates without registry access |

## 4. Resource types

| Resource | API version | Created when |
|---|---|---|
| `Microsoft.Communication/communicationServices` | 2026-03-18 | Always |
| `Microsoft.Communication/emailServices` | 2026-03-18 | `deployEmailService` = `true` |
| `Microsoft.Communication/emailServices/domains` (`AzureManagedDomain`, `AzureManaged`) | 2026-03-18 | Email on and `azureManagedDomain` = `true` |
| `Microsoft.Communication/emailServices/domains` (`<customDomainName>`, `CustomerManaged`) | 2026-03-18 | Email on and `customDomainName` set |
| `Microsoft.Authorization/roleAssignments` | 2022-04-01 | One per `grants` entry |
| `Microsoft.Insights/diagnosticSettings` | 2021-05-01-preview | `LOG_ANALYTICS_WORKSPACE_ID` set |

Sender usernames (`emailServices/domains/senderUsernames`), phone numbers and DNS records are **not** created.

## 5. Input parameters

### `input.json`

| Key | Value |
|---|---|
| `resourceTargets.communicationServices` | `"yes"` deploys the resource; `"no"` (default) skips it |

### GitHub Environment variable `COMMUNICATION_SERVICES` (one JSON object)

| Key | Required | Example `dev` | Notes |
|---|---|---|---|
| `dataLocation` | Yes | `"United States"` | Not an Azure region. Fixed at creation. Other values include `Europe`, `UK`, `Australia`, `Canada`, `Japan` |
| `disableLocalAuth` | Optional | `true` | `false` re-enables access keys (not recommended) |
| `identityType` | Optional | `"None"` | `None` / `SystemAssigned` / `UserAssigned` / `SystemAssigned,UserAssigned` |
| `userAssignedIdentityIds` | With `UserAssigned` | `[]` | Identity resource IDs |
| `publicNetworkAccess` | Optional | `""` | Empty: not set (Azure default). `Enabled` / `Disabled` / `SecuredByPerimeter` |
| `grants` | Optional | `[]` | `[{"principalId":"<sender managed identity object id>"}]` → Communication and Email Service Owner |
| `deployEmailService` | Optional | `false` | `true` creates the email service and its domains |
| `azureManagedDomain` | Optional | `true` | With email: add and link `AzureManagedDomain` |
| `customDomainName` | Optional | `""` | With email: for example `notify.example.com` |
| `linkCustomDomain` | Optional | `false` | `true` only **after** the custom domain is verified |
| `userEngagementTracking` | Optional | `"Disabled"` | `Enabled` turns on open and click tracking |

`LOG_ANALYTICS_WORKSPACE_ID` (optional, shared) turns on diagnostics. `RESOURCE_TAGS` (required, shared) supplies the tags. There is no `location`: the resource is global.

### To Add Now (GitHub Environment `dev`)

Every GitHub variable this module needs, with the `dev` value to enter (single-line JSON):

| S.No | GitHub Variable | Value |
|---|---|---|
| 1 | `AZURE_CONTEXT` | `{"tags":{"owner":"<owner>","cost-center":"<cost-center>","data-class":"<data-class>","ManagedBy":"Bicep"}}` |
| 2 | `LOG_ANALYTICS` | `{"dailyQuotaGb":1,"retentionDays":30,"sku":"PerGB2018","disableLocalAuth":true,"publicNetworkAccessIngestion":"Enabled","publicNetworkAccessQuery":"Enabled","capacityReservationGb":0,"workspaceId":""}` |
| 3 | `COMMUNICATION_SERVICES` | `{"dataLocation":"United States","disableLocalAuth":true,"identityType":"None","userAssignedIdentityIds":[],"publicNetworkAccess":"","grants":[],"deployEmailService":false,"azureManagedDomain":true,"customDomainName":"","linkCustomDomain":false,"userEngagementTracking":"Disabled"}` |

- `AZURE_CONTEXT` → `tags` gives `RESOURCE_TAGS` (required). `LOG_ANALYTICS` → `workspaceId` gives `LOG_ANALYTICS_WORKSPACE_ID` (`""` = no diagnostics). Both are shared and already in [Dev_Environment_Variables.md](../../docs/Dev_Environment_Variables.md) → *To Add Now* (rows 2 and 20).
- `COMMUNICATION_SERVICES` is new (row 38). Set `deployEmailService` to `true` to add Email Communication Services.
- No new secrets: local auth is off.

### Module parameters

| Parameter | Type | Default | Source |
|---|---|---|---|
| `environmentName`, `workload`, `purpose` | string | — | `input.json` |
| `dataLocation` | string | — | `COMMUNICATION_SERVICES.dataLocation` |
| `disableLocalAuth` / `deployEmailService` / `azureManagedDomain` / `linkCustomDomain` | bool | `true` / `false` / `true` / `false` | `COMMUNICATION_SERVICES.*` |
| `identityType` | string | `None` | `COMMUNICATION_SERVICES.identityType` |
| `userAssignedIdentityIds` | string[] | `[]` | `COMMUNICATION_SERVICES.userAssignedIdentityIds` |
| `publicNetworkAccess`, `customDomainName` | string | `''` | `COMMUNICATION_SERVICES.*` |
| `userEngagementTracking` | string | `Disabled` | `COMMUNICATION_SERVICES.userEngagementTracking` |
| `grants` | `{principalId, principalType?}[]` | `[]` | `COMMUNICATION_SERVICES.grants` |
| `diagnosticWorkspaceId` | string | `''` | `LOG_ANALYTICS_WORKSPACE_ID` |
| `tags` | object | — | `RESOURCE_TAGS` |

## 6. Outputs

| Output | Description |
|---|---|
| `deployedResourceId` / `deployedResourceName` | The Communication Services resource |
| `resourceGuid` | Seed of the name suffix |
| `endpoint` | `https://<name>.<geo>.communication.azure.com` for the SDKs (with Entra ID credentials) |
| `principalId` | System-assigned identity object ID (empty when there is none) |
| `emailServiceName` | Email service name (empty without email) |
| `azureManagedSenderDomain` | `<guid>.azurecomm.net`; send from `DoNotReply@` it (empty without the managed domain) |
| `linkedDomainIds` | Email domains linked in this run |

## 7. Dependencies

| Dependency | Type | Detail |
|---|---|---|
| Resource group | Required, added automatically | `rg-<workload>-<env>` |
| Resource provider | Required | `Microsoft.Communication` registered in the subscription |
| Sender identities | Optional, must exist | Object IDs in `grants` (for example a Container App or Function identity) |
| DNS zone for a custom domain | Optional, outside this module | The domain owner adds the verification, SPF, DKIM and DKIM2 records |
| Log Analytics workspace | Optional | `LOG_ANALYTICS_WORKSPACE_ID` |
| Permissions | With `grants` | The deployment identity needs `Microsoft.Authorization/roleAssignments/write` on the resource group |

## 8. Deployment sequence

Plan order: `resourceGroup` *(auto)* → … → **`communicationServices`**, after the messaging and data entries and the Logic App.

Inside the module:
1. Email service
2. Domains
3. Communication Services, with the linked domains
4. Role grants
5. Diagnostic setting

**Custom domain, three steps:**
1. Run with `customDomainName` set and `linkCustomDomain` = `false`. The domain is created unverified, and the plan prints a notice.
2. Add the DNS records shown in the portal (or `az communication email domain show`) and start the verification.
3. Set `linkCustomDomain` = `true` and run again.

## 9. Example input

`input.json`:

```json
"resourceTargets": { "communicationServices": "yes" }
```

`COMMUNICATION_SERVICES` (dev, no email):

```json
{"dataLocation":"United States","disableLocalAuth":true,"identityType":"None","userAssignedIdentityIds":[],"publicNetworkAccess":"","grants":[],"deployEmailService":false,"azureManagedDomain":true,"customDomainName":"","linkCustomDomain":false,"userEngagementTracking":"Disabled"}
```

With email through the Azure-managed domain and one sender:

```json
{"dataLocation":"United States","grants":[{"principalId":"<sender managed identity object id>"}],"deployEmailService":true,"azureManagedDomain":true}
```

## 10. Security

- **No keys:** local auth is off, so applications authenticate with Entra ID tokens from their managed identity (`DefaultAzureCredential` with the `endpoint` output).
- **Sender roles:**
  - Only the identities in `grants` get *Communication and Email Service Owner*, on this resource only.
  - The role also carries ListKeys, which has no effect while local auth is off.
- **Engagement tracking:** open and click tracking is off, so recipient behaviour is not collected unless requested.
- **Email domains:**
  - A custom domain gets SPF and DKIM through the DNS records Azure lists.
  - Add a DMARC record in the domain's DNS zone.
- **Logs:** email send, delivery and operational logs go to Log Analytics when diagnostics are on.

## 11. Networking

- Communication Services is a global service. Senders reach `*.communication.azure.com` over HTTPS 443.
- This module creates **no private endpoint**.
- `publicNetworkAccess` can be set to `Disabled` or `SecuredByPerimeter` (network security perimeter) where the client architecture supports it. Leave it empty to keep the Azure default.
- Outbound firewalls of sending workloads must allow `*.communication.azure.com`.

## 12. Limitations

- **Linked domains are rewritten on every run:**
  - Turning `deployEmailService` off, or `linkCustomDomain` back to `false`, on a later run **unlinks** domains that were linked before.
  - The email resources themselves are not deleted (incremental deployment).
- **Custom domain verification is manual** (DNS records plus the verification start); the module only creates the domain and links it when told.
- **Sending limits:** the Azure-managed domain has low limits meant for testing. Use a verified custom domain for production volumes, and request higher limits from Microsoft.
- **Fixed at creation:**
  - `dataLocation` cannot be changed after creation.
  - Domains link only when their email service has the same data location (this module always uses the same value).
- **Not provisioned:** phone numbers, SMS, Teams interoperability, Event Grid subscriptions for delivery reports, and sender usernames.

## 13. Troubleshooting

| Symptom | Cause and fix |
|---|---|
| Plan fails: "linkCustomDomain needs … customDomainName" | Set the domain name, or turn linking off |
| Plan fails: customDomainName "must be a DNS domain" | Use a fully qualified domain such as `notify.example.com` |
| Deployment rejects the linked domain (domain not verified) | The custom domain is not verified yet. Set `linkCustomDomain` to `false`, finish DNS verification, then set it to `true` |
| Domain cannot be linked: data location mismatch | The email service and Communication Services must share `dataLocation`. Recreate the email service with the matching value |
| `401` / `403` from the SDK | The caller's identity is not in `grants`, or it uses a connection string while local auth is off |
| `MissingSubscriptionRegistration` for `Microsoft.Communication` | Register the provider in the subscription |
| Emails throttled (`429`) | Azure-managed domain limits. Move to a verified custom domain |

## Reference analysis

| Field | Detail |
|---|---|
| **Source Repository** | Joel — `PikeElectric-KVN/Pike-Platform` (read-only clone, commit `92a8508`) |
| **Original Module Path** | `modules/communication-services/main.bicep` (+ `main.tests.bicepparam`, `communication-services.tests.ps1`); live adoption in `workloads/it-support/prod/rg-cim-comm-services/main.bicep` |
| **Source Architecture** | AVM `br/public:avm/res/communication/email-service:0.4.5` and `communication-service:0.6.0`. Names `ecs-`/`acs-<workload>-<env>-<region>-<instance>`. Location `global`, `dataLocation` restricted to `United States`, `disableLocalAuth: true`. The email service is always created with `AzureManagedDomain` linked. `senderPrincipalIds` get Communication and Email Service Owner. Diagnostics to Log Analytics. Mandatory tags |
| **Dependencies** | Public Bicep registry (AVM), Log Analytics, sender identities |
| **Parameters** | workload name, environment, region code, instance, data location, sender principal IDs, workspace ID, tags |
| **Outputs** | Resource IDs / names, managed sender domain |
| **Improvements** | **Email is optional and off by default.** Native resources (no registry dependency on the self-hosted runner). `dataLocation` is a variable. Optional custom domain with a verify-then-link flow. Optional managed identity and public network access. Grants with principal type. Pike naming (global, deterministic suffix), tags, outputs and workflow checks |
| **Final Target Path** | `modules/communication-services/communicationServices.bicep` |
