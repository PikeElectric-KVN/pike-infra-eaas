# Dev Environment Variables and Their Values

GitHub Environment: **dev** (all modules, including Service Bus). Existing values are transcribed exactly as provided. Rows marked *proposed* or *optional, module default* come from the repo's `docs/github-environment-variables.md`. GitHub secrets are listed in [Secrets to Add](#secrets-to-add).

## To Add Now

The 47 GitHub variables to create:
- Rows 1-44 go in the `dev` environment: 40 module groups (JSON objects) and 4 Container App configs (one per app).
- Rows 35-44 are needed only when their `resourceTargets` key in `input.json` is `yes`. Row 44 (`DRIFT_DETECTION`) is also read by every drift check.
- Rows 45-46 are optional **repository variables** (Settings → Secrets and variables → Actions → *Variables* → **Repository variables**), not `dev` environment variables, because the drift workflow reads them before any environment is selected. `false` (or not set) = off. Every optional setting is defined in its group with the module's default value, so the run passes each one explicitly and never reports "keeps the module default". `LOG_ANALYTICS_WORKSPACE_ID` is `LOG_ANALYTICS` → `workspaceId`.

| S.No | GitHub Variable | Value |
|---|---|---|
| 1 | `RBAC_CONFIG` | `{"pimReaderRoleDefinitionId":"acdd72a7-3385-48ef-bd42-f606fba81ae7","readerRoleDefinitionId":"acdd72a7-3385-48ef-bd42-f606fba81ae7","scope":"resourceGroup","pimRequestType":"AdminAssign","pimMaxDuration":"P90D","pimJustification":"<business reason / ticket number>","pimClientId":"","pimRolePolicies":{"acdd72a7-3385-48ef-bd42-f606fba81ae7":{"name":"Reader","maxDuration":"P90D","ticketPattern":"[A-Z][A-Z0-9]+-[0-9]+"}}}` |
| 2 | `AZURE_CONTEXT` | `{"tags":{"owner":"<owner>","cost-center":"<cost-center>","data-class":"<data-class>","ManagedBy":"Bicep"}}` |
| 3 | `VIRTUAL_NETWORK` | `{"addressPrefixes":["10.40.0.0/16"],"dnsServers":[]}` |
| 4 | `SUBNET` | `{"addressPrefix":"10.40.1.0/24","privateEndpointNetworkPolicies":"Enabled","privateLinkServiceNetworkPolicies":"Enabled","serviceEndpoints":[]}` |
| 5 | `ROUTE_TABLE` | `{"disableBgpPropagation":false,"routes":[]}` |
| 6 | `NSG` | `{"securityRules":[]}` |
| 7 | `APP_GATEWAY` | `{"backendHttpSettings":[{"name":"http-settings-80","port":80,"protocol":"Http","requestTimeout":30,"cookieBasedAffinity":"Disabled","probeName":"probe-http"}],"backendPools":[{"name":"backend-pool-001","backendAddresses":[]}],"enableHttp2":true,"frontendPorts":[{"name":"port-http-80","port":80}],"healthProbes":[{"name":"probe-http","protocol":"Http","host":"127.0.0.1","path":"/health","interval":30,"timeout":30,"unhealthyThreshold":3,"statusCodes":["200-399"]}],"listeners":[{"name":"listener-public-http","frontendIPConfigurationName":"frontend-public","frontendPortName":"port-http-80","protocol":"Http"},{"name":"listener-private-http","frontendIPConfigurationName":"frontend-private","frontendPortName":"port-http-80","protocol":"Http"}],"maxCapacity":5,"minCapacity":2,"privateFrontendIp":"10.40.2.10","routingRules":[{"name":"rule-public-http","priority":100,"listenerName":"listener-public-http","backendPoolName":"backend-pool-001","httpSettingName":"http-settings-80"},{"name":"rule-private-http","priority":101,"listenerName":"listener-private-http","backendPoolName":"backend-pool-001","httpSettingName":"http-settings-80"}],"sku":"Standard_v2","subnetAddressPrefix":"10.40.2.0/24"}` |
| 8 | `LOAD_BALANCER` | `{"backendPools":[{"name":"backend-pool-001","addresses":[]}],"frontends":[{"name":"frontend-private-001","privateIp":"10.40.1.10"}],"probes":[{"name":"probe-tcp-80","protocol":"Tcp","port":80,"intervalInSeconds":15,"numberOfProbes":2}],"rules":[{"name":"rule-tcp-80","frontendName":"frontend-private-001","backendPoolName":"backend-pool-001","probeName":"probe-tcp-80","protocol":"Tcp","frontendPort":80,"backendPort":80,"idleTimeoutInMinutes":4,"enableFloatingIp":false,"enableTcpReset":true}],"sku":"Standard","tier":"Regional"}` |
| 9 | `KEY_VAULT` | `{"publicNetworkAccess":"Enabled","purgeProtection":true,"rbacAuthorization":true,"sku":"standard","skuFamily":"A","softDeleteRetentionDays":7}` |
| 10 | `STORAGE_ACCOUNT` | `{"accessTier":"Hot","allowBlobPublicAccess":false,"allowSharedKeyAccess":true,"blobServiceName":"default","containerNames":["appdata"],"containerPublicAccess":"None","httpsOnly":true,"kind":"StorageV2","minTlsVersion":"TLS1_2","publicNetworkAccess":"Enabled","sku":"Standard_LRS"}` |
| 11 | `AZURE_SQL` | `{"adminUsername":"pikehexsqladmin","capacity":5,"maxSizeGb":2,"minTlsVersion":"1.2","publicNetworkAccess":"Disabled","sku":"Basic","tier":"Basic","version":"12.0"}` |
| 12 | `AZURE_OPENAI` | `{"publicNetworkAccess":"Enabled","sku":"S0"}` |
| 13 | `VM_COMMON` | `{"adminUsername":"azureadmin","bootDiagnosticsEnabled":true,"diskType":"StandardSSD_LRS","osDiskSizeGb":128,"privateIpAllocationMethod":"Dynamic"}` |
| 14 | `VM_LINUX` | `{"image":"Canonical:ubuntu-24_04-lts:server:latest","size":"Standard_B2ats_v2"}` |
| 15 | `VM_WINDOWS` | `{"image":"MicrosoftWindowsServer:WindowsServer:2022-datacenter-azure-edition:latest","size":"Standard_B2als_v2"}` |
| 16 | `VM_WINDOWS_SQL` | `{"image":"MicrosoftSQLServer:SQL2022-WS2022:sqldev-gen2:latest","size":"Standard_D2as_v5"}` |
| 17 | `BACKUP` | `{"storageRedundancy":"LocallyRedundant","policyType":"Enhanced","scheduleTime":"01:00","timeZone":"UTC","dailyRetentionDays":14,"instantRestoreDays":2,"weeklyRetentionWeeks":0,"weeklyRetentionDay":"Sunday","monthlyRetentionMonths":0,"yearlyRetentionYears":0,"crossRegionRestore":"Disabled","softDeleteState":"AlwaysON","softDeleteRetentionDays":14,"immutabilityState":"Disabled","publicNetworkAccess":"Enabled","crossSubscriptionRestore":"Disabled","alertActionGroupId":""}` |
| 18 | `POSTGRESQL` | `{"adminUsername":"pikehexpgadmin","backupRetentionDays":7,"geoRedundantBackup":"Disabled","haMode":"Disabled","privateDnsZoneName":"privatelink.postgres.database.azure.com","sku":"Standard_D2ads_v5","storageSizeGb":32,"subnetAddressPrefix":"10.40.3.0/28","tier":"GeneralPurpose","version":"15"}` |
| 19 | `APP_SERVICE` | `{"allowedIpRanges":[],"alwaysOn":true,"appSettings":{},"minTlsVersion":"1.2","planCapacity":1,"planSku":"S1","publicNetworkAccess":"Enabled","routeAllTraffic":true,"runtime":"DOTNETCORE\|8.0","subnetAddressPrefix":"10.40.4.0/24","zoneRedundant":false}` |
| 20 | `LOG_ANALYTICS` | `{"dailyQuotaGb":1,"retentionDays":30,"sku":"PerGB2018","disableLocalAuth":true,"publicNetworkAccessIngestion":"Enabled","publicNetworkAccessQuery":"Enabled","capacityReservationGb":0,"workspaceId":""}` |
| 21 | `APP_INSIGHTS` | `{"applicationType":"web","samplingPercentage":100,"disableLocalAuth":true,"publicNetworkAccessIngestion":"Enabled","publicNetworkAccessQuery":"Enabled","agentExtensionVersion":"~3"}` |
| 22 | `CONTAINER_REGISTRY` | `{"sku":"Standard","publicNetworkAccess":"Enabled","zoneRedundancy":false,"imports":[{"source":"docker.io/library/postgres:16-alpine","image":"postgres:16-alpine"}],"options":{}}` |
| 23 | `CONTAINER_APPS_ENVIRONMENT` | `{"subnetAddressPrefix":"10.40.8.0/27","internal":false,"zoneRedundant":false,"workloadProfiles":[{"name":"Consumption","workloadProfileType":"Consumption"}],"publicNetworkAccess":"Enabled","privateEndpoint":{"enabled":false},"peerEncryption":true,"mtls":false,"identityType":"None","nfsStorages":[]}` |
| 24 | `FRONT_DOOR` | `{"sku":"Standard_AzureFrontDoor","responseTimeoutSeconds":60,"originGroups":[],"routes":[],"customDomains":[],"ruleSets":[],"wafPolicy":{}}` |
| 25 | `SERVICE_BUS` | `{"sku":"Standard","publicNetworkAccess":"Enabled","capacity":1,"zoneRedundant":false,"queues":[],"topics":[],"grants":[],"privateEndpointSubnetId":"","privateDnsZoneId":""}` |
| 26 | `CONTAINER_APP_POSTGRESQL_CONFIG` | `{"registry":{"useDeployedRegistry":true},"containers":[{"name":"postgres","image":"{registry}/postgres:16-alpine","resources":{"cpu":1,"memory":"2Gi"},"env":[{"name":"POSTGRES_USER","value":"pikeadmin"},{"name":"POSTGRES_DB","value":"pikedb"},{"name":"POSTGRES_PASSWORD","secretRef":"postgres-password"},{"name":"PGDATA","value":"/var/lib/postgresql/data/pgdata"}],"probes":[{"type":"Liveness","tcpSocket":{"port":5432},"periodSeconds":30,"failureThreshold":3}],"volumeMounts":[{"volumeName":"pgdata","mountPath":"/var/lib/postgresql/data"}]}],"volumes":[{"name":"pgdata","storageType":"EmptyDir"}],"ingress":{"external":false,"transport":"tcp","targetPort":5432,"exposedPort":5432},"scale":{"minReplicas":1,"maxReplicas":1}}` |
| 27 | `CONTAINER_APP_BACKEND_CONFIG` | `{"workloadProfileName":"Consumption","registry":{"useDeployedRegistry":true},"keyVault":{"useDeployedKeyVault":true},"containers":[{"name":"backend","image":"mcr.microsoft.com/k8se/quickstart:latest","resources":{"cpu":0.5,"memory":"1Gi"},"env":[{"name":"APP_ROLE","value":"backend"}]}],"ingress":{"external":true,"targetPort":80,"transport":"auto","allowInsecure":false},"scale":{"minReplicas":1,"maxReplicas":3,"rules":[{"name":"http-scaling","http":{"metadata":{"concurrentRequests":"50"}}}]}}` |
| 28 | `CONTAINER_APP_FRONTEND_CONFIG` | `{"registry":{"useDeployedRegistry":true},"containers":[{"name":"frontend","image":"mcr.microsoft.com/k8se/quickstart:latest","resources":{"cpu":0.25,"memory":"0.5Gi"}}],"ingress":{"external":true,"targetPort":80,"transport":"auto"},"scale":{"minReplicas":1,"maxReplicas":3,"rules":[{"name":"http-scaling","http":{"metadata":{"concurrentRequests":"100"}}}]}}` |
| 29 | `CONTAINER_APP_RUNTIME_CONFIG` | `{"registry":{"useDeployedRegistry":true},"keyVault":{"useDeployedKeyVault":true},"containers":[{"name":"runtime","image":"mcr.microsoft.com/k8se/quickstart:latest","resources":{"cpu":0.5,"memory":"1Gi"},"env":[{"name":"PIKE_RUNTIME_KEY","secretRef":"runtime-key"},{"name":"POLL_INTERVAL","value":"2"}]}],"scale":{"minReplicas":1,"maxReplicas":3,"rules":[{"name":"cpu-scale","custom":{"type":"cpu","metadata":{"type":"Utilization","value":"70"}}}]},"secrets":[{"name":"runtime-key","keyVaultUrl":"{keyVault}/secrets/runtime-key","identity":"created"}]}` |
| 30 | `DATA_FACTORY` | `{"publicNetworkAccess":"Enabled","managedVirtualNetwork":true,"dataLakeStorageAccountName":"","privateEndpointSubnetId":"","privateDnsZoneId":"","portalPrivateDnsZoneId":""}` |
| 31 | `DATABRICKS` | `{"sku":"premium","publicNetworkAccess":"Enabled","noPublicIp":true,"hostSubnetAddressPrefix":"10.40.5.0/24","containerSubnetAddressPrefix":"10.40.6.0/24"}` |
| 32 | `EVENT_GRID` | `{"publicNetworkAccess":"Enabled","allowedIpRanges":[],"inputSchema":"EventGridSchema","disableLocalAuth":true,"grants":[],"privateEndpointSubnetId":"","privateDnsZoneId":""}` |
| 33 | `REDIS` | `{"sku":"Balanced_B0","highAvailability":false,"publicNetworkAccess":"Enabled","evictionPolicy":"VolatileLRU","clusteringPolicy":"OSSCluster","accessPrincipalIds":[],"privateEndpointSubnetId":"","privateDnsZoneId":""}` |
| 34 | `NAT_GATEWAY` | `{"idleTimeoutInMinutes":4,"publicIpZones":[]}` |
| 35 | `BASTION` | `{"sku":"Standard","virtualNetworkResourceId":"","subnetAddressPrefix":"10.40.7.0/26","deployNetworkSecurityGroup":true,"allowedSourceAddressPrefixes":[],"scaleUnits":2,"enableTunneling":true,"enableIpConnect":false,"enableShareableLink":false,"enableFileCopy":false,"disableCopyPaste":false,"enableKerberos":false,"enablePrivateOnly":false,"enableSessionRecording":false,"publicIpZones":[]}` |
| 36 | `LOGIC_APP` | `{"state":"Enabled","identityType":"SystemAssigned","userAssignedIdentityId":"","allowedCallerIpRanges":[],"definition":{},"definitionParameters":{},"integrationAccountId":""}` |
| 37 | `DATA_LAKE` | `{"sku":"Standard_LRS","publicNetworkAccess":"Enabled","accessTier":"Hot","fileSystems":["raw","curated"],"networkDefaultAction":"Deny","networkBypass":"AzureServices","allowedIpRanges":[],"allowedSubnetIds":[],"allowSharedKeyAccess":false,"infrastructureEncryption":true,"softDeleteRetentionDays":7,"grants":[],"privateEndpointSubnetId":"","blobPrivateDnsZoneId":"","dfsPrivateDnsZoneId":""}` |
| 38 | `COMMUNICATION_SERVICES` | `{"dataLocation":"United States","disableLocalAuth":true,"identityType":"None","userAssignedIdentityIds":[],"publicNetworkAccess":"","grants":[],"deployEmailService":false,"azureManagedDomain":true,"customDomainName":"","linkCustomDomain":false,"userEngagementTracking":"Disabled"}` |
| 39 | `POWER_BI_EMBEDDED` | `{"sku":"A1","administrators":["SKumarMunis-Hex-adm@pike.com"],"grants":[]}` |
| 40 | `FABRIC_CAPACITY` | `{"sku":"F2","administrators":["SKumarMunis-Hex-adm@pike.com"],"grants":[]}` |
| 41 | `AKS` | `{"skuTier":"Free","systemNodeVmSize":"Standard_D2s_v5","kubernetesVersion":"","systemNodeMinCount":1,"systemNodeMaxCount":3,"systemNodeOsSku":"","maxPods":250,"availabilityZones":[],"userNodePools":[],"subnetId":"","subnetAddressPrefix":"10.40.16.0/24","networkDataplane":"cilium","networkPolicy":"cilium","podCidr":"10.244.0.0/16","serviceCidr":"172.16.0.0/16","dnsServiceIp":"172.16.0.10","outboundType":"loadBalancer","natGatewayResourceId":"","routeTableResourceId":"","privateCluster":false,"authorizedIpRanges":[],"disableLocalAccounts":true,"adminGroupObjectIds":[],"containerRegistryResourceId":"","upgradeChannel":"patch","nodeOsUpgradeChannel":"NodeImage","enableMaintenanceWindow":true,"maintenanceDay":"Sunday","maintenanceStartTime":"00:00","maintenanceDurationHours":4,"maintenanceUtcOffset":"+00:00","enableImageCleaner":true,"imageCleanerIntervalHours":168,"enableKeyVaultSecretsProvider":true,"enableAzurePolicy":true,"enableDefender":false,"diagnosticLogCategories":["kube-audit-admin","guard","cluster-autoscaler"]}` |
| 42 | `FUNCTION_APP` | `{"runtimeName":"dotnet-isolated","runtimeVersion":"10.0","instanceMemoryMB":2048,"maximumInstanceCount":40,"alwaysReady":[],"zoneRedundant":false,"storageSku":"Standard_LRS","publicNetworkAccess":"Enabled","allowedIpRanges":[],"subnetId":"","subnetAddressPrefix":"10.40.9.0/27","applicationInsightsResourceId":"","appSettings":{}}` |
| 43 | `MONITOR_ALERTS` | `{"deployActionGroup":true,"actionGroupShortName":"","emailReceivers":["SKumarMunis-Hex-adm@pike.com"],"existingActionGroupIds":[],"metricAlerts":[],"logAlerts":[],"activityLogAlerts":[]}` |
| 44 | `DRIFT_DETECTION` | `{"clientId":"","readerScope":"resourceGroup","whatIfRoleDefinitionId":"","federatedSubject":"","ignoredChanges":[]}` |
| 45 | `DRIFT_DETECT_ENABLED` *(repository variable, optional)* | `false` |
| 46 | `DRIFT_DETECT_OPEN_ISSUE` *(repository variable, optional)* | `false` |
| 47 | `SUBSCRIPTION` | `{"managementGroupId":"<management group ID>","workloadType":"DevTest","ownerRoleDefinitionId":"<role definition GUID>","displayName":"","roleAssignments":[],"clientId":""}` |

Row 1 (`RBAC_CONFIG`), PIM keys:
- They are read only when `accessRequests.pim.request` = `yes`. `AdminAssign` and `P90D` are *proposed*; the access owner decides them. Replace the `pimJustification` placeholder with a real reason.
- `pimClientId` is filled in after a subscription Owner has deployed the PIM identity once: it is the `clientId` output of `id-pim-pike-dev` (see [modules/access/pim/README.md](../modules/access/pim/README.md)). Empty = requests are submitted with `AZURE_CLIENT_ID`, which then needs User Access Administrator in addition to Contributor.
- `pimRolePolicies` holds the per-role rules: only the listed roles can be requested, up to `maxDuration`, and with a ticket number in `pimJustification` that matches `ticketPattern`. The Reader rule (90 days, Jira-style number such as `ABC-123`) is *proposed*; the access owner decides it. Without this key the rules are **not** checked and the run shows a warning. Rules: [modules/access/pim/README.md](../modules/access/pim/README.md#per-role-rules).

Rows 45-46:
- `DRIFT_DETECT_ENABLED` = `true` turns on the weekly drift check (Mondays 04:00 UTC). A manual run of *PIKE Drift Detection* always works, whatever this value is.
- `DRIFT_DETECT_OPEN_ISSUE` = `true` makes scheduled runs open or update the issue "PIKE drift detected" when drift is found, and close it when a later check is clean.

Row 47 (`SUBSCRIPTION`):
- It goes in the `dev` environment, and is needed only to create a new subscription with the workflow *PIKE Azure Subscription Creation*. The deployment workflow does not read it.
- Replace both placeholders; the workflow rejects them before it creates anything. `workloadType` is `DevTest` (*proposed*) or `Production`.
- It also needs the secret `AZURE_BILLING_SCOPE` (see [Secrets to Add](#secrets-to-add)). Details: [modules/subscription/README.md](../modules/subscription/README.md).

---

## Secrets to Add

GitHub secrets go in **Settings → Environments → dev → Environment secrets**, not in variables. The workflow masks them in every log and never prints their values. A JSON secret must be one line of valid JSON.

| S.No | GitHub Secret | When it is needed | Value |
|---|---|---|---|
| 1 | `AZURE_CLIENT_ID` | Always | Client ID of the app registration the workflow signs in with (OIDC). |
| 2 | `AZURE_TENANT_ID` | Always | Microsoft Entra tenant ID. |
| 3 | `AZURE_SUBSCRIPTION_ID` | Always | ID of the subscription to deploy into. |
| 4 | `KEY_VAULT_SECRETS` | When a Container App config reads a secret from Key Vault (`keyVaultUrl`). The test Runtime config reads `runtime-key`; the real Backend config also reads `database-url`. | `{"runtime-key":"<value>","database-url":"<database connection string>"}` |
| 5 | `CONTAINER_APP_POSTGRESQL_SECRETS` | When the PostgreSQL Container App is `yes`. Its config uses `secretRef: postgres-password`. | `{"postgres-password":"<strong password>"}` |
| 6 | `POSTGRESQL_ADMIN_PASSWORD` | When the PostgreSQL Flexible Server is `yes`. | Administrator password (plain text, not JSON). |
| 7 | `SQL_ADMIN_PASSWORD` | When Azure SQL is `yes`. | Administrator password (plain text, not JSON). |
| 8 | `VM_ADMIN_PASSWORD` | When any virtual machine is `yes`. | Administrator password (plain text, not JSON). |
| 9 | `CONTAINER_APP_BACKEND_SECRETS`, `CONTAINER_APP_FRONTEND_SECRETS`, `CONTAINER_APP_RUNTIME_SECRETS` | Not needed with the current configs. Only when an app config uses `secretRef` for a secret that is neither in Key Vault nor in another secret. | `{"<secret name>":"<value>"}` |
| 10 | `MONITOR_ALERTS_WEBHOOKS` | Optional. Only when `monitorAlerts` is `yes` and the action group should also call webhooks (Teams, ITSM). A webhook URL carries its token, so it is a secret, not a variable. Not set = email receivers only. | `{"<receiver name>":"https://<webhook URL>"}` |
| 11 | `AZURE_BILLING_SCOPE` | Only to create a new subscription (*PIKE Azure Subscription Creation*). The identity that signs in needs the billing role *Azure subscription creator* on this invoice section. | `/providers/Microsoft.Billing/billingAccounts/<account>/billingProfiles/<profile>/invoiceSections/<section>` (plain text, not JSON) |

**For the next run:** secrets 1-3 (already set), `KEY_VAULT_SECRETS` with at least `runtime-key`, and `CONTAINER_APP_POSTGRESQL_SECRETS`. Add the passwords (6-8) only for the resources you set to `yes`, and `AZURE_BILLING_SCOPE` (11) only before you create a subscription.

The PIM identity needs **no** secret: it signs in with OIDC. Its client ID (`RBAC_CONFIG.pimClientId`) and `SUBSCRIPTION.clientId` are variables.

### How `KEY_VAULT_SECRETS` works

- Each name and value in the JSON becomes one Key Vault secret. The secrets are written in the same deployment as the Key Vault, so they exist before any Container App starts.
- The workflow writes them through Azure Resource Manager. The workflow identity needs no Key Vault data role, and the vault firewall does not block it.
- The workflow checks the names before What-If. Each name must be 1-127 letters, digits and hyphens, and each value must be non-empty text. The log lists the secret names, never the values.
- The names must match the `keyVaultUrl` paths in the app configs. `{keyVault}/secrets/runtime-key` needs the name `runtime-key`.
- If the Key Vault already exists and was added only because a Container App needs it, the workflow still applies it when `KEY_VAULT_SECRETS` is set, so the secrets are written. Without the secret, an existing vault is left as it is.
- Each run writes the values again; Key Vault keeps the older values as versions. A name you remove from the JSON stays in the vault; it is not deleted.

---

**Total:** 313 variables (96 existing, 217 added). GitHub allows 100 variables per environment.

The private DNS zone and private endpoint modules have no variables of their own. Their switches are in the Container Registry, Container Apps Environment, Service Bus, PostgreSQL, Data Factory, Event Grid, Redis and Data Lake groups.

Grouped format: the workflow reads these as one JSON variable per module group (see the division table below; the JSON values are in *To Add Now*). The flat names in this list are what the workflow and the modules receive after expansion, so they stay the reference for each setting.

## Variables by Module

### Tags and Access (RBAC and PIM)

| S.No | Environment Variable | Value |
|---|---|---|
| 1 | `PIM_READER_ROLE_DEFINITION_ID` | `acdd72a7-3385-48ef-bd42-f606fba81ae7` |
| 2 | `RBAC_READER_ROLE_DEFINITION_ID` | `acdd72a7-3385-48ef-bd42-f606fba81ae7` |
| 3 | `RBAC_SCOPE` | `resourceGroup` |
| 4 | `RESOURCE_TAGS` | `{"owner":"<owner>","cost-center":"<cost-center>","data-class":"<data-class>","ManagedBy":"Bicep"}` *(fill in the placeholders)* |
| 303 | `PIM_REQUEST_TYPE` | `AdminAssign` *(proposed)*: or `AdminUpdate`, `AdminRemove`, `AdminExtend`, `AdminRenew` |
| 304 | `PIM_MAX_DURATION` | `P90D` *(proposed)*: ISO 8601 duration from the list in `modules/access/pim/pim.bicep` |
| 305 | `PIM_JUSTIFICATION` | `<business reason / ticket number>` *(fill in)*: required when `accessRequests.pim.request` = `yes` |
| 306 | `PIM_CLIENT_ID` | `""` *(optional, fill in after the PIM identity is deployed)*: the `clientId` output of `id-pim-pike-dev`; empty = PIM requests are submitted with `AZURE_CLIENT_ID` |
| 313 | `PIM_ROLE_POLICIES` | `{"acdd72a7-3385-48ef-bd42-f606fba81ae7":{"name":"Reader","maxDuration":"P90D","ticketPattern":"[A-Z][A-Z0-9]+-[0-9]+"}}` *(proposed)*: per-role rules; not set = not checked |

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
| 56 | `AZURE_SQL_VERSION` | `12.0` |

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
| 76 | `BACKUP_WEEKLY_RETENTION_WEEKS` | `0` *(optional, module default)* |
| 77 | `BACKUP_WEEKLY_RETENTION_DAY` | `Sunday` *(optional, module default)* |
| 78 | `BACKUP_MONTHLY_RETENTION_MONTHS` | `0` *(optional, module default)* |
| 79 | `BACKUP_YEARLY_RETENTION_YEARS` | `0` *(optional, module default)* |
| 80 | `BACKUP_CROSS_REGION_RESTORE` | `Disabled` *(optional, module default)*: `Enabled` needs `GeoRedundant` |
| 81 | `BACKUP_SOFT_DELETE_STATE` | `AlwaysON` *(optional, module default)*: only value `AlwaysON` |
| 82 | `BACKUP_SOFT_DELETE_RETENTION_DAYS` | `14` *(optional, module default)*: (14–180) |
| 83 | `BACKUP_IMMUTABILITY_STATE` | `Disabled` *(optional, module default)* |
| 84 | `BACKUP_PUBLIC_NETWORK_ACCESS` | `Enabled` *(optional, module default)* |
| 85 | `BACKUP_CROSS_SUBSCRIPTION_RESTORE` | `Disabled` *(optional, module default)* |
| 86 | `BACKUP_ALERT_ACTION_GROUP_ID` | `""` *(optional, module default)*: action group for job-failure alerts |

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
| 102 | `APP_SERVICE_PLAN_SKU` | `S1` *(B1 has no quota in the subscription; use B1 again once the quota is approved)* |
| 103 | `APP_SERVICE_PUBLIC_NETWORK_ACCESS` | `Enabled` |
| 104 | `APP_SERVICE_ROUTE_ALL_TRAFFIC` | `TRUE` |
| 105 | `APP_SERVICE_RUNTIME` | `DOTNETCORE&#124;8.0` |
| 106 | `APP_SERVICE_SUBNET_ADDRESS_PREFIX` | `10.40.4.0/24` |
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
| 115 | `LOG_ANALYTICS_CAPACITY_RESERVATION_GB` | `0` *(optional, module default)*: only with `CapacityReservation` |
| 116 | `LOG_ANALYTICS_WORKSPACE_ID` | `""` *(optional, module default)*: resource ID of the existing workspace, for diagnostics |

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
| 127 | `CONTAINER_REGISTRY_OPTIONS` | `{}` *(optional, module default)*: JSON object of the optional settings, e.g. `{"privateEndpoint":{"enabled":true,"subnetName":"snet-app","privateDnsZoneId":""}}` (Premium only) |
| 128 | `CONTAINER_REGISTRY_IMPORTS` | `[{"source":"docker.io/library/postgres:16-alpine","image":"postgres:16-alpine"}]` *(images the workflow copies into the registry after deploying it; not a module parameter)* |

**Note:** the workflow reads the Container Registry optional settings as one JSON variable, `CONTAINER_REGISTRY_OPTIONS`. The container platform README lists them as separate variables (for example `CONTAINER_REGISTRY_PRIVATE_ENDPOINT`). These two sources disagree; confirm which one to use before setting the registry's private endpoint.

### Container Apps Environment

| S.No | Environment Variable | Value |
|---|---|---|
| 129 | `CONTAINER_APPS_ENVIRONMENT_SUBNET_ADDRESS_PREFIX` | `10.40.8.0/27` *(proposed)* |
| 130 | `CONTAINER_APPS_ENVIRONMENT_INTERNAL` | `false` *(proposed)* |
| 131 | `CONTAINER_APPS_ENVIRONMENT_ZONE_REDUNDANT` | `false` *(proposed)* |
| 132 | `CONTAINER_APPS_ENVIRONMENT_WORKLOAD_PROFILES` | `[{"name":"Consumption","workloadProfileType":"Consumption"}]` *(proposed)* |
| 133 | `CONTAINER_APPS_ENVIRONMENT_PUBLIC_NETWORK_ACCESS` | `Enabled` *(proposed)* |
| 134 | `CONTAINER_APPS_ENVIRONMENT_PRIVATE_ENDPOINT` | `{"enabled":false}` *(optional, module default)*: to turn on: `{"enabled":true,"subnetName":"snet-app","privateDnsZoneId":""}` (needs public network access `Disabled`) |
| 135 | `CONTAINER_APPS_ENVIRONMENT_PEER_ENCRYPTION` | `true` *(optional, module default)* |
| 136 | `CONTAINER_APPS_ENVIRONMENT_MTLS` | `false` *(optional, module default)* |
| 137 | `CONTAINER_APPS_ENVIRONMENT_IDENTITY_TYPE` | `None` *(optional, module default)* |
| 138 | `CONTAINER_APPS_ENVIRONMENT_NFS_STORAGES` | `[]` *(optional, module default)* |

### Container Apps (one variable per app)

| S.No | Environment Variable | Value |
|---|---|---|
| 139 | `CONTAINER_APP_POSTGRESQL_CONFIG` | Single-line JSON, shown in *To Add Now* (row 26). Required only when `containerAppPostgresql` = yes |
| 140 | `CONTAINER_APP_BACKEND_CONFIG` | Single-line JSON, shown in *To Add Now* (row 27). Required only when `containerAppBackend` = yes |
| 141 | `CONTAINER_APP_FRONTEND_CONFIG` | Single-line JSON, shown in *To Add Now* (row 28). Required only when `containerAppFrontend` = yes |
| 142 | `CONTAINER_APP_RUNTIME_CONFIG` | Single-line JSON, shown in *To Add Now* (row 29). Required only when `containerAppRuntime` = yes |

### Azure Front Door

| S.No | Environment Variable | Value |
|---|---|---|
| 143 | `FRONT_DOOR_SKU` | `Standard_AzureFrontDoor` *(proposed; or `Premium_AzureFrontDoor`)* |
| 144 | `FRONT_DOOR_RESPONSE_TIMEOUT_SECONDS` | `60` *(optional, module default)*: 16–240 |
| 145 | `FRONT_DOOR_ORIGIN_GROUPS` | `[]` *(optional, module default)*: JSON array |
| 146 | `FRONT_DOOR_ROUTES` | `[]` *(optional, module default)*: JSON array |
| 147 | `FRONT_DOOR_CUSTOM_DOMAINS` | `[]` *(optional, module default)*: JSON array; the domain must be one you own |
| 148 | `FRONT_DOOR_RULE_SETS` | `[]` *(optional, module default)*: JSON array |
| 149 | `FRONT_DOOR_WAF_POLICY` | `{}` *(optional, module default)*: JSON object |

### Service Bus

| S.No | Environment Variable | Value |
|---|---|---|
| 150 | `SERVICE_BUS_SKU` | `Standard` *(proposed; `Premium` for a private endpoint)* |
| 151 | `SERVICE_BUS_PUBLIC_NETWORK_ACCESS` | `Enabled` *(proposed)* |
| 152 | `SERVICE_BUS_CAPACITY` | `1` *(optional, module default)*: Premium only |
| 153 | `SERVICE_BUS_ZONE_REDUNDANT` | `false` *(optional, module default)*: Premium only |
| 154 | `SERVICE_BUS_QUEUES` | `[]` *(optional, module default)*: JSON array |
| 155 | `SERVICE_BUS_TOPICS` | `[]` *(optional, module default)*: JSON array |
| 156 | `SERVICE_BUS_GRANTS` | `[]` *(optional, module default)*: JSON array |
| 157 | `SERVICE_BUS_PRIVATE_ENDPOINT_SUBNET_ID` | `""` *(optional, module default)*: subnet resource ID (Premium only) |
| 158 | `SERVICE_BUS_PRIVATE_DNS_ZONE_ID` | `""` *(optional, module default)*: zone resource ID (Premium only); required with the subnet ID |

### Data Factory

| S.No | Environment Variable | Value |
|---|---|---|
| 159 | `DATA_FACTORY_PUBLIC_NETWORK_ACCESS` | `Enabled` *(proposed)* |
| 160 | `DATA_FACTORY_MANAGED_VIRTUAL_NETWORK` | `true` *(proposed)* |
| 161 | `DATA_FACTORY_DATA_LAKE_STORAGE_ACCOUNT_NAME` | `""` *(optional, module default)*: storage account in the same resource group; managed private endpoints are created Pending and must be approved |
| 162 | `DATA_FACTORY_PRIVATE_ENDPOINT_SUBNET_ID` | `""` *(optional, module default)*: subnet resource ID |
| 163 | `DATA_FACTORY_PRIVATE_DNS_ZONE_ID` | `""` *(optional, module default)*: `privatelink.datafactory.azure.net` zone ID; required with the subnet ID |
| 164 | `DATA_FACTORY_PORTAL_PRIVATE_DNS_ZONE_ID` | `""` *(optional, module default)*: `privatelink.adf.azure.com` zone ID; required with the subnet ID |

### Databricks

| S.No | Environment Variable | Value |
|---|---|---|
| 165 | `DATABRICKS_SKU` | `premium` *(proposed)* |
| 166 | `DATABRICKS_PUBLIC_NETWORK_ACCESS` | `Enabled` *(proposed)* |
| 167 | `DATABRICKS_NO_PUBLIC_IP` | `true` *(proposed)* |
| 168 | `DATABRICKS_HOST_SUBNET_ADDRESS_PREFIX` | `10.40.5.0/24` *(proposed)* |
| 169 | `DATABRICKS_CONTAINER_SUBNET_ADDRESS_PREFIX` | `10.40.6.0/24` *(proposed)* |

### Event Grid

| S.No | Environment Variable | Value |
|---|---|---|
| 170 | `EVENT_GRID_PUBLIC_NETWORK_ACCESS` | `Enabled` *(proposed)* |
| 171 | `EVENT_GRID_ALLOWED_IP_RANGES` | `[]` *(proposed)* |
| 172 | `EVENT_GRID_INPUT_SCHEMA` | `EventGridSchema` *(optional, module default)* |
| 173 | `EVENT_GRID_DISABLE_LOCAL_AUTH` | `true` *(optional, module default)* |
| 174 | `EVENT_GRID_GRANTS` | `[]` *(optional, module default)*: JSON array `[{"principalId":"<object id>"}]` |
| 175 | `EVENT_GRID_PRIVATE_ENDPOINT_SUBNET_ID` | `""` *(optional, module default)*: subnet resource ID |
| 176 | `EVENT_GRID_PRIVATE_DNS_ZONE_ID` | `""` *(optional, module default)*: `privatelink.eventgrid.azure.net` zone ID; required with the subnet ID |

### Redis (Azure Managed Redis)

| S.No | Environment Variable | Value |
|---|---|---|
| 177 | `REDIS_SKU` | `Balanced_B0` *(proposed)* |
| 178 | `REDIS_HIGH_AVAILABILITY` | `false` *(proposed)* |
| 179 | `REDIS_PUBLIC_NETWORK_ACCESS` | `Enabled` *(proposed)* |
| 180 | `REDIS_EVICTION_POLICY` | `VolatileLRU` *(optional, module default)* |
| 181 | `REDIS_CLUSTERING_POLICY` | `OSSCluster` *(optional, module default)* |
| 182 | `REDIS_ACCESS_PRINCIPAL_IDS` | `[]` *(optional, module default)*: JSON array of managed identity object IDs |
| 183 | `REDIS_PRIVATE_ENDPOINT_SUBNET_ID` | `""` *(optional, module default)*: subnet resource ID |
| 184 | `REDIS_PRIVATE_DNS_ZONE_ID` | `""` *(optional, module default)*: `privatelink.redis.azure.net` zone ID; required with the subnet ID |

### NAT Gateway (used by Databricks)

| S.No | Environment Variable | Value |
|---|---|---|
| 185 | `NAT_GATEWAY_IDLE_TIMEOUT_IN_MINUTES` | `4` *(proposed)* |
| 186 | `NAT_GATEWAY_PUBLIC_IP_ZONES` | `[]` *(optional, module default)*: `["1","2","3"]` for a zone-redundant public IP |

### Azure Bastion

| S.No | Environment Variable | Value |
|---|---|---|
| 187 | `BASTION_SKU` | `Standard` *(proposed)*: `Developer` / `Basic` / `Standard` / `Premium` |
| 188 | `BASTION_VIRTUAL_NETWORK_RESOURCE_ID` | `""` *(optional, module default)*: existing VNet resource ID; empty = `vnet-pike-<env>` in this resource group |
| 189 | `BASTION_SUBNET_ADDRESS_PREFIX` | `10.40.7.0/26` *(proposed)*: AzureBastionSubnet, /26 or larger; empty = the subnet must already exist |
| 190 | `BASTION_DEPLOY_NETWORK_SECURITY_GROUP` | `true` *(optional, module default)* |
| 191 | `BASTION_ALLOWED_SOURCE_ADDRESS_PREFIXES` | `[]` *(optional, module default)*: empty = `Internet` |
| 192 | `BASTION_SCALE_UNITS` | `2` *(optional, module default)*: 2-50, Standard and Premium |
| 193 | `BASTION_ENABLE_TUNNELING` | `true` *(optional, module default)* |
| 194 | `BASTION_ENABLE_IP_CONNECT` | `false` *(optional, module default)* |
| 195 | `BASTION_ENABLE_SHAREABLE_LINK` | `false` *(optional, module default)* |
| 196 | `BASTION_ENABLE_FILE_COPY` | `false` *(optional, module default)* |
| 197 | `BASTION_DISABLE_COPY_PASTE` | `false` *(optional, module default)* |
| 198 | `BASTION_ENABLE_KERBEROS` | `false` *(optional, module default)* |
| 199 | `BASTION_ENABLE_PRIVATE_ONLY` | `false` *(optional, module default)*: Premium only |
| 200 | `BASTION_ENABLE_SESSION_RECORDING` | `false` *(optional, module default)*: Premium only |
| 201 | `BASTION_PUBLIC_IP_ZONES` | `[]` *(optional, module default)* |

### Logic App (Consumption)

| S.No | Environment Variable | Value |
|---|---|---|
| 202 | `LOGIC_APP_STATE` | `Enabled` *(proposed)* |
| 203 | `LOGIC_APP_IDENTITY_TYPE` | `SystemAssigned` *(optional, module default)* |
| 204 | `LOGIC_APP_USER_ASSIGNED_IDENTITY_ID` | `""` *(optional, module default)*: required with `UserAssigned` |
| 205 | `LOGIC_APP_ALLOWED_CALLER_IP_RANGES` | `[]` *(optional, module default)*: empty = only other Logic Apps can call |
| 206 | `LOGIC_APP_DEFINITION` | `{}` *(optional, module default)*: empty = blank workflow |
| 207 | `LOGIC_APP_DEFINITION_PARAMETERS` | `{}` *(optional, module default)*: no secrets |
| 208 | `LOGIC_APP_INTEGRATION_ACCOUNT_ID` | `""` *(optional, module default)* |

### Data Lake (ADLS Gen2)

| S.No | Environment Variable | Value |
|---|---|---|
| 209 | `DATA_LAKE_SKU` | `Standard_LRS` *(proposed)* |
| 210 | `DATA_LAKE_PUBLIC_NETWORK_ACCESS` | `Enabled` *(proposed)*: the firewall below decides |
| 211 | `DATA_LAKE_ACCESS_TIER` | `Hot` *(optional, module default)* |
| 212 | `DATA_LAKE_FILE_SYSTEMS` | `["raw","curated"]` *(proposed)* |
| 213 | `DATA_LAKE_NETWORK_DEFAULT_ACTION` | `Deny` *(optional, module default)* |
| 214 | `DATA_LAKE_NETWORK_BYPASS` | `AzureServices` *(optional, module default)* |
| 215 | `DATA_LAKE_ALLOWED_IP_RANGES` | `[]` *(optional, module default)*: no /31 |
| 216 | `DATA_LAKE_ALLOWED_SUBNET_IDS` | `[]` *(optional, module default)* |
| 217 | `DATA_LAKE_ALLOW_SHARED_KEY_ACCESS` | `false` *(optional, module default)* |
| 218 | `DATA_LAKE_INFRASTRUCTURE_ENCRYPTION` | `true` *(optional, module default)* |
| 219 | `DATA_LAKE_SOFT_DELETE_RETENTION_DAYS` | `7` *(optional, module default)*: 0 = off |
| 220 | `DATA_LAKE_GRANTS` | `[]` *(optional, module default)*: `[{"principalId":"<object id>","role":"StorageBlobDataContributor"}]` |
| 221 | `DATA_LAKE_PRIVATE_ENDPOINT_SUBNET_ID` | `""` *(optional, module default)*: subnet resource ID |
| 222 | `DATA_LAKE_BLOB_PRIVATE_DNS_ZONE_ID` | `""` *(optional, module default)*: `privatelink.blob.core.windows.net` zone ID; required with the subnet ID |
| 223 | `DATA_LAKE_DFS_PRIVATE_DNS_ZONE_ID` | `""` *(optional, module default)*: `privatelink.dfs.core.windows.net` zone ID; required with the subnet ID |

### Azure Communication Services

| S.No | Environment Variable | Value |
|---|---|---|
| 224 | `COMMUNICATION_SERVICES_DATA_LOCATION` | `United States` *(proposed)*: fixed at creation |
| 225 | `COMMUNICATION_SERVICES_DISABLE_LOCAL_AUTH` | `true` *(optional, module default)* |
| 226 | `COMMUNICATION_SERVICES_IDENTITY_TYPE` | `None` *(optional, module default)* |
| 227 | `COMMUNICATION_SERVICES_USER_ASSIGNED_IDENTITY_IDS` | `[]` *(optional, module default)* |
| 228 | `COMMUNICATION_SERVICES_PUBLIC_NETWORK_ACCESS` | `""` *(optional, module default)*: empty = Azure default |
| 229 | `COMMUNICATION_SERVICES_GRANTS` | `[]` *(optional, module default)*: `[{"principalId":"<sender object id>"}]` |
| 230 | `COMMUNICATION_SERVICES_DEPLOY_EMAIL_SERVICE` | `false` *(optional, module default)*: `true` adds Email Communication Services |
| 231 | `COMMUNICATION_SERVICES_AZURE_MANAGED_DOMAIN` | `true` *(optional, module default)* |
| 232 | `COMMUNICATION_SERVICES_CUSTOM_DOMAIN_NAME` | `""` *(optional, module default)* |
| 233 | `COMMUNICATION_SERVICES_LINK_CUSTOM_DOMAIN` | `false` *(optional, module default)*: `true` only after DNS verification |
| 234 | `COMMUNICATION_SERVICES_USER_ENGAGEMENT_TRACKING` | `Disabled` *(optional, module default)* |

### Power BI Embedded

| S.No | Environment Variable | Value |
|---|---|---|
| 235 | `POWER_BI_EMBEDDED_SKU` | `A1` *(proposed)* |
| 236 | `POWER_BI_EMBEDDED_ADMINISTRATORS` | `["SKumarMunis-Hex-adm@pike.com"]` *(interim, until the owner confirms)* |
| 237 | `POWER_BI_EMBEDDED_GRANTS` | `[]` *(optional, module default)* |

### Microsoft Fabric Capacity

| S.No | Environment Variable | Value |
|---|---|---|
| 238 | `FABRIC_CAPACITY_SKU` | `F2` *(proposed)* |
| 239 | `FABRIC_CAPACITY_ADMINISTRATORS` | `["SKumarMunis-Hex-adm@pike.com"]` *(interim, until the owner confirms)* |
| 240 | `FABRIC_CAPACITY_GRANTS` | `[]` *(optional, module default)* |

### Azure Kubernetes Service (AKS)

| S.No | Environment Variable | Value |
|---|---|---|
| 241 | `AKS_SKU_TIER` | `Free` *(proposed, as Srinadh's dev)*: `Free` / `Standard` / `Premium`; `Standard` for prod (uptime SLA) |
| 242 | `AKS_SYSTEM_NODE_VM_SIZE` | `Standard_D2s_v5` *(proposed, as Srinadh's dev)*: at least 2 vCPU and 4 GiB |
| 243 | `AKS_KUBERNETES_VERSION` | `""` *(optional, module default)*: empty = the AKS default at creation; a minor version such as `1.33`, never a patch version |
| 244 | `AKS_SYSTEM_NODE_MIN_COUNT` | `1` *(optional, module default)* |
| 245 | `AKS_SYSTEM_NODE_MAX_COUNT` | `3` *(optional, module default)* |
| 246 | `AKS_SYSTEM_NODE_OS_SKU` | `""` *(optional, module default)*: empty = the AKS default; `AzureLinux` or `Ubuntu` |
| 247 | `AKS_MAX_PODS` | `250` *(optional, module default)* |
| 248 | `AKS_AVAILABILITY_ZONES` | `[]` *(optional, module default)*: `["1","2","3"]` spreads the nodes; fixed at pool creation |
| 249 | `AKS_USER_NODE_POOLS` | `[]` *(optional, module default)*: `[{"name":"apps","vmSize":"Standard_D4s_v5","minCount":1,"maxCount":3}]` |
| 250 | `AKS_SUBNET_ID` | `""` *(optional, module default)*: existing node subnet resource ID; when set, no VNet and no subnet is created |
| 251 | `AKS_SUBNET_ADDRESS_PREFIX` | `10.40.16.0/24` *(proposed)*: `snet-app-aks` in `vnet-pike-dev`; required when `subnetId` is empty |
| 252 | `AKS_NETWORK_DATAPLANE` | `cilium` *(optional, module default)* |
| 253 | `AKS_NETWORK_POLICY` | `cilium` *(optional, module default)* |
| 254 | `AKS_POD_CIDR` | `10.244.0.0/16` *(optional, module default)*: overlay range, outside the VNet |
| 255 | `AKS_SERVICE_CIDR` | `172.16.0.0/16` *(optional, module default)* |
| 256 | `AKS_DNS_SERVICE_IP` | `172.16.0.10` *(optional, module default)*: inside the service CIDR |
| 257 | `AKS_OUTBOUND_TYPE` | `loadBalancer` *(optional, module default)*: `userAssignedNATGateway` or `userDefinedRouting` on request; fixed at creation |
| 258 | `AKS_NAT_GATEWAY_RESOURCE_ID` | `""` *(optional, module default)*: with `userAssignedNATGateway` |
| 259 | `AKS_ROUTE_TABLE_RESOURCE_ID` | `""` *(optional, module default)*: with `userDefinedRouting` |
| 260 | `AKS_PRIVATE_CLUSTER` | `false` *(optional, module default)*: fixed at creation |
| 261 | `AKS_AUTHORIZED_IP_RANGES` | `[]` *(optional, module default)*: add the office / VPN egress ranges; empty = any source (Entra ID sign-in still required) |
| 262 | `AKS_DISABLE_LOCAL_ACCOUNTS` | `true` *(optional, module default)* |
| 263 | `AKS_ADMIN_GROUP_OBJECT_IDS` | `[]` *(optional, module default)*: object ID of the Entra ID group of cluster admins |
| 264 | `AKS_CONTAINER_REGISTRY_RESOURCE_ID` | `""` *(optional, module default)*: registry the nodes pull from (AcrPull) |
| 265 | `AKS_UPGRADE_CHANNEL` | `patch` *(optional, module default)* |
| 266 | `AKS_NODE_OS_UPGRADE_CHANNEL` | `NodeImage` *(optional, module default)* |
| 267 | `AKS_ENABLE_MAINTENANCE_WINDOW` | `true` *(optional, module default)* |
| 268 | `AKS_MAINTENANCE_DAY` | `Sunday` *(optional, module default)* |
| 269 | `AKS_MAINTENANCE_START_TIME` | `00:00` *(optional, module default)* |
| 270 | `AKS_MAINTENANCE_DURATION_HOURS` | `4` *(optional, module default)* |
| 271 | `AKS_MAINTENANCE_UTC_OFFSET` | `+00:00` *(optional, module default)* |
| 272 | `AKS_ENABLE_IMAGE_CLEANER` | `true` *(optional, module default)* |
| 273 | `AKS_IMAGE_CLEANER_INTERVAL_HOURS` | `168` *(optional, module default)* |
| 274 | `AKS_ENABLE_KEY_VAULT_SECRETS_PROVIDER` | `true` *(optional, module default)* |
| 275 | `AKS_ENABLE_AZURE_POLICY` | `true` *(optional, module default)* |
| 276 | `AKS_ENABLE_DEFENDER` | `false` *(optional, module default)*: needs `LOG_ANALYTICS_WORKSPACE_ID` |
| 277 | `AKS_DIAGNOSTIC_LOG_CATEGORIES` | `["kube-audit-admin","guard","cluster-autoscaler"]` *(optional, module default)* |

### Function App (Flex Consumption)

| S.No | Environment Variable | Value |
|---|---|---|
| 278 | `FUNCTION_APP_RUNTIME_NAME` | `dotnet-isolated` *(proposed, as Srinadh's reference)*: `dotnet-isolated` / `node` / `python` / `java` / `powershell` / `custom` |
| 279 | `FUNCTION_APP_RUNTIME_VERSION` | `10.0` *(proposed, as Srinadh's reference)*: a version Flex Consumption supports for the runtime |
| 280 | `FUNCTION_APP_INSTANCE_MEMORY_MB` | `2048` *(optional, module default)*: `512` / `2048` / `4096` |
| 281 | `FUNCTION_APP_MAXIMUM_INSTANCE_COUNT` | `40` *(optional, module default)*: 1-1000 |
| 282 | `FUNCTION_APP_ALWAYS_READY` | `[]` *(optional, module default)*: empty = scale to zero |
| 283 | `FUNCTION_APP_ZONE_REDUNDANT` | `false` *(optional, module default)* |
| 284 | `FUNCTION_APP_STORAGE_SKU` | `Standard_LRS` *(optional, module default)* |
| 285 | `FUNCTION_APP_PUBLIC_NETWORK_ACCESS` | `Enabled` *(optional, module default)* |
| 286 | `FUNCTION_APP_ALLOWED_IP_RANGES` | `[]` *(optional, module default)*: add the callers' public ranges; empty = no public caller (deny by default) |
| 287 | `FUNCTION_APP_SUBNET_ID` | `""` *(optional, module default)*: existing subnet delegated to `Microsoft.App/environments`; when set, no VNet and no subnet is created |
| 288 | `FUNCTION_APP_SUBNET_ADDRESS_PREFIX` | `10.40.9.0/27` *(proposed)*: `snet-app-func` in `vnet-pike-dev`, /27 or larger; empty = no VNet integration |
| 289 | `FUNCTION_APP_APPLICATION_INSIGHTS_RESOURCE_ID` | `""` *(optional, module default)*: Application Insights resource ID; empty = no telemetry |
| 290 | `FUNCTION_APP_APP_SETTINGS` | `{}` *(optional, module default)*: no secrets (use Key Vault references) |

### Azure Monitor Alerts

| S.No | Environment Variable | Value |
|---|---|---|
| 291 | `MONITOR_ALERTS_DEPLOY_ACTION_GROUP` | `true` *(optional, module default)*: creates `ag-pike-app-dev` |
| 292 | `MONITOR_ALERTS_ACTION_GROUP_SHORT_NAME` | `""` *(optional, module default)*: empty = `pikeappdev`; at most 12 characters |
| 293 | `MONITOR_ALERTS_EMAIL_RECEIVERS` | `["SKumarMunis-Hex-adm@pike.com"]`: receives the alert emails (replace with a team distribution list later) |
| 294 | `MONITOR_ALERTS_EXISTING_ACTION_GROUP_IDS` | `[]` *(optional, module default)*: action groups every rule also notifies |
| 295 | `MONITOR_ALERTS_METRIC_ALERTS` | `[]` *(optional, module default)*: metric alert rules (format in `modules/monitor-alerts/README.md`) |
| 296 | `MONITOR_ALERTS_LOG_ALERTS` | `[]` *(optional, module default)*: log search alert rules |
| 297 | `MONITOR_ALERTS_ACTIVITY_LOG_ALERTS` | `[]` *(optional, module default)*: activity log alert rules; with no rules at all only the action group is created |

### Drift Detection

| S.No | Environment Variable | Value |
|---|---|---|
| 298 | `DRIFT_DETECTION_CLIENT_ID` | `""` *(fill in after the first `driftDetection` run)*: the `clientId` output of `id-drift-pike-dev`; empty = drift checks sign in with `AZURE_CLIENT_ID` |
| 299 | `DRIFT_DETECTION_READER_SCOPE` | `resourceGroup` *(optional, module default)*: `subscription` for VM / PostgreSQL SKU checks and resources in other resource groups |
| 300 | `DRIFT_DETECTION_WHAT_IF_ROLE_DEFINITION_ID` | `""` *(optional, module default)*: empty = the module creates the role `PIKE What-If Operator` |
| 301 | `DRIFT_DETECTION_FEDERATED_SUBJECT` | `""` *(optional, module default)*: empty = `repo:<owner>/<repository>:environment:dev` |
| 302 | `DRIFT_DETECTION_IGNORED_CHANGES` | `[]` *(optional)*: known What-If noise, `[{"resourceType":"<type>","path":"<property path>","reason":"<why>"}]` |

### Azure Subscription

Read only by *PIKE Azure Subscription Creation*.

| S.No | Environment Variable | Value |
|---|---|---|
| 307 | `SUBSCRIPTION_MANAGEMENT_GROUP_ID` | `<management group ID>` *(fill in)*: the ID (name), not the display name |
| 308 | `SUBSCRIPTION_WORKLOAD_TYPE` | `DevTest` *(proposed)*: or `Production` |
| 309 | `SUBSCRIPTION_OWNER_ROLE_DEFINITION_ID` | `<role definition GUID>` *(fill in)*: role given to `subscriptionRequest.ownerEmail` |
| 310 | `SUBSCRIPTION_DISPLAY_NAME` | `""` *(optional, module default)*: empty = `sub-pike-<workload>-<env>` |
| 311 | `SUBSCRIPTION_ROLE_ASSIGNMENTS` | `[]` *(optional, module default)*: `[{"principalId":"<object ID>","principalType":"Group","roleDefinitionGuid":"<GUID>"}]` |
| 312 | `SUBSCRIPTION_CLIENT_ID` | `""` *(optional)*: client ID of a separate identity with the billing role; empty = `AZURE_CLIENT_ID` |

---

## Proposed Variable Division by Resource

| # | Proposed Variable | Resource | Settings Included (Flat Names After Expansion) | Count |
|---|---|---|---|---|
| 1 | `RBAC_CONFIG` | Role assignments | `PIM_READER_ROLE_DEFINITION_ID`, `RBAC_READER_ROLE_DEFINITION_ID`, `RBAC_SCOPE`, `PIM_REQUEST_TYPE`, `PIM_MAX_DURATION`, `PIM_JUSTIFICATION`, `PIM_CLIENT_ID`, `PIM_ROLE_POLICIES` | 8 |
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
| 17 | `BACKUP` | VM backup (Recovery Services vault) | `BACKUP_STORAGE_REDUNDANCY`, `BACKUP_POLICY_TYPE`, `BACKUP_SCHEDULE_TIME`, `BACKUP_TIME_ZONE`, `BACKUP_DAILY_RETENTION_DAYS`, `BACKUP_INSTANT_RESTORE_DAYS`, `BACKUP_WEEKLY_RETENTION_WEEKS`, `BACKUP_WEEKLY_RETENTION_DAY`, `BACKUP_MONTHLY_RETENTION_MONTHS`, `BACKUP_YEARLY_RETENTION_YEARS`, `BACKUP_CROSS_REGION_RESTORE`, `BACKUP_SOFT_DELETE_STATE`, `BACKUP_SOFT_DELETE_RETENTION_DAYS`, `BACKUP_IMMUTABILITY_STATE`, `BACKUP_PUBLIC_NETWORK_ACCESS`, `BACKUP_CROSS_SUBSCRIPTION_RESTORE`, `BACKUP_ALERT_ACTION_GROUP_ID` | 17 |
| 18 | `POSTGRESQL` | PostgreSQL flexible server | `POSTGRESQL_ADMIN_USERNAME`, `POSTGRESQL_BACKUP_RETENTION_DAYS`, `POSTGRESQL_GEO_REDUNDANT_BACKUP`, `POSTGRESQL_HA_MODE`, `POSTGRESQL_PRIVATE_DNS_ZONE_NAME`, `POSTGRESQL_SKU`, `POSTGRESQL_STORAGE_SIZE_GB`, `POSTGRESQL_SUBNET_ADDRESS_PREFIX`, `POSTGRESQL_TIER`, `POSTGRESQL_VERSION` | 10 |
| 19 | `APP_SERVICE` | App Service plan and web app | `APP_SERVICE_ALLOWED_IP_RANGES`, `APP_SERVICE_ALWAYS_ON`, `APP_SERVICE_APP_SETTINGS`, `APP_SERVICE_MIN_TLS_VERSION`, `APP_SERVICE_PLAN_CAPACITY`, `APP_SERVICE_PLAN_SKU`, `APP_SERVICE_PUBLIC_NETWORK_ACCESS`, `APP_SERVICE_ROUTE_ALL_TRAFFIC`, `APP_SERVICE_RUNTIME`, `APP_SERVICE_SUBNET_ADDRESS_PREFIX`, `APP_SERVICE_ZONE_REDUNDANT` | 11 |
| 20 | `LOG_ANALYTICS` | Log Analytics workspace | `LOG_ANALYTICS_DAILY_QUOTA_GB`, `LOG_ANALYTICS_RETENTION_DAYS`, `LOG_ANALYTICS_SKU`, `LOG_ANALYTICS_DISABLE_LOCAL_AUTH`, `LOG_ANALYTICS_PUBLIC_NETWORK_ACCESS_INGESTION`, `LOG_ANALYTICS_PUBLIC_NETWORK_ACCESS_QUERY`, `LOG_ANALYTICS_CAPACITY_RESERVATION_GB`, `LOG_ANALYTICS_WORKSPACE_ID` | 8 |
| 21 | `APP_INSIGHTS` | Application Insights | `APP_INSIGHTS_APPLICATION_TYPE`, `APP_INSIGHTS_SAMPLING_PERCENTAGE`, `APP_INSIGHTS_DISABLE_LOCAL_AUTH`, `APP_INSIGHTS_PUBLIC_NETWORK_ACCESS_INGESTION`, `APP_INSIGHTS_PUBLIC_NETWORK_ACCESS_QUERY`, `APP_INSIGHTS_AGENT_EXTENSION_VERSION` | 6 |
| 22 | `CONTAINER_REGISTRY` | Container Registry | `CONTAINER_REGISTRY_SKU`, `CONTAINER_REGISTRY_PUBLIC_NETWORK_ACCESS`, `CONTAINER_REGISTRY_ZONE_REDUNDANCY`, `CONTAINER_REGISTRY_IMPORTS`, `CONTAINER_REGISTRY_OPTIONS` | 5 |
| 23 | `CONTAINER_APPS_ENVIRONMENT` | Container Apps environment | `CONTAINER_APPS_ENVIRONMENT_SUBNET_ADDRESS_PREFIX`, `CONTAINER_APPS_ENVIRONMENT_INTERNAL`, `CONTAINER_APPS_ENVIRONMENT_ZONE_REDUNDANT`, `CONTAINER_APPS_ENVIRONMENT_WORKLOAD_PROFILES`, `CONTAINER_APPS_ENVIRONMENT_PUBLIC_NETWORK_ACCESS`, `CONTAINER_APPS_ENVIRONMENT_PRIVATE_ENDPOINT`, `CONTAINER_APPS_ENVIRONMENT_PEER_ENCRYPTION`, `CONTAINER_APPS_ENVIRONMENT_MTLS`, `CONTAINER_APPS_ENVIRONMENT_IDENTITY_TYPE`, `CONTAINER_APPS_ENVIRONMENT_NFS_STORAGES` | 10 |
| 24 | `FRONT_DOOR` | Azure Front Door | `FRONT_DOOR_SKU`, `FRONT_DOOR_RESPONSE_TIMEOUT_SECONDS`, `FRONT_DOOR_ORIGIN_GROUPS`, `FRONT_DOOR_ROUTES`, `FRONT_DOOR_CUSTOM_DOMAINS`, `FRONT_DOOR_RULE_SETS`, `FRONT_DOOR_WAF_POLICY` | 7 |
| 25 | `SERVICE_BUS` | Service Bus namespace | `SERVICE_BUS_SKU`, `SERVICE_BUS_PUBLIC_NETWORK_ACCESS`, `SERVICE_BUS_CAPACITY`, `SERVICE_BUS_ZONE_REDUNDANT`, `SERVICE_BUS_QUEUES`, `SERVICE_BUS_TOPICS`, `SERVICE_BUS_GRANTS`, `SERVICE_BUS_PRIVATE_ENDPOINT_SUBNET_ID`, `SERVICE_BUS_PRIVATE_DNS_ZONE_ID` | 9 |
| 26 | `CONTAINER_APP_POSTGRESQL_CONFIG` | Container App (one per app) | `CONTAINER_APP_POSTGRESQL_CONFIG` | 1 |
| 27 | `CONTAINER_APP_BACKEND_CONFIG` | Container App (one per app) | `CONTAINER_APP_BACKEND_CONFIG` | 1 |
| 28 | `CONTAINER_APP_FRONTEND_CONFIG` | Container App (one per app) | `CONTAINER_APP_FRONTEND_CONFIG` | 1 |
| 29 | `CONTAINER_APP_RUNTIME_CONFIG` | Container App (one per app) | `CONTAINER_APP_RUNTIME_CONFIG` | 1 |
| 30 | `DATA_FACTORY` | Data Factory | `DATA_FACTORY_PUBLIC_NETWORK_ACCESS`, `DATA_FACTORY_MANAGED_VIRTUAL_NETWORK`, `DATA_FACTORY_DATA_LAKE_STORAGE_ACCOUNT_NAME`, `DATA_FACTORY_PRIVATE_ENDPOINT_SUBNET_ID`, `DATA_FACTORY_PRIVATE_DNS_ZONE_ID`, `DATA_FACTORY_PORTAL_PRIVATE_DNS_ZONE_ID` | 6 |
| 31 | `DATABRICKS` | Databricks workspace | `DATABRICKS_SKU`, `DATABRICKS_PUBLIC_NETWORK_ACCESS`, `DATABRICKS_NO_PUBLIC_IP`, `DATABRICKS_HOST_SUBNET_ADDRESS_PREFIX`, `DATABRICKS_CONTAINER_SUBNET_ADDRESS_PREFIX` | 5 |
| 32 | `EVENT_GRID` | Event Grid topic | `EVENT_GRID_PUBLIC_NETWORK_ACCESS`, `EVENT_GRID_ALLOWED_IP_RANGES`, `EVENT_GRID_INPUT_SCHEMA`, `EVENT_GRID_DISABLE_LOCAL_AUTH`, `EVENT_GRID_GRANTS`, `EVENT_GRID_PRIVATE_ENDPOINT_SUBNET_ID`, `EVENT_GRID_PRIVATE_DNS_ZONE_ID` | 7 |
| 33 | `REDIS` | Azure Managed Redis | `REDIS_SKU`, `REDIS_HIGH_AVAILABILITY`, `REDIS_PUBLIC_NETWORK_ACCESS`, `REDIS_EVICTION_POLICY`, `REDIS_CLUSTERING_POLICY`, `REDIS_ACCESS_PRINCIPAL_IDS`, `REDIS_PRIVATE_ENDPOINT_SUBNET_ID`, `REDIS_PRIVATE_DNS_ZONE_ID` | 8 |
| 34 | `NAT_GATEWAY` | NAT gateway | `NAT_GATEWAY_IDLE_TIMEOUT_IN_MINUTES`, `NAT_GATEWAY_PUBLIC_IP_ZONES` | 2 |
| 35 | `BASTION` | Azure Bastion | `BASTION_SKU`, `BASTION_VIRTUAL_NETWORK_RESOURCE_ID`, `BASTION_SUBNET_ADDRESS_PREFIX`, `BASTION_DEPLOY_NETWORK_SECURITY_GROUP`, `BASTION_ALLOWED_SOURCE_ADDRESS_PREFIXES`, `BASTION_SCALE_UNITS`, `BASTION_ENABLE_TUNNELING`, `BASTION_ENABLE_IP_CONNECT`, `BASTION_ENABLE_SHAREABLE_LINK`, `BASTION_ENABLE_FILE_COPY`, `BASTION_DISABLE_COPY_PASTE`, `BASTION_ENABLE_KERBEROS`, `BASTION_ENABLE_PRIVATE_ONLY`, `BASTION_ENABLE_SESSION_RECORDING`, `BASTION_PUBLIC_IP_ZONES` | 15 |
| 36 | `LOGIC_APP` | Logic App (Consumption) | `LOGIC_APP_STATE`, `LOGIC_APP_IDENTITY_TYPE`, `LOGIC_APP_USER_ASSIGNED_IDENTITY_ID`, `LOGIC_APP_ALLOWED_CALLER_IP_RANGES`, `LOGIC_APP_DEFINITION`, `LOGIC_APP_DEFINITION_PARAMETERS`, `LOGIC_APP_INTEGRATION_ACCOUNT_ID` | 7 |
| 37 | `DATA_LAKE` | Data Lake (ADLS Gen2) | `DATA_LAKE_SKU`, `DATA_LAKE_PUBLIC_NETWORK_ACCESS`, `DATA_LAKE_ACCESS_TIER`, `DATA_LAKE_FILE_SYSTEMS`, `DATA_LAKE_NETWORK_DEFAULT_ACTION`, `DATA_LAKE_NETWORK_BYPASS`, `DATA_LAKE_ALLOWED_IP_RANGES`, `DATA_LAKE_ALLOWED_SUBNET_IDS`, `DATA_LAKE_ALLOW_SHARED_KEY_ACCESS`, `DATA_LAKE_INFRASTRUCTURE_ENCRYPTION`, `DATA_LAKE_SOFT_DELETE_RETENTION_DAYS`, `DATA_LAKE_GRANTS`, `DATA_LAKE_PRIVATE_ENDPOINT_SUBNET_ID`, `DATA_LAKE_BLOB_PRIVATE_DNS_ZONE_ID`, `DATA_LAKE_DFS_PRIVATE_DNS_ZONE_ID` | 15 |
| 38 | `COMMUNICATION_SERVICES` | Azure Communication Services | `COMMUNICATION_SERVICES_DATA_LOCATION`, `COMMUNICATION_SERVICES_DISABLE_LOCAL_AUTH`, `COMMUNICATION_SERVICES_IDENTITY_TYPE`, `COMMUNICATION_SERVICES_USER_ASSIGNED_IDENTITY_IDS`, `COMMUNICATION_SERVICES_PUBLIC_NETWORK_ACCESS`, `COMMUNICATION_SERVICES_GRANTS`, `COMMUNICATION_SERVICES_DEPLOY_EMAIL_SERVICE`, `COMMUNICATION_SERVICES_AZURE_MANAGED_DOMAIN`, `COMMUNICATION_SERVICES_CUSTOM_DOMAIN_NAME`, `COMMUNICATION_SERVICES_LINK_CUSTOM_DOMAIN`, `COMMUNICATION_SERVICES_USER_ENGAGEMENT_TRACKING` | 11 |
| 39 | `POWER_BI_EMBEDDED` | Power BI Embedded capacity | `POWER_BI_EMBEDDED_SKU`, `POWER_BI_EMBEDDED_ADMINISTRATORS`, `POWER_BI_EMBEDDED_GRANTS` | 3 |
| 40 | `FABRIC_CAPACITY` | Microsoft Fabric capacity | `FABRIC_CAPACITY_SKU`, `FABRIC_CAPACITY_ADMINISTRATORS`, `FABRIC_CAPACITY_GRANTS` | 3 |
| 41 | `AKS` | Azure Kubernetes Service | `AKS_SKU_TIER`, `AKS_SYSTEM_NODE_VM_SIZE`, `AKS_KUBERNETES_VERSION`, `AKS_SYSTEM_NODE_MIN_COUNT`, `AKS_SYSTEM_NODE_MAX_COUNT`, `AKS_SYSTEM_NODE_OS_SKU`, `AKS_MAX_PODS`, `AKS_AVAILABILITY_ZONES`, `AKS_USER_NODE_POOLS`, `AKS_SUBNET_ID`, `AKS_SUBNET_ADDRESS_PREFIX`, `AKS_NETWORK_DATAPLANE`, `AKS_NETWORK_POLICY`, `AKS_POD_CIDR`, `AKS_SERVICE_CIDR`, `AKS_DNS_SERVICE_IP`, `AKS_OUTBOUND_TYPE`, `AKS_NAT_GATEWAY_RESOURCE_ID`, `AKS_ROUTE_TABLE_RESOURCE_ID`, `AKS_PRIVATE_CLUSTER`, `AKS_AUTHORIZED_IP_RANGES`, `AKS_DISABLE_LOCAL_ACCOUNTS`, `AKS_ADMIN_GROUP_OBJECT_IDS`, `AKS_CONTAINER_REGISTRY_RESOURCE_ID`, `AKS_UPGRADE_CHANNEL`, `AKS_NODE_OS_UPGRADE_CHANNEL`, `AKS_ENABLE_MAINTENANCE_WINDOW`, `AKS_MAINTENANCE_DAY`, `AKS_MAINTENANCE_START_TIME`, `AKS_MAINTENANCE_DURATION_HOURS`, `AKS_MAINTENANCE_UTC_OFFSET`, `AKS_ENABLE_IMAGE_CLEANER`, `AKS_IMAGE_CLEANER_INTERVAL_HOURS`, `AKS_ENABLE_KEY_VAULT_SECRETS_PROVIDER`, `AKS_ENABLE_AZURE_POLICY`, `AKS_ENABLE_DEFENDER`, `AKS_DIAGNOSTIC_LOG_CATEGORIES` | 37 |
| 42 | `FUNCTION_APP` | Function App (Flex Consumption) | `FUNCTION_APP_RUNTIME_NAME`, `FUNCTION_APP_RUNTIME_VERSION`, `FUNCTION_APP_INSTANCE_MEMORY_MB`, `FUNCTION_APP_MAXIMUM_INSTANCE_COUNT`, `FUNCTION_APP_ALWAYS_READY`, `FUNCTION_APP_ZONE_REDUNDANT`, `FUNCTION_APP_STORAGE_SKU`, `FUNCTION_APP_PUBLIC_NETWORK_ACCESS`, `FUNCTION_APP_ALLOWED_IP_RANGES`, `FUNCTION_APP_SUBNET_ID`, `FUNCTION_APP_SUBNET_ADDRESS_PREFIX`, `FUNCTION_APP_APPLICATION_INSIGHTS_RESOURCE_ID`, `FUNCTION_APP_APP_SETTINGS` | 13 |
| 43 | `MONITOR_ALERTS` | Azure Monitor alerts | `MONITOR_ALERTS_DEPLOY_ACTION_GROUP`, `MONITOR_ALERTS_ACTION_GROUP_SHORT_NAME`, `MONITOR_ALERTS_EMAIL_RECEIVERS`, `MONITOR_ALERTS_EXISTING_ACTION_GROUP_IDS`, `MONITOR_ALERTS_METRIC_ALERTS`, `MONITOR_ALERTS_LOG_ALERTS`, `MONITOR_ALERTS_ACTIVITY_LOG_ALERTS` | 7 |
| 44 | `DRIFT_DETECTION` | Drift detection identity and drift checks | `DRIFT_DETECTION_CLIENT_ID`, `DRIFT_DETECTION_READER_SCOPE`, `DRIFT_DETECTION_WHAT_IF_ROLE_DEFINITION_ID`, `DRIFT_DETECTION_FEDERATED_SUBJECT`, `DRIFT_DETECTION_IGNORED_CHANGES` | 5 |
| 47 | `SUBSCRIPTION` | New Azure subscription | `SUBSCRIPTION_MANAGEMENT_GROUP_ID`, `SUBSCRIPTION_WORKLOAD_TYPE`, `SUBSCRIPTION_OWNER_ROLE_DEFINITION_ID`, `SUBSCRIPTION_DISPLAY_NAME`, `SUBSCRIPTION_ROLE_ASSIGNMENTS`, `SUBSCRIPTION_CLIENT_ID` | 6 |

**Total:** 41 grouped variables + 4 per-app Container App variables = 45 variables, 311 settings. `LOG_ANALYTICS_WORKSPACE_ID` is in `LOG_ANALYTICS` as `workspaceId`. Secrets are not counted.

---

## Container Apps: Configuration Values

Each `CONTAINER_APP_<ROLE>_CONFIG` is one GitHub variable holding a single-line JSON object, shown in *To Add Now* (rows 26-29).

**Secrets (GitHub secrets, not variables):** `CONTAINER_APP_<ROLE>_SECRETS`, a JSON object of name to value, for example `{"postgres-password":"<strong password>"}` for PostgreSQL. Key Vault secrets referenced by the configs (`keyVaultUrl`) come from the GitHub secret `KEY_VAULT_SECRETS`, which the workflow writes into the vault when it deploys the Key Vault. See [Secrets to Add](#secrets-to-add).

### Test configs (sample image), now in To Add Now

The values for Backend, Frontend and Runtime in *To Add Now* are test configs. They run Microsoft's public sample image `mcr.microsoft.com/k8se/quickstart:latest` (a web page on port 80), so nothing has to be pushed to the registry before the run. They differ from the application configs below in these ways:

- Backend listens on port 80 instead of 8000.
- No health probes: the sample image has no `/health` path.
- Backend and Frontend have no Key Vault secret references. Runtime keeps one, `runtime-key`, so the secret written from `KEY_VAULT_SECRETS` and the app's Key Vault read role are tested. Set `KEY_VAULT_SECRETS` to at least `{"runtime-key":"<value>"}`.
- No Backend CORS policy (it pointed at the example address `app.example.com`).

`CONTAINER_APP_POSTGRESQL_CONFIG` is the real config. It uses the public `postgres:16-alpine` image, which the workflow imports into the registry because `CONTAINER_REGISTRY` lists it under `imports`. Nothing is run by hand.

### Application configs (use when the images are in the registry)

Use these only after the application build has pushed `pike-backend:1.0.0`, `pike-frontend:1.0.0` and `pike-runtime:1.0.0` to the registry. Before that, each app fails with `MANIFEST_UNKNOWN` (as in the Test_3 and Test_4 runs). The Backend also needs `database-url` in `KEY_VAULT_SECRETS`.

| S.No | GitHub Variable | Value |
|---|---|---|
| 1 | `CONTAINER_APP_BACKEND_CONFIG` | `{"workloadProfileName":"Consumption","registry":{"useDeployedRegistry":true},"keyVault":{"useDeployedKeyVault":true},"containers":[{"name":"backend","image":"{registry}/pike-backend:1.0.0","resources":{"cpu":0.5,"memory":"1Gi"},"env":[{"name":"DATABASE_URL","secretRef":"database-url"},{"name":"FRONTEND_URL","value":"https://app.example.com"}],"probes":[{"type":"Startup","httpGet":{"path":"/health","port":8000},"initialDelaySeconds":10,"periodSeconds":10,"failureThreshold":30},{"type":"Liveness","httpGet":{"path":"/health","port":8000},"periodSeconds":30,"failureThreshold":3},{"type":"Readiness","httpGet":{"path":"/health","port":8000},"periodSeconds":10,"failureThreshold":3}]}],"ingress":{"external":true,"targetPort":8000,"transport":"auto","allowInsecure":false,"corsPolicy":{"allowedOrigins":["https://app.example.com"],"allowedMethods":["GET","POST","PUT","PATCH","DELETE","OPTIONS"],"allowedHeaders":["*"],"allowCredentials":true}},"scale":{"minReplicas":1,"maxReplicas":3,"rules":[{"name":"http-scaling","http":{"metadata":{"concurrentRequests":"50"}}},{"name":"cpu-scaling","custom":{"type":"cpu","metadata":{"type":"Utilization","value":"70"}}}]},"secrets":[{"name":"database-url","keyVaultUrl":"{keyVault}/secrets/database-url","identity":"created"}]}` |
| 2 | `CONTAINER_APP_FRONTEND_CONFIG` | `{"registry":{"useDeployedRegistry":true},"containers":[{"name":"frontend","image":"{registry}/pike-frontend:1.0.0","resources":{"cpu":0.25,"memory":"0.5Gi"},"probes":[{"type":"Liveness","httpGet":{"path":"/health","port":80},"initialDelaySeconds":10,"periodSeconds":30}]}],"ingress":{"external":true,"targetPort":80,"transport":"auto"},"scale":{"minReplicas":1,"maxReplicas":3,"rules":[{"name":"http-scaling","http":{"metadata":{"concurrentRequests":"100"}}}]}}` |
| 3 | `CONTAINER_APP_RUNTIME_CONFIG` | `{"registry":{"useDeployedRegistry":true},"keyVault":{"useDeployedKeyVault":true},"containers":[{"name":"runtime","image":"{registry}/pike-runtime:1.0.0","resources":{"cpu":0.5,"memory":"1Gi"},"env":[{"name":"PIKE_RUNTIME_KEY","secretRef":"runtime-key"},{"name":"POLL_INTERVAL","value":"2"},{"name":"PYTHONUNBUFFERED","value":"1"}]}],"scale":{"minReplicas":1,"maxReplicas":3,"rules":[{"name":"cpu-scale","custom":{"type":"cpu","metadata":{"type":"Utilization","value":"70"}}}]},"secrets":[{"name":"runtime-key","keyVaultUrl":"{keyVault}/secrets/runtime-key","identity":"created"}]}` |

---

## Private Endpoints and Private DNS Zones

The modules below can create a private endpoint or the private DNS zone they use. The private DNS zone and private endpoint modules have no variables of their own. Each parent module sets them up from its group, and a private endpoint is created only when its switch is on.

| S.No | Module | Group variable and key | JSON to add | Private DNS zone | Notes |
|---|---|---|---|---|---|
| 1 | Container Registry (Premium) | `CONTAINER_REGISTRY` → `options` | `{"options":{"privateEndpoint":{"enabled":true,"subnetName":"snet-app","privateDnsZoneId":""}}}` | `privatelink.azurecr.io`, created in the resource group when `privateDnsZoneId` is empty | Premium only. Sets the flat variable `CONTAINER_REGISTRY_OPTIONS` |
| 2 | Container Apps environment | `CONTAINER_APPS_ENVIRONMENT` → `privateEndpoint` | `{"privateEndpoint":{"enabled":true,"subnetName":"snet-app","privateDnsZoneId":""}}` | `privatelink.<region>.azurecontainerapps.io`, created when `privateDnsZoneId` is empty | Needs `publicNetworkAccess` = `Disabled` |
| 3 | Service Bus namespace (Premium) | `SERVICE_BUS` → `privateEndpointSubnetId` and `privateDnsZoneId` | `{"privateEndpointSubnetId":"<subnet resource ID>","privateDnsZoneId":"<zone resource ID>"}` | `privatelink.servicebus.windows.net`, must already exist | The workflow requires the zone ID with the subnet ID, and Premium SKU |
| 4 | PostgreSQL flexible server | `POSTGRESQL` → `privateDnsZoneName` | `{"privateDnsZoneName":"privatelink.postgres.database.azure.com"}` | `privatelink.postgres.database.azure.com`, created by the PostgreSQL module and linked to the VNet | Already in the `POSTGRESQL` group; no private endpoint is needed for this one |
| 5 | Data Factory | `DATA_FACTORY` → `privateEndpointSubnetId`, `privateDnsZoneId`, `portalPrivateDnsZoneId` | `{"privateEndpointSubnetId":"<subnet resource ID>","privateDnsZoneId":"<zone resource ID>","portalPrivateDnsZoneId":"<zone resource ID>"}` | `privatelink.datafactory.azure.net` and `privatelink.adf.azure.com`, existing zones (not created by the module) | Two endpoints: `dataFactory` and `portal` |
| 6 | Event Grid topic | `EVENT_GRID` → `privateEndpointSubnetId` and `privateDnsZoneId` | `{"privateEndpointSubnetId":"<subnet resource ID>","privateDnsZoneId":"<zone resource ID>"}` | `privatelink.eventgrid.azure.net`, existing zone | |
| 7 | Azure Managed Redis | `REDIS` → `privateEndpointSubnetId` and `privateDnsZoneId` | `{"privateEndpointSubnetId":"<subnet resource ID>","privateDnsZoneId":"<zone resource ID>"}` | `privatelink.redis.azure.net`, existing zone | |
| 8 | Data Lake (ADLS Gen2) | `DATA_LAKE` → `privateEndpointSubnetId`, `blobPrivateDnsZoneId`, `dfsPrivateDnsZoneId` | `{"privateEndpointSubnetId":"<subnet resource ID>","blobPrivateDnsZoneId":"<zone resource ID>","dfsPrivateDnsZoneId":"<zone resource ID>"}` | `privatelink.blob.core.windows.net` and `privatelink.dfs.core.windows.net`, existing zones | Two endpoints, `blob` then `dfs`. The workflow requires both zone IDs with the subnet ID |

**Rules**
- `subnetName` defaults to `snet-<purpose>` when left out.
- An empty `privateDnsZoneId` means the module creates the zone in the resource group and links it to the VNet.
- Leave the private endpoint keys out to keep the feature off. The module defaults apply.
