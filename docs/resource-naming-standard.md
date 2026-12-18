# Pike Resource Naming — How Names Are Built

Resource names are **defined inside each Bicep module**. A module receives naming tokens as parameters and builds the name itself, for example:

```bicep
var resourceGroupName = 'rg-${workload}-${environmentName}'
```

The workflows never write out a full name. They pass only the token values, which come from `input.json` → `target`:

| Token | `input.json` key | Current value |
|---|---|---|
| `<env>` | `environment` | `dev` |
| `<workload>` | `target.workload` | `platform-svc` |
| `<system>` | `target.system` | `sap` |
| `<purpose>` | `target.purpose` | `app` (one purpose for the whole deployment; 2-11 lowercase letters/digits) |

## 1. Rules (from the Pike naming sheet)

- **Pattern:** one pattern for every resource: lowercase, hyphenated, environment last. **Exception:** Key Vault, storage account and Azure OpenAI use **no hyphens** (see below).
- **Tokens:**
  - `<env>` = `dev` | `qa` | `uat` | `prod`
  - `<workload>` = `int-<system>-<entity>` | `app-<name>` | `platform-svc` | `shared-infra`
  - `<system>` = source/target system (`sap`, `okta`, `fleet` …)
  - `<domain>` = business area (`hr`, `finance`, `ops` …)
- **Region code:** goes before `<env>` only if the deployment is multi-region. This is *not used*, because the deployment is single-region.
- **Globally unique names** include `pike`. **Key Vault, storage account, Data Lake, Azure OpenAI, container registry, PostgreSQL, Azure SQL server, App Service web app, Service Bus namespace, data factory, Event Grid topic, Azure Managed Redis, Communication Services, Power BI Embedded capacity, Fabric capacity, Function App and its host storage account** also get a **unique suffix**, so they can never collide with a name already used anywhere in Azure (Power BI and Fabric capacity names are unique per region):
  - pattern `<prefix>pike<purpose><env><suffix>`: all **lowercase**, **no spaces**, **no hyphens** (PostgreSQL, SQL server, web app and Service Bus keep the hyphenated pattern, which they allow: `psql-pike-<purpose>-<env>-<suffix>`, `sql-<workload>-<env>-<suffix>`, `app-pike-<purpose>-<env>-<suffix>`, `sbns-pike-<env>-<suffix>`, `adf-pike-<purpose>-<env>-<suffix>`, `evgt-pike-<purpose>-<env>-<suffix>`, `redis-pike-<purpose>-<env>-<suffix>`, `acs-pike-<purpose>-<env>-<suffix>`, `func-pike-<purpose>-<env>-<suffix>`);
  - `resourceGuid` = `guid(<resource group ID>, <resource type>)`: the globally defined GUID of the resource, declared inside the Key Vault, storage account, Azure OpenAI, PostgreSQL, App Service, Service Bus, Data Factory, Event Grid, Redis, Communication Services, Power BI Embedded and Fabric modules (not in the workflow) and returned as their `resourceGuid` output. The Data Lake adds `'dataLake'`, `guid(<resource group ID>, <resource type>, 'dataLake')`, so it never shares a name or suffix with the storage account module's account. The Function App module declares two: `guid(<resource group ID>, 'Microsoft.Web/sites', 'functionApp')` for the app and `guid(<resource group ID>, 'Microsoft.Storage/storageAccounts', 'functionHost')` for its host storage. Key Vault and Azure OpenAI add the resource group's name seed: `guid(<resource group ID>, <resource type>, <seed>)` (see the note below section 2);
  - `<suffix>` = the first characters of `uniqueString(resourceGuid)` (Azure SQL server: `uniqueString(<resource group ID>, <resource type>)`) (6 characters, shortened only when needed to stay within 24, never fewer than 3);
  - the suffix is **deterministic**: re-running in the same resource group gives the same name, so the resource is updated, not duplicated. Another subscription or resource group gets a different name.
- **Length limits:** every name is checked against the Microsoft limit in [section 2](#2-names-built-by-the-existing-modules).
- **Required tags:** `env`, `workload`, `owner`, `cost-center`, `data-class`. Every module adds `env` and `workload`. The other three come from the `RESOURCE_TAGS` variable, and the run fails if any of them is missing.

### Validation before deployment

- **`input.json`:** the `plan` job checks that `environment` is one of the four values and that every target is `yes` or `no`.
- **Workload and tags:** the `plan` job checks `input.json` → `target` (workload format, system, location); the `context` job checks the required tags.
- **Resource names:** the `plan` job builds every name that will be deployed and checks it against the Microsoft length and character rules in section 2. A name that is too long or has invalid characters fails the run **before** anything is deployed, and the run summary shows a *Resource name check* table.
- **Naming tokens:** `.github/actions/deploy-bicep` checks every token for lowercase letters/digits with single hyphens. `target.purpose` must be 2-11 lowercase letters/digits (no spaces, no hyphens), because it is part of the Key Vault and storage account names.
- **Module rules:** the same action also checks each module's own allowed values and minimum/maximum lengths before calling Azure.

## 2. Names built by the existing modules

Microsoft limits are from [Naming rules and restrictions for Azure resources](https://learn.microsoft.com/azure/azure-resource-manager/management/resource-name-rules) (storage: [Storage account overview](https://learn.microsoft.com/azure/storage/common/storage-account-overview); OpenAI subdomain: [Custom subdomain names](https://learn.microsoft.com/azure/ai-services/cognitive-services-custom-subdomains)).

| Resource | Module (where the name is defined) | Pattern | `dev` example | Microsoft limit: scope · length · characters | Pike max length |
|---|---|---|---|---|---|
| Resource group | `modules/RG/resourcegroup.bicep` | `rg-<workload>-<env>` | `rg-platform-svc-dev` | Subscription · **1–90** · letters, digits, `_` `-` `.` `(` `)`; cannot end with `.` | checked |
| Virtual network | `modules/networking/vnet.bicep` | `vnet-pike-<env>` | `vnet-pike-dev` | Resource group · **2–64** · letters, digits, `_` `.` `-`; start with letter/digit, end with letter/digit/`_` | 14 |
| Subnet | `modules/networking/subnet.bicep` | `snet-<purpose>` | `snet-app` | Virtual network · **1–80** · as VNet | 16 |
| Application Gateway subnet | `modules/networking/applicationGatewaySubnet.bicep` | `snet-<purpose>-agw` | `snet-app-agw` | Virtual network · **1–80** · as VNet | 20 |
| Application Gateway | `modules/networking/applicationGateway.bicep` | `agw-pike-<env>` (public IP `pip-agw-pike-<env>`) | `agw-pike-dev` | Resource group · **1–80** · as VNet | 13 / 17 |
| Network security group | `modules/networking/nsg.bicep` | `nsg-pike-<purpose>-<env>` | `nsg-pike-app-dev` | Resource group · **1–80** · as VNet | 25 |
| Route table | `modules/networking/routetable.bicep` | `rt-pike-<purpose>-<env>` | `rt-pike-app-dev` | Resource group · **1–80** · as VNet | 24 |
| Load balancer | `modules/loadbalancer/lb.bicep` | `lb-pike-<purpose>-<env>` | `lb-pike-app-dev` | Resource group · **1–80** · as VNet | 24 |
| **Key Vault** | `modules/security/keyvault.bicep` | `kvpike<purpose><env><suffix>` | `kvpikeappdev` + 6 chars | **Global** · **3–24** · letters, digits, `-`; start with a letter, end with letter/digit. **Pike: lowercase, no hyphens** | **24** |
| **Storage account** | `modules/storage/storageAccount.bicep` | `stpike<purpose><env><suffix>` | `stpikeappdev` + 6 chars | **Global** · **3–24** · **lowercase letters and digits only** | **24** |
| **Azure OpenAI** (name + custom subdomain) | `modules/ai/openai.bicep` | `oaipike<purpose><env><suffix>` | `oaipikeappdev` + 6 chars | Account: resource group · **2–64** · letters, digits, `-`; start/end alphanumeric. Subdomain: **global** · **2–64** · cannot end with `-`; cannot be changed later. **Pike: lowercase, no hyphens** | 28 |
| **Azure SQL server (apps)** | `modules/database/sql.bicep` | `sql-<workload>-<env>-<suffix>` | `sql-platform-svc-dev-` + 6 chars | **Global** · **1–63** · lowercase letters, digits, `-`; cannot start/end with `-` | checked (`workload` ≤ 47) |
| Azure SQL database | `modules/database/sql.bicep` | `<purpose>` | `app` | Server · **1–128** · no `<>*%&:\/?`; cannot end with `.` or space | 11 |
| **PostgreSQL flexible server** | `modules/database/postgresql.bicep` | `psql-pike-<purpose>-<env>-<suffix>` (delegated subnet `snet-<purpose>-psql`) | `psql-pike-app-dev-` + 6 chars | **Global** · **3–63** · lowercase letters, digits, `-`; cannot start/end with `-` | 33 |
| VM — Windows | `modules/compute/vm.bicep` (`vmType=windows`) | `vm-pike-<system>-<purpose>-win-<env>` | `vm-pike-sap-app-win-dev` | Resource group · resource name **1–64**; Windows **computer name 1–15**, no periods, cannot end with `-` | checked (limits `system`); computer name cut to 15 |
| VM — Linux | `modules/compute/vm.bicep` (`vmType=linux`) | `vm-pike-<system>-<purpose>-lnx-<env>` | `vm-pike-sap-app-lnx-dev` | Resource group · **1–64** (also the Linux computer name); cannot end with `.` or `-` | checked (limits `system`) |
| VM — Windows + SQL image | `modules/compute/vm.bicep` (`vmType=windows-sql`) | `vm-pike-<system>-<purpose>-sql-<env>` | `vm-pike-sap-app-sql-dev` | As VM — Windows | checked |
| VM network interface | `modules/compute/vm.bicep` | `nic-<vm name>` | `nic-vm-pike-sap-app-win-dev` | Resource group · **1–80** · as VNet | checked |
| Recovery Services vault (VM backup) | `modules/compute/backup.bicep` | `rsv-pike-<purpose>-<env>` | `rsv-pike-app-dev` | Resource group · **2–50** · letters, digits, `-`; start with a letter | 25 |
| VM backup policy | `modules/compute/backup.bicep` | `bkpol-vm-daily` (Enhanced or Standard, `BACKUP_POLICY_TYPE`) | `bkpol-vm-daily` | Vault · fixed name | fixed |
| Backup diagnostic setting / alert processing rule | `modules/compute/backup.bicep` | `diag-<vault name>` / `apr-<vault name>` (optional) | `diag-rsv-pike-app-dev` | Resource | via vault name |
| Instant-restore resource group (created by Azure Backup) | `modules/compute/backup.bicep` (policy setting) | `rg-<workload>-<env>-rp-<n>` | `rg-platform-svc-dev-rp-1` | Subscription · **1–90** | not checked (created by Azure Backup on the first backup) |
| **Container registry** | `modules/container-platform/container-registry/containerRegistry.bicep` | `crpike<purpose><env><suffix>` | `crpikeappdev` + 6 chars | **Global** · **5–50** · letters and digits only. **Pike: lowercase, no hyphens** | 27 |
| Container Apps environment | `modules/container-platform/container-apps/containerAppsEnvironment.bicep` | `cae-pike-<env>` (delegated subnet `snet-<purpose>-cae`) | `cae-pike-dev` | Resource group · **2–60** · lowercase letters, digits, `-`; start with a letter, end alphanumeric | 13 |
| Container App | `modules/container-platform/container-apps/containerApp.bicep` | `ca-<workload>-<role>-<env>`, role = `backend`, `frontend`, `runtime`, `psql` | `ca-platform-svc-backend-dev` | Resource group · **2–32** · lowercase letters, digits, `-`; start with a letter, end alphanumeric, no `--` | checked (limits `workload`) |
| Managed identity (Container App) | `modules/container-platform/container-apps/containerApp.bicep` | `id-<workload>-<role>-<env>` (only when the module creates one) | `id-platform-svc-backend-dev` | Resource group · **3–128** · letters, digits, `-`, `_` | as Container App |
| App Service plan | `modules/appservice/appService.bicep` | `asp-pike-<purpose>-<env>` | `asp-pike-app-dev` | Resource group · **1–60** · letters, digits, `-` | 25 |
| **App Service web app** | `modules/appservice/appService.bicep` | `app-pike-<purpose>-<env>-<suffix>` (integration subnet `snet-<purpose>-app`) | `app-pike-app-dev-` + 6 chars | **Global** (`<name>.azurewebsites.net`) · **2–60** · lowercase letters, digits, `-`; cannot start/end with `-` | 32 |
| Log Analytics workspace | `modules/log-analytics/logAnalytics.bicep` | `log-pike-<env>` | `log-pike-dev` | Resource group · **4–63** · letters, digits, `-`; start and end with a letter/digit | 13 |
| Application Insights | `modules/app-insights/appInsights.bicep` | `appi-<workload>-<env>` | `appi-platform-svc-dev` | Resource group · **1–260** · no `%` `&` `\` `?` `/`; cannot end with a space or `.` | checked |
| **Service Bus namespace** | `modules/service-bus/serviceBus.bicep` | `sbns-pike-<env>-<suffix>` | `sbns-pike-dev-` + 6 chars | **Global** (`<name>.servicebus.windows.net`) · **6–50** · letters, digits, `-`; start with a letter, end with a letter/digit; cannot end with `-sb` or `-mgmt` | 21 |
| Service Bus queue / topic / subscription | `modules/service-bus/serviceBus.bicep` (names come from `SERVICE_BUS.queues` / `SERVICE_BUS.topics`) | `q-<system>-<entity>` / `sbt-<domain>-<event>` / `sbs-<target>` | `q-sap-orders` / `sbt-ops-order-created` / `sbs-fleet` | Namespace (subscription: topic) · queue and topic **1–260**, subscription **1–50** · letters, digits, `.` `-` `_` | set in the variables; the module checks the length |
| NAT gateway | `modules/networking/natGateway.bicep` | `ng-pike-<env>` (public IP `pip-ng-pike-<env>`) | `ng-pike-dev` / `pip-ng-pike-dev` | Resource group · **1–80** · letters, digits, `_` `.` `-`; start with a letter/digit, end with a letter/digit/`_` | 11 / 15 |
| **Data factory** | `modules/data-factory/dataFactory.bicep` | `adf-pike-<purpose>-<env>-<suffix>` (managed VNet `default`, runtime `AutoResolveIntegrationRuntime`, managed private endpoints `mpe-<storage account>-blob` / `-dfs`) | `adf-pike-app-dev-` + 6 chars | **Global** (`<name>.<region>.datafactory.azure.net`) · **3–63** · letters, digits, `-`; start and end with a letter/digit; no `--` | 32 |
| Databricks workspace | `modules/databricks/databricks.bicep` | `dbw-pike-<purpose>-<env>` | `dbw-pike-app-dev` | Resource group · **3–64** · letters, digits, `_` `-` | 25 |
| Databricks managed resource group | `modules/databricks/databricks.bicep` | `rg-<workload>-<env>-dbw-managed` | `rg-platform-svc-dev-dbw-managed` | Subscription · **1–90** · as resource group; must not exist before the workspace | checked |
| Databricks NSG / subnets (VNet injection) | `modules/databricks/databricks.bicep` | `nsg-pike-<purpose>-dbw-<env>`; `snet-<purpose>-dbw-host`, `snet-<purpose>-dbw-container` | `nsg-pike-app-dbw-dev`; `snet-app-dbw-host` | Resource group / VNet · **1–80** · letters, digits, `_` `.` `-` | 29 / 30 |
| **Event Grid topic** | `modules/event-grid/eventGrid.bicep` | `evgt-pike-<purpose>-<env>-<suffix>` | `evgt-pike-app-dev-` + 6 chars | **Region** (`<name>.<region>-1.eventgrid.azure.net`) · **3–50** · letters, digits, `-` | 33 |
| **Azure Managed Redis** | `modules/redis/redis.bicep` | `redis-pike-<purpose>-<env>-<suffix>` (database `default`) | `redis-pike-app-dev-` + 6 chars | **Global** (`<name>.<region>.redis.azure.net`) · **1–60** · letters, digits, `-`; start with a letter, end with a letter/digit; no `--` | 34 |
| Bastion host | `modules/bastion/bastion.bicep` (host built by `bastionHost.bicep`, in the VNet's resource group) | `bas-pike-<env>` (public IP `pip-bas-pike-<env>`, NSG `nsg-pike-bas-<env>`, subnet `AzureBastionSubnet` fixed by Azure) | `bas-pike-dev` / `pip-bas-pike-dev` / `nsg-pike-bas-dev` | Resource group · **1–80** · letters, digits, `_` `.` `-`; start with a letter/digit, end with a letter/digit/`_` | 13 / 17 / 17 |
| Logic App (Consumption) | `modules/logic-app/logicApp.bicep` | `logic-pike-<purpose>-<env>` | `logic-pike-app-dev` | Resource group · **1–43** · letters, digits, `-` `_` `.` `(` `)` | 27 |
| **Data Lake (ADLS Gen2 storage account)** | `modules/data-lake/dataLake.bicep` | `dlspike<purpose><env><suffix>` (file systems from `DATA_LAKE.fileSystems`; private endpoints `pe-<account>-blob` / `pe-<account>-dfs`) | `dlspikeappdev` + 6 chars | **Global** · **3–24** · **lowercase letters and digits only** | **24** (`purpose` + `env` ≤ 14, so that at least 3 suffix characters fit) |
| **Communication Services** | `modules/communication-services/communicationServices.bicep` | `acs-pike-<purpose>-<env>-<suffix>` (email service `ecs-pike-<purpose>-<env>-<suffix>`; domains `AzureManagedDomain` / `<custom domain>`) | `acs-pike-app-dev-` + 6 chars | **Global** (`<name>.<geo>.communication.azure.com`) · **1–63** · letters, digits, `-`; no `_`; cannot start/end with `-` | 32 |
| **Power BI Embedded capacity** | `modules/power-bi/powerBiEmbedded.bicep` | `pbipike<purpose><env><suffix>` | `pbipikeappdev` + 6 chars | **Region** · **3–63** · lowercase letters and digits; start with a letter | 28 |
| **Fabric capacity** | `modules/fabric/fabricCapacity.bicep` | `fcpike<purpose><env><suffix>` | `fcpikeappdev` + 6 chars | **Region** · **3–63** · lowercase letters and digits; start with a letter | 27 |
| AKS cluster (also the API server DNS prefix) | `modules/aks/aks.bicep` | `aks-pike-<purpose>-<env>` (system pool `system`; user pools from `AKS.userNodePools`, 1–12 lowercase letters/digits; maintenance configurations `aksManagedAutoUpgradeSchedule` / `aksManagedNodeOSUpgradeSchedule`, fixed by Azure) | `aks-pike-app-dev` | Resource group · **1–63**; DNS prefix **1–54** · letters, digits, `-`; start and end with a letter/digit | 25 |
| AKS control-plane identity | `modules/aks/aks.bicep` | `id-aks-pike-<purpose>-<env>` | `id-aks-pike-app-dev` | Resource group · **3–128** · letters, digits, `-`, `_` | 28 |
| AKS node resource group (created by AKS) | `modules/aks/aks.bicep` (`nodeResourceGroup`) | `rg-<workload>-<env>-aks-<purpose>` | `rg-platform-svc-dev-aks-app` | Subscription · **1–80** · as resource group; must not exist before the cluster | checked |
| AKS node subnet | `modules/aks/aks.bicep` (only with `AKS.subnetAddressPrefix`) | `snet-<purpose>-aks` | `snet-app-aks` | Virtual network · **1–80** · as VNet | 20 |
| **Function App (Flex Consumption)** | `modules/function-app/functionApp.bicep` | `func-pike-<purpose>-<env>-<suffix>` | `func-pike-app-dev-` + 6 chars | **Global** (`<name>.azurewebsites.net`) · **2–60** · lowercase letters, digits, `-`; cannot start/end with `-` | 33 |
| Flex Consumption plan | `modules/function-app/functionApp.bicep` | `asp-pike-<purpose>-func-<env>` | `asp-pike-app-func-dev` | Resource group · **1–60** · letters, digits, `-` | 30 |
| Function App runtime identity | `modules/function-app/functionApp.bicep` | `id-func-pike-<purpose>-<env>` | `id-func-pike-app-dev` | Resource group · **3–128** · letters, digits, `-`, `_` | 29 |
| **Function App host storage account** | `modules/function-app/functionApp.bicep` | `stfnpike<purpose><env><suffix>` (container `app-package`) | `stfnpikeappdev` + 6 chars | **Global** · **3–24** · **lowercase letters and digits only** | **24** (`purpose` + `env` ≤ 13, so that at least 3 suffix characters fit) |
| Function App integration subnet | `modules/function-app/functionApp.bicep` (only with `FUNCTION_APP.subnetAddressPrefix`) | `snet-<purpose>-func` (delegated to `Microsoft.App/environments`) | `snet-app-func` | Virtual network · **1–80** · as VNet | 21 |
| Action group | `modules/monitor-alerts/monitorAlerts.bicep` | `ag-pike-<purpose>-<env>` (short name ≤ 12, default `pike<purpose><env>` cut to 12) | `ag-pike-app-dev` | Resource group (location `global`) · **1–260** · no `*` `#` `&` `+` `:` `<` `>` `?` `@` `%` `{` `}` `\` `/` | 24 |
| Alert rule (metric, log search, activity log) | `modules/monitor-alerts/monitorAlerts.bicep` (`<name>` from the `MONITOR_ALERTS` lists, 1–60 lowercase letters, digits, `-`) | `alert-pike-<purpose>-<name>-<env>` | `alert-pike-app-aks-node-cpu-dev` | Resource group · **1–260** · as action group | 88 |
| Drift detection identity | `modules/drift-detection/driftDetection.bicep` | `id-drift-pike-<env>` (federated credential `github-<env>`) | `id-drift-pike-dev` | Resource group · **3–128** · letters, digits, `-`, `_`; credential **3–120** | 18 |
| What-If Operator custom role | `modules/drift-detection/driftDetectionSubscriptionAccess.bicep` | role name `PIKE What-If Operator (<subscription name>)`, definition ID `guid(<subscription ID>, 'pike-what-if-operator')` | `PIKE What-If Operator (<subscription>)` | Tenant-unique role name | via subscription name |
| Front Door profile | `modules/networking/azure-front-door/frontDoor.bicep` | `afd-pike-<env>` | `afd-pike-dev` | Resource group · **1–260** · letters, digits, `-`; start and end with a letter/digit | 13 |
| Front Door endpoint | `modules/networking/azure-front-door/frontDoor.bicep` | `fde-pike-<purpose>-<env>` | `fde-pike-app-dev` | **Global** (Azure adds a hash to the host name) · **2–46** · letters, digits, `-`; start and end with a letter/digit | 25 |
| Front Door WAF policy | `modules/networking/azure-front-door/frontDoorWaf.bicep` (name set in `frontDoor.bicep`) | `fdfppike<purpose><env>` | `fdfppikeappdev` | Resource group · **1–128** · letters and digits only; start with a letter. **Pike: lowercase, no hyphens** | 23 |
| Front Door security policy | `modules/networking/azure-front-door/frontDoor.bicep` | `sp-<WAF policy name>` | `sp-fdfppikeappdev` | Profile · **1–260** · letters, digits, `-` | 26 |
| Front Door origin groups, origins, routes, rule sets, custom domains | `modules/networking/azure-front-door/frontDoor.bicep` | from the `FRONT_DOOR` variable (custom domain certificate secret `cert-<custom domain name>`) | `og-backend`, `route-api` | Profile · **1–260** (origin groups, origins, routes, custom domains: letters, digits, `-`; rule sets and rules: letters and digits, start with a letter) | set in the variables |
| Private DNS zone | `modules/networking/private-dns-zone/privateDnsZone.bicep` (called by the PostgreSQL, container registry and Container Apps environment modules) | fixed per service: `privatelink.postgres.database.azure.com` (PostgreSQL, `POSTGRESQL_PRIVATE_DNS_ZONE_NAME`), `privatelink.azurecr.io` (registry), `privatelink.<location>.azurecontainerapps.io` (environment). VNet link `link-vnet-pike-<env>` | `privatelink.azurecr.io` | Resource group · **1–63** characters, 2–34 labels. Link: virtual network link · **1–80** | fixed values |
| Private DNS zone (internal Container Apps environment) | `modules/container-platform/container-apps/environmentDefaultDomainZone.bicep` | the environment's default domain (set by Azure), VNet link `link-vnet-pike-<env>` | `<random>.centralus.azurecontainerapps.io` | as Private DNS zone | set by Azure |
| Private endpoint | `modules/networking/private-endpoint/privateEndpoint.bicep` (called by the container registry, Container Apps environment, Service Bus, Data Factory, Event Grid, Redis and Data Lake modules) | `pe-<resource name>`, NIC `nic-pe-<resource name>`, DNS zone group `default` | `pe-cae-pike-dev`, `pe-sbns-pike-dev-` + 6 chars | Resource group · **2–64** · letters, digits, `_` `.` `-`; start with a letter/digit, end with a letter/digit or `_` | cut to 64 |
| Diagnostic setting | every module with `diagnosticWorkspaceId` / `LOG_ANALYTICS_WORKSPACE_ID` | `diag-<resource name>` | `diag-afd-pike-dev` | Resource · **1–260** | via resource name |
| RBAC assignment | `modules/access/rbac/*.bicep` | GUID derived from scope + principal + role | — | GUID | — |
| PIM identity | `modules/access/pim/pimIdentity.bicep` | `id-pim-pike-<env>` (federated credential `github-<env>`) | `id-pim-pike-dev` | Resource group · **3–128** · letters, digits, `-`, `_`; credential **3–120** | 16 |
| PIM Operator custom role | `modules/access/pim/pimIdentitySubscriptionAccess.bicep` | role name `PIKE PIM Operator (<subscription name>)`, definition ID `guid(<subscription ID>, 'pike-pim-operator')` | `PIKE PIM Operator (<subscription>)` | Tenant-unique role name | via subscription name |
| Subscription (display name and alias) | `modules/subscription/subscription.bicep` | `sub-pike-<workload>-<env>` (sheet: `sub-pike-acs-<env>`) | `sub-pike-shared-infra-dev` | Tenant · limited to **63** here | checked (`workload` ≤ 45) |
| PIM eligibility request | `modules/access/pim/pim.bicep` | GUID derived from principal + role + start time | — | GUID | — |

"Pike max length" is the longest name the pattern can produce with the token limits the `plan` job enforces (`purpose` ≤ 11, `env` ≤ 4). Where it says **checked**, the length depends on `workload` or `system`, which have no fixed limit, so the `plan` job checks the real name on every run.

> ⚠️ **Soft delete keeps names reserved.** A deleted Key Vault keeps its name until its soft-delete retention period ends (7–90 days, `KEY_VAULT_SOFT_DELETE_RETENTION_DAYS`; with purge protection it cannot be purged early). A deleted Azure OpenAI account keeps its name for 48 hours unless purged.
>
> **Name seed (Key Vault and Azure OpenAI):** their `resourceGuid` also includes the resource group tag `pikeNameSeed`, `guid(<resource group ID>, <resource type>, <seed>)`. The workflow (`context` job) creates a random seed when it creates the resource group and reads the same tag back on every later run, so re-runs keep the names. A **deleted and re-created** resource group gets a new seed and so new names, instead of colliding with a soft-deleted vault or account that still holds the old name. Resource groups that already held a Key Vault or Azure OpenAI account without the tag keep the original formula (no seed), so their names do not change. Do not remove or edit the `pikeNameSeed` tag: the next run would build new names.
>
> If only the vault or account is deleted and the resource group is kept, the seed and the name stay the same: wait for the retention period (or purge the OpenAI account) before the next run.

Sub-resources follow their parent: a VM NIC is `nic-<vm name>`. The Windows computer name is the first 15 characters of `<system><purpose><os><env>`. Every private DNS zone link is `link-vnet-pike-<env>`. The `-agw`, `-psql`, `-app`, `-cae`, `-aks`, `-func` and `-dbw-host` / `-dbw-container` suffixes keep the role-specific subnets separate from the main `snet-<purpose>` subnet, because the whole deployment shares one purpose.

## 3. Resource types on the sheet or in CLAUDE.md with no module

No modules were created for these. They are **not currently implemented**. (Service Bus, Front Door, Log Analytics, Application Insights, App Service, NAT gateway, Data Factory, Databricks, Event Grid topic, Azure Managed Redis, private DNS zones, private endpoints, Bastion, Logic App (Consumption), Data Lake Gen2, Communication Services, Power BI Embedded capacity, Fabric capacity, AKS, Function App (Flex Consumption), Azure Monitor action groups and alert rules, and the drift detection identity now have modules: see section 2.)

| Resource | Pattern (Pike sheet / CLAUDE.md) |
|---|---|
| Container Apps job | `caj-<workload>-<job>-<env>` (environment, apps and registry are implemented: see section 2) |
| Managed identity (standalone) | `id-<workload>-<env>` (Container App, AKS, Function App and drift detection identities are created by their modules: see section 2) |
| Event Grid namespace / Event Hubs | `egns-pike-<env>` / `evhns-pike-<env>` (the Event Grid **custom topic** `evgt-pike-<purpose>-<env>-<suffix>` is implemented: see section 2) |
| API Management | `apim-pike-<env>` / `<domain>-api` |
| Public DNS zone, Cosmos DB, Logic App **Standard**, Function App on other hosting plans (Consumption Y1, Premium, Dedicated), VPN Gateway | See CLAUDE.md section 3 |
| Power BI workspaces / Fabric workspaces and items | Not Azure resources: created in Power BI / Fabric, not by Bicep (see `modules/power-bi/README.md`, `modules/fabric/README.md`) |

