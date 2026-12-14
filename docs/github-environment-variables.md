# GitHub Environment `dev` — Secrets and Variables

`input.json` contains the target environment, the deployment target (`workload`, `system`, `purpose`, `location`), a `yes`/`no` for each resource type, and the RBAC/PIM requests (`yes`/`no` plus the requestor email). Every other value lives in the GitHub Environment named by `input.json` → `environment`.

When `environment` is `dev`, every job runs in the GitHub Environment **`dev`**: it signs in with that environment's secrets and reads that environment's variables. To deploy to `qa`, `uat` or `prod`, create an environment with that name, add the same keys with that environment's values, and change `environment` in `input.json`.

Add everything below in **GitHub → Settings → Environments → `dev`**.

- **Values:** copied from the previous `input.json`.
- **Naming values** (`workload`, `system`, `purpose`) are **not** GitHub variables. They are set once in `input.json` → `target` and used by every module.
- **Data-structure variables (JSON):** enter them on a **single line**.

---

## 1. Secrets (`dev` → Environment secrets)

| Secret | Used by | Required when |
|---|---|---|
| `AZURE_CLIENT_ID` | `azure/login` (OIDC) in every job | Always |
| `AZURE_TENANT_ID` | `azure/login` (OIDC) in every job | Always |
| `AZURE_SUBSCRIPTION_ID` | `azure/login`; subscription check in the `context` job | Always |
| `VM_ADMIN_PASSWORD` | `modules/compute/vm.bicep` → `vmAdminPassword` | `vmWindows`, `vmLinux` or `vmWindowsSql` = yes |
| `SQL_ADMIN_PASSWORD` | `modules/database/sql.bicep` → `administratorLoginPassword` | `sqlDatabase` = yes |
| `POSTGRESQL_ADMIN_PASSWORD` | `modules/database/postgresql.bicep` → `administratorLoginPassword` | `postgresql` = yes |
| `CONTAINER_APP_POSTGRESQL_SECRETS` | `modules/container-platform/container-apps/containerApp.bicep` → `secretValues` | **Optional**, `containerAppPostgresql` = yes. JSON object, for example `{"postgres-password":"<value>"}` |
| `CONTAINER_APP_BACKEND_SECRETS` / `_FRONTEND_SECRETS` / `_RUNTIME_SECRETS` | same module → `secretValues` | **Optional**. Prefer Key Vault references in the app config |

---

## 2. Deployment target (in input.json) and tags

The modules build every resource name from naming tokens; see [resource-naming-standard.md](resource-naming-standard.md). Three of those values are set in **`input.json` → `target`**, not as GitHub variables:

| `input.json` key | Current value | Notes |
|---|---|---|
| `target.workload` | `platform-svc` | Must be `int-<system>-<entity>`, `app-<name>`, `platform-svc` or `shared-infra`. Gives the resource group name `rg-<workload>-<env>` and the `workload` tag. |
| `target.system` | `sap` | Source/target system, for example `sap`, `okta` or `fleet`. Used in VM names. |
| `target.purpose` | `app` | One purpose for the whole deployment, used in every resource name (see section 5). Must be 2-11 lowercase letters/digits: no spaces, no hyphens, no uppercase, because it is also part of the Key Vault and storage account names. |
| `target.location` | `eastus` | Azure region for every resource. |

`resourceTargets` holds only `yes`/`no` for each resource type, plus `VM_Backup` (`yes`/`no`) and the `azureFrontDoor` object (deploy flags only).

The tags are a GitHub Environment variable:

| Variable | `dev` value | Notes |
|---|---|---|
| `RESOURCE_TAGS` | `{"owner":"<owner>","cost-center":"<cost-center>","data-class":"<data-class>","ManagedBy":"Bicep"}` | Must contain `owner`, `cost-center` and `data-class`; the run stops if any is missing. `env` and `workload` are added by the modules. `ManagedBy` comes from the previous tags. |

---

## 3. Variables per resource

### Resource Group — `resourceGroup`
Name: `rg-<target.workload>-dev`, so `rg-platform-svc-dev`. Only `RESOURCE_TAGS` from section 2 is needed.

### Network Security Group — `networkSecurityGroup`
Name: `nsg-pike-<target.purpose>-dev`

| Variable | `dev` value |
|---|---|
| `NSG_SECURITY_RULES` | `[]` |

### Route Table — `routeTable`
Name: `rt-pike-<target.purpose>-dev`

| Variable | `dev` value |
|---|---|
| `ROUTE_TABLE_ROUTES` | `[]` |
| `ROUTE_TABLE_DISABLE_BGP_PROPAGATION` | `false` |

### Virtual Network — `virtualNetwork`
Name: `vnet-pike-dev`

| Variable | `dev` value |
|---|---|
| `VNET_ADDRESS_PREFIXES` | `["10.40.0.0/16"]` |
| `VNET_DNS_SERVERS` | `[]` |

### Subnet — `subnet`
Name: `snet-<target.purpose>`. The subnet is associated with the NSG and route table only when those targets are `yes`.

| Variable | `dev` value |
|---|---|
| `SUBNET_ADDRESS_PREFIX` | `10.40.1.0/24` |
| `SUBNET_SERVICE_ENDPOINTS` | `[]` |
| `SUBNET_PRIVATE_ENDPOINT_NETWORK_POLICIES` | `Enabled` |
| `SUBNET_PRIVATE_LINK_SERVICE_NETWORK_POLICIES` | `Enabled` |

### Application Gateway Subnet — `applicationGatewaySubnet`
Name: `snet-<target.purpose>-agw` (the `-agw` suffix keeps it separate from the main subnet)

| Variable | `dev` value |
|---|---|
| `APP_GATEWAY_SUBNET_ADDRESS_PREFIX` | `10.40.2.0/24` |

### Load Balancer — `loadBalancer`
Name: `lb-pike-<target.purpose>-dev`. The frontend goes in subnet `snet-<target.purpose>`.

| Variable | `dev` value |
|---|---|
| `LOAD_BALANCER_SKU` | `Standard` |
| `LOAD_BALANCER_TIER` | `Regional` |
| `LOAD_BALANCER_FRONTENDS` | `[{"name":"frontend-private-001","privateIp":"10.40.1.10"}]` |
| `LOAD_BALANCER_BACKEND_POOLS` | `[{"name":"backend-pool-001","addresses":[]}]` |
| `LOAD_BALANCER_PROBES` | `[{"name":"probe-tcp-80","protocol":"Tcp","port":80,"intervalInSeconds":15,"numberOfProbes":2}]` |
| `LOAD_BALANCER_RULES` | `[{"name":"rule-tcp-80","frontendName":"frontend-private-001","backendPoolName":"backend-pool-001","probeName":"probe-tcp-80","protocol":"Tcp","frontendPort":80,"backendPort":80,"idleTimeoutInMinutes":4,"enableFloatingIp":false,"enableTcpReset":true}]` |

### Application Gateway — `applicationGateway`
Name: `agw-pike-dev`; public IP: `pip-agw-pike-dev`. The gateway goes in subnet `snet-<target.purpose>-agw`.

| Variable | `dev` value |
|---|---|
| `APP_GATEWAY_SKU` | `Standard_v2` *(this value was previously fixed inside the module)* |
| `APP_GATEWAY_PRIVATE_FRONTEND_IP` | `10.40.2.10` |
| `APP_GATEWAY_MIN_CAPACITY` | `2` |
| `APP_GATEWAY_MAX_CAPACITY` | `5` |
| `APP_GATEWAY_ENABLE_HTTP2` | `true` |
| `APP_GATEWAY_FRONTEND_PORTS` | `[{"name":"port-http-80","port":80}]` |
| `APP_GATEWAY_BACKEND_POOLS` | `[{"name":"backend-pool-001","backendAddresses":[]}]` |
| `APP_GATEWAY_HEALTH_PROBES` | `[{"name":"probe-http","protocol":"Http","host":"127.0.0.1","path":"/health","interval":30,"timeout":30,"unhealthyThreshold":3,"statusCodes":["200-399"]}]` |
| `APP_GATEWAY_BACKEND_HTTP_SETTINGS` | `[{"name":"http-settings-80","port":80,"protocol":"Http","requestTimeout":30,"cookieBasedAffinity":"Disabled","probeName":"probe-http"}]` |
| `APP_GATEWAY_LISTENERS` | `[{"name":"listener-public-http","frontendIPConfigurationName":"frontend-public","frontendPortName":"port-http-80","protocol":"Http"},{"name":"listener-private-http","frontendIPConfigurationName":"frontend-private","frontendPortName":"port-http-80","protocol":"Http"}]` |
| `APP_GATEWAY_ROUTING_RULES` | `[{"name":"rule-public-http","priority":100,"listenerName":"listener-public-http","backendPoolName":"backend-pool-001","httpSettingName":"http-settings-80"},{"name":"rule-private-http","priority":101,"listenerName":"listener-private-http","backendPoolName":"backend-pool-001","httpSettingName":"http-settings-80"}]` |

### Key Vault — `keyVault`
Name: `kvpike<target.purpose>dev<suffix>`: all lowercase, no hyphens, globally unique through a 6-character suffix from `uniqueString(resourceGuid)` (`resourceGuid` = `guid(<resource group ID>, <resource type>)`, declared in the module), 24 characters at most. See [modules/security/README.md](../modules/security/README.md#naming-rules).

| Variable | `dev` value |
|---|---|
| `KEY_VAULT_SKU` | `standard` |
| `KEY_VAULT_SKU_FAMILY` | `A` |
| `KEY_VAULT_RBAC_AUTHORIZATION` | `true` |
| `KEY_VAULT_PURGE_PROTECTION` | `true` |
| `KEY_VAULT_SOFT_DELETE_RETENTION_DAYS` | `7` |
| `KEY_VAULT_PUBLIC_NETWORK_ACCESS` | `Enabled` |

### Storage Account — `storageAccount`
Name: `stpike<target.purpose>dev<suffix>`. Storage account names have **no spaces, no hyphens, and are all lowercase** (3–24 characters, unique across Azure): this is why `target.purpose` must be lowercase letters or digits only. The 6-character suffix from `uniqueString(resourceGuid)` (`resourceGuid` = `guid(<resource group ID>, <resource type>)`, declared in the module) keeps the name unique. See [modules/storage/README.md](../modules/storage/README.md#naming-rules).

| Variable | `dev` value |
|---|---|
| `STORAGE_ACCOUNT_SKU` | `Standard_LRS` |
| `STORAGE_ACCOUNT_KIND` | `StorageV2` |
| `STORAGE_ACCOUNT_ACCESS_TIER` | `Hot` |
| `STORAGE_ACCOUNT_MIN_TLS_VERSION` | `TLS1_2` |
| `STORAGE_ACCOUNT_HTTPS_ONLY` | `true` |
| `STORAGE_ACCOUNT_ALLOW_BLOB_PUBLIC_ACCESS` | `false` |
| `STORAGE_ACCOUNT_ALLOW_SHARED_KEY_ACCESS` | `true` |
| `STORAGE_ACCOUNT_PUBLIC_NETWORK_ACCESS` | `Enabled` |
| `STORAGE_ACCOUNT_CONTAINER_NAMES` | `["appdata"]` |
| `STORAGE_ACCOUNT_BLOB_SERVICE_NAME` | `default` |
| `STORAGE_ACCOUNT_CONTAINER_PUBLIC_ACCESS` | `None` |

### Azure SQL — `sqlDatabase`
Server name: `sql-<target.workload>-dev`; database name: `<target.purpose>`.

| Variable | `dev` value |
|---|---|
| `AZURE_SQL_ADMIN_USERNAME` | `pikehexsqladmin` |
| `AZURE_SQL_VERSION` | `12.0` |
| `AZURE_SQL_SKU` | `Basic` |
| `AZURE_SQL_TIER` | `Basic` |
| `AZURE_SQL_CAPACITY` | `5` |
| `AZURE_SQL_MAX_SIZE_GB` | `2` *(previously `databaseMaxSizeBytes: 2147483648`)* |
| `AZURE_SQL_PUBLIC_NETWORK_ACCESS` | `Disabled` |
| `AZURE_SQL_MIN_TLS_VERSION` | `1.2` |

### Azure OpenAI — `openAi`
Name and custom subdomain: `oaipike<target.purpose>dev<suffix>`: all lowercase, no hyphens, globally unique through a 6-character suffix from `uniqueString(resourceGuid)` (`resourceGuid` = `guid(<resource group ID>, <resource type>)`, declared in the module). See [modules/ai/README.md](../modules/ai/README.md#naming-rules).

| Variable | `dev` value |
|---|---|
| `AZURE_OPENAI_SKU` | `S0` |
| `AZURE_OPENAI_PUBLIC_NETWORK_ACCESS` | `Enabled` |

### Virtual machines — `vmWindows`, `vmLinux`, `vmWindowsSql`
All three use `modules/compute/vm.bicep`. Name: `vm-pike-<target.system>-<target.purpose>-<win|lnx|sql>-dev`; NIC: `nic-<vm name>`. The VMs go in subnet `snet-<target.purpose>`. Image format: `publisher:offer:sku:version`.

Shared by all three VM types:

| Variable | `dev` value |
|---|---|
| `VM_ADMIN_USERNAME` | `azureadmin` |
| `VM_PRIVATE_IP_ALLOCATION_METHOD` | `Dynamic` |
| `VM_DISK_TYPE` | `StandardSSD_LRS` |
| `VM_OS_DISK_SIZE_GB` | `128` |
| `VM_BOOT_DIAGNOSTICS_ENABLED` | `true` |

Per VM type:

| Variable | `dev` value | Needed when |
|---|---|---|
| `VM_WINDOWS_SQL_IMAGE` | `MicrosoftSQLServer:SQL2022-WS2022:sqldev-gen2:latest` | `vmWindowsSql` = yes |
| `VM_WINDOWS_SQL_SIZE` | `Standard_D2as_v5` | `vmWindowsSql` = yes |
| `VM_WINDOWS_IMAGE` | Not in the previous input.json — owner to provide | `vmWindows` = yes |
| `VM_WINDOWS_SIZE` | Not set → selected automatically (see section 3a) | `vmWindows` = yes |
| `VM_LINUX_IMAGE` | Not in the previous input.json — owner to provide | `vmLinux` = yes |
| `VM_LINUX_SIZE` | Not set → selected automatically (see section 3a) | `vmLinux` = yes |

Every resource now gets the same tags (`RESOURCE_TAGS` plus `env` and `workload`).

### VM backup — `input.json` → `resourceTargets.VM_Backup`
`modules/compute/backup.bicep` (vault `rsv-pike-<target.purpose>-<env>`, policy `bkpol-vm-daily`). Deployed only when `resourceTargets.VM_Backup` = `yes` and at least one VM is `yes`; `input.json` holds only that flag. All settings are variables; no secret is needed. Details, allowed values and examples: [modules/compute/README.md](../modules/compute/README.md).

**When it is triggered**

| `input.json` | Plan |
|---|---|
| `"VM_Backup": "yes"` and no VM `yes` | Nothing is deployed for backup; the plan shows a notice |
| `"VM_Backup": "yes"` + `"vmWindows": "yes"` (or `vmLinux` / `vmWindowsSql`) | `resourceGroup` *(auto)* → `virtualNetwork` *(auto)* → `subnet` *(auto)* → **`vmBackup`** → every VM that is `yes`, each protected by the policy |
| `"VM_Backup": "no"` | No vault; VMs deploy without protection |

Variables needed for that run: the six required `BACKUP_*` below, `RESOURCE_TAGS`, the VM variables above (shared five + `VM_<TYPE>_IMAGE`, secret `VM_ADMIN_PASSWORD`), and the VNet and subnet variables of the auto-added prerequisites (`VNET_ADDRESS_PREFIXES`, `VNET_DNS_SERVERS`, `SUBNET_*`) — they are validated even when those resources already exist.

The vault is created with soft delete **AlwaysON** (the Recovery Services API 2026-07-01 rejects anything else), so a vault that protected a VM cannot be deleted at once: stop protection, delete the backup data, and wait for the soft-delete retention to end.

| Variable | `dev` value | Required | Notes |
|---|---|---|---|
| `BACKUP_STORAGE_REDUNDANCY` | *not set yet* (suggested `LocallyRedundant`) | yes | `LocallyRedundant` / `GeoRedundant` / `ZoneRedundant`; fixed once a VM is protected |
| `BACKUP_POLICY_TYPE` | *not set yet* (suggested `Enhanced`) | yes | `Enhanced` / `Standard` |
| `BACKUP_SCHEDULE_TIME` | *not set yet* (suggested `01:00`) | yes | `HH:00` or `HH:30` |
| `BACKUP_TIME_ZONE` | *not set yet* (suggested `UTC`) | yes | Windows time zone ID |
| `BACKUP_DAILY_RETENTION_DAYS` | *not set yet* (suggested `14`) | yes | 7–9999 |
| `BACKUP_INSTANT_RESTORE_DAYS` | *not set yet* (suggested `2`) | yes | 1–30 (Enhanced), 1–5 (Standard) |
| `BACKUP_WEEKLY_RETENTION_WEEKS` | *not set* | no | Default `0` |
| `BACKUP_WEEKLY_RETENTION_DAY` | *not set* | no | Default `Sunday` |
| `BACKUP_MONTHLY_RETENTION_MONTHS` | *not set* | no | Default `0` |
| `BACKUP_YEARLY_RETENTION_YEARS` | *not set* | no | Default `0` |
| `BACKUP_CROSS_REGION_RESTORE` | *not set* | no | Default `Disabled`; `Enabled` needs `GeoRedundant` |
| `BACKUP_SOFT_DELETE_STATE` | *not set* | no | Default and only value `AlwaysON` (required by the vault API) |
| `BACKUP_SOFT_DELETE_RETENTION_DAYS` | *not set* | no | Default `14` (14–180) |
| `BACKUP_IMMUTABILITY_STATE` | *not set* | no | Default `Disabled` |
| `BACKUP_PUBLIC_NETWORK_ACCESS` | *not set* | no | Default `Enabled` |
| `BACKUP_CROSS_SUBSCRIPTION_RESTORE` | *not set* | no | Default `Disabled` |
| `BACKUP_ALERT_ACTION_GROUP_ID` | *not set* | no | Action group for job-failure alerts |
| `LOG_ANALYTICS_WORKSPACE_ID` | *(existing)* | no | Reused: vault diagnostic setting |
| `RESOURCE_TAGS` | *(existing)* | yes | Vault tags |

### PostgreSQL Flexible Server — `postgresql`
Server name: `psql-pike-<target.purpose>-dev-<suffix>`: globally unique through a 6-character suffix from `uniqueString(resourceGuid)` (`resourceGuid` = `guid(<resource group ID>, <resource type>)`, declared in the module). The module also creates its own delegated subnet `snet-<target.purpose>-psql` and the private DNS link `link-vnet-pike-dev`.

| Variable | `dev` value |
|---|---|
| `POSTGRESQL_ADMIN_USERNAME` | `pikehexpgadmin` |
| `POSTGRESQL_VERSION` | `15` |
| `POSTGRESQL_SKU` | `Standard_D2ads_v5` |
| `POSTGRESQL_TIER` | `GeneralPurpose` |
| `POSTGRESQL_STORAGE_SIZE_GB` | `32` |
| `POSTGRESQL_BACKUP_RETENTION_DAYS` | `7` |
| `POSTGRESQL_GEO_REDUNDANT_BACKUP` | `Disabled` *(previously fixed inside the module)* |
| `POSTGRESQL_HA_MODE` | `Disabled` *(previously fixed inside the module)* |
| `POSTGRESQL_SUBNET_ADDRESS_PREFIX` | `10.40.3.0/28` |
| `POSTGRESQL_PRIVATE_DNS_ZONE_NAME` | `privatelink.postgres.database.azure.com` |

### Container platform — `containerRegistry`, `containerAppsEnvironment`, `containerApp*`
Modules in [modules/container-platform](../modules/container-platform/README.md). The values below are **proposed** `dev` values (these targets are `no` in the current input). Variables marked *optional* may be left undefined: the module's secure default applies (feature off). Full descriptions, JSON schemas and examples: [container platform README, section 5](../modules/container-platform/README.md#5-environment-variables-and-secrets).

Shared:

| Variable | Proposed `dev` value | Notes |
|---|---|---|
| `LOG_ANALYTICS_WORKSPACE_ID` | resource ID of the workspace | *Optional*. Diagnostics for the registry, environment and apps |

**Container Registry — `containerRegistry`**. Name: `crpike<target.purpose>dev` + 6-char suffix.

| Variable | Proposed `dev` value |
|---|---|
| `CONTAINER_REGISTRY_SKU` | `Standard` (`Premium` for private endpoint, IP rules, CMK, data endpoints, retention) |
| `CONTAINER_REGISTRY_PUBLIC_NETWORK_ACCESS` | `Enabled` |
| `CONTAINER_REGISTRY_ZONE_REDUNDANCY` | `false` |
| `CONTAINER_REGISTRY_ROLE_ASSIGNMENTS` | *optional*, `[{"principalId":"<CI identity object id>","role":"AcrPush"}]` |
| `CONTAINER_REGISTRY_ADMIN_USER_ENABLED`, `_ANONYMOUS_PULL_ENABLED`, `_ALLOWED_IP_RANGES`, `_NETWORK_RULE_BYPASS`, `_DATA_ENDPOINT_ENABLED`, `_ROLE_ASSIGNMENT_MODE`, `_POLICIES`, `_IDENTITY`, `_CUSTOMER_MANAGED_KEY`, `_PRIVATE_ENDPOINT` | *optional*, not set |

**Container Apps environment — `containerAppsEnvironment`**. Name: `cae-pike-dev`; the module creates its delegated subnet `snet-<target.purpose>-cae`.

| Variable | Proposed `dev` value |
|---|---|
| `CONTAINER_APPS_ENVIRONMENT_SUBNET_ADDRESS_PREFIX` | `10.40.8.0/27` |
| `CONTAINER_APPS_ENVIRONMENT_INTERNAL` | `false` |
| `CONTAINER_APPS_ENVIRONMENT_ZONE_REDUNDANT` | `false` |
| `CONTAINER_APPS_ENVIRONMENT_WORKLOAD_PROFILES` | `[{"name":"Consumption","workloadProfileType":"Consumption"}]` |
| `CONTAINER_APPS_ENVIRONMENT_PUBLIC_NETWORK_ACCESS` | `Enabled` |
| `CONTAINER_APPS_ENVIRONMENT_PEER_ENCRYPTION`, `_MTLS`, `_IDENTITY_TYPE`, `_PRIVATE_ENDPOINT`, `_NFS_STORAGES` | *optional*, not set |

**Container Apps — `containerAppPostgresql`, `containerAppBackend`, `containerAppFrontend`, `containerAppRuntime`**. Names: `ca-<target.workload>-<psql|backend|frontend|runtime>-dev` (max 32 characters). One generic module for all four ([container-apps README](../modules/container-platform/container-apps/README.md)).

*What one app = `yes` triggers*

`resourceGroup` *(auto)* → `virtualNetwork` *(auto)* → `keyVault` *(auto)* → `containerAppsEnvironment` *(auto)* → **the app**. *(auto)* = added automatically and created only if it does not exist yet. Several apps `yes` share one environment and one Key Vault. Ordering links: every app waits for `containerRegistry` when it is `yes` (a failed registry blocks the apps); the backend also waits for `postgresql` / `containerAppPostgresql`.

*Everything a Container Apps run needs*

| Name | Kind | Required | Comes from | Notes |
|---|---|---|---|---|
| `RESOURCE_TAGS` | Variable | yes | resource group, all modules | |
| `VNET_ADDRESS_PREFIXES`, `VNET_DNS_SERVERS` | Variable | yes | auto-added VNet | The environment's subnet is carved from it |
| `KEY_VAULT_SKU`, `_SKU_FAMILY`, `_RBAC_AUTHORIZATION`, `_PURGE_PROTECTION`, `_SOFT_DELETE_RETENTION_DAYS`, `_PUBLIC_NETWORK_ACCESS` | Variable | yes | **auto-added Key Vault** | Same values as the [Key Vault section](#key-vault--keyvault); needed even when the vault exists. `_RBAC_AUTHORIZATION` must be `true` (the apps get *Key Vault Secrets User*) |
| `CONTAINER_APPS_ENVIRONMENT_SUBNET_ADDRESS_PREFIX`, `_INTERNAL`, `_ZONE_REDUNDANT`, `_WORKLOAD_PROFILES`, `_PUBLIC_NETWORK_ACCESS` | Variable | yes | auto-added environment | Values in the table above |
| `CONTAINER_REGISTRY_SKU`, `_PUBLIC_NETWORK_ACCESS`, `_ZONE_REDUNDANCY` | Variable | when `containerRegistry` = yes | registry | Needed for `"registry":{"useDeployedRegistry":true}` |
| `CONTAINER_APP_<ROLE>_CONFIG` | Variable | yes, per app | the app | `<ROLE>` = `POSTGRESQL`, `BACKEND`, `FRONTEND`, `RUNTIME`. Single-line JSON (see below) |
| `CONTAINER_APP_<ROLE>_SECRETS` | **Secret** | no | the app | JSON **object** of name → value, e.g. `{"postgres-password":"<value>"}`. Must start with `{`; a plain string fails validation |
| `LOG_ANALYTICS_WORKSPACE_ID` | Variable | no | environment, registry | Diagnostics |

*`CONTAINER_APP_<ROLE>_CONFIG` format* (one line; full schema in [section 3 of the README](../modules/container-platform/container-apps/README.md#3-app-configuration-container_app_role_config), tested examples in [section 5](../modules/container-platform/container-apps/README.md#5-examples-per-purpose)):

```json
{"registry":{"useDeployedRegistry":true},"keyVault":{"useDeployedKeyVault":true},"containers":[{"name":"backend","image":"{registry}/pike-backend:1.0.0","resources":{"cpu":0.5,"memory":"1Gi"},"env":[{"name":"DATABASE_URL","secretRef":"database-url"}]}],"ingress":{"external":true,"targetPort":8000},"secrets":[{"name":"database-url","keyVaultUrl":"{keyVault}/secrets/database-url","identity":"created"}]}
```

`{registry}` and `{keyVault}` are replaced with the registry login server and vault URL of this resource group.

*Before the first successful Container Apps run (outside GitHub)*

1. **Role-assignment permission** for the deployment identity (service principal of the GitHub OIDC app): *Role Based Access Control Administrator* on the resource group, constrained to **AcrPull** and **Key Vault Secrets User** for **Service principals**. Without it every app fails with `roleAssignments/write` denied. Steps: [container-apps README](../modules/container-platform/container-apps/README.md#prerequisite-allow-the-deployment-identity-to-assign-roles).
2. **Key Vault secrets** the configs reference (`database-url`, `runtime-key`, …): add them after the vault exists; needs *Key Vault Secrets Officer* for whoever adds them.
3. **Images** in the registry: `az acr import --name <registry> --source docker.io/library/postgres:16-alpine --image postgres:16-alpine`, and push the application images (`pike-backend`, `pike-frontend`, `pike-runtime`).

### Azure Front Door — `input.json` → `resourceTargets.azureFrontDoor`
`modules/networking/azure-front-door/frontDoor.bicep`. Triggered by `"azureFrontDoor": {"deploy": "yes", ...}`: `resourceGroup` *(auto)* → **`frontDoor`**. `endpoint.deploy` and `waf.deploy` only change what is created. Ordered after `storageAccount`, `appService` and the Container Apps when they are in the run, but **not blocked** when they fail (a warning is shown). Details: [Front Door README](../modules/networking/azure-front-door/README.md).

| Variable | Required | Notes |
|---|---|---|
| `FRONT_DOOR_SKU` | yes | `Standard_AzureFrontDoor` / `Premium_AzureFrontDoor` |
| `RESOURCE_TAGS` | yes | |
| `FRONT_DOOR_ORIGIN_GROUPS` | no | JSON **array**, single line, plain `"` quotes (no `\"`) |
| `FRONT_DOOR_ROUTES` | no | JSON array |
| `FRONT_DOOR_CUSTOM_DOMAINS` | no | JSON array; the domain must be one you own (DNS validation) |
| `FRONT_DOOR_RULE_SETS` | no | JSON array |
| `FRONT_DOOR_WAF_POLICY` | no | JSON object; used when `waf.deploy` = yes |
| `FRONT_DOOR_RESPONSE_TIMEOUT_SECONDS` | no | 16–240 |
| `LOG_ANALYTICS_WORKSPACE_ID` | no | Diagnostics |

---

## 3a. SKU selection at deploy time (`auto`)

The `deploy` job runs a **SKU selection** step after the Azure login and before any resource is deployed ([.github/scripts/select-skus.js](../.github/scripts/select-skus.js)). It checks against **the subscription of the selected GitHub Environment** in `input.json` → `target.location`. Its decisions appear in the run summary under *SKU selection*, and the chosen SKU is written to the inventory CSV.

| Variable value | What happens |
|---|---|
| empty, not defined, or `auto` | The **lowest-cost SKU available to this subscription in the region** is chosen |
| an explicit SKU | It is checked. If it is restricted, incompatible or over quota, that entry fails **before deployment** and the error lists the three cheapest available alternatives |

| Variable | `auto` chooses |
|---|---|
| `VM_WINDOWS_SIZE`, `VM_LINUX_SIZE`, `VM_WINDOWS_SQL_SIZE` | Cheapest size by pay-as-you-go price (Windows prices for Windows VMs, Linux prices for Linux) that is not restricted, matches the image's generation (Gen1/Gen2) and CPU architecture, meets the minimum vCPU/memory below, and fits the remaining vCPU quota (VMs in the same run are counted) |
| `VM_DISK_TYPE` | Cheapest disk type offered in the region: `Standard_LRS`, then `StandardSSD_LRS`, then `Premium_LRS` |
| `VM_OS_DISK_SIZE_GB` | `0` = the image's own disk size (the smallest billing tier the image allows) |
| `POSTGRESQL_SKU` (and `POSTGRESQL_TIER`) | Lowest tier, then fewest vCores, then least memory: Burstable before GeneralPurpose before MemoryOptimized. Burstable is skipped when `POSTGRESQL_HA_MODE` is not `Disabled`. The tier is set to match the SKU |

PostgreSQL also checks that `POSTGRESQL_VERSION` and `POSTGRESQL_STORAGE_SIZE_GB` are offered in the region.

**Optional minimums for `auto` VM sizes** (defaults shown; set them only to change the floor):

| Variable | Default | Reason for the default |
|---|---|---|
| `VM_LINUX_MIN_MEMORY_GB` / `VM_LINUX_MIN_VCPUS` | `0.5` / `1` | Smallest size that runs a minimal Linux server |
| `VM_WINDOWS_MIN_MEMORY_GB` / `VM_WINDOWS_MIN_VCPUS` | `2` / `1` | Windows Server with Desktop Experience needs 2 GB. Use `1` for a Server Core image |
| `VM_WINDOWS_SQL_MIN_MEMORY_GB` / `VM_WINDOWS_SQL_MIN_VCPUS` | `4` / `2` | Microsoft's recommended minimum for SQL Server |

**Runner requirements:** VM prices come from the public Azure Retail Prices API (`https://prices.azure.com`), so the runner needs outbound HTTPS to it (GitHub-hosted runners have it). Without it, `auto` VM entries fail with a clear message, while explicit sizes are still checked for availability. The workflow identity needs read access to the subscription (`Microsoft.Compute/skus/read`, usage and PostgreSQL capabilities), which the *Reader* role covers.

---

## 4. Access requests

### RBAC — `accessRequests.rbac` (`yes` in the current input)

The requestor is always a Microsoft Entra **user**. The person receiving access is the **requestor email** in `input.json` → `accessRequests.rbac.requestorEmail` (currently `SKumarMunis-Hex-adm@pike.com`). The workflow looks up that email in Microsoft Entra ID, so the workflow's Azure identity needs Microsoft Graph read permission.

| Variable | `dev` value | Notes |
|---|---|---|
| `RBAC_SCOPE` | `resourceGroup` | `subscription`, `resourceGroup` or `storageAccount` |
| `RBAC_READER_ROLE_DEFINITION_ID` | `acdd72a7-3385-48ef-bd42-f606fba81ae7` | Built-in Reader role |
| `RBAC_STORAGE_ACCOUNT_NAME` | — | Only when `RBAC_SCOPE` = `storageAccount` |

The role is assigned on the resource group from section 3 (`rg-<target.workload>-dev`).

### PIM — `accessRequests.pim` (`no` in the current input)

The requestor is always a Microsoft Entra **user**. The person receiving the eligible role is the **requestor email** in `input.json` → `accessRequests.pim.requestorEmail`. Set it when `request` is `yes`.

| Variable | `dev` value | Notes |
|---|---|---|
| `PIM_READER_ROLE_DEFINITION_ID` | `acdd72a7-3385-48ef-bd42-f606fba81ae7` *(proposed: Reader)* | |
| `PIM_REQUEST_TYPE` | Owner to provide | `AdminAssign`, `AdminUpdate`, `AdminRemove`, `AdminExtend` or `AdminRenew` |
| `PIM_MAX_DURATION` | Owner to provide | ISO 8601 duration, for example `P90D` (the allowed list is in `pim.bicep`) |
| `PIM_JUSTIFICATION` | Owner to provide | Required |

PIM requests are submitted at subscription scope with `modules/access/pim/pim.bicep`.

---

## 5. Resulting `dev` names (from the current input.json)

| Resource | Name |
|---|---|
| Resource group | `rg-platform-svc-dev` |
| NSG | `nsg-pike-app-dev` |
| Route table | `rt-pike-app-dev` |
| VNet | `vnet-pike-dev` |
| Subnets | `snet-app` (main), `snet-app-agw` (application gateway), `snet-app-psql` (PostgreSQL, created by the PostgreSQL module) |
| Load balancer | `lb-pike-app-dev` |
| Application gateway | `agw-pike-dev` (public IP `pip-agw-pike-dev`) |
| Key Vault | `kvpikeappdev` + 6-char suffix |
| Storage account | `stpikeappdev` + 6-char suffix |
| SQL server / database | `sql-platform-svc-dev-` + 6-char suffix / `app` |
| Azure OpenAI | `oaipikeappdev` + 6-char suffix |
| VM (Windows + SQL) | `vm-pike-sap-app-sql-dev` (computer name `sapappsqldev`) |
| PostgreSQL | `psql-pike-app-dev-` + 6-char suffix |
| Container registry *(when enabled)* | `crpikeappdev` + 6-char suffix |
| Container Apps environment *(when enabled)* | `cae-pike-dev`, subnet `snet-app-cae` |
| Container Apps *(when enabled)* | `ca-platform-svc-backend-dev`, `ca-platform-svc-frontend-dev`, `ca-platform-svc-runtime-dev`, `ca-platform-svc-psql-dev` |
| Recovery Services vault / VM backup policy *(when `resourceTargets.VM_Backup` = yes)* | `rsv-pike-app-dev` / `bkpol-vm-daily` |
