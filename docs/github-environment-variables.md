# GitHub Environment `dev` — Secrets and Variables

`input.json` contains the target environment, the deployment target (`workload`, `system`, `purpose`, `location`), a `yes`/`no` for each resource type, and the RBAC/PIM requests (`yes`/`no` plus the requestor email). Every other value lives in the GitHub Environment named by `input.json` → `environment`.

When `environment` is `dev`, every job runs in the GitHub Environment **`dev`**: it signs in with that environment's secrets and reads that environment's variables. To deploy to `qa`, `uat` or `prod`, create an environment with that name, add the same keys with that environment's values, and change `environment` in `input.json`.

Add everything below in **GitHub → Settings → Environments → `dev`**.

> **Grouped variables.** Each module group is one GitHub variable holding a JSON object (see the table in `Dev_Environment_Variables.md`). `.github/scripts/expand-variables.js` turns each key into the flat name shown in the sections below: group prefix + key in UPPER_SNAKE_CASE, for example `APP_GATEWAY` `{"enableHttp2":true}` gives `APP_GATEWAY_ENABLE_HTTP2`. The `dev` environment holds 40 group variables, 4 Container App variables and the optional `LOG_ANALYTICS_WORKSPACE_ID`. Ten of the group variables are needed only when their targets are `yes`: `BASTION`, `LOGIC_APP`, `DATA_LAKE`, `COMMUNICATION_SERVICES`, `POWER_BI_EMBEDDED`, `FABRIC_CAPACITY`, `AKS`, `FUNCTION_APP`, `MONITOR_ALERTS` and `DRIFT_DETECTION`. `DRIFT_DETECTION` is also read by every drift check. Two repository-level variables, `DRIFT_DETECT_ENABLED` and `DRIFT_DETECT_OPEN_ISSUE`, control drift detection (see the Drift Detection section). `LOG_ANALYTICS_WORKSPACE_ID` is kept flat. The flat names in the sections below are what the workflow and the modules receive after expansion.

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
| `KEY_VAULT_SECRETS` | `modules/security/keyvault.bicep` → `secretValues` | **Optional**. Needed when a Container App config reads a Key Vault secret (`keyVaultUrl`). JSON object of secret name → value, for example `{"runtime-key":"<value>","database-url":"<connection string>"}`. Written into the vault in the same deployment as the vault, before any Container App |
| `MONITOR_ALERTS_WEBHOOKS` | `modules/monitor-alerts/monitorAlerts.bicep` → `webhookReceivers` (`@secure()`) | **Optional**, `monitorAlerts` = yes. JSON object of receiver name → webhook URL, for example `{"teams-ops":"https://<webhook URL>"}`. A secret because the URLs embed tokens |
| `AZURE_BILLING_SCOPE` | `modules/subscription/subscription.bicep` → `billingScope` (`@secure()`) | Only for `subscription.yml`. Resource ID of the invoice section that pays for the new subscription |

---

## 2. Deployment target (in input.json) and tags

The modules build every resource name from naming tokens; see [resource-naming-standard.md](resource-naming-standard.md). Three of those values are set in **`input.json` → `target`**, not as GitHub variables:

| `input.json` key | Current value | Notes |
|---|---|---|
| `target.workload` | `platform-svc` | Must be `int-<system>-<entity>`, `app-<name>`, `platform-svc` or `shared-infra`. Gives the resource group name `rg-<workload>-<env>` and the `workload` tag. |
| `target.system` | `sap` | Source/target system, for example `sap`, `okta` or `fleet`. Used in VM names. |
| `target.purpose` | `app` | One purpose for the whole deployment, used in every resource name (see section 5). Must be 2-11 lowercase letters/digits: no spaces, no hyphens, no uppercase, because it is also part of the Key Vault and storage account names. |
| `target.location` | `eastus` | Azure region for every resource. |

`resourceTargets` holds only `yes`/`no` for each resource type, plus `VM_Backup` (`yes`/`no`) and `azureFrontDoor` (`yes`/`no`).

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
Name: `kvpike<target.purpose>dev<suffix>`: all lowercase, no hyphens, globally unique through a 6-character suffix from `uniqueString(resourceGuid)` (`resourceGuid` = `guid(<resource group ID>, <resource type>, <name seed>)`, declared in the module; the name seed is the resource group tag `pikeNameSeed`, so a re-created resource group gets a new name), 24 characters at most. See [modules/security/README.md](../modules/security/README.md#naming-rules).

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
Name and custom subdomain: `oaipike<target.purpose>dev<suffix>`: all lowercase, no hyphens, globally unique through a 6-character suffix from `uniqueString(resourceGuid)` (`resourceGuid` = `guid(<resource group ID>, <resource type>, <name seed>)`, declared in the module; the name seed is the resource group tag `pikeNameSeed`, so a re-created resource group gets a new name). See [modules/ai/README.md](../modules/ai/README.md#naming-rules).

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

### Log Analytics and Application Insights — `logAnalyticsWorkspace`, `applicationInsights`
Workspace `log-pike-dev` ([README](../modules/log-analytics/README.md)) and workspace-based component `appi-<target.workload>-dev` ([README](../modules/app-insights/README.md)). `applicationInsights` adds the workspace automatically (created only if missing). When `appService` is also `yes`, App Insights runs right after it and connects the web app (connection string, Entra ID telemetry, diagnostic settings). The values below are **proposed** `dev` values.

| Variable | `dev` value | Notes |
|---|---|---|
| `LOG_ANALYTICS_SKU` | `PerGB2018` | |
| `LOG_ANALYTICS_CAPACITY_RESERVATION_GB` | *(not set)* | Only with `CapacityReservation` |
| `LOG_ANALYTICS_RETENTION_DAYS` | `30` | prod e.g. `90` |
| `LOG_ANALYTICS_DAILY_QUOTA_GB` | `1` | `-1` = no cap (prod) |
| `LOG_ANALYTICS_DISABLE_LOCAL_AUTH` | `true` | |
| `LOG_ANALYTICS_PUBLIC_NETWORK_ACCESS_INGESTION` | `Enabled` | |
| `LOG_ANALYTICS_PUBLIC_NETWORK_ACCESS_QUERY` | `Enabled` | |
| `APP_INSIGHTS_APPLICATION_TYPE` | `web` | |
| `APP_INSIGHTS_DISABLE_LOCAL_AUTH` | `true` | |
| `APP_INSIGHTS_PUBLIC_NETWORK_ACCESS_INGESTION` | `Enabled` | |
| `APP_INSIGHTS_PUBLIC_NETWORK_ACCESS_QUERY` | `Enabled` | |
| `APP_INSIGHTS_SAMPLING_PERCENTAGE` | `100` | |
| `APP_INSIGHTS_AGENT_EXTENSION_VERSION` | `~3` | Required when `appService` is `yes` |
| `LOG_ANALYTICS_WORKSPACE_ID` | *(existing, optional)* | When set, App Insights uses that workspace |

### Service Bus — `serviceBus` (variables in GitHub Environment `dev`)
Service Bus reads its variables from the `SERVICE_BUS` group in the main GitHub Environment `dev`, like every other module. It deploys in the main job, into the same resource group. Details and JSON shapes: [Service Bus README](../modules/service-bus/README.md).

| Variable (`dev`) | Proposed value | Notes |
|---|---|---|
| `SERVICE_BUS_SKU` | `Standard` | `Premium` for a private endpoint |
| `SERVICE_BUS_PUBLIC_NETWORK_ACCESS` | `Enabled` | |
| `SERVICE_BUS_CAPACITY` | *(not set)* | Premium only |
| `SERVICE_BUS_ZONE_REDUNDANT` | *(not set)* | Premium only |
| `SERVICE_BUS_QUEUES` | *(optional)* | JSON array |
| `SERVICE_BUS_TOPICS` | *(optional)* | JSON array |
| `SERVICE_BUS_GRANTS` | *(optional)* | JSON array |
| `SERVICE_BUS_PRIVATE_ENDPOINT_SUBNET_ID` / `SERVICE_BUS_PRIVATE_DNS_ZONE_ID` | *(not set)* | Premium only |
| `LOG_ANALYTICS_WORKSPACE_ID` | *(optional)* | Diagnostics |

### Data Factory — `dataFactory`
Variables from the `DATA_FACTORY` group. Details: [Data Factory README](../modules/data-factory/README.md).

| Variable (`dev`) | Proposed value | Notes |
|---|---|---|
| `DATA_FACTORY_PUBLIC_NETWORK_ACCESS` | `Enabled` | `Enabled` / `Disabled` |
| `DATA_FACTORY_MANAGED_VIRTUAL_NETWORK` | `true` | Managed VNet + AutoResolve integration runtime |
| `DATA_FACTORY_DATA_LAKE_STORAGE_ACCOUNT_NAME` | *(optional)* | Storage account in the same resource group; managed private endpoints are created Pending and must be approved |
| `DATA_FACTORY_PRIVATE_ENDPOINT_SUBNET_ID` | *(not set)* | Private endpoints `dataFactory` + `portal` |
| `DATA_FACTORY_PRIVATE_DNS_ZONE_ID` / `DATA_FACTORY_PORTAL_PRIVATE_DNS_ZONE_ID` | *(not set)* | Required with the subnet ID |
| `LOG_ANALYTICS_WORKSPACE_ID` | *(optional)* | Diagnostics |

### NAT gateway — `natGateway` (added automatically for `databricks`)
Variables from the `NAT_GATEWAY` group. Details: [networking README](../modules/networking/README.md#7-nat-gateway--natgatewaybicep).

| Variable (`dev`) | Proposed value | Notes |
|---|---|---|
| `NAT_GATEWAY_IDLE_TIMEOUT_IN_MINUTES` | `4` | 4–120 |
| `NAT_GATEWAY_PUBLIC_IP_ZONES` | *(not set)* | `["1","2","3"]` = zone-redundant IP |
| `LOG_ANALYTICS_WORKSPACE_ID` | *(optional)* | Diagnostics (metrics) |

### Databricks — `databricks`
Variables from the `DATABRICKS` group. Deployed only while the workspace does not exist. Details: [Databricks README](../modules/databricks/README.md).

| Variable (`dev`) | Proposed value | Notes |
|---|---|---|
| `DATABRICKS_SKU` | `premium` | `premium` / `standard` / `trial` |
| `DATABRICKS_PUBLIC_NETWORK_ACCESS` | `Enabled` | |
| `DATABRICKS_NO_PUBLIC_IP` | `true` | Secure cluster connectivity |
| `DATABRICKS_HOST_SUBNET_ADDRESS_PREFIX` | `10.40.5.0/24` | Set both prefixes for VNet injection (/26 or larger) |
| `DATABRICKS_CONTAINER_SUBNET_ADDRESS_PREFIX` | `10.40.6.0/24` | |
| `LOG_ANALYTICS_WORKSPACE_ID` | *(optional)* | Diagnostics |

### Event Grid — `eventGrid`
Variables from the `EVENT_GRID` group. Details: [Event Grid README](../modules/event-grid/README.md).

| Variable (`dev`) | Proposed value | Notes |
|---|---|---|
| `EVENT_GRID_PUBLIC_NETWORK_ACCESS` | `Enabled` | |
| `EVENT_GRID_ALLOWED_IP_RANGES` | `[]` | JSON array; empty = every address |
| `EVENT_GRID_INPUT_SCHEMA` | *(not set)* | Default `EventGridSchema` |
| `EVENT_GRID_DISABLE_LOCAL_AUTH` | *(not set)* | Default `true` |
| `EVENT_GRID_GRANTS` | *(optional)* | `[{"principalId":"<object id>"}]` |
| `EVENT_GRID_PRIVATE_ENDPOINT_SUBNET_ID` / `EVENT_GRID_PRIVATE_DNS_ZONE_ID` | *(not set)* | Zone required with the subnet ID |
| `LOG_ANALYTICS_WORKSPACE_ID` | *(optional)* | Diagnostics |

### Redis (Azure Managed Redis) — `redis`
Variables from the `REDIS` group. Details: [Redis README](../modules/redis/README.md).

| Variable (`dev`) | Proposed value | Notes |
|---|---|---|
| `REDIS_SKU` | `Balanced_B0` | |
| `REDIS_HIGH_AVAILABILITY` | `false` | Can be turned on later, never off |
| `REDIS_PUBLIC_NETWORK_ACCESS` | `Enabled` | Entra ID always required |
| `REDIS_EVICTION_POLICY` / `REDIS_CLUSTERING_POLICY` | *(not set)* | Defaults `VolatileLRU` / `OSSCluster` |
| `REDIS_ACCESS_PRINCIPAL_IDS` | *(optional)* | JSON array of managed identity object IDs |
| `REDIS_PRIVATE_ENDPOINT_SUBNET_ID` / `REDIS_PRIVATE_DNS_ZONE_ID` | *(not set)* | Zone required with the subnet ID |
| `LOG_ANALYTICS_WORKSPACE_ID` | *(optional)* | Diagnostics |

### Azure Bastion — `bastion`
Variables from the `BASTION` group. Details: [Bastion README](../modules/bastion/README.md). Needs a VNet: the workflow adds `vnet-pike-<env>` automatically and deploys it first (created when missing), unless `BASTION_VIRTUAL_NETWORK_RESOURCE_ID` names an existing VNet (then `vnet-pike-<env>` is *not needed*). Boolean features are sent per SKU and never as `null` (Test_6 fix).

| Variable (`dev`) | Proposed value | Notes |
|---|---|---|
| `BASTION_SKU` | `Standard` | `Developer` / `Basic` / `Standard` / `Premium` |
| `BASTION_VIRTUAL_NETWORK_RESOURCE_ID` | `""` | Empty: `vnet-pike-dev` in `rg-<workload>-dev`. Set an existing VNet ID to deploy into that VNet's resource group |
| `BASTION_SUBNET_ADDRESS_PREFIX` | `10.40.7.0/26` | AzureBastionSubnet, /26 or larger, free range in `10.40.0.0/16`. Empty: the subnet must already exist |
| `BASTION_DEPLOY_NETWORK_SECURITY_GROUP` | `true` | `nsg-pike-bas-dev` with the full Bastion rule set |
| `BASTION_ALLOWED_SOURCE_ADDRESS_PREFIXES` | `[]` | Empty: `Internet` |
| `BASTION_SCALE_UNITS` | `2` | Standard and Premium |
| `BASTION_ENABLE_TUNNELING` / `_IP_CONNECT` / `_SHAREABLE_LINK` / `_FILE_COPY` | `true` / `false` / `false` / `false` | Standard and Premium |
| `BASTION_DISABLE_COPY_PASTE` / `BASTION_ENABLE_KERBEROS` | `false` / `false` | |
| `BASTION_ENABLE_PRIVATE_ONLY` / `BASTION_ENABLE_SESSION_RECORDING` | `false` / `false` | Premium only |
| `BASTION_PUBLIC_IP_ZONES` | `[]` | Fixed at creation |
| `LOG_ANALYTICS_WORKSPACE_ID` | *(optional)* | Diagnostics |

### Logic App (Consumption) — `logicApp`
Variables from the `LOGIC_APP` group. Details: [Logic App README](../modules/logic-app/README.md). Created once; an existing workflow is never re-applied. Logic Apps Standard is not provided.

| Variable (`dev`) | Proposed value | Notes |
|---|---|---|
| `LOGIC_APP_STATE` | `Enabled` | |
| `LOGIC_APP_IDENTITY_TYPE` / `LOGIC_APP_USER_ASSIGNED_IDENTITY_ID` | `SystemAssigned` / `""` | ID required with `UserAssigned` |
| `LOGIC_APP_ALLOWED_CALLER_IP_RANGES` | `[]` | Empty: only other Logic Apps can call; run history contents hidden |
| `LOGIC_APP_DEFINITION` / `LOGIC_APP_DEFINITION_PARAMETERS` | `{}` / `{}` | Empty: blank workflow. No secrets in parameters |
| `LOGIC_APP_INTEGRATION_ACCOUNT_ID` | `""` | |
| `LOG_ANALYTICS_WORKSPACE_ID` | *(optional)* | Diagnostics |

### Data Lake (ADLS Gen2) — `dataLake`
Variables from the `DATA_LAKE` group. Details: [Data Lake README](../modules/data-lake/README.md). A separate module from `storageAccount` (hierarchical namespace on).

| Variable (`dev`) | Proposed value | Notes |
|---|---|---|
| `DATA_LAKE_SKU` | `Standard_LRS` | Premium SKUs give a premium (BlockBlobStorage) lake |
| `DATA_LAKE_PUBLIC_NETWORK_ACCESS` | `Enabled` | `Disabled`: private endpoints only |
| `DATA_LAKE_ACCESS_TIER` | `Hot` | |
| `DATA_LAKE_FILE_SYSTEMS` | `["raw","curated"]` | |
| `DATA_LAKE_NETWORK_DEFAULT_ACTION` / `DATA_LAKE_NETWORK_BYPASS` | `Deny` / `AzureServices` | |
| `DATA_LAKE_ALLOWED_IP_RANGES` / `DATA_LAKE_ALLOWED_SUBNET_IDS` | `[]` / `[]` | No /31 |
| `DATA_LAKE_ALLOW_SHARED_KEY_ACCESS` / `DATA_LAKE_INFRASTRUCTURE_ENCRYPTION` | `false` / `true` | Entra ID only; double encryption |
| `DATA_LAKE_SOFT_DELETE_RETENTION_DAYS` | `7` | 0 = off |
| `DATA_LAKE_GRANTS` | `[]` | `[{"principalId":"<object id>","role":"StorageBlobDataContributor"}]` |
| `DATA_LAKE_PRIVATE_ENDPOINT_SUBNET_ID` / `DATA_LAKE_BLOB_PRIVATE_DNS_ZONE_ID` / `DATA_LAKE_DFS_PRIVATE_DNS_ZONE_ID` | `""` | Both zones required with the subnet ID |
| `LOG_ANALYTICS_WORKSPACE_ID` | *(optional)* | Diagnostics |

### Azure Communication Services — `communicationServices`
Variables from the `COMMUNICATION_SERVICES` group. Details: [Communication Services README](../modules/communication-services/README.md). Email Communication Services is created only with `deployEmailService` = `true`.

| Variable (`dev`) | Proposed value | Notes |
|---|---|---|
| `COMMUNICATION_SERVICES_DATA_LOCATION` | `United States` | Fixed at creation; not an Azure region |
| `COMMUNICATION_SERVICES_DISABLE_LOCAL_AUTH` | `true` | Entra ID only |
| `COMMUNICATION_SERVICES_IDENTITY_TYPE` / `_USER_ASSIGNED_IDENTITY_IDS` | `None` / `[]` | |
| `COMMUNICATION_SERVICES_PUBLIC_NETWORK_ACCESS` | `""` | Empty: Azure default |
| `COMMUNICATION_SERVICES_GRANTS` | `[]` | Sender identities → Communication and Email Service Owner |
| `COMMUNICATION_SERVICES_DEPLOY_EMAIL_SERVICE` | `false` | `true` adds the email service |
| `COMMUNICATION_SERVICES_AZURE_MANAGED_DOMAIN` | `true` | With email |
| `COMMUNICATION_SERVICES_CUSTOM_DOMAIN_NAME` / `_LINK_CUSTOM_DOMAIN` | `""` / `false` | Link only after DNS verification |
| `COMMUNICATION_SERVICES_USER_ENGAGEMENT_TRACKING` | `Disabled` | |
| `LOG_ANALYTICS_WORKSPACE_ID` | *(optional)* | Diagnostics |

### Power BI Embedded — `powerBiEmbedded`
Variables from the `POWER_BI_EMBEDDED` group. Details: [Power BI README](../modules/power-bi/README.md). Azure capacity only; workspaces, reports, semantic models and tenant settings are Power BI objects.

| Variable (`dev`) | Proposed value | Notes |
|---|---|---|
| `POWER_BI_EMBEDDED_SKU` | `A1` | `A1`-`A8` |
| `POWER_BI_EMBEDDED_ADMINISTRATORS` | *(owner to provide)* | JSON array of UPNs / service principal object IDs, same tenant |
| `POWER_BI_EMBEDDED_GRANTS` | `[]` | Azure Contributor on the capacity |
| `LOG_ANALYTICS_WORKSPACE_ID` | *(optional)* | Engine logs and metrics |

### Microsoft Fabric capacity — `fabricCapacity`
Variables from the `FABRIC_CAPACITY` group. Details: [Fabric README](../modules/fabric/README.md). Azure capacity only; workspaces and items are created in Fabric. Needs `Microsoft.Fabric` registered and Fabric CU quota in the region.

| Variable (`dev`) | Proposed value | Notes |
|---|---|---|
| `FABRIC_CAPACITY_SKU` | `F2` | `F2`-`F2048` |
| `FABRIC_CAPACITY_ADMINISTRATORS` | *(owner to provide)* | JSON array: UPNs for users, object IDs for service principals, same tenant |
| `FABRIC_CAPACITY_GRANTS` | `[]` | Azure Contributor on the capacity |

### Azure Kubernetes Service — `aks`
Variables from the `AKS` group. Details: [AKS README](../modules/aks/README.md). Srinadh's and Joel's AKS modules merged. The nodes use `AKS_SUBNET_ID`, or `snet-<purpose>-aks` created in `vnet-pike-<env>`; the VNet is added only in that case.

| Variable (`dev`) | Proposed value | Notes |
|---|---|---|
| `AKS_SKU_TIER` | `Free` | **Required.** `Standard` recommended for prod |
| `AKS_SYSTEM_NODE_VM_SIZE` | `Standard_D2s_v5` | **Required** |
| `AKS_KUBERNETES_VERSION` | `""` | Minor version, for example `1.33`; empty = AKS default |
| `AKS_SYSTEM_NODE_MIN_COUNT` / `_MAX_COUNT` | `1` / `3` | Autoscaler range |
| `AKS_SYSTEM_NODE_OS_SKU` / `AKS_MAX_PODS` | `""` / `250` | |
| `AKS_AVAILABILITY_ZONES` / `AKS_USER_NODE_POOLS` | `[]` / `[]` | Zones fixed at creation; user pools as JSON array |
| `AKS_SUBNET_ID` / `AKS_SUBNET_ADDRESS_PREFIX` | `""` / `10.40.16.0/24` | One of the two is required |
| `AKS_NETWORK_DATAPLANE` / `AKS_NETWORK_POLICY` | `cilium` / `cilium` | |
| `AKS_POD_CIDR` / `AKS_SERVICE_CIDR` / `AKS_DNS_SERVICE_IP` | `10.244.0.0/16` / `172.16.0.0/16` / `172.16.0.10` | Outside the VNet; DNS IP inside the service CIDR |
| `AKS_OUTBOUND_TYPE` | `loadBalancer` | Or `userAssignedNATGateway` / `userDefinedRouting`; fixed at creation |
| `AKS_NAT_GATEWAY_RESOURCE_ID` / `AKS_ROUTE_TABLE_RESOURCE_ID` | `""` / `""` | For the subnet this module creates |
| `AKS_PRIVATE_CLUSTER` / `AKS_AUTHORIZED_IP_RANGES` | `false` / `[]` | Empty ranges on a public API server = any source (notice; warning in prod) |
| `AKS_DISABLE_LOCAL_ACCOUNTS` / `AKS_ADMIN_GROUP_OBJECT_IDS` | `true` / `[]` | Entra ID group object IDs |
| `AKS_CONTAINER_REGISTRY_RESOURCE_ID` | `""` | AcrPull for the kubelet identity |
| `AKS_UPGRADE_CHANNEL` / `AKS_NODE_OS_UPGRADE_CHANNEL` | `patch` / `NodeImage` | |
| `AKS_ENABLE_MAINTENANCE_WINDOW` / `_MAINTENANCE_DAY` / `_START_TIME` / `_DURATION_HOURS` / `_UTC_OFFSET` | `true` / `Sunday` / `00:00` / `4` / `+00:00` | |
| `AKS_ENABLE_IMAGE_CLEANER` / `AKS_IMAGE_CLEANER_INTERVAL_HOURS` | `true` / `168` | |
| `AKS_ENABLE_KEY_VAULT_SECRETS_PROVIDER` / `AKS_ENABLE_AZURE_POLICY` / `AKS_ENABLE_DEFENDER` | `true` / `true` / `false` | Defender needs the workspace |
| `AKS_DIAGNOSTIC_LOG_CATEGORIES` | `["kube-audit-admin","guard","cluster-autoscaler"]` | |
| `LOG_ANALYTICS_WORKSPACE_ID` | *(optional)* | Diagnostics, Defender |

### Azure Function App (Flex Consumption) — `functionApp`
Variables from the `FUNCTION_APP` group. Details: [Function App README](../modules/function-app/README.md). Infrastructure only; the application pipeline publishes the code. The VNet is added only when the module creates `snet-<purpose>-func`.

| Variable (`dev`) | Proposed value | Notes |
|---|---|---|
| `FUNCTION_APP_RUNTIME_NAME` / `FUNCTION_APP_RUNTIME_VERSION` | `dotnet-isolated` / `10.0` | **Required** |
| `FUNCTION_APP_INSTANCE_MEMORY_MB` / `FUNCTION_APP_MAXIMUM_INSTANCE_COUNT` | `2048` / `40` | 512 / 2048 / 4096; 1-1000 |
| `FUNCTION_APP_ALWAYS_READY` / `FUNCTION_APP_ZONE_REDUNDANT` | `[]` / `false` | |
| `FUNCTION_APP_STORAGE_SKU` | `Standard_LRS` | Host storage (ZRS with zone redundancy) |
| `FUNCTION_APP_PUBLIC_NETWORK_ACCESS` / `FUNCTION_APP_ALLOWED_IP_RANGES` | `Enabled` / `[]` | Deny by default: empty = no public caller |
| `FUNCTION_APP_SUBNET_ID` / `FUNCTION_APP_SUBNET_ADDRESS_PREFIX` | `""` / `10.40.9.0/27` | Delegated to `Microsoft.App/environments`, /27 or larger; both empty = no VNet integration |
| `FUNCTION_APP_APPLICATION_INSIGHTS_RESOURCE_ID` | `""` | Telemetry with Entra ID authentication |
| `FUNCTION_APP_APP_SETTINGS` | `{}` | No secrets: use Key Vault references |
| `LOG_ANALYTICS_WORKSPACE_ID` | *(optional)* | Diagnostics |

### Azure Monitor Alerts — `monitorAlerts`
Variables from the `MONITOR_ALERTS` group, plus the optional secret `MONITOR_ALERTS_WEBHOOKS`. Details, rule formats and examples: [Monitor Alerts README](../modules/monitor-alerts/README.md).

| Variable (`dev`) | Proposed value | Notes |
|---|---|---|
| `MONITOR_ALERTS_DEPLOY_ACTION_GROUP` | `true` | `false`: notify existing action groups only |
| `MONITOR_ALERTS_ACTION_GROUP_SHORT_NAME` | `""` | ≤ 12; empty = `pike<purpose><env>` cut to 12 |
| `MONITOR_ALERTS_EMAIL_RECEIVERS` | `[]` | Team distribution list recommended |
| `MONITOR_ALERTS_EXISTING_ACTION_GROUP_IDS` | `[]` | Action group resource IDs |
| `MONITOR_ALERTS_METRIC_ALERTS` / `_LOG_ALERTS` / `_ACTIVITY_LOG_ALERTS` | `[]` / `[]` / `[]` | Rule lists; rule names `alert-pike-<purpose>-<name>-<env>` |

### Drift Detection — `driftDetection` and `drift-detect.yml`
Variables from the `DRIFT_DETECTION` group. Details and set-up: [Drift Detection README](../modules/drift-detection/README.md). The group is read both when the identity is deployed and by every drift check.

| Variable (`dev`) | Proposed value | Notes |
|---|---|---|
| `DRIFT_DETECTION_CLIENT_ID` | `""` | Client ID of `id-drift-pike-dev` (module output). Empty: drift checks sign in with `AZURE_CLIENT_ID` |
| `DRIFT_DETECTION_READER_SCOPE` | `resourceGroup` | `subscription` for VM / PostgreSQL SKU checks and other resource groups |
| `DRIFT_DETECTION_WHAT_IF_ROLE_DEFINITION_ID` | `""` | Empty: the custom role is created (Owner / User Access Administrator) |
| `DRIFT_DETECTION_FEDERATED_SUBJECT` | `""` | Only for a customized GitHub OIDC subject |
| `DRIFT_DETECTION_IGNORED_CHANGES` | `[]` | `[{"resourceType":"…","path":"…","reason":"…"}]` |

**Repository variables** (Settings → Secrets and variables → Actions → *Variables*, repository level, not in `dev`):

| Variable | Proposed value | Notes |
|---|---|---|
| `DRIFT_DETECT_ENABLED` | *(unset)* | `true` turns on the weekly drift check (Mondays 04:00 UTC) |
| `DRIFT_DETECT_OPEN_ISSUE` | *(unset)* | `true` opens / updates / closes the issue "PIKE drift detected" |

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
| `CONTAINER_REGISTRY_IMPORTS` | *optional* (key `imports` of `CONTAINER_REGISTRY`), images the workflow imports into the registry after deploying it: `[{"source":"docker.io/library/postgres:16-alpine","image":"postgres:16-alpine"}]` |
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
2. **Key Vault secrets** the configs reference (`database-url`, `runtime-key`, …): put them in the GitHub secret `KEY_VAULT_SECRETS` (for example `{"runtime-key":"<value>","database-url":"<connection string>"}`). The workflow writes them into the vault when it deploys the Key Vault, before the apps. Nobody adds them by hand.
3. **Images** in the registry: public images (for example `postgres:16-alpine`) are imported by the workflow when they are listed in `CONTAINER_REGISTRY` → `imports`; the application images (`pike-backend`, `pike-frontend`, `pike-runtime`) are pushed by the application build, or imported the same way from another registry.

### Azure Front Door — `input.json` → `resourceTargets.azureFrontDoor`
`modules/networking/azure-front-door/frontDoor.bicep`. Triggered by `"azureFrontDoor": "yes"`: `resourceGroup` *(auto)* → **`frontDoor`**. The endpoint and the WAF policy are always deployed with it. Ordered after `storageAccount`, `appService` and the Container Apps when they are in the run, but **not blocked** when they fail (a warning is shown). Details: [Front Door README](../modules/networking/azure-front-door/README.md).

| Variable | Required | Notes |
|---|---|---|
| `FRONT_DOOR_SKU` | yes | `Standard_AzureFrontDoor` / `Premium_AzureFrontDoor` |
| `RESOURCE_TAGS` | yes | |
| `FRONT_DOOR_ORIGIN_GROUPS` | no | JSON **array**, single line, plain `"` quotes (no `\"`) |
| `FRONT_DOOR_ROUTES` | no | JSON array |
| `FRONT_DOOR_CUSTOM_DOMAINS` | no | JSON array; the domain must be one you own (DNS validation) |
| `FRONT_DOOR_RULE_SETS` | no | JSON array |
| `FRONT_DOOR_WAF_POLICY` | no | JSON object; the WAF policy is always deployed with Front Door |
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

**Runner requirements:** VM prices come from the public Azure Retail Prices API (`https://prices.azure.com`), so the self-hosted runner needs outbound HTTPS to it. Without it, `auto` VM entries fail with a clear message, while explicit sizes are still checked for availability. The workflow identity needs read access to the subscription (`Microsoft.Compute/skus/read`, usage and PostgreSQL capabilities), which the *Reader* role covers.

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

In GitHub these are keys of the `RBAC_CONFIG` group: `scope`, `readerRoleDefinitionId`, `storageAccountName`.

### PIM — `accessRequests.pim` (`no` in the current input)

The requestor is always a Microsoft Entra **user**. The person receiving the eligible role is the **requestor email** in `input.json` → `accessRequests.pim.requestorEmail`. Set it when `request` is `yes`.

| Variable | `dev` value | Notes |
|---|---|---|
| `PIM_READER_ROLE_DEFINITION_ID` | `acdd72a7-3385-48ef-bd42-f606fba81ae7` *(proposed: Reader)* | |
| `PIM_REQUEST_TYPE` | Owner to provide | `AdminAssign`, `AdminUpdate`, `AdminRemove`, `AdminExtend` or `AdminRenew` |
| `PIM_MAX_DURATION` | Owner to provide | ISO 8601 duration, for example `P90D` (the allowed list is in `pim.bicep`) |
| `PIM_JUSTIFICATION` | Owner to provide | Required |
| `PIM_CLIENT_ID` | `""` | Client ID of `id-pim-pike-dev` ([pimIdentity.bicep](../modules/access/pim/README.md)). Empty: the request is submitted with `AZURE_CLIENT_ID` |
| `PIM_ROLE_POLICIES` | `{"acdd72a7-3385-48ef-bd42-f606fba81ae7":{"name":"Reader","maxDuration":"P90D","ticketPattern":"[A-Z][A-Z0-9]+-[0-9]+"}}` *(proposed)* | [Per-role rules](../modules/access/pim/README.md#per-role-rules): allowed roles, maximum duration, ticket number. Not set: the rules are not checked |

PIM requests are submitted at subscription scope with `modules/access/pim/pim.bicep`.

In GitHub these are keys of the `RBAC_CONFIG` group: `pimReaderRoleDefinitionId`, `pimRequestType`, `pimMaxDuration`, `pimJustification`, `pimClientId`, `pimRolePolicies`.

### Azure subscription — `subscriptionRequest` and `subscription.yml`

Variables from the `SUBSCRIPTION` group, read only by the workflow *PIKE Azure Subscription Creation*. Details: [Subscription README](../modules/subscription/README.md).

| Variable | `dev` value | Notes |
|---|---|---|
| `SUBSCRIPTION_MANAGEMENT_GROUP_ID` | Owner to provide | ID (name) of the management group |
| `SUBSCRIPTION_WORKLOAD_TYPE` | Owner to provide | `DevTest` or `Production` |
| `SUBSCRIPTION_OWNER_ROLE_DEFINITION_ID` | Owner to provide | Role GUID for `subscriptionRequest.ownerEmail` |
| `SUBSCRIPTION_DISPLAY_NAME` | `""` | Empty: `sub-pike-<workload>-<env>` |
| `SUBSCRIPTION_ROLE_ASSIGNMENTS` | `[]` | `[{"principalId":"…","principalType":"Group","roleDefinitionGuid":"…"}]` |
| `SUBSCRIPTION_CLIENT_ID` | `""` | Separate identity with the billing role. Empty: `AZURE_CLIENT_ID` |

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
| Data factory *(when enabled)* | `adf-pike-app-dev-` + 6-char suffix |
| NAT gateway *(when enabled, or with Databricks)* | `ng-pike-dev`, public IP `pip-ng-pike-dev` |
| Databricks *(when enabled)* | `dbw-pike-app-dev`, managed RG `rg-platform-svc-dev-dbw-managed`, NSG `nsg-pike-app-dbw-dev`, subnets `snet-app-dbw-host` / `snet-app-dbw-container` |
| Event Grid topic *(when enabled)* | `evgt-pike-app-dev-` + 6-char suffix |
| Azure Managed Redis *(when enabled)* | `redis-pike-app-dev-` + 6-char suffix |
| Bastion *(when enabled)* | `bas-pike-dev`, public IP `pip-bas-pike-dev`, NSG `nsg-pike-bas-dev`, subnet `AzureBastionSubnet` |
| Logic App *(when enabled)* | `logic-pike-app-dev` |
| Data Lake *(when enabled)* | `dlspikeappdev` + 6-char suffix |
| Communication Services *(when enabled)* | `acs-pike-app-dev-` + 6-char suffix (email service `ecs-pike-app-dev-` + same suffix when requested) |
| Power BI Embedded capacity *(when enabled)* | `pbipikeappdev` + 6-char suffix |
| Fabric capacity *(when enabled)* | `fcpikeappdev` + 6-char suffix |
