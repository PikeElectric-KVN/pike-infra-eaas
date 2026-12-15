# Dev Environment Variables and Their Values

GitHub Environment: **dev** (all modules, including Service Bus). Existing values are transcribed exactly as provided. Rows marked *proposed* or *Not set* come from the repo's `docs/github-environment-variables.md`. Secrets are not listed here.

## To Add Now

The 29 GitHub variables to create in `dev`: 25 module groups (JSON objects) and 4 Container App configs (one per app). `LOG_ANALYTICS_WORKSPACE_ID` is optional and not in this list.

| S.No | GitHub Variable | Value |
|---|---|---|
| 1 | `RBAC_CONFIG` | `{"pimReaderRoleDefinitionId":"acdd72a7-3385-48ef-bd42-f606fba81ae7","readerRoleDefinitionId":"acdd72a7-3385-48ef-bd42-f606fba81ae7","scope":"resourceGroup"}` |
| 2 | `AZURE_CONTEXT` | `{"tags":{"owner":"<owner>","cost-center":"<cost-center>","data-class":"<data-class>","ManagedBy":"Bicep"}}` |
| 3 | `VIRTUAL_NETWORK` | `{"addressPrefixes":["10.40.0.0/16"],"dnsServers":[]}` |
| 4 | `SUBNET` | `{"addressPrefix":"10.40.1.0/24","privateEndpointNetworkPolicies":"Enabled","privateLinkServiceNetworkPolicies":"Enabled","serviceEndpoints":[]}` |
| 5 | `ROUTE_TABLE` | `{"disableBgpPropagation":false,"routes":[]}` |
| 6 | `NSG` | `{"securityRules":[]}` |
| 7 | `APP_GATEWAY` | `{"backendHttpSettings":[{"name":"http-settings-80","port":80,"protocol":"Http","requestTimeout":30,"cookieBasedAffinity":"Disabled","probeName":"probe-http"}],"backendPools":[{"name":"backend-pool-001","backendAddresses":[]}],"enableHttp2":true,"frontendPorts":[{"name":"port-http-80","port":80}],"healthProbes":[{"name":"probe-http","protocol":"Http","host":"127.0.0.1","path":"/health","interval":30,"timeout":30,"unhealthyThreshold":3,"statusCodes":["200-399"]}],"listeners":[{"name":"listener-public-http","frontendIPConfigurationName":"frontend-public","frontendPortName":"port-http-80","protocol":"Http"},{"name":"listener-private-http","frontendIPConfigurationName":"frontend-private","frontendPortName":"port-http-80","protocol":"Http"}],"maxCapacity":5,"minCapacity":2,"privateFrontendIp":"10.40.2.10","routingRules":[{"name":"rule-public-http","priority":100,"listenerName":"listener-public-http","backendPoolName":"backend-pool-001","httpSettingName":"http-settings-80"},{"name":"rule-private-http","priority":101,"listenerName":"listener-private-http","backendPoolName":"backend-pool-001","httpSettingName":"http-settings-80"}],"sku":"Standard_v2","subnetAddressPrefix":"10.40.2.0/24"}` |
| 8 | `LOAD_BALANCER` | `{"backendPools":[{"name":"backend-pool-001","addresses":[]}],"frontends":[{"name":"frontend-private-001","privateIp":"10.40.1.10"}],"probes":[{"name":"probe-tcp-80","protocol":"Tcp","port":80,"intervalInSeconds":15,"numberOfProbes":2}],"rules":[{"name":"rule-tcp-80","frontendName":"frontend-private-001","backendPoolName":"backend-pool-001","probeName":"probe-tcp-80","protocol":"Tcp","frontendPort":80,"backendPort":80,"idleTimeoutInMinutes":4,"enableFloatingIp":false,"enableTcpReset":true}],"sku":"Standard","tier":"Regional"}` |
| 9 | `KEY_VAULT` | `{"publicNetworkAccess":"Enabled","purgeProtection":true,"rbacAuthorization":true,"sku":"standard","skuFamily":"A","softDeleteRetentionDays":7}` |
| 10 | `STORAGE_ACCOUNT` | `{"accessTier":"Hot","allowBlobPublicAccess":false,"allowSharedKeyAccess":true,"blobServiceName":"default","containerNames":["appdata"],"containerPublicAccess":"None","httpsOnly":true,"kind":"StorageV2","minTlsVersion":"TLS1_2","publicNetworkAccess":"Enabled","sku":"Standard_LRS"}` |
| 11 | `AZURE_SQL` | `{"adminUsername":"pikehexsqladmin","capacity":5,"maxSizeGb":2,"minTlsVersion":"1.2","publicNetworkAccess":"Disabled","sku":"Basic","tier":"Basic","version":"12"}` |
| 12 | `AZURE_OPENAI` | `{"publicNetworkAccess":"Enabled","sku":"S0"}` |
| 13 | `VM_COMMON` | `{"adminUsername":"azureadmin","bootDiagnosticsEnabled":true,"diskType":"StandardSSD_LRS","osDiskSizeGb":128,"privateIpAllocationMethod":"Dynamic"}` |
| 14 | `VM_LINUX` | `{"image":"Canonical:ubuntu-24_04-lts:server:latest","size":"Standard_B2ats_v2"}` |
| 15 | `VM_WINDOWS` | `{"image":"MicrosoftWindowsServer:WindowsServer:2022-datacenter-azure-edition:latest","size":"Standard_B2als_v2"}` |
| 16 | `VM_WINDOWS_SQL` | `{"image":"MicrosoftSQLServer:SQL2022-WS2022:sqldev-gen2:latest","size":"Standard_D2as_v5"}` |
| 17 | `BACKUP` | `{"storageRedundancy":"LocallyRedundant","policyType":"Enhanced","scheduleTime":"01:00","timeZone":"UTC","dailyRetentionDays":14,"instantRestoreDays":2}` |
| 18 | `POSTGRESQL` | `{"adminUsername":"pikehexpgadmin","backupRetentionDays":7,"geoRedundantBackup":"Disabled","haMode":"Disabled","privateDnsZoneName":"privatelink.postgres.database.azure.com","sku":"Standard_D2ads_v5","storageSizeGb":32,"subnetAddressPrefix":"10.40.3.0/28","tier":"GeneralPurpose","version":"15"}` |
| 19 | `APP_SERVICE` | `{"allowedIpRanges":[],"alwaysOn":true,"appSettings":{},"minTlsVersion":"1.2","planCapacity":1,"planSku":"B1","publicNetworkAccess":"Enabled","routeAllTraffic":true,"runtime":"DOTNETCORE\|8.0","subnetAddressPrefix":"10.0.20.0/24","zoneRedundant":false}` |
| 20 | `LOG_ANALYTICS` | `{"dailyQuotaGb":1,"retentionDays":30,"sku":"PerGB2018","disableLocalAuth":true,"publicNetworkAccessIngestion":"Enabled","publicNetworkAccessQuery":"Enabled"}` |
| 21 | `APP_INSIGHTS` | `{"applicationType":"web","samplingPercentage":100,"disableLocalAuth":true,"publicNetworkAccessIngestion":"Enabled","publicNetworkAccessQuery":"Enabled","agentExtensionVersion":"~3"}` |
| 22 | `CONTAINER_REGISTRY` | `{"sku":"Standard","publicNetworkAccess":"Enabled","zoneRedundancy":false}` |
| 23 | `CONTAINER_APPS_ENVIRONMENT` | `{"subnetAddressPrefix":"10.40.8.0/27","internal":false,"zoneRedundant":false,"workloadProfiles":[{"name":"Consumption","workloadProfileType":"Consumption"}],"publicNetworkAccess":"Enabled"}` |
| 24 | `FRONT_DOOR` | `{"sku":"Standard_AzureFrontDoor"}` |
| 25 | `SERVICE_BUS` | `{"sku":"Standard","publicNetworkAccess":"Enabled"}` |
| 26 | `CONTAINER_APP_POSTGRESQL_CONFIG` | `{"registry":{"useDeployedRegistry":true},"containers":[{"name":"postgres","image":"{registry}/postgres:16-alpine","resources":{"cpu":1,"memory":"2Gi"},"env":[{"name":"POSTGRES_USER","value":"pikeadmin"},{"name":"POSTGRES_DB","value":"pikedb"},{"name":"POSTGRES_PASSWORD","secretRef":"postgres-password"},{"name":"PGDATA","value":"/var/lib/postgresql/data/pgdata"}],"probes":[{"type":"Liveness","tcpSocket":{"port":5432},"periodSeconds":30,"failureThreshold":3}],"volumeMounts":[{"volumeName":"pgdata","mountPath":"/var/lib/postgresql/data"}]}],"volumes":[{"name":"pgdata","storageType":"EmptyDir"}],"ingress":{"external":false,"transport":"tcp","targetPort":5432,"exposedPort":5432},"scale":{"minReplicas":1,"maxReplicas":1}}` |
| 27 | `CONTAINER_APP_BACKEND_CONFIG` | `{"workloadProfileName":"Consumption","registry":{"useDeployedRegistry":true},"keyVault":{"useDeployedKeyVault":true},"containers":[{"name":"backend","image":"{registry}/pike-backend:1.0.0","resources":{"cpu":0.5,"memory":"1Gi"},"env":[{"name":"DATABASE_URL","secretRef":"database-url"},{"name":"FRONTEND_URL","value":"https://app.example.com"}],"probes":[{"type":"Startup","httpGet":{"path":"/health","port":8000},"initialDelaySeconds":10,"periodSeconds":10,"failureThreshold":30},{"type":"Liveness","httpGet":{"path":"/health","port":8000},"periodSeconds":30,"failureThreshold":3},{"type":"Readiness","httpGet":{"path":"/health","port":8000},"periodSeconds":10,"failureThreshold":3}]}],"ingress":{"external":true,"targetPort":8000,"transport":"auto","allowInsecure":false,"corsPolicy":{"allowedOrigins":["https://app.example.com"],"allowedMethods":["GET","POST","PUT","PATCH","DELETE","OPTIONS"],"allowedHeaders":["*"],"allowCredentials":true}},"scale":{"minReplicas":1,"maxReplicas":3,"rules":[{"name":"http-scaling","http":{"metadata":{"concurrentRequests":"50"}}},{"name":"cpu-scaling","custom":{"type":"cpu","metadata":{"type":"Utilization","value":"70"}}}]},"secrets":[{"name":"database-url","keyVaultUrl":"{keyVault}/secrets/database-url","identity":"created"}]}` |
| 28 | `CONTAINER_APP_FRONTEND_CONFIG` | `{"registry":{"useDeployedRegistry":true},"containers":[{"name":"frontend","image":"{registry}/pike-frontend:1.0.0","resources":{"cpu":0.25,"memory":"0.5Gi"},"probes":[{"type":"Liveness","httpGet":{"path":"/health","port":80},"initialDelaySeconds":10,"periodSeconds":30}]}],"ingress":{"external":true,"targetPort":80,"transport":"auto"},"scale":{"minReplicas":1,"maxReplicas":3,"rules":[{"name":"http-scaling","http":{"metadata":{"concurrentRequests":"100"}}}]}}` |
| 29 | `CONTAINER_APP_RUNTIME_CONFIG` | `{"registry":{"useDeployedRegistry":true},"keyVault":{"useDeployedKeyVault":true},"containers":[{"name":"runtime","image":"{registry}/pike-runtime:1.0.0","resources":{"cpu":0.5,"memory":"1Gi"},"env":[{"name":"PIKE_RUNTIME_KEY","secretRef":"runtime-key"},{"name":"POLL_INTERVAL","value":"2"},{"name":"PYTHONUNBUFFERED","value":"1"}]}],"scale":{"minReplicas":1,"maxReplicas":3,"rules":[{"name":"cpu-scale","custom":{"type":"cpu","metadata":{"type":"Utilization","value":"70"}}}]},"secrets":[{"name":"runtime-key","keyVaultUrl":"{keyVault}/secrets/runtime-key","identity":"created"}]}` |

---

**Total:** 157 variables (96 existing, 61 added). GitHub allows 100 variables per environment.

The private DNS zone and private endpoint modules have no variables of their own. Their switches are in the Container Registry, Container Apps Environment, Service Bus and PostgreSQL groups.

Grouped format: the workflow reads these as one JSON variable per module group (see the division and JSON tables below). The flat names in this list are what the workflow and the modules receive after expansion, so they stay the reference for each setting.

## Variables by Module

### Tags and Access (RBAC and PIM)

| S.No | Environment Variable | Value |
|---|---|---|
| 1 | `PIM_READER_ROLE_DEFINITION_ID` | `acdd72a7-3385-48ef-bd42-f606fba81ae7` |
| 2 | `RBAC_READER_ROLE_DEFINITION_ID` | `acdd72a7-3385-48ef-bd42-f606fba81ae7` |
| 3 | `RBAC_SCOPE` | `resourceGroup` |
| 4 | `RESOURCE_TAGS` | `{"owner":"<owner>","cost-center":"<cost-center>","data-class":"<data-class>","ManagedBy":"Bicep"}` *(fill in the placeholders)* |

### Virtual Network

| S.No | Environment Variable | Value |
|---|---|---|
| 5 | `VNET_ADDRESS_PREFIXES` | `["10.40.0.0/16"]` |
| 6 | `VNET_DNS_SERVERS` | `[]` |

### Subnet

| S.No | Environment Variable | Value |
|---|---|---|
| 7 | `SUBNET_ADDRESS_PREFIX` | `10.40.1.0/24` |
| 8 | `SUBNET_PRIVATE_ENDPOINT_NETWORK_POLICIES` | `Enabled` |
| 9 | `SUBNET_PRIVATE_LINK_SERVICE_NETWORK_POLICIES` | `Enabled` |
| 10 | `SUBNET_SERVICE_ENDPOINTS` | `[]` |

### Route Table

| S.No | Environment Variable | Value |
|---|---|---|
| 11 | `ROUTE_TABLE_DISABLE_BGP_PROPAGATION` | `FALSE` |
| 12 | `ROUTE_TABLE_ROUTES` | `[]` |

### Network Security Group

| S.No | Environment Variable | Value |
|---|---|---|
| 13 | `NSG_SECURITY_RULES` | `[]` |

### Application Gateway

| S.No | Environment Variable | Value |
|---|---|---|
| 14 | `APP_GATEWAY_BACKEND_HTTP_SETTINGS` | `[{"name":"http-settings-80","port":80,"protocol":"Http","requestTimeout":30,"cookieBasedAffinity":"Disabled","probeName":"probe-http"}]` |
| 15 | `APP_GATEWAY_BACKEND_POOLS` | `[{"name":"backend-pool-001","backendAddresses":[]}]` |
| 16 | `APP_GATEWAY_ENABLE_HTTP2` | `TRUE` |
| 17 | `APP_GATEWAY_FRONTEND_PORTS` | `[{"name":"port-http-80","port":80}]` |
| 18 | `APP_GATEWAY_HEALTH_PROBES` | `[{"name":"probe-http","protocol":"Http","host":"127.0.0.1","path":"/health","interval":30,"timeout":30,"unhealthyThreshold":3,"statusCodes":["200-399"]}]` |
| 19 | `APP_GATEWAY_LISTENERS` | `[{"name":"listener-public-http","frontendIPConfigurationName":"frontend-public","frontendPortName":"port-http-80","protocol":"Http"},{"name":"listener-private-http","frontendIPConfigurationName":"frontend-private","frontendPortName":"port-http-80","protocol":"Http"}]` |
| 20 | `APP_GATEWAY_MAX_CAPACITY` | `5` |
| 21 | `APP_GATEWAY_MIN_CAPACITY` | `2` |
| 22 | `APP_GATEWAY_PRIVATE_FRONTEND_IP` | `10.40.2.10` |
| 23 | `APP_GATEWAY_ROUTING_RULES` | `[{"name":"rule-public-http","priority":100,"listenerName":"listener-public-http","backendPoolName":"backend-pool-001","httpSettingName":"http-settings-80"},{"name":"rule-private-http","priority":101,"listenerName":"listener-private-http","backendPoolName":"backend-pool-001","httpSettingName":"http-settings-80"}]` |
| 24 | `APP_GATEWAY_SKU` | `Standard_v2` |
| 25 | `APP_GATEWAY_SUBNET_ADDRESS_PREFIX` | `10.40.2.0/24` |

### Load Balancer

| S.No | Environment Variable | Value |
|---|---|---|
| 26 | `LOAD_BALANCER_BACKEND_POOLS` | `[{"name":"backend-pool-001","addresses":[]}]` |
| 27 | `LOAD_BALANCER_FRONTENDS` | `[{"name":"frontend-private-001","privateIp":"10.40.1.10"}]` |
| 28 | `LOAD_BALANCER_PROBES` | `[{"name":"probe-tcp-80","protocol":"Tcp","port":80,"intervalInSeconds":15,"numberOfProbes":2}]` |
| 29 | `LOAD_BALANCER_RULES` | `[{"name":"rule-tcp-80","frontendName":"frontend-private-001","backendPoolName":"backend-pool-001","probeName":"probe-tcp-80","protocol":"Tcp","frontendPort":80,"backendPort":80,"idleTimeoutInMinutes":4,"enableFloatingIp":false,"enableTcpReset":true}]` |
| 30 | `LOAD_BALANCER_SKU` | `Standard` |
| 31 | `LOAD_BALANCER_TIER` | `Regional` |

### Key Vault

| S.No | Environment Variable | Value |
|---|---|---|
| 32 | `KEY_VAULT_PUBLIC_NETWORK_ACCESS` | `Enabled` |
| 33 | `KEY_VAULT_PURGE_PROTECTION` | `TRUE` |
| 34 | `KEY_VAULT_RBAC_AUTHORIZATION` | `TRUE` |
| 35 | `KEY_VAULT_SKU` | `standard` |
| 36 | `KEY_VAULT_SKU_FAMILY` | `A` |
| 37 | `KEY_VAULT_SOFT_DELETE_RETENTION_DAYS` | `7` |

### Storage Account

| S.No | Environment Variable | Value |
|---|---|---|
| 38 | `STORAGE_ACCOUNT_ACCESS_TIER` | `Hot` |
| 39 | `STORAGE_ACCOUNT_ALLOW_BLOB_PUBLIC_ACCESS` | `FALSE` |
| 40 | `STORAGE_ACCOUNT_ALLOW_SHARED_KEY_ACCESS` | `TRUE` |
| 41 | `STORAGE_ACCOUNT_BLOB_SERVICE_NAME` | `default` |
| 42 | `STORAGE_ACCOUNT_CONTAINER_NAMES` | `["appdata"]` |
| 43 | `STORAGE_ACCOUNT_CONTAINER_PUBLIC_ACCESS` | `None` |
| 44 | `STORAGE_ACCOUNT_HTTPS_ONLY` | `TRUE` |
| 45 | `STORAGE_ACCOUNT_KIND` | `StorageV2` |
| 46 | `STORAGE_ACCOUNT_MIN_TLS_VERSION` | `TLS1_2` |
| 47 | `STORAGE_ACCOUNT_PUBLIC_NETWORK_ACCESS` | `Enabled` |
| 48 | `STORAGE_ACCOUNT_SKU` | `Standard_LRS` |

### Azure SQL Database

| S.No | Environment Variable | Value |
|---|---|---|
| 49 | `AZURE_SQL_ADMIN_USERNAME` | `pikehexsqladmin` |
| 50 | `AZURE_SQL_CAPACITY` | `5` |
| 51 | `AZURE_SQL_MAX_SIZE_GB` | `2` |
| 52 | `AZURE_SQL_MIN_TLS_VERSION` | `1.2` |
| 53 | `AZURE_SQL_PUBLIC_NETWORK_ACCESS` | `Disabled` |
| 54 | `AZURE_SQL_SKU` | `Basic` |
| 55 | `AZURE_SQL_TIER` | `Basic` |
| 56 | `AZURE_SQL_VERSION` | `12` |

### Azure OpenAI

| S.No | Environment Variable | Value |
|---|---|---|
| 57 | `AZURE_OPENAI_PUBLIC_NETWORK_ACCESS` | `Enabled` |
| 58 | `AZURE_OPENAI_SKU` | `S0` |

### Virtual Machines

| S.No | Environment Variable | Value |
|---|---|---|
| 59 | `VM_ADMIN_USERNAME` | `azureadmin` |
| 60 | `VM_BOOT_DIAGNOSTICS_ENABLED` | `TRUE` |
| 61 | `VM_DISK_TYPE` | `StandardSSD_LRS` |
| 62 | `VM_LINUX_IMAGE` | `Canonical:ubuntu-24_04-lts:server:latest` |
| 63 | `VM_LINUX_SIZE` | `Standard_B2ats_v2` |
| 64 | `VM_OS_DISK_SIZE_GB` | `128` |
| 65 | `VM_PRIVATE_IP_ALLOCATION_METHOD` | `Dynamic` |
| 66 | `VM_WINDOWS_IMAGE` | `MicrosoftWindowsServer:WindowsServer:2022-datacenter-azure-edition:latest` |
| 67 | `VM_WINDOWS_SIZE` | `Standard_B2als_v2` |
| 68 | `VM_WINDOWS_SQL_IMAGE` | `MicrosoftSQLServer:SQL2022-WS2022:sqldev-gen2:latest` |
| 69 | `VM_WINDOWS_SQL_SIZE` | `Standard_D2as_v5` |

### VM Backup (Recovery Services Vault)

| S.No | Environment Variable | Value |
|---|---|---|
| 70 | `BACKUP_STORAGE_REDUNDANCY` | `LocallyRedundant` *(proposed; or `GeoRedundant` / `ZoneRedundant`, fixed once a VM is protected)* |
| 71 | `BACKUP_POLICY_TYPE` | `Enhanced` *(proposed; or `Standard`)* |
| 72 | `BACKUP_SCHEDULE_TIME` | `01:00` *(proposed; `HH:00` or `HH:30`)* |
| 73 | `BACKUP_TIME_ZONE` | `UTC` *(proposed; Windows time zone ID)* |
| 74 | `BACKUP_DAILY_RETENTION_DAYS` | `14` *(proposed; 7–9999)* |
| 75 | `BACKUP_INSTANT_RESTORE_DAYS` | `2` *(proposed; 1–30 for Enhanced, 1–5 for Standard)* |
| 76 | `BACKUP_WEEKLY_RETENTION_WEEKS` | *Not set (optional)*: default `0` |
| 77 | `BACKUP_WEEKLY_RETENTION_DAY` | *Not set (optional)*: default `Sunday` |
| 78 | `BACKUP_MONTHLY_RETENTION_MONTHS` | *Not set (optional)*: default `0` |
| 79 | `BACKUP_YEARLY_RETENTION_YEARS` | *Not set (optional)*: default `0` |
| 80 | `BACKUP_CROSS_REGION_RESTORE` | *Not set (optional)*: default `Disabled`; `Enabled` needs `GeoRedundant` |
| 81 | `BACKUP_SOFT_DELETE_STATE` | *Not set (optional)*: only value `AlwaysON` |
| 82 | `BACKUP_SOFT_DELETE_RETENTION_DAYS` | *Not set (optional)*: default `14` (14–180) |
| 83 | `BACKUP_IMMUTABILITY_STATE` | *Not set (optional)*: default `Disabled` |
| 84 | `BACKUP_PUBLIC_NETWORK_ACCESS` | *Not set (optional)*: default `Enabled` |
| 85 | `BACKUP_CROSS_SUBSCRIPTION_RESTORE` | *Not set (optional)*: default `Disabled` |
| 86 | `BACKUP_ALERT_ACTION_GROUP_ID` | *Not set (optional)*: action group for job-failure alerts |

### PostgreSQL Flexible Server

| S.No | Environment Variable | Value |
|---|---|---|
| 87 | `POSTGRESQL_ADMIN_USERNAME` | `pikehexpgadmin` |
| 88 | `POSTGRESQL_BACKUP_RETENTION_DAYS` | `7` |
| 89 | `POSTGRESQL_GEO_REDUNDANT_BACKUP` | `Disabled` |
| 90 | `POSTGRESQL_HA_MODE` | `Disabled` |
| 91 | `POSTGRESQL_PRIVATE_DNS_ZONE_NAME` | `privatelink.postgres.database.azure.com` |
| 92 | `POSTGRESQL_SKU` | `Standard_D2ads_v5` |
| 93 | `POSTGRESQL_STORAGE_SIZE_GB` | `32` |
| 94 | `POSTGRESQL_SUBNET_ADDRESS_PREFIX` | `10.40.3.0/28` |
| 95 | `POSTGRESQL_TIER` | `GeneralPurpose` |
| 96 | `POSTGRESQL_VERSION` | `15` |

### App Service

| S.No | Environment Variable | Value |
|---|---|---|
| 97 | `APP_SERVICE_ALLOWED_IP_RANGES` | `[]` |
| 98 | `APP_SERVICE_ALWAYS_ON` | `TRUE` |
| 99 | `APP_SERVICE_APP_SETTINGS` | `{}` |
| 100 | `APP_SERVICE_MIN_TLS_VERSION` | `1.2` |
| 101 | `APP_SERVICE_PLAN_CAPACITY` | `1` |
| 102 | `APP_SERVICE_PLAN_SKU` | `B1` |
| 103 | `APP_SERVICE_PUBLIC_NETWORK_ACCESS` | `Enabled` |
| 104 | `APP_SERVICE_ROUTE_ALL_TRAFFIC` | `TRUE` |
| 105 | `APP_SERVICE_RUNTIME` | `DOTNETCORE&#124;8.0` |
| 106 | `APP_SERVICE_SUBNET_ADDRESS_PREFIX` | `10.0.20.0/24` |
| 107 | `APP_SERVICE_ZONE_REDUNDANT` | `FALSE` |

### Log Analytics Workspace

| S.No | Environment Variable | Value |
|---|---|---|
| 108 | `LOG_ANALYTICS_DAILY_QUOTA_GB` | `1` |
| 109 | `LOG_ANALYTICS_PUBLIC_NETWORK_ACCESS` | `Enabled` *(not read by deploy.yml; replaced by the `_INGESTION` and `_QUERY` variables)* |
| 110 | `LOG_ANALYTICS_RETENTION_DAYS` | `30` |
| 111 | `LOG_ANALYTICS_SKU` | `PerGB2018` |
| 112 | `LOG_ANALYTICS_DISABLE_LOCAL_AUTH` | `true` |
| 113 | `LOG_ANALYTICS_PUBLIC_NETWORK_ACCESS_INGESTION` | `Enabled` |
| 114 | `LOG_ANALYTICS_PUBLIC_NETWORK_ACCESS_QUERY` | `Enabled` |
| 115 | `LOG_ANALYTICS_CAPACITY_RESERVATION_GB` | *Not set (optional)*: only with `CapacityReservation` |
| 116 | `LOG_ANALYTICS_WORKSPACE_ID` | *Not set (optional)*: resource ID of the existing workspace, for diagnostics |

### Application Insights

| S.No | Environment Variable | Value |
|---|---|---|
| 117 | `APP_INSIGHTS_APPLICATION_TYPE` | `web` |
| 118 | `APP_INSIGHTS_RETENTION_DAYS` | `90` *(not read by deploy.yml)* |
| 119 | `APP_INSIGHTS_SAMPLING_PERCENTAGE` | `100` |
| 120 | `APP_INSIGHTS_DISABLE_LOCAL_AUTH` | `true` |
| 121 | `APP_INSIGHTS_PUBLIC_NETWORK_ACCESS_INGESTION` | `Enabled` |
| 122 | `APP_INSIGHTS_PUBLIC_NETWORK_ACCESS_QUERY` | `Enabled` |
| 123 | `APP_INSIGHTS_AGENT_EXTENSION_VERSION` | `~3` (required when App Service is `yes`) |

### Container Registry

| S.No | Environment Variable | Value |
|---|---|---|
| 124 | `CONTAINER_REGISTRY_SKU` | `Standard` *(proposed; `Premium` for a private endpoint)* |
| 125 | `CONTAINER_REGISTRY_PUBLIC_NETWORK_ACCESS` | `Enabled` *(proposed)* |
| 126 | `CONTAINER_REGISTRY_ZONE_REDUNDANCY` | `false` *(proposed)* |
| 127 | `CONTAINER_REGISTRY_OPTIONS` | *Not set (optional)*: JSON object of the optional settings, e.g. `{"privateEndpoint":{"enabled":true,"subnetName":"snet-app","privateDnsZoneId":""}}` (Premium only) |

**Note:** the workflow reads the Container Registry optional settings as one JSON variable, `CONTAINER_REGISTRY_OPTIONS`. The container platform README lists them as separate variables (for example `CONTAINER_REGISTRY_PRIVATE_ENDPOINT`). These two sources disagree; confirm which one to use before setting the registry's private endpoint.

### Container Apps Environment

| S.No | Environment Variable | Value |
|---|---|---|
| 128 | `CONTAINER_APPS_ENVIRONMENT_SUBNET_ADDRESS_PREFIX` | `10.40.8.0/27` *(proposed)* |
| 129 | `CONTAINER_APPS_ENVIRONMENT_INTERNAL` | `false` *(proposed)* |
| 130 | `CONTAINER_APPS_ENVIRONMENT_ZONE_REDUNDANT` | `false` *(proposed)* |
| 131 | `CONTAINER_APPS_ENVIRONMENT_WORKLOAD_PROFILES` | `[{"name":"Consumption","workloadProfileType":"Consumption"}]` *(proposed)* |
| 132 | `CONTAINER_APPS_ENVIRONMENT_PUBLIC_NETWORK_ACCESS` | `Enabled` *(proposed)* |
| 133 | `CONTAINER_APPS_ENVIRONMENT_PRIVATE_ENDPOINT` | *Not set (optional)*: default `{"enabled":false}`; to turn on: `{"enabled":true,"subnetName":"snet-app","privateDnsZoneId":""}` (needs public network access `Disabled`) |
| 134 | `CONTAINER_APPS_ENVIRONMENT_PEER_ENCRYPTION` | *Not set (optional)* |
| 135 | `CONTAINER_APPS_ENVIRONMENT_MTLS` | *Not set (optional)* |
| 136 | `CONTAINER_APPS_ENVIRONMENT_IDENTITY_TYPE` | *Not set (optional)* |
| 137 | `CONTAINER_APPS_ENVIRONMENT_NFS_STORAGES` | *Not set (optional)* |

### Container Apps (one variable per app)

| S.No | Environment Variable | Value |
|---|---|---|
| 138 | `CONTAINER_APP_POSTGRESQL_CONFIG` | Single-line JSON, shown in the JSON table below. Required only when `containerAppPostgresql` = yes |
| 139 | `CONTAINER_APP_BACKEND_CONFIG` | Single-line JSON, shown in the JSON table below. Required only when `containerAppBackend` = yes |
| 140 | `CONTAINER_APP_FRONTEND_CONFIG` | Single-line JSON, shown in the JSON table below. Required only when `containerAppFrontend` = yes |
| 141 | `CONTAINER_APP_RUNTIME_CONFIG` | Single-line JSON, shown in the JSON table below. Required only when `containerAppRuntime` = yes |

### Azure Front Door

| S.No | Environment Variable | Value |
|---|---|---|
| 142 | `FRONT_DOOR_SKU` | `Standard_AzureFrontDoor` *(proposed; or `Premium_AzureFrontDoor`)* |
| 143 | `FRONT_DOOR_RESPONSE_TIMEOUT_SECONDS` | *Not set (optional)*: 16–240 |
| 144 | `FRONT_DOOR_ORIGIN_GROUPS` | *Not set (optional)*: JSON array |
| 145 | `FRONT_DOOR_ROUTES` | *Not set (optional)*: JSON array |
| 146 | `FRONT_DOOR_CUSTOM_DOMAINS` | *Not set (optional)*: JSON array; the domain must be one you own |
| 147 | `FRONT_DOOR_RULE_SETS` | *Not set (optional)*: JSON array |
| 148 | `FRONT_DOOR_WAF_POLICY` | *Not set (optional)*: JSON object |

### Service Bus

| S.No | Environment Variable | Value |
|---|---|---|
| 149 | `SERVICE_BUS_SKU` | `Standard` *(proposed; `Premium` for a private endpoint)* |
| 150 | `SERVICE_BUS_PUBLIC_NETWORK_ACCESS` | `Enabled` *(proposed)* |
| 151 | `SERVICE_BUS_CAPACITY` | *Not set (optional)*: Premium only |
| 152 | `SERVICE_BUS_ZONE_REDUNDANT` | *Not set (optional)*: Premium only |
| 153 | `SERVICE_BUS_QUEUES` | *Not set (optional)*: JSON array |
| 154 | `SERVICE_BUS_TOPICS` | *Not set (optional)*: JSON array |
| 155 | `SERVICE_BUS_GRANTS` | *Not set (optional)*: JSON array |
| 156 | `SERVICE_BUS_PRIVATE_ENDPOINT_SUBNET_ID` | *Not set (optional)*: subnet resource ID (Premium only) |
| 157 | `SERVICE_BUS_PRIVATE_DNS_ZONE_ID` | *Not set (optional)*: zone resource ID (Premium only); required with the subnet ID |

---

## Proposed Variable Division by Resource

| # | Proposed Variable | Resource | Settings Included (Flat Names After Expansion) | Count |
|---|---|---|---|---|
| 1 | `RBAC_CONFIG` | Role assignments | `PIM_READER_ROLE_DEFINITION_ID`, `RBAC_READER_ROLE_DEFINITION_ID`, `RBAC_SCOPE` | 3 |
| 2 | `AZURE_CONTEXT` | Subscription and tenant | `RESOURCE_TAGS` | 1 |
| 3 | `VIRTUAL_NETWORK` | Virtual network | `VNET_ADDRESS_PREFIXES`, `VNET_DNS_SERVERS` | 2 |
| 4 | `SUBNET` | Default subnet | `SUBNET_ADDRESS_PREFIX`, `SUBNET_PRIVATE_ENDPOINT_NETWORK_POLICIES`, `SUBNET_PRIVATE_LINK_SERVICE_NETWORK_POLICIES`, `SUBNET_SERVICE_ENDPOINTS` | 4 |
| 5 | `ROUTE_TABLE` | Route table | `ROUTE_TABLE_DISABLE_BGP_PROPAGATION`, `ROUTE_TABLE_ROUTES` | 2 |
| 6 | `NSG` | Network security group | `NSG_SECURITY_RULES` | 1 |
| 7 | `APP_GATEWAY` | Application Gateway | `APP_GATEWAY_BACKEND_HTTP_SETTINGS`, `APP_GATEWAY_BACKEND_POOLS`, `APP_GATEWAY_ENABLE_HTTP2`, `APP_GATEWAY_FRONTEND_PORTS`, `APP_GATEWAY_HEALTH_PROBES`, `APP_GATEWAY_LISTENERS`, `APP_GATEWAY_MAX_CAPACITY`, `APP_GATEWAY_MIN_CAPACITY`, `APP_GATEWAY_PRIVATE_FRONTEND_IP`, `APP_GATEWAY_ROUTING_RULES`, `APP_GATEWAY_SKU`, `APP_GATEWAY_SUBNET_ADDRESS_PREFIX` | 12 |
| 8 | `LOAD_BALANCER` | Load balancer | `LOAD_BALANCER_BACKEND_POOLS`, `LOAD_BALANCER_FRONTENDS`, `LOAD_BALANCER_PROBES`, `LOAD_BALANCER_RULES`, `LOAD_BALANCER_SKU`, `LOAD_BALANCER_TIER` | 6 |
| 9 | `KEY_VAULT` | Key Vault | `KEY_VAULT_PUBLIC_NETWORK_ACCESS`, `KEY_VAULT_PURGE_PROTECTION`, `KEY_VAULT_RBAC_AUTHORIZATION`, `KEY_VAULT_SKU`, `KEY_VAULT_SKU_FAMILY`, `KEY_VAULT_SOFT_DELETE_RETENTION_DAYS` | 6 |
| 10 | `STORAGE_ACCOUNT` | Storage account | `STORAGE_ACCOUNT_ACCESS_TIER`, `STORAGE_ACCOUNT_ALLOW_BLOB_PUBLIC_ACCESS`, `STORAGE_ACCOUNT_ALLOW_SHARED_KEY_ACCESS`, `STORAGE_ACCOUNT_BLOB_SERVICE_NAME`, `STORAGE_ACCOUNT_CONTAINER_NAMES`, `STORAGE_ACCOUNT_CONTAINER_PUBLIC_ACCESS`, `STORAGE_ACCOUNT_HTTPS_ONLY`, `STORAGE_ACCOUNT_KIND`, `STORAGE_ACCOUNT_MIN_TLS_VERSION`, `STORAGE_ACCOUNT_PUBLIC_NETWORK_ACCESS`, `STORAGE_ACCOUNT_SKU` | 11 |
| 11 | `AZURE_SQL` | Azure SQL server and database | `AZURE_SQL_ADMIN_USERNAME`, `AZURE_SQL_CAPACITY`, `AZURE_SQL_MAX_SIZE_GB`, `AZURE_SQL_MIN_TLS_VERSION`, `AZURE_SQL_PUBLIC_NETWORK_ACCESS`, `AZURE_SQL_SKU`, `AZURE_SQL_TIER`, `AZURE_SQL_VERSION` | 8 |
| 12 | `AZURE_OPENAI` | Azure OpenAI | `AZURE_OPENAI_PUBLIC_NETWORK_ACCESS`, `AZURE_OPENAI_SKU` | 2 |
| 13 | `VM_COMMON` | All virtual machines | `VM_ADMIN_USERNAME`, `VM_BOOT_DIAGNOSTICS_ENABLED`, `VM_DISK_TYPE`, `VM_OS_DISK_SIZE_GB`, `VM_PRIVATE_IP_ALLOCATION_METHOD` | 5 |
| 14 | `VM_LINUX` | Linux VM | `VM_LINUX_IMAGE`, `VM_LINUX_SIZE` | 2 |
| 15 | `VM_WINDOWS` | Windows Server VM | `VM_WINDOWS_IMAGE`, `VM_WINDOWS_SIZE` | 2 |
| 16 | `VM_WINDOWS_SQL` | Windows SQL Server VM | `VM_WINDOWS_SQL_IMAGE`, `VM_WINDOWS_SQL_SIZE` | 2 |
| 17 | `BACKUP` | VM backup (Recovery Services vault) | `BACKUP_STORAGE_REDUNDANCY`, `BACKUP_POLICY_TYPE`, `BACKUP_SCHEDULE_TIME`, `BACKUP_TIME_ZONE`, `BACKUP_DAILY_RETENTION_DAYS`, `BACKUP_INSTANT_RESTORE_DAYS` | 6 |
| 18 | `POSTGRESQL` | PostgreSQL flexible server | `POSTGRESQL_ADMIN_USERNAME`, `POSTGRESQL_BACKUP_RETENTION_DAYS`, `POSTGRESQL_GEO_REDUNDANT_BACKUP`, `POSTGRESQL_HA_MODE`, `POSTGRESQL_PRIVATE_DNS_ZONE_NAME`, `POSTGRESQL_SKU`, `POSTGRESQL_STORAGE_SIZE_GB`, `POSTGRESQL_SUBNET_ADDRESS_PREFIX`, `POSTGRESQL_TIER`, `POSTGRESQL_VERSION` | 10 |
| 19 | `APP_SERVICE` | App Service plan and web app | `APP_SERVICE_ALLOWED_IP_RANGES`, `APP_SERVICE_ALWAYS_ON`, `APP_SERVICE_APP_SETTINGS`, `APP_SERVICE_MIN_TLS_VERSION`, `APP_SERVICE_PLAN_CAPACITY`, `APP_SERVICE_PLAN_SKU`, `APP_SERVICE_PUBLIC_NETWORK_ACCESS`, `APP_SERVICE_ROUTE_ALL_TRAFFIC`, `APP_SERVICE_RUNTIME`, `APP_SERVICE_SUBNET_ADDRESS_PREFIX`, `APP_SERVICE_ZONE_REDUNDANT` | 11 |
| 20 | `LOG_ANALYTICS` | Log Analytics workspace | `LOG_ANALYTICS_DAILY_QUOTA_GB`, `LOG_ANALYTICS_RETENTION_DAYS`, `LOG_ANALYTICS_SKU`, `LOG_ANALYTICS_DISABLE_LOCAL_AUTH`, `LOG_ANALYTICS_PUBLIC_NETWORK_ACCESS_INGESTION`, `LOG_ANALYTICS_PUBLIC_NETWORK_ACCESS_QUERY` | 6 |
| 21 | `APP_INSIGHTS` | Application Insights | `APP_INSIGHTS_APPLICATION_TYPE`, `APP_INSIGHTS_SAMPLING_PERCENTAGE`, `APP_INSIGHTS_DISABLE_LOCAL_AUTH`, `APP_INSIGHTS_PUBLIC_NETWORK_ACCESS_INGESTION`, `APP_INSIGHTS_PUBLIC_NETWORK_ACCESS_QUERY`, `APP_INSIGHTS_AGENT_EXTENSION_VERSION` | 6 |
| 22 | `CONTAINER_REGISTRY` | Container Registry | `CONTAINER_REGISTRY_SKU`, `CONTAINER_REGISTRY_PUBLIC_NETWORK_ACCESS`, `CONTAINER_REGISTRY_ZONE_REDUNDANCY` | 3 |
| 23 | `CONTAINER_APPS_ENVIRONMENT` | Container Apps environment | `CONTAINER_APPS_ENVIRONMENT_SUBNET_ADDRESS_PREFIX`, `CONTAINER_APPS_ENVIRONMENT_INTERNAL`, `CONTAINER_APPS_ENVIRONMENT_ZONE_REDUNDANT`, `CONTAINER_APPS_ENVIRONMENT_WORKLOAD_PROFILES`, `CONTAINER_APPS_ENVIRONMENT_PUBLIC_NETWORK_ACCESS` | 5 |
| 24 | `FRONT_DOOR` | Azure Front Door | `FRONT_DOOR_SKU` | 1 |
| 25 | `SERVICE_BUS` | Service Bus namespace | `SERVICE_BUS_SKU`, `SERVICE_BUS_PUBLIC_NETWORK_ACCESS` | 2 |
| 26 | `CONTAINER_APP_POSTGRESQL_CONFIG` | Container App (one per app) | `CONTAINER_APP_POSTGRESQL_CONFIG` | 1 |
| 27 | `CONTAINER_APP_BACKEND_CONFIG` | Container App (one per app) | `CONTAINER_APP_BACKEND_CONFIG` | 1 |
| 28 | `CONTAINER_APP_FRONTEND_CONFIG` | Container App (one per app) | `CONTAINER_APP_FRONTEND_CONFIG` | 1 |
| 29 | `CONTAINER_APP_RUNTIME_CONFIG` | Container App (one per app) | `CONTAINER_APP_RUNTIME_CONFIG` | 1 |

**Total:** 25 grouped variables + 4 per-app Container App variables = 29 variables, 119 settings. Plus `LOG_ANALYTICS_WORKSPACE_ID` (optional, one flat variable shared by all modules). Secrets are not counted.

---

## Proposed Variables in JSON Format

| S.No | Proposed Variable | Resource | JSON Format Variable | Count |
|---|---|---|---|---|
| 1 | `RBAC_CONFIG` | Role assignments | `{"pimReaderRoleDefinitionId":"acdd72a7-3385-48ef-bd42-f606fba81ae7","readerRoleDefinitionId":"acdd72a7-3385-48ef-bd42-f606fba81ae7","scope":"resourceGroup"}` | 3 |
| 2 | `AZURE_CONTEXT` | Subscription and tenant | `{"tags":{"owner":"<owner>","cost-center":"<cost-center>","data-class":"<data-class>","ManagedBy":"Bicep"}}` | 1 |
| 3 | `VIRTUAL_NETWORK` | Virtual network | `{"addressPrefixes":["10.40.0.0/16"],"dnsServers":[]}` | 2 |
| 4 | `SUBNET` | Default subnet | `{"addressPrefix":"10.40.1.0/24","privateEndpointNetworkPolicies":"Enabled","privateLinkServiceNetworkPolicies":"Enabled","serviceEndpoints":[]}` | 4 |
| 5 | `ROUTE_TABLE` | Route table | `{"disableBgpPropagation":false,"routes":[]}` | 2 |
| 6 | `NSG` | Network security group | `{"securityRules":[]}` | 1 |
| 7 | `APP_GATEWAY` | Application Gateway | `{"backendHttpSettings":[{"name":"http-settings-80","port":80,"protocol":"Http","requestTimeout":30,"cookieBasedAffinity":"Disabled","probeName":"probe-http"}],"backendPools":[{"name":"backend-pool-001","backendAddresses":[]}],"enableHttp2":true,"frontendPorts":[{"name":"port-http-80","port":80}],"healthProbes":[{"name":"probe-http","protocol":"Http","host":"127.0.0.1","path":"/health","interval":30,"timeout":30,"unhealthyThreshold":3,"statusCodes":["200-399"]}],"listeners":[{"name":"listener-public-http","frontendIPConfigurationName":"frontend-public","frontendPortName":"port-http-80","protocol":"Http"},{"name":"listener-private-http","frontendIPConfigurationName":"frontend-private","frontendPortName":"port-http-80","protocol":"Http"}],"maxCapacity":5,"minCapacity":2,"privateFrontendIp":"10.40.2.10","routingRules":[{"name":"rule-public-http","priority":100,"listenerName":"listener-public-http","backendPoolName":"backend-pool-001","httpSettingName":"http-settings-80"},{"name":"rule-private-http","priority":101,"listenerName":"listener-private-http","backendPoolName":"backend-pool-001","httpSettingName":"http-settings-80"}],"sku":"Standard_v2","subnetAddressPrefix":"10.40.2.0/24"}` | 12 |
| 8 | `LOAD_BALANCER` | Load balancer | `{"backendPools":[{"name":"backend-pool-001","addresses":[]}],"frontends":[{"name":"frontend-private-001","privateIp":"10.40.1.10"}],"probes":[{"name":"probe-tcp-80","protocol":"Tcp","port":80,"intervalInSeconds":15,"numberOfProbes":2}],"rules":[{"name":"rule-tcp-80","frontendName":"frontend-private-001","backendPoolName":"backend-pool-001","probeName":"probe-tcp-80","protocol":"Tcp","frontendPort":80,"backendPort":80,"idleTimeoutInMinutes":4,"enableFloatingIp":false,"enableTcpReset":true}],"sku":"Standard","tier":"Regional"}` | 6 |
| 9 | `KEY_VAULT` | Key Vault | `{"publicNetworkAccess":"Enabled","purgeProtection":true,"rbacAuthorization":true,"sku":"standard","skuFamily":"A","softDeleteRetentionDays":7}` | 6 |
| 10 | `STORAGE_ACCOUNT` | Storage account | `{"accessTier":"Hot","allowBlobPublicAccess":false,"allowSharedKeyAccess":true,"blobServiceName":"default","containerNames":["appdata"],"containerPublicAccess":"None","httpsOnly":true,"kind":"StorageV2","minTlsVersion":"TLS1_2","publicNetworkAccess":"Enabled","sku":"Standard_LRS"}` | 11 |
| 11 | `AZURE_SQL` | Azure SQL server and database | `{"adminUsername":"pikehexsqladmin","capacity":5,"maxSizeGb":2,"minTlsVersion":"1.2","publicNetworkAccess":"Disabled","sku":"Basic","tier":"Basic","version":"12"}` | 8 |
| 12 | `AZURE_OPENAI` | Azure OpenAI | `{"publicNetworkAccess":"Enabled","sku":"S0"}` | 2 |
| 13 | `VM_COMMON` | All virtual machines | `{"adminUsername":"azureadmin","bootDiagnosticsEnabled":true,"diskType":"StandardSSD_LRS","osDiskSizeGb":128,"privateIpAllocationMethod":"Dynamic"}` | 5 |
| 14 | `VM_LINUX` | Linux VM | `{"image":"Canonical:ubuntu-24_04-lts:server:latest","size":"Standard_B2ats_v2"}` | 2 |
| 15 | `VM_WINDOWS` | Windows Server VM | `{"image":"MicrosoftWindowsServer:WindowsServer:2022-datacenter-azure-edition:latest","size":"Standard_B2als_v2"}` | 2 |
| 16 | `VM_WINDOWS_SQL` | Windows SQL Server VM | `{"image":"MicrosoftSQLServer:SQL2022-WS2022:sqldev-gen2:latest","size":"Standard_D2as_v5"}` | 2 |
| 17 | `BACKUP` | VM backup (Recovery Services vault) | `{"storageRedundancy":"LocallyRedundant","policyType":"Enhanced","scheduleTime":"01:00","timeZone":"UTC","dailyRetentionDays":14,"instantRestoreDays":2}` | 6 |
| 18 | `POSTGRESQL` | PostgreSQL flexible server | `{"adminUsername":"pikehexpgadmin","backupRetentionDays":7,"geoRedundantBackup":"Disabled","haMode":"Disabled","privateDnsZoneName":"privatelink.postgres.database.azure.com","sku":"Standard_D2ads_v5","storageSizeGb":32,"subnetAddressPrefix":"10.40.3.0/28","tier":"GeneralPurpose","version":"15"}` | 10 |
| 19 | `APP_SERVICE` | App Service plan and web app | `{"allowedIpRanges":[],"alwaysOn":true,"appSettings":{},"minTlsVersion":"1.2","planCapacity":1,"planSku":"B1","publicNetworkAccess":"Enabled","routeAllTraffic":true,"runtime":"DOTNETCORE\|8.0","subnetAddressPrefix":"10.0.20.0/24","zoneRedundant":false}` | 11 |
| 20 | `LOG_ANALYTICS` | Log Analytics workspace | `{"dailyQuotaGb":1,"retentionDays":30,"sku":"PerGB2018","disableLocalAuth":true,"publicNetworkAccessIngestion":"Enabled","publicNetworkAccessQuery":"Enabled"}` | 6 |
| 21 | `APP_INSIGHTS` | Application Insights | `{"applicationType":"web","samplingPercentage":100,"disableLocalAuth":true,"publicNetworkAccessIngestion":"Enabled","publicNetworkAccessQuery":"Enabled","agentExtensionVersion":"~3"}` | 6 |
| 22 | `CONTAINER_REGISTRY` | Container Registry | `{"sku":"Standard","publicNetworkAccess":"Enabled","zoneRedundancy":false}` | 3 |
| 23 | `CONTAINER_APPS_ENVIRONMENT` | Container Apps environment | `{"subnetAddressPrefix":"10.40.8.0/27","internal":false,"zoneRedundant":false,"workloadProfiles":[{"name":"Consumption","workloadProfileType":"Consumption"}],"publicNetworkAccess":"Enabled"}` | 5 |
| 24 | `FRONT_DOOR` | Azure Front Door | `{"sku":"Standard_AzureFrontDoor"}` | 1 |
| 25 | `SERVICE_BUS` | Service Bus namespace | `{"sku":"Standard","publicNetworkAccess":"Enabled"}` | 2 |
| 26 | `CONTAINER_APP_POSTGRESQL_CONFIG` | Container App (one per app) | `{"registry":{"useDeployedRegistry":true},"containers":[{"name":"postgres","image":"{registry}/postgres:16-alpine","resources":{"cpu":1,"memory":"2Gi"},"env":[{"name":"POSTGRES_USER","value":"pikeadmin"},{"name":"POSTGRES_DB","value":"pikedb"},{"name":"POSTGRES_PASSWORD","secretRef":"postgres-password"},{"name":"PGDATA","value":"/var/lib/postgresql/data/pgdata"}],"probes":[{"type":"Liveness","tcpSocket":{"port":5432},"periodSeconds":30,"failureThreshold":3}],"volumeMounts":[{"volumeName":"pgdata","mountPath":"/var/lib/postgresql/data"}]}],"volumes":[{"name":"pgdata","storageType":"EmptyDir"}],"ingress":{"external":false,"transport":"tcp","targetPort":5432,"exposedPort":5432},"scale":{"minReplicas":1,"maxReplicas":1}}` | 1 object |
| 27 | `CONTAINER_APP_BACKEND_CONFIG` | Container App (one per app) | `{"workloadProfileName":"Consumption","registry":{"useDeployedRegistry":true},"keyVault":{"useDeployedKeyVault":true},"containers":[{"name":"backend","image":"{registry}/pike-backend:1.0.0","resources":{"cpu":0.5,"memory":"1Gi"},"env":[{"name":"DATABASE_URL","secretRef":"database-url"},{"name":"FRONTEND_URL","value":"https://app.example.com"}],"probes":[{"type":"Startup","httpGet":{"path":"/health","port":8000},"initialDelaySeconds":10,"periodSeconds":10,"failureThreshold":30},{"type":"Liveness","httpGet":{"path":"/health","port":8000},"periodSeconds":30,"failureThreshold":3},{"type":"Readiness","httpGet":{"path":"/health","port":8000},"periodSeconds":10,"failureThreshold":3}]}],"ingress":{"external":true,"targetPort":8000,"transport":"auto","allowInsecure":false,"corsPolicy":{"allowedOrigins":["https://app.example.com"],"allowedMethods":["GET","POST","PUT","PATCH","DELETE","OPTIONS"],"allowedHeaders":["*"],"allowCredentials":true}},"scale":{"minReplicas":1,"maxReplicas":3,"rules":[{"name":"http-scaling","http":{"metadata":{"concurrentRequests":"50"}}},{"name":"cpu-scaling","custom":{"type":"cpu","metadata":{"type":"Utilization","value":"70"}}}]},"secrets":[{"name":"database-url","keyVaultUrl":"{keyVault}/secrets/database-url","identity":"created"}]}` | 1 object |
| 28 | `CONTAINER_APP_FRONTEND_CONFIG` | Container App (one per app) | `{"registry":{"useDeployedRegistry":true},"containers":[{"name":"frontend","image":"{registry}/pike-frontend:1.0.0","resources":{"cpu":0.25,"memory":"0.5Gi"},"probes":[{"type":"Liveness","httpGet":{"path":"/health","port":80},"initialDelaySeconds":10,"periodSeconds":30}]}],"ingress":{"external":true,"targetPort":80,"transport":"auto"},"scale":{"minReplicas":1,"maxReplicas":3,"rules":[{"name":"http-scaling","http":{"metadata":{"concurrentRequests":"100"}}}]}}` | 1 object |
| 29 | `CONTAINER_APP_RUNTIME_CONFIG` | Container App (one per app) | `{"registry":{"useDeployedRegistry":true},"keyVault":{"useDeployedKeyVault":true},"containers":[{"name":"runtime","image":"{registry}/pike-runtime:1.0.0","resources":{"cpu":0.5,"memory":"1Gi"},"env":[{"name":"PIKE_RUNTIME_KEY","secretRef":"runtime-key"},{"name":"POLL_INTERVAL","value":"2"},{"name":"PYTHONUNBUFFERED","value":"1"}]}],"scale":{"minReplicas":1,"maxReplicas":3,"rules":[{"name":"cpu-scale","custom":{"type":"cpu","metadata":{"type":"Utilization","value":"70"}}}]},"secrets":[{"name":"runtime-key","keyVaultUrl":"{keyVault}/secrets/runtime-key","identity":"created"}]}` | 1 object |

**Total:** 29 variables. Each grouped variable is one GitHub variable; its keys become flat names when the workflow runs.

**Optional keys** (not in the JSON unless set; add a key to the group to turn the setting on):
- `RBAC_CONFIG`: storageAccountName (only when scope is `storageAccount`); pimRequestType, pimMaxDuration, pimJustification (required when the PIM request is `yes`; owner to provide)
- `BACKUP`: weeklyRetentionWeeks, weeklyRetentionDay, monthlyRetentionMonths, yearlyRetentionYears, crossRegionRestore, softDeleteState, softDeleteRetentionDays, immutabilityState, publicNetworkAccess, crossSubscriptionRestore, alertActionGroupId
- `CONTAINER_REGISTRY`: options (JSON object, for example `{"privateEndpoint":{"enabled":true,"subnetName":"snet-app","privateDnsZoneId":""}}`)
- `CONTAINER_APPS_ENVIRONMENT`: privateEndpoint, peerEncryption, mtls, identityType, nfsStorages
- `LOG_ANALYTICS`: capacityReservationGb
- `FRONT_DOOR`: responseTimeoutSeconds, originGroups, routes, customDomains, ruleSets, wafPolicy
- `SERVICE_BUS`: capacity, zoneRedundant, queues, topics, grants, privateEndpointSubnetId, privateDnsZoneId
- `LOG_ANALYTICS_WORKSPACE_ID` is a separate flat variable (not in a group), shared by all modules.

**Notes on the JSON:**
- `TRUE` and `FALSE` are JSON booleans; numbers are JSON numbers; `version` values stay strings.
- `APP_SERVICE` runtime is `DOTNETCORE|8.0` (decoded from `DOTNETCORE&#124;8.0`). Confirm the value in GitHub before using it.
- `RESOURCE_TAGS` is inside `AZURE_CONTEXT` as `tags`; replace the placeholders `<owner>`, `<cost-center>` and `<data-class>` before use.
- `APP_SERVICE` subnet `10.0.20.0/24` is outside the virtual network range `10.40.0.0/16`. Check it before use.
- The four Container App variables are one per app and are not part of a group. Their values are in the JSON table above; the secrets they need are described in the section below.

---

## Container Apps: Configuration Values

Each `CONTAINER_APP_<ROLE>_CONFIG` is one GitHub variable holding a single-line JSON object, shown in the JSON table above.

**Secrets (GitHub secrets, not variables):** `CONTAINER_APP_<ROLE>_SECRETS`, a JSON object of name to value, for example `{"postgres-password":"<strong password>"}` for PostgreSQL. Key Vault secrets referenced by the configs are added to the vault separately.

---

## Private Endpoints and Private DNS Zones

Three modules can create a private endpoint, and the private DNS zones they use. The private DNS zone and private endpoint modules have no variables of their own. Each parent module sets them up from its group, and a private endpoint is created only when its switch is on.

| S.No | Module | Group variable and key | JSON to add | Private DNS zone | Notes |
|---|---|---|---|---|---|
| 1 | Container Registry (Premium) | `CONTAINER_REGISTRY` → `options` | `{"options":{"privateEndpoint":{"enabled":true,"subnetName":"snet-app","privateDnsZoneId":""}}}` | `privatelink.azurecr.io`, created in the resource group when `privateDnsZoneId` is empty | Premium only. Sets the flat variable `CONTAINER_REGISTRY_OPTIONS` |
| 2 | Container Apps environment | `CONTAINER_APPS_ENVIRONMENT` → `privateEndpoint` | `{"privateEndpoint":{"enabled":true,"subnetName":"snet-app","privateDnsZoneId":""}}` | `privatelink.<region>.azurecontainerapps.io`, created when `privateDnsZoneId` is empty | Needs `publicNetworkAccess` = `Disabled` |
| 3 | Service Bus namespace (Premium) | `SERVICE_BUS` → `privateEndpointSubnetId` and `privateDnsZoneId` | `{"privateEndpointSubnetId":"<subnet resource ID>","privateDnsZoneId":"<zone resource ID>"}` | `privatelink.servicebus.windows.net`, must already exist | The workflow requires the zone ID with the subnet ID, and Premium SKU |
| 4 | PostgreSQL flexible server | `POSTGRESQL` → `privateDnsZoneName` | `{"privateDnsZoneName":"privatelink.postgres.database.azure.com"}` | `privatelink.postgres.database.azure.com`, created by the PostgreSQL module and linked to the VNet | Already in the `POSTGRESQL` group; no private endpoint is needed for this one |

**Rules**
- `subnetName` defaults to `snet-<purpose>` when left out.
- An empty `privateDnsZoneId` means the module creates the zone in the resource group and links it to the VNet.
- Leave the private endpoint keys out to keep the feature off. The module defaults apply.
