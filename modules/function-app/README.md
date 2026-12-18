# ⚡ Azure Function App module — `functionApp.bicep`

Creates a **Function App on Flex Consumption** `func-pike-<purpose>-<env>-<suffix>`. It is adapted from Srinadh's eaas reference; see [Reference analysis](#reference-analysis). The module creates:
- the app's own Flex Consumption (FC1) plan;
- a user-assigned runtime identity;
- host storage that accepts Entra ID only (no keys);
- optionally, outbound VNet integration and Application Insights with Entra ID authentication.

The app starts empty: the application pipeline deploys the code.

| | |
|---|---|
| **Files** | [functionApp.bicep](functionApp.bicep) (deployed by the workflow) → [functionAppInsightsAccess.bicep](functionAppInsightsAccess.bicep) (in the Application Insights resource group) |
| **Azure resources** | `Microsoft.Web/serverfarms@2025-03-01` (FC1); `Microsoft.Web/sites@2025-03-01` (+ `basicPublishingCredentialsPolicies`); `Microsoft.ManagedIdentity/userAssignedIdentities@2024-11-30`; `Microsoft.Storage/storageAccounts@2025-06-01` (+ blob service, container); `Microsoft.Network/virtualNetworks/subnets@2025-07-01` (optional); `Microsoft.Authorization/roleAssignments@2022-04-01`; `Microsoft.Insights/diagnosticSettings` (optional) |
| **Deployment scope** | Resource group `rg-<workload>-<env>`; one role assignment in the Application Insights resource group (any subscription) |
| **`input.json` key** | `resourceTargets.functionApp` |
| **Names** | `func-pike-<purpose>-<env>-<6 chars>` (globally unique), `asp-pike-<purpose>-func-<env>`, `id-func-pike-<purpose>-<env>`, `stfnpike<purpose><env><suffix>` (container `app-package`), `snet-<purpose>-func`, `diag-<resource name>` |
| **Reference** | Srinadh's eaas `modules/function-app.bicep` |
| **Status** | Builds and lints clean; workflow checks, plan and inventory simulated offline; not deployed to Azure in this task |

## 1. Overview

| Decision | Behaviour |
|---|---|
| Hosting | One Linux app on its own Flex Consumption plan. It scales to zero unless `alwaysReady` keeps instances warm |
| Runtime | `FUNCTION_APP.runtimeName` + `runtimeVersion` (dev: `dotnet-isolated` `10.0`), set in `functionAppConfig` |
| Host storage | Shared keys off. `AzureWebJobsStorage` and the code package (`app-package`) are reached through the runtime identity, which is the storage account's only principal |
| Inbound | `publicNetworkAccess` = `Enabled`: deny by default; only `allowedIpRanges` may call the app and its SCM site. `Disabled`: no public inbound |
| Outbound VNet integration | `subnetId` set: that subnet (delegated to `Microsoft.App/environments`). Otherwise `subnetAddressPrefix` set: `snet-<purpose>-func` is created in `vnet-pike-<env>`. Both empty: no VNet integration |
| VNet | `vnet-pike-<env>` is a conditional prerequisite, needed only when the module creates the subnet |
| Telemetry | `applicationInsightsResourceId` set: Application Insights in any resource group or subscription, with Entra ID authentication. Empty: no telemetry |
| Code | Not deployed here. The application pipeline publishes the package with Entra ID (basic-auth publishing is off) |

## 2. Architecture diagram

```mermaid
flowchart LR
    subgraph GH["GitHub Actions · deploy.yml"]
      PLANW["Plan<br/>functionApp = yes"]
    end
    CALL(["Callers<br/>FUNCTION_APP.allowedIpRanges"])
    subgraph RG["rg-&lt;workload&gt;-&lt;env&gt;"]
      ID["id-func-pike-&lt;purpose&gt;-&lt;env&gt;<br/>runtime identity"]
      ASP["asp-pike-&lt;purpose&gt;-func-&lt;env&gt;<br/>Flex Consumption FC1"]
      APP["func-pike-&lt;purpose&gt;-&lt;env&gt;-&lt;suffix&gt;<br/>Linux function app"]
      ST["stfnpike&lt;purpose&gt;&lt;env&gt;&lt;suffix&gt;<br/>host storage · app-package"]
      subgraph VNET["vnet-pike-&lt;env&gt; · only when the module creates the subnet"]
        SN["snet-&lt;purpose&gt;-func<br/>delegated Microsoft.App/environments"]
      end
    end
    subgraph EXT["Existing resources (any resource group / subscription)"]
      ESN["Integration subnet<br/>FUNCTION_APP.subnetId"]
      APPI["Application Insights<br/>applicationInsightsResourceId"]
      KV["Key Vault<br/>@Microsoft.KeyVault references"]
      LAW["Log Analytics<br/>LOG_ANALYTICS_WORKSPACE_ID"]
    end
    PLANW --> APP
    CALL -->|HTTPS, deny by default| APP
    ASP --> APP
    ID --> APP
    ID -->|Blob Data Owner · Queue / Table Data Contributor| ST
    APP -->|code package · AzureWebJobsStorage| ST
    APP -.->|outbound| SN
    APP -.->|outbound| ESN
    ID -.->|Monitoring Metrics Publisher| APPI
    APP -.->|telemetry, Entra ID auth| APPI
    APP -.->|secrets, granted separately| KV
    APP -.->|logs · metrics| LAW
    class PLANW gh
    class SN,VNET pre
    class APP main
    class ID,ASP,ST made
    class ESN,APPI,KV,LAW,CALL opt
    classDef gh fill:#ede9fe,stroke:#7c3aed,color:#2e1065
    classDef pre fill:#fef3c7,stroke:#d97706,color:#78350f
    classDef main fill:#dbeafe,stroke:#2563eb,color:#172554,stroke-width:2px
    classDef made fill:#dcfce7,stroke:#16a34a,color:#14532d
    classDef opt fill:#f3f4f6,stroke:#6b7280,color:#374151,stroke-dasharray:4 3
```

**Key:** 🟪 workflow · 🟨 created only when the module creates the subnet · 🟦 this module · 🟩 created with the app · ⬜ dashed = optional or existing resources, used only when their variable is set.

## 3. Resource types

| Resource | API version | Created when |
|---|---|---|
| `Microsoft.Web/serverfarms` (FC1, `FlexConsumption`) | 2025-03-01 | Always |
| `Microsoft.Web/sites` (`functionapp,linux`) | 2025-03-01 | Always |
| `Microsoft.Web/sites/basicPublishingCredentialsPolicies` (`ftp`, `scm`) | 2025-03-01 | Always (both `allow: false`) |
| `Microsoft.ManagedIdentity/userAssignedIdentities` | 2024-11-30 | Always |
| `Microsoft.Storage/storageAccounts` (+ `blobServices`, `containers`) | 2025-06-01 | Always (host storage, container `app-package`) |
| `Microsoft.Authorization/roleAssignments` | 2022-04-01 | Always: three data roles on the host storage. With Application Insights: Monitoring Metrics Publisher on it |
| `Microsoft.Network/virtualNetworks/subnets` | 2025-07-01 | `subnetId` empty and `subnetAddressPrefix` set |
| `Microsoft.Insights/diagnosticSettings` | 2021-05-01-preview | `LOG_ANALYTICS_WORKSPACE_ID` set: on the app (all logs + metrics), the plan (metrics) and the host storage (transactions) |
| `Microsoft.Network/virtualNetworks`, `Microsoft.Insights/components` | 2025-07-01, 2020-02-02 | **Read only** (`existing`) |

`Microsoft.Web` 2025-03-01 is the version Srinadh's module uses, and it supports `functionAppConfig` (Flex Consumption). Bicep 0.49.2 has its types, so the build checks every property.

## 4. Supported features

| Feature | Detail |
|---|---|
| Runtimes | `dotnet-isolated`, `node`, `python`, `java`, `powershell`, `custom`; any version Flex Consumption offers in the region |
| Scale | Instance memory 512 / 2048 / 4096 MB; maximum instances 1-1000; always-ready instances per function group (`http`, `blob`, `durable`) or per function (`function:<name>`) |
| Zone redundancy | `zoneRedundant` on the plan. The workflow warns unless the host storage is ZRS/GZRS and at least 2 instances are always ready |
| Keyless host storage | `AzureWebJobsStorage__credential = managedidentity` with blob, queue and table service URIs; code package read with the runtime identity |
| Keyless telemetry | `APPLICATIONINSIGHTS_AUTHENTICATION_STRING = Authorization=AAD;ClientId=…` + Monitoring Metrics Publisher |
| Identity for code | `AZURE_CLIENT_ID` = runtime identity, so `DefaultAzureCredential` signs in as it; Key Vault references resolve with it |
| Inbound restrictions | Deny-by-default rules for the site; the SCM site uses the same rules; a bare IP becomes /32 |
| Outbound | VNet integration through an existing or a new delegated subnet |
| Site hardening | HTTPS only, TLS 1.2 (site and SCM), FTP off, basic-auth publishing off (FTP and SCM), remote debugging off, HTTP/2, no client affinity |
| App settings | Extra settings from `FUNCTION_APP.appSettings`, checked for clashes with module-owned and non-Flex settings, and for plain-text secrets |
| Diagnostics | App, plan and host storage to Log Analytics |

## 5. Parameters

### `input.json`

| Key | Value |
|---|---|
| `resourceTargets.functionApp` | `"yes"` deploys the app; `"no"` (default) skips it |

### GitHub Environment variable `FUNCTION_APP` (one JSON object)

| Key | Required | Default (dev proposal) | Notes |
|---|---|---|---|
| `runtimeName` | Yes | `"dotnet-isolated"` | `dotnet-isolated` / `node` / `python` / `java` / `powershell` / `custom` |
| `runtimeVersion` | Yes | `"10.0"` | For example `10.0`, `22`, `3.12`, `21`, `7.4`; format checked |
| `instanceMemoryMB` | Optional | `2048` | `512` / `2048` / `4096` |
| `maximumInstanceCount` | Optional | `40` | 1-1000. Caps cost and the regional Flex quota |
| `alwaysReady` | Optional | `[]` | `[{"name":"http","instanceCount":1}]`; empty = scale to zero |
| `zoneRedundant` | Optional | `false` | Fixed at plan creation |
| `storageSku` | Optional | `"Standard_LRS"` | `Standard_LRS` / `Standard_ZRS` / `Standard_GRS` / `Standard_GZRS` |
| `publicNetworkAccess` | Optional | `"Enabled"` | `Disabled` closes all public inbound (no private endpoint is created) |
| `allowedIpRanges` | Optional | `[]` | IPv4 or CIDR. Empty with public access on: no public caller is allowed (notice) |
| `subnetId` | Optional | `""` | Existing subnet delegated to `Microsoft.App/environments` |
| `subnetAddressPrefix` | Optional | `"10.40.9.0/27"` | `snet-<purpose>-func`; /27 or larger (checked); ignored when `subnetId` is set |
| `applicationInsightsResourceId` | Optional | `""` | Format checked; for example the ID of `appi-<workload>-<env>` |
| `appSettings` | Optional | `{}` | `{"NAME":"value"}`; no secrets: use `@Microsoft.KeyVault(SecretUri=…)` |

Shared: `RESOURCE_TAGS` (required) and `LOG_ANALYTICS_WORKSPACE_ID` (optional). The workflow passes `environmentName`, `workload`, `location` and `purpose` from `input.json`.

### To Add Now (GitHub Environment `dev`)

| S.No | GitHub Variable | Value |
|---|---|---|
| 1 | `AZURE_CONTEXT` | already in *To Add Now* (row 2) |
| 2 | `VIRTUAL_NETWORK` | already in *To Add Now* (row 3); needed while `FUNCTION_APP.subnetAddressPrefix` is used |
| 3 | `FUNCTION_APP` | row 42 of [Dev_Environment_Variables.md](../../docs/Dev_Environment_Variables.md) |

No secrets: sign-in uses the existing `AZURE_CLIENT_ID`, `AZURE_TENANT_ID` and `AZURE_SUBSCRIPTION_ID`, and the app itself holds no keys.

## 6. Outputs

| Output | Description |
|---|---|
| `deployedResourceId` / `deployedResourceName` | The function app |
| `resourceGuid` | GUID the name suffix comes from |
| `defaultHostName` | `<name>.azurewebsites.net` |
| `planName` | Flex Consumption plan |
| `storageAccountName` | Host storage account |
| `runtimeIdentityId` / `runtimeIdentityPrincipalId` / `runtimeIdentityClientId` | Runtime identity (grant it access to what the code calls) |
| `integrationSubnetId` | Integration subnet, empty without VNet integration |

The name has a random suffix, so the workflow does not compare it with an expected name. The inventory shows the deployed name.

## 7. Dependencies

| Dependency | Type | Detail |
|---|---|---|
| Resource group | Required, added automatically | `rg-<workload>-<env>` |
| Virtual network | Conditional | `prerequisiteConditions: { virtualNetwork: { onlyIfSet: [FUNCTION_APP_SUBNET_ADDRESS_PREFIX], unlessSet: [FUNCTION_APP_SUBNET_ID] } }`. Needed, and blocking on failure, only when the module creates `snet-<purpose>-func`. Otherwise skipped as not needed |
| Application Insights | Ordering, blocking only when used | `after: applicationInsights` with `onlyIfSet: [FUNCTION_APP_APPLICATION_INSIGHTS_RESOURCE_ID]`. When it is `yes` in the same plan it runs first, and its failure blocks the app only if the ID is set |
| Log Analytics workspace | Optional | `LOG_ANALYTICS_WORKSPACE_ID` |
| `Microsoft.App` resource provider | Subscription prerequisite | Must be registered for VNet integration on Flex Consumption. The workflow does not register providers |

A failed Function App entry blocks nothing else in the plan.

## 8. Networking requirements

| Rule | Detail |
|---|---|
| Integration subnet | Delegated to **`Microsoft.App/environments`** (not `Microsoft.Web/serverFarms`). At least **/27** (the workflow rejects smaller). /26 if several apps scale out. Used by nothing else. Same region as the app |
| Existing subnet | Must already carry the delegation. The module does not change it |
| Inbound | Public endpoint `<name>.azurewebsites.net`, deny by default. Only `allowedIpRanges` reach the site and its SCM (deployment) site. Non-HTTP triggers (queues, timers, events) are not affected by inbound rules |
| `publicNetworkAccess = Disabled` | No public inbound and no private endpoint (not created by this module), so HTTP triggers are unreachable |
| Host storage | Public endpoint with Entra ID only (shared keys off). No storage firewall (see [Limitations](#14-limitations)) |
| Address plan | Dev proposal `10.40.9.0/27` inside `vnet-pike-dev` (`10.40.0.0/16`); not used by any other proposed subnet |

## 9. Security considerations

- **No keys:** storage shared keys off; host storage and telemetry use the runtime identity. Nothing secret is in an app setting, template or variable.
- **Least privilege:** the runtime identity is the only principal on the host storage. It gets exactly Blob Data Owner, Queue Data Contributor and Table Data Contributor, as the Functions host requires.
- **Deployment:** basic-auth publishing (FTP and SCM) is off, so code is deployed with Entra ID. SCM uses the main site's inbound rules.
- **Transport:** HTTPS only, TLS 1.2 minimum, FTP disabled, remote debugging off.
- **Secrets:** GitHub variables are not secret. The workflow warns about setting names that look secret with a plain value. Use Key Vault references, resolved with the runtime identity.
- **App settings are replaced on every run.** Settings added in the portal are lost, and that is deliberate: configuration lives in `FUNCTION_APP.appSettings`.
- **Code:** `AZURE_CLIENT_ID` points the code at the runtime identity. Grant that identity only what the code needs.

## 10. Managed identity requirements

| Identity | Created by | Used for |
|---|---|---|
| `id-func-pike-<purpose>-<env>` (user-assigned) | This module | Host storage (`AzureWebJobsStorage`), code package, telemetry, Key Vault references, the code's own Azure calls (`AZURE_CLIENT_ID`) |
| Grants made here | This module | Storage Blob Data Owner, Storage Queue Data Contributor, Storage Table Data Contributor on the host storage. Monitoring Metrics Publisher on Application Insights |
| Grants **not** made here | Application teams | Key Vault Secrets User on vaults used by references; roles on the services the code calls |

No system-assigned identity is used.

## 11. Azure permissions

| Who | Scope | Permission |
|---|---|---|
| Workflow identity | `rg-<workload>-<env>` | Create the plan, app, identity, storage and diagnostic settings (the existing deployment role). Role-assignment write for the three storage grants |
| Workflow identity | Application Insights resource group (when set) | Role-assignment write (Monitoring Metrics Publisher) |
| Workflow identity | VNet resource group | Subnet write when the module creates `snet-<purpose>-func`. `subnets/join/action` on an existing subnet |
| Subscription admin (once) | Subscription | Register `Microsoft.App` (VNet integration) |
| Application pipeline | Function app | **Website Contributor** on the app (not Owner/Contributor on the resource group) to publish code with Entra ID |

## 12. Deployment sequence

Plan order: `resourceGroup` *(auto)* → `virtualNetwork` *(auto; only when the module creates the subnet)* → … → `applicationInsights` *(when `yes`)* → **`functionApp`**.

Inside the module:
1. `snet-<purpose>-func` (only when created here, delegated)
2. `id-func-pike-<purpose>-<env>`
3. Host storage, blob service and the `app-package` container
4. The three storage role assignments
5. Monitoring Metrics Publisher (with Application Insights)
6. The Flex Consumption plan
7. The function app, after steps 1-6 so its first start finds the package container and its permissions
8. Basic-auth policies (`ftp`, then `scm`)
9. Diagnostic settings

## 13. Example configuration

`input.json`:

```json
"resourceTargets": { "functionApp": "yes" }
```

`FUNCTION_APP` for dev (new `/27` subnet, no telemetry, nobody allowed in yet):

```json
{"runtimeName":"dotnet-isolated","runtimeVersion":"10.0","instanceMemoryMB":2048,"maximumInstanceCount":40,"alwaysReady":[],"zoneRedundant":false,"storageSku":"Standard_LRS","publicNetworkAccess":"Enabled","allowedIpRanges":[],"subnetId":"","subnetAddressPrefix":"10.40.9.0/27","applicationInsightsResourceId":"","appSettings":{}}
```

A production-style app with these settings:
- an existing delegated subnet;
- zone redundancy with ZRS storage and 2 always-ready HTTP instances;
- Application Insights;
- one allowed range (a documentation range);
- an app setting that is a Key Vault reference.

Keys left out take the module defaults.

```json
{"runtimeName":"dotnet-isolated","runtimeVersion":"10.0","maximumInstanceCount":100,"alwaysReady":[{"name":"http","instanceCount":2}],"zoneRedundant":true,"storageSku":"Standard_ZRS","allowedIpRanges":["203.0.113.0/24"],"subnetId":"/subscriptions/<subscription-id>/resourceGroups/<network-rg>/providers/Microsoft.Network/virtualNetworks/<vnet>/subnets/<func-subnet>","applicationInsightsResourceId":"/subscriptions/<subscription-id>/resourceGroups/<rg>/providers/Microsoft.Insights/components/<appi-name>","appSettings":{"ORDERS_QUEUE_NAME":"orders","PAYMENTS_API_KEY":"@Microsoft.KeyVault(SecretUri=https://<vault>.vault.azure.net/secrets/payments-api-key/)"}}
```

## 14. Limitations

- **No private endpoint.** Srinadh's prod private endpoint is not adopted; `publicNetworkAccess = Disabled` therefore closes HTTP triggers completely.
- **No Front Door or Application Gateway inbound rules.** Srinadh's uat Front Door rule (`X-Azure-FDID`) and the `snet-appgw` rule are not adopted. Use `allowedIpRanges`.
- **Host storage is less hardened than Srinadh's storage module.**
  - The public endpoint is open (Entra ID only), with no default-deny firewall and no VNet rule for the integration subnet. Srinadh's version needs a `Microsoft.Storage` service endpoint on the subnet, and VNet integration is optional here.
  - There is no blob or container soft delete (Srinadh: 7 days in dev, 30 in prod).
  - Infrastructure encryption and blocking cross-tenant replication are not set.
  - Suggested follow-up for prod: a configurable soft-delete period and a storage firewall whenever VNet integration is used.
- **Default host name** is `<name>.azurewebsites.net`. Srinadh's unique default host name (`autoGeneratedDomainNameLabelScope: TenantReuse`, which guards against subdomain takeover) is not set. The name already carries a random suffix.
- **One identity per app.** Srinadh's shared workload identity is not attached.
- **Flex Consumption limits:**
  - Linux only, one app per plan, no deployment slots.
  - Not available in every region: `az functionapp list-flexconsumption-locations`.
  - Runtime versions vary by region: `az functionapp list-flexconsumption-runtimes`.
  - All Flex apps in a region share a regional core quota.
- **App settings are replaced on every run.** Code deployment is not part of this module.
- **Not deployed in Azure** in this task.

## 15. Troubleshooting

| Symptom | Cause and fix |
|---|---|
| Plan fails: "…subnetAddressPrefix must be /27 or larger" | Use /27 or /26 |
| Subnet delegation error with `FUNCTION_APP.subnetId` | Delegate the subnet to `Microsoft.App/environments` and use it for nothing else |
| `MissingSubscriptionRegistration` for `Microsoft.App` | Register the provider once: `az provider register --namespace Microsoft.App` |
| Location or runtime version not supported | Choose from `az functionapp list-flexconsumption-locations` / `az functionapp list-flexconsumption-runtimes --location <region> --runtime <name>` |
| Plan fails: "…is set by the module" / "…not supported on Flex Consumption" | Remove that key from `FUNCTION_APP.appSettings` (`AzureWebJobsStorage*`, `APPLICATIONINSIGHTS_*`, `AZURE_CLIENT_ID`, `FUNCTIONS_WORKER_RUNTIME`, `WEBSITE_RUN_FROM_PACKAGE`, …) |
| HTTP 403 from the app or SCM site | Caller IP not in `allowedIpRanges` (deny by default), or `publicNetworkAccess = Disabled` |
| Host does not start right after the first deployment (storage 403) | The new role assignments take a few minutes to propagate. Restart the app. Check the three storage roles on the runtime identity |
| No telemetry | `applicationInsightsResourceId` empty, or the Monitoring Metrics Publisher grant failed (role-assignment write in that resource group) |
| Key Vault reference shows an error | Grant the runtime identity Key Vault Secrets User on the vault. The vault firewall must admit the app's outbound path |
| Code deployment returns 401 | Basic-auth publishing is off by design. Deploy with Entra ID (OIDC) and Website Contributor |
| Quota error when scaling | Lower `maximumInstanceCount` / `instanceMemoryMB`, or request more Flex quota for the region |

## Reference analysis

| Field | Value |
|---|---|
| **Repository** | `PikeElectric-KVN/eaas` (Srinadh; read-only clone, commit `ec22931`) |
| **Original path** | `modules/function-app.bicep` (host storage through `modules/storage-account.bicep`; values in `environments/<env>.bicep`) |
| **Final path** | `modules/function-app/functionApp.bicep`, `modules/function-app/functionAppInsightsAccess.bicep` |

| Aspect | Srinadh | Final module |
|---|---|---|
| Plan | FC1, one app per plan | Same |
| Runtime | `dotnet-isolated` `10.0`, fixed | `runtimeName` / `runtimeVersion` (dev values the same) |
| Scale | 40 × 2048 MB, fixed | `maximumInstanceCount` / `instanceMemoryMB` (same defaults) + `alwaysReady` |
| Zone redundancy | Parameter (prod: on, ZRS) | Parameter + workflow checks for ZRS and always-ready instances |
| Identities | Runtime identity + shared workload identity (`AZURE_CLIENT_ID`, Key Vault references) | Runtime identity for everything |
| Host storage | Entra ID only, soft delete, infrastructure encryption, default-deny firewall + VNet rule; private endpoint in prod | Entra ID only, TLS 1.2, no public blobs; the rest is listed under Limitations |
| Telemetry | Application Insights in the same resource group, required | Optional, any resource group / subscription by resource ID |
| Inbound | Deny by default + allowed ranges + `snet-appgw` + Front Door (uat); private endpoint (prod) | Deny by default + `allowedIpRanges`; `publicNetworkAccess` configurable |
| Outbound | `snet-func` always | Existing subnet, `snet-<purpose>-func`, or none |
| Site hardening | HTTPS only, TLS 1.2, remote debugging off, HTTP/2, FTP and SCM basic auth off, unique default host name | Same, plus `ftpsState = Disabled`; no unique default host name |
| Diagnostics | App (all logs + metrics), plan (metrics) | Same + host storage transactions |
| Naming / tags | `names()` helper / common tags | Pike names / `RESOURCE_TAGS` + `env`, `workload` |
