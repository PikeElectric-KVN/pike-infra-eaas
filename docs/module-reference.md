# Module reference — Bastion, Logic App, Data Lake, Communication Services, Power BI, Fabric, AKS, Function App, Monitor Alerts, Drift Detection

This page records where ten modules came from, what they depend on, and how the workflow deploys them:
- Azure Bastion (fixed after the Test_6 failure)
- Logic App
- Data Lake
- Azure Communication Services
- Power BI Embedded
- Microsoft Fabric capacity
- Azure Kubernetes Service
- Azure Function App
- Azure Monitor Alerts
- Drift Detection as a Service

Each module also has its own README with parameters, examples, security, networking, limitations and troubleshooting.

## 1. Summary

| Module | Source | Dependencies | Deployment Type |
|---|---|---|---|
| [Azure Bastion](../modules/bastion/README.md) — `modules/bastion/bastion.bicep` | Srinadh (`eaas`): `modules/bastion.bicep` + Bastion part of `modules/network.bicep` — referenced and adapted; **fixed** after the Test_6 failure | Resource group (auto). Virtual network `vnet-pike-<env>`: added automatically and created when missing, unless `BASTION.virtualNetworkResourceId` names an existing VNet (then *not needed*). AzureBastionSubnet: created from `BASTION.subnetAddressPrefix` or existing. Optional Log Analytics | Optional target `resourceTargets.bastion`. Resource group deployment with a nested deployment into the **VNet's** resource group. Create or update |
| [Logic App (Consumption)](../modules/logic-app/README.md) — `modules/logic-app/logicApp.bicep` | Srinadh (`eaas`): `modules/logic-app.bicep` — referenced and adapted | Resource group (auto); optional user-assigned identity, integration account, Log Analytics | Optional target `resourceTargets.logicApp`. Resource group deployment. **Create once** (`alwaysSkipIfExists`: an existing workflow is never re-applied) |
| [Data Lake (ADLS Gen2)](../modules/data-lake/README.md) — `modules/data-lake/dataLake.bicep` | Hexaware `modules/storage/storageAccount.bicep` + Srinadh (`eaas`) `modules/storage-account.bicep` (`dls` row) — compared and adapted into a separate module | Resource group (auto); optional private endpoint subnet (ordered after `subnet`), private DNS zones (blob, dfs), Log Analytics; `dataFactory` runs after it | Optional target `resourceTargets.dataLake`. Resource group deployment. Create or update |
| [Azure Communication Services](../modules/communication-services/README.md) — `modules/communication-services/communicationServices.bicep` | Joel (`Pike-Platform`): `modules/communication-services/main.bicep` — referenced and adapted | Resource group (auto); `Microsoft.Communication` provider; optional sender identities, Log Analytics; DNS for a custom email domain | Optional target `resourceTargets.communicationServices`. Resource group deployment, global resources. Create or update; **Email Communication Services only when `deployEmailService` = `true`** |
| [Power BI Embedded](../modules/power-bi/README.md) — `modules/power-bi/powerBiEmbedded.bicep` | New (no reference implementation) | Resource group (auto); `Microsoft.PowerBIDedicated` provider; Power BI tenant; capacity admins in the same tenant; optional Log Analytics | Optional target `resourceTargets.powerBiEmbedded`. Resource group deployment. Create or update (**Azure capacity only**; workspaces, reports, semantic models and tenant settings are not ARM resources) |
| [Microsoft Fabric capacity](../modules/fabric/README.md) — `modules/fabric/fabricCapacity.bicep` | New (no reference implementation) | Resource group (auto); `Microsoft.Fabric` provider; Fabric CU quota in the region; Fabric-enabled tenant; capacity admins in the same tenant | Optional target `resourceTargets.fabricCapacity`. Resource group deployment. Create or update (**Azure capacity only**; workspaces and items are created in Fabric) |
| [Azure Kubernetes Service](../modules/aks/README.md) — `modules/aks/aks.bicep` | Srinadh (`eaas`): `modules/aks.bicep` (base) + Joel (`Pike-Platform`): `modules/aks/main.bicep` — compared and integrated | Resource group (auto). `vnet-pike-<env>` only when the module creates `snet-<purpose>-aks` (*not needed* with `AKS.subnetId`). Ordered after NAT gateway, route table and container registry, blocking only when `AKS` points at them. Optional Log Analytics | Optional target `resourceTargets.aks`. Resource group deployment with nested deployments into the subnet's and the registry's resource groups. Create or update |
| [Azure Function App](../modules/function-app/README.md) — `modules/function-app/functionApp.bicep` | Srinadh (`eaas`): `modules/function-app.bicep` — referenced and adapted | Resource group (auto). `vnet-pike-<env>` only when the module creates `snet-<purpose>-func`. Ordered after Application Insights, blocking only with `FUNCTION_APP.applicationInsightsResourceId`. `Microsoft.App` provider for VNet integration. Optional Log Analytics | Optional target `resourceTargets.functionApp`. Resource group deployment with a nested deployment into the Application Insights resource group. Create or update (infrastructure only; code is published by the application pipeline) |
| [Azure Monitor Alerts](../modules/monitor-alerts/README.md) — `modules/monitor-alerts/monitorAlerts.bicep` | Joel (`Pike-Platform`): `modules/action-group`, `modules/alerts-*`, `modules/iac-onboard-nonprod-grant/alert.bicep` — referenced and adapted into one generic module | Resource group (auto); the resources in each rule's `scopes`; optional secret `MONITOR_ALERTS_WEBHOOKS` | Optional target `resourceTargets.monitorAlerts`. Resource group deployment, **last catalogue entry** (after the resources it watches). Create or update |
| [Drift Detection](../modules/drift-detection/README.md) — `modules/drift-detection/driftDetection.bicep` + `.github/workflows/drift-detect.yml` | Joel (`Pike-Platform`): `.github/workflows/drift-detect.yml`, `modules/iac-whatif-operator-role`, `iac-plan-main-identity`, `iac-plan-read-grants` — referenced and adapted | Resource group (auto); subscription access for the role and its assignment; GitHub Environment (federated subject) | Identity: optional target `resourceTargets.driftDetection`, resource group + subscription deployment, create or update. Drift check: `deploy.yml` with `operation: drift` (**What-If only**, never deploys) |

**Common to all ten:**
- off by default (`"no"` in `input.json`);
- settings in one grouped JSON GitHub Environment variable each, expanded by `.github/scripts/expand-variables.js`;
- names built inside the module and checked by the `plan` job;
- tags from `RESOURCE_TAGS` plus `env` and `workload`;
- outputs `deployedResourceId` and `deployedResourceName`;
- one row each in the deployment inventory CSV (and in the drift report).

## 2. Source repositories

| Name used here | Repository | How it was used |
|---|---|---|
| Srinadh | `PikeElectric-KVN/eaas` (commit `ec22931`) | Cloned read-only to a temporary folder; **not modified** |
| Joel | `PikeElectric-KVN/Pike-Platform` (commit `92a8508`) | Cloned read-only to a temporary folder; **not modified** |
| Hexaware | `pike-infra-eaas` (this repository) | Target |

## 3. Reference analysis per module

### Azure Bastion

| Field | Detail |
|---|---|
| Source Repository | Srinadh — `PikeElectric-KVN/eaas` |
| Original Module Path | `modules/bastion.bicep`; `modules/network.bicep` (`bastionRules`, `AzureBastionSubnet`, NSG `nsg-bas-<app>-<env>`) |
| Source Architecture | Standard SKU, 2 scale units, tunnelling on, other features off. Zone-redundant Standard static public IP. Diagnostics on host and IP. The subnet and NSG are owned by the network module, which also creates the VNet |
| Dependencies | Srinadh's network module, Log Analytics |
| Parameters | name, location, subnet ID, tags, workspace |
| Outputs | ID, name |
| Improvements | The VNet is a prerequisite (`vnet-pike-<env>` added automatically) unless an existing VNet in any resource group or subscription hosts Bastion (`BASTION.virtualNetworkResourceId`, then the VNet entry is *not needed*). Optional subnet + full NSG. All SKUs with SKU-safe features. HTTPS source restriction. Premium private-only and session recording. Workflow checks (VNet ID format, /26 or larger, Premium-only features) |
| Test_6 fix | The host sent `null` for Boolean properties (`enablePrivateOnlyBastion`, `enableSessionRecording` and others), which `bastionHosts@2025-07-01` rejects. The host template now builds per-SKU property sets: unsupported properties are left out, and supported but disabled features are sent as `false`. Details in the [Bastion README](../modules/bastion/README.md#16-test_6-deployment-failure--root-cause-and-fix) |
| Final Target Path | `modules/bastion/bastion.bicep`, `modules/bastion/bastionHost.bicep` |

### Logic App

| Field | Detail |
|---|---|
| Source Repository | Srinadh — `PikeElectric-KVN/eaas` |
| Original Module Path | `modules/logic-app.bicep` |
| Source Architecture | **Consumption** (`Microsoft.Logic/workflows@2019-05-01`), created only if missing, user-assigned identity, empty definition, IP-restricted triggers, hidden run-history contents, diagnostics |
| Dependencies | Srinadh's identity module, Log Analytics |
| Parameters | name, location, identity ID, caller IPs, exists flag, tags, workspace |
| Outputs | ID, name |
| Improvements | Pike `skipIfExists` instead of an exists flag. System- or user-assigned identity. Optional definition, parameters and integration account. `principalId` and `accessEndpoint` outputs. **Consumption vs Standard documented; Standard (`Microsoft.Web/sites` workflowapp + plan + storage) is not provisioned** |
| Final Target Path | `modules/logic-app/logicApp.bicep` |

### Data Lake

| Field | Detail |
|---|---|
| Source Repository | Hexaware (this repository) and Srinadh — `PikeElectric-KVN/eaas` |
| Original Module Path | Hexaware `modules/storage/storageAccount.bicep`; Srinadh `modules/storage-account.bicep` (`dls` row, `environments/prod.bicep`; name `dls${app}${env}${id}`) |
| Source Architecture | Hexaware: general-purpose StorageV2 without HNS (documented as not supported), no firewall, private endpoint, grants or diagnostics. Srinadh: HNS, Entra ID only, TLS 1.2, infrastructure encryption, firewall Deny + AzureServices + IP/VNet rules, soft delete, versioning off with HNS, Storage Blob Data grants, private endpoints blob + dfs, diagnostics |
| Dependencies | Subnet and private DNS zones (optional), Log Analytics (optional) |
| Parameters | SKU, public access, tier, file systems, firewall, shared key, encryption, soft delete, grants, private endpoints |
| Outputs | `deployedResourceId`, `deployedResourceName`, `resourceGuid`, `dfsEndpoint`, `blobEndpoint`, `fileSystemNames` |
| Improvements | **Separate module:** the working storage module is unchanged and no settings are duplicated. Hexaware naming, suffix and outputs with Srinadh's lake hardening. Grants by role name. Premium (BlockBlobStorage). /32 handling and /31 rejection. Ordered before Data Factory |
| Final Target Path | `modules/data-lake/dataLake.bicep` |

### Azure Communication Services

| Field | Detail |
|---|---|
| Source Repository | Joel — `PikeElectric-KVN/Pike-Platform` |
| Original Module Path | `modules/communication-services/main.bicep` (tests: `main.tests.bicepparam`, `communication-services.tests.ps1`) |
| Source Architecture | AVM registry modules `communication-service:0.6.0` and `email-service:0.4.5`. Global location, `United States` only, local auth off. The email service is always deployed with `AzureManagedDomain` linked. Sender principals get Communication and Email Service Owner. Diagnostics |
| Dependencies | Public Bicep registry, Log Analytics, sender identities |
| Parameters | workload, environment, region code, instance, data location, sender principal IDs, workspace, tags |
| Outputs | IDs, names, sender domain |
| Improvements | **Email optional and off by default.** Native resource types (the self-hosted runner has no registry access). Data location as a variable. Custom domain with a verify-then-link flow. Optional identity and public network access. Grants with principal type |
| Final Target Path | `modules/communication-services/communicationServices.bicep` |

### Power BI Embedded

| Field | Detail |
|---|---|
| Source Repository | None (new) |
| Original Module Path | — |
| Source Architecture | Designed from `Microsoft.PowerBIDedicated/capacities@2021-01-01` (latest API) and Microsoft Learn |
| Dependencies | Resource provider, Power BI tenant, capacity admins |
| Parameters | SKU (A1-A8), administrators, grants, diagnostics, tags |
| Outputs | `deployedResourceId`, `deployedResourceName`, `resourceGuid`, `state` |
| Improvements | Explicit split between the ARM capacity and Power BI service objects. Admin validation in the workflow |
| Final Target Path | `modules/power-bi/powerBiEmbedded.bicep` |

### Microsoft Fabric

| Field | Detail |
|---|---|
| Source Repository | None (new) |
| Original Module Path | — |
| Source Architecture | Designed from `Microsoft.Fabric/capacities@2023-11-01` (the only GA API; later previews add overage settings) and Microsoft Learn |
| Dependencies | Resource provider, CU quota, Fabric-enabled tenant, capacity admins |
| Parameters | SKU (F2-F2048), administrators, grants, tags |
| Outputs | `deployedResourceId`, `deployedResourceName`, `resourceGuid`, `state` |
| Improvements | Explicit split between capacity infrastructure and Fabric workspaces and items. Admin validation in the workflow |
| Final Target Path | `modules/fabric/fabricCapacity.bicep` |

### Azure Kubernetes Service

| Field | Detail |
|---|---|
| Source Repository | Srinadh — `PikeElectric-KVN/eaas` (base) and Joel — `PikeElectric-KVN/Pike-Platform` |
| Original Module Path | Srinadh `modules/aks.bicep` (values in `environments/<env>.bicep`, `snet-aks` in `modules/network.bicep`); Joel `modules/aks/main.bicep` (+ `main.tests.bicepparam`) |
| Source Architecture | **Srinadh:** native `managedClusters@2026-06-01`; user-assigned control plane with Network Contributor on the subnet; Entra ID + Azure RBAC, local accounts off; CNI overlay with Cilium; NAT gateway egress; authorized ranges or private API server; `patch` + `NodeImage` upgrades in a Sunday window; image cleaner, Key Vault CSI, Azure Policy, kubelet AcrPull, optional Defender; 3 log categories. **Joel:** AVM `managed-cluster:0.9.0`; system-assigned identity; Azure CNI with `azure` policy; workload identity, Key Vault CSI, Defender and container insights on; Standard tier in prod only; min 3 / max 5 nodes; 6 log categories; Entra ID profile, authorized ranges and maintenance window left open |
| Dependencies | A node subnet (Srinadh's or Joel's network module), registry, Log Analytics |
| Parameters | Srinadh: names, subnet ID, tier, node size and counts, zones, private flag, ranges, version, registry, Defender. Joel: workload, environment, region, instance, subnet, workspace, node size and counts, tags |
| Outputs | Cluster ID / name, OIDC issuer URL (both); kubelet identity (Srinadh) |
| Improvements | Srinadh's design as the base, with every setting in `AKS`. The subnet is existing or `snet-<purpose>-aks` (never its own VNet). Outbound type is configurable (load balancer by default, so dev needs no NAT gateway). Data plane / policy configurable. Optional user node pools. Admin groups. Registry in any subscription. Joel's wider log categories, Free-in-non-prod rule (as a prod warning) and Defender to Log Analytics. Workflow checks (subnet, CIDRs, DNS IP, versions, pools, maintenance format). **Container insights is not implemented** |
| Final Target Path | `modules/aks/aks.bicep`, `modules/aks/aksSubnetAccess.bicep`, `modules/aks/aksRegistryAccess.bicep` |

### Azure Function App

| Field | Detail |
|---|---|
| Source Repository | Srinadh — `PikeElectric-KVN/eaas` |
| Original Module Path | `modules/function-app.bicep` (host storage through `modules/storage-account.bicep`; values in `environments/<env>.bicep`) |
| Source Architecture | Flex Consumption (FC1) per app; `dotnet-isolated` 10.0, 40 × 2048 MB fixed; runtime identity as the only principal of Entra-only host storage (soft delete, infrastructure encryption, default-deny firewall); shared workload identity for code and Key Vault references; deny-by-default inbound with allowed ranges, `snet-appgw` and a uat Front Door rule; private endpoint in prod; `snet-func` VNet integration always; Application Insights with Entra ID authentication; unique default host name; diagnostics |
| Dependencies | Network module (`snet-func`), identity module, monitoring module, storage module |
| Parameters | names, network, storage SKU, soft delete days, subnet, zone redundancy, workload identity, App Insights name, Front Door ID, App Gateway subnet |
| Outputs | ID, name, default host name |
| Improvements | Runtime, version, memory, scale, always-ready, zone redundancy, storage SKU, public access, allowed ranges, subnet and app settings come from `FUNCTION_APP`. VNet integration is optional (existing subnet or `snet-<purpose>-func`). Application Insights is optional and may be in any resource group. Workflow checks (/27 minimum, module-owned and non-Flex settings, plain-text secrets, zone redundancy). **Not adopted:** private endpoint, Front Door / App Gateway rules, shared workload identity, host storage soft delete / firewall / infrastructure encryption, unique default host name (see the README limitations) |
| Final Target Path | `modules/function-app/functionApp.bicep`, `modules/function-app/functionAppInsightsAccess.bicep` |

### Azure Monitor Alerts

| Field | Detail |
|---|---|
| Source Repository | Joel — `PikeElectric-KVN/Pike-Platform` |
| Original Module Path | `modules/action-group`, `modules/alerts-container-apps`, `modules/alerts-container-apps-job`, `modules/alerts-database`, `modules/alerts-integration`, `modules/alerts-job-runs`, `modules/alerts-service-bus`, `modules/iac-onboard-nonprod-grant/alert.bicep` |
| Source Architecture | One action group per workload (email with the common alert schema to a distribution list, optional webhook, short name = first 12 characters). One module per resource type with fixed static-threshold metric alerts (severity 2, PT5M-PT15M) and scheduled query rules. Activity log alerts on administrative operations |
| Dependencies | The watched resources, Log Analytics |
| Parameters | Per module: workload, environment, resource IDs, action group ID, thresholds |
| Outputs | Action group ID, rule IDs |
| Improvements | **One generic module**: every rule is data in `MONITOR_ALERTS` (typed metric, log search and activity log rules), so new rules need no code. Webhooks only from the secret `MONITOR_ALERTS_WEBHOOKS`. Existing action groups can be notified. The action group is optional. Workflow checks (rule names, scopes, multi-resource fields, aggregation column, category condition, emails, action group IDs). Last in the plan, blocked only by the resource group |
| Final Target Path | `modules/monitor-alerts/monitorAlerts.bicep` |

### Drift Detection as a Service

| Field | Detail |
|---|---|
| Source Repository | Joel — `PikeElectric-KVN/Pike-Platform` |
| Original Module Path | `.github/workflows/drift-detect.yml` (ADR-0010); `modules/iac-whatif-operator-role`, `modules/iac-plan-main-identity`, `modules/iac-plan-read-grants` |
| Source Architecture | Scheduled What-If (nightly prod, weekly non-prod) gated by `DRIFT_DETECT_ENABLED`. Read-only `id-iac-plan-main` (Reader + custom "Pike IaC What-If Operator": `deployments/whatIf/action` + `validate/action`) federated to GitHub, `AZURE_PLAN_CLIENT_ID`, `--validation-level ProviderNoRbac`. GitHub issue labelled `drift`, closed on a clean run. No remediation |
| Dependencies | GitHub OIDC, the stacks being compared |
| Parameters | Identity name, subject, scopes |
| Outputs | Client ID, principal ID, role definition ID |
| Improvements | **No second deployment mechanism:** `deploy.yml` gains `operation: drift` (What-If only, RBAC / PIM off), so the same plan, variables, checks and modules are compared. Statuses InSync / Drift / Missing / NotCompared / Unverifiable / Failed / Skipped. Drift report CSV. `ignoredChanges` with mandatory reasons. One self-closing issue (opt-in). The identity is optional (falls back to `AZURE_CLIENT_ID`). Reader scope configurable. An existing What-If role can be reused. No remediation |
| Final Target Path | `.github/workflows/drift-detect.yml`; drift mode in `.github/workflows/deploy.yml` and `.github/actions/deploy-bicep/action.yml`; `modules/drift-detection/driftDetection.bicep`, `modules/drift-detection/driftDetectionSubscriptionAccess.bicep` |

## 4. Deployment sequence

The `plan` job orders entries by the static catalogue in `.github/workflows/deploy.yml`. Only entries set to `"yes"` (and their automatic prerequisites) run, one at a time, each validated and previewed with What-If first. A drift check walks the same plan with What-If only. The entries described here sit as follows:

```mermaid
flowchart LR
    RG["resourceGroup"] --> NET["logAnalyticsWorkspace · networkSecurityGroup · routeTable<br/>natGateway · virtualNetwork · subnet"]
    NET --> AGW["applicationGatewaySubnet · loadBalancer<br/>applicationGateway"]
    AGW --> BAS["bastion"]
    BAS --> KV["keyVault · storageAccount"]
    KV --> DLS["dataLake"]
    DLS --> MID["sqlDatabase · openAi · VMs · postgresql<br/>appService · applicationInsights"]
    MID --> FUNC["functionApp"]
    FUNC --> SB["serviceBus · dataFactory · databricks<br/>eventGrid · redis"]
    SB --> LA["logicApp"]
    LA --> ACS["communicationServices"]
    ACS --> PBI["powerBiEmbedded"]
    PBI --> FC["fabricCapacity"]
    FC --> CR["containerRegistry"]
    CR --> AKS["aks"]
    AKS --> CP["containerAppsEnvironment · Container Apps<br/>frontDoor"]
    CP --> ALR["monitorAlerts"]
    ALR --> DRIFT["driftDetection"]
    class BAS,DLS,LA,ACS,PBI,FC,AKS,FUNC,ALR,DRIFT new
    classDef new fill:#dcfce7,stroke:#16a34a,color:#14532d,stroke-width:2px
```

| Entry | `requires` (added automatically) | `after` (ordering only, when both are planned) | Conditions (`prerequisiteConditions`) |
|---|---|---|---|
| `bastion` | `resourceGroup`, `virtualNetwork` | — | `virtualNetwork` unless `BASTION_VIRTUAL_NETWORK_RESOURCE_ID` is set |
| `dataLake` | `resourceGroup` | `subnet` | — |
| `dataFactory` | `resourceGroup` | `storageAccount`, `dataLake` | — |
| `logicApp` | `resourceGroup` | — | — |
| `communicationServices` | `resourceGroup` | — | — |
| `powerBiEmbedded` | `resourceGroup` | — | — |
| `fabricCapacity` | `resourceGroup` | — | — |
| `functionApp` | `resourceGroup`, `virtualNetwork` | `applicationInsights` | `virtualNetwork` only if `FUNCTION_APP_SUBNET_ADDRESS_PREFIX` is set and unless `FUNCTION_APP_SUBNET_ID` is set; `applicationInsights` blocks only if `FUNCTION_APP_APPLICATION_INSIGHTS_RESOURCE_ID` is set |
| `aks` | `resourceGroup`, `virtualNetwork` | `natGateway`, `routeTable`, `containerRegistry` | `virtualNetwork` unless `AKS_SUBNET_ID` is set; the three `after` entries block only if `AKS_NAT_GATEWAY_RESOURCE_ID`, `AKS_ROUTE_TABLE_RESOURCE_ID`, `AKS_CONTAINER_REGISTRY_RESOURCE_ID` are set |
| `monitorAlerts` | `resourceGroup` | — (last but one in the catalogue, so the watched resources come first) | — |
| `driftDetection` | `resourceGroup` | — | — |

A conditional prerequisite that no entry needs in this run is not deployed. It is reported as *not needed*, and its failure blocks nothing. When it is needed, it is created when missing (an existing VNet is never re-applied), deployed first, and a failure blocks only the entries that need it. A failed AKS, Function App, Monitor Alerts or Drift Detection entry blocks no other entry.

## 5. Workflow integration

| Place | Change |
|---|---|
| `input.json` → `resourceTargets` | `bastion`, `logicApp`, `dataLake`, `communicationServices`, `powerBiEmbedded`, `fabricCapacity`, `aks`, `functionApp`, `monitorAlerts`, `driftDetection`, all `"no"`; optional keys (a file without them stays valid) |
| `deploy.yml` → `workflow_call` | Input `operation` (`deploy` / `drift`); outputs `drift-keys`, `failed-keys` |
| `deploy.yml` → `plan` | Target lists, name rules (length and characters), catalogue entries with `prerequisiteConditions`, drift-mode plan summary (RBAC / PIM off) |
| `deploy.yml` → `deploy` → *Check variable combinations* | Bastion (VNet ID, /26 or larger, Premium-only features, SKU warnings); Logic App; Data Lake; Communication Services; Power BI and Fabric (see the module READMEs). AKS: subnet or prefix, CIDRs, data plane / policy, outbound type, versions, zones, ranges, admin groups, maintenance format, user pools, DNS IP, Defender, tier. Function App: subnet /27, runtime version, app settings, allowed ranges, zone redundancy, Application Insights ID. Monitor Alerts: rule names, scopes, required fields, emails, action group IDs. Drift Detection: role ID, client ID |
| `deploy.yml` → sign-in | A drift check uses `DRIFT_DETECTION.clientId` when it is set (What-If with `ProviderNoRbac`), otherwise `AZURE_CLIENT_ID` |
| `deploy.yml` → `inventory` | One CSV row mapper per module; drift mode writes `drift-report-<run>.csv` (artifact `PIKE-Drift-Report-<run>`) |
| `.github/actions/deploy-bicep/action.yml` | `mode` (`deploy` / `whatif`), `whatif-validation-level`, drift classification, `ignoredChanges`, `drift-keys` output, conditional prerequisites (`unlessSet` / `onlyIfSet`, *not needed*) |
| `.github/workflows/drift-detect.yml` | New: weekly (opt-in with `DRIFT_DETECT_ENABLED`) or manual drift check; optional self-closing issue (`DRIFT_DETECT_OPEN_ISSUE`) |
| `.github/scripts/expand-variables.js` | Groups `BASTION`, `LOGIC_APP`, `DATA_LAKE`, `COMMUNICATION_SERVICES`, `POWER_BI_EMBEDDED`, `FABRIC_CAPACITY`, `AKS`, `FUNCTION_APP`, `MONITOR_ALERTS`, `DRIFT_DETECTION` |
| Credentials | The existing OIDC login with the `AZURE_CLIENT_ID`, `AZURE_TENANT_ID` and `AZURE_SUBSCRIPTION_ID` secrets is reused. One optional secret, `MONITOR_ALERTS_WEBHOOKS`. The drift identity is keyless (GitHub OIDC) |

## 6. Permissions and licensing

| Module | Deployment identity needs | Other prerequisites |
|---|---|---|
| Bastion | Network write on the VNet's resource group (outside `rg-<workload>-<env>` when `virtualNetworkResourceId` points elsewhere) | Users need Reader on the VM, its NIC and the Bastion host to connect |
| Logic App | Contributor on the resource group | API connections and their consent are created by the application team |
| Data Lake | Contributor; `roleAssignments/write` with `grants`; network join on the private endpoint subnet and DNS zone write with private endpoints | — |
| Communication Services | Contributor; `roleAssignments/write` with `grants` | `Microsoft.Communication` registered; DNS access for a custom domain |
| Power BI Embedded | Contributor; `roleAssignments/write` with `grants` | `Microsoft.PowerBIDedicated` registered. Power BI tenant; admins in the same tenant. Content publishers need Power BI Pro or PPU licences |
| Fabric capacity | Contributor; `roleAssignments/write` with `grants` | `Microsoft.Fabric` registered. Fabric CU quota in the region. Fabric enabled in tenant settings. Below F64, viewers of Power BI content need Pro or PPU licences |
| AKS | Contributor on the resource group; `roleAssignments/write` on the node subnet (Network Contributor) and the registry (AcrPull); subnet write or join | VM-family vCPU quota in the region. People need *Azure Kubernetes Service Cluster User Role* + an AKS RBAC role (or an admin group) |
| Function App | Contributor on the resource group; `roleAssignments/write` on the host storage and Application Insights; subnet write or join | `Microsoft.App` registered (VNet integration); Flex Consumption offered in the region; the application pipeline needs Website Contributor on the app |
| Monitor Alerts | Contributor (or Monitoring Contributor) on the resource group; Reader on rule scopes outside it | — |
| Drift Detection | `roleAssignments/write` on the resource group and subscription; `roleDefinitions/write` on the subscription (**Owner or User Access Administrator**) unless `whatIfRoleDefinitionId` is given | Repository variables `DRIFT_DETECT_ENABLED` / `DRIFT_DETECT_OPEN_ISSUE`; GitHub Environment named as in `input.json` |
