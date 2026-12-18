// Pike naming:
//   Function app (Flex Consumption):  func-pike-<purpose>-<env>-<suffix>   e.g. func-pike-app-dev-<6 chars> (globally unique)
//   Flex Consumption plan:            asp-pike-<purpose>-func-<env>        one app per Flex plan
//   Runtime identity:                 id-func-pike-<purpose>-<env>         user-assigned; host storage + telemetry sign-in
//   Host storage account:             stfnpike<purpose><env><suffix>       Entra ID only; container app-package
//   Integration subnet:               snet-<purpose>-func                  only when FUNCTION_APP.subnetAddressPrefix is set
//   Diagnostic settings:              diag-<resource name>                 only with diagnosticWorkspaceId
//
// Microsoft rules: function app name 2-60 lowercase letters, digits and hyphens, not starting or ending with a hyphen,
// globally unique (<name>.azurewebsites.net); plan 1-60 letters, digits and hyphens; storage account 3-24 lowercase
// letters and digits, globally unique. resourceGuid = guid(resource group ID, resource type[, 'functionHost']) and
// <suffix> = the first characters of uniqueString(resourceGuid), as for the other globally unique Pike names.
//
// Based on Srinadh's eaas modules/function-app.bicep:
//   - Flex Consumption (FC1) plan holding one Linux app; runtime, scale and memory in functionAppConfig;
//   - its own user-assigned runtime identity, the only principal of the host storage (Storage Blob Data Owner, Queue
//     Data Contributor, Table Data Contributor) and of the code package container app-package;
//   - host storage with shared keys off (AzureWebJobsStorage__credential = managedidentity);
//   - Application Insights with Entra ID authentication (APPLICATIONINSIGHTS_AUTHENTICATION_STRING) and Monitoring
//     Metrics Publisher for the runtime identity;
//   - HTTPS only, TLS 1.2, no remote debugging, HTTP/2, no FTP and no basic-auth publishing;
//   - inbound access restrictions that deny by default; outbound through a subnet delegated to Microsoft.App/environments;
//   - all logs and metrics of the app (metrics of the plan) to Log Analytics.
// Differences: Pike naming and tags; runtime, version, memory, scale, zone redundancy, network and app settings come
// from the FUNCTION_APP GitHub Environment variable; the subnet is an existing one (FUNCTION_APP.subnetId), created
// here (snet-<purpose>-func in vnet-pike-<env>) or none; Application Insights is optional; Srinadh's prod private
// endpoint, Front Door rule and shared workload identity are not created (see README Limitations). Code is deployed
// by the application pipeline, not by this module.

@description('Environment token.')
@allowed(['dev', 'qa', 'uat', 'prod'])
param environmentName string

@description('Workload token (used for the workload tag).')
@minLength(3)
@maxLength(60)
param workload string

@description('Azure region of the plan, app and host storage (Flex Consumption must be offered there).')
param location string

@description('Purpose token, part of the names (2-11 lowercase letters/digits).')
@minLength(2)
@maxLength(11)
param purpose string

@description('Language runtime of the app.')
@allowed([
  'dotnet-isolated'
  'node'
  'python'
  'java'
  'powershell'
  'custom'
])
param runtimeName string

@description('Runtime version supported by Flex Consumption, for example 8.0 (dotnet-isolated), 22 (node), 3.12 (python), 21 (java), 7.4 (powershell), 1.0 (custom).')
param runtimeVersion string

@description('Memory of each instance in MB. Optional: FUNCTION_APP_INSTANCE_MEMORY_MB.')
@allowed([
  512
  2048
  4096
])
param instanceMemoryMB int = 2048

@description('Most instances the app scales out to (1-1000). Caps cost and the regional Flex quota. Optional: FUNCTION_APP_MAXIMUM_INSTANCE_COUNT.')
@minValue(1)
@maxValue(1000)
param maximumInstanceCount int = 40

@description('Always-ready instances per function group, for example [{"name":"http","instanceCount":1}]. Empty: scale to zero. Optional: FUNCTION_APP_ALWAYS_READY.')
param alwaysReady alwaysReadyType[] = []

@description('Spread the app across availability zones (needs Standard_ZRS host storage and at least 2 always-ready instances). Optional: FUNCTION_APP_ZONE_REDUNDANT.')
param zoneRedundant bool = false

@description('Replication of the host storage account. Optional: FUNCTION_APP_STORAGE_SKU.')
@allowed([
  'Standard_LRS'
  'Standard_ZRS'
  'Standard_GRS'
  'Standard_GZRS'
])
param storageSkuName string = 'Standard_LRS'

@description('Public network access to the app. Optional: FUNCTION_APP_PUBLIC_NETWORK_ACCESS.')
@allowed([
  'Enabled'
  'Disabled'
])
param publicNetworkAccess string = 'Enabled'

@description('Public IPs or CIDR ranges allowed to reach the app and its SCM site (a bare IP becomes /32). Everything else is denied; empty = no public source allowed. Optional: FUNCTION_APP_ALLOWED_IP_RANGES.')
param allowedIpRanges string[] = []

@description('Resource ID of an existing subnet delegated to Microsoft.App/environments for outbound VNet integration. Optional: FUNCTION_APP_SUBNET_ID.')
param subnetId string = ''

@description('Address prefix of snet-<purpose>-func, created in vnet-pike-<env> (delegated to Microsoft.App/environments; /27 or larger) when subnetId is empty. Empty: no VNet integration. Optional: FUNCTION_APP_SUBNET_ADDRESS_PREFIX.')
param subnetAddressPrefix string = ''

@description('Resource ID of the Application Insights component that receives the telemetry (Entra ID authentication). Empty: no telemetry. Optional: FUNCTION_APP_APPLICATION_INSIGHTS_RESOURCE_ID.')
param applicationInsightsResourceId string = ''

@description('Extra app settings {"NAME":"value"}; no secrets (use Key Vault references, resolved with the runtime identity). Replaced on every run. Optional: FUNCTION_APP_APP_SETTINGS.')
param appSettings object = {}

@description('Resource ID of a Log Analytics workspace for logs and metrics. Empty: no diagnostic settings. Optional: LOG_ANALYTICS_WORKSPACE_ID.')
param diagnosticWorkspaceId string = ''

@description('Tags. Must contain owner, cost-center and data-class; env and workload are added here.')
param tags object

type alwaysReadyType = {
  @description('Function group (http, blob, durable) or function:<name>.')
  name: string
  @description('Always-ready instances for it.')
  @minValue(0)
  instanceCount: int
}

var resourceTags = union(tags, { env: environmentName, workload: workload })
var siteGuid = guid(resourceGroup().id, 'Microsoft.Web/sites', 'functionApp')
var storageGuid = guid(resourceGroup().id, 'Microsoft.Storage/storageAccounts', 'functionHost')
var functionAppName = toLower('func-pike-${purpose}-${environmentName}-${take(uniqueString(siteGuid), 6)}')
var planName = 'asp-pike-${purpose}-func-${environmentName}'
var identityName = 'id-func-pike-${purpose}-${environmentName}'
var storageBase = 'stfnpike${purpose}${environmentName}'
// take(..., 24) never shortens the name (the suffix already stops at 24); it only tells Bicep the maximum length.
var storageName = take(toLower('${storageBase}${take(uniqueString(storageGuid), min(6, 24 - length(storageBase)))}'), 24)
var subnetName = 'snet-${purpose}-func'
var vnetName = 'vnet-pike-${environmentName}'
var storageSuffix = environment().suffixes.storage
var packageContainer = 'app-package'

var createSubnet = empty(subnetId) && !empty(subnetAddressPrefix)
var integrationSubnetId = !empty(subnetId) ? subnetId : (createSubnet ? '${vnet.id}/subnets/${subnetName}' : '')
var useAppInsights = !empty(applicationInsightsResourceId)
var appInsightsIdParts = split(applicationInsightsResourceId, '/')

// Built-in role definition IDs (the same in every Azure tenant).
var storageRoles = [
  'b7e6dc6d-f1e8-4753-8033-0f276bb0955b' // Storage Blob Data Owner
  '974c5e8b-45b9-4653-ba55-5f855dd0fb88' // Storage Queue Data Contributor
  '0a9a7e1f-b9d0-4cc4-a60d-0319b160aaa3' // Storage Table Data Contributor
]

// App Service admits every source while a site has no rules, so the app denies by default and allows only these
// ranges (as appService.bicep). App Service takes CIDR notation, so a bare address becomes /32.
var accessRules = [
  for (range, i) in allowedIpRanges: {
    name: 'allow-ip-${i}'
    priority: 100 + i
    action: 'Allow'
    ipAddress: contains(range, '/') ? range : '${range}/32'
  }
]

// Settings this module owns; FUNCTION_APP.appSettings may not repeat them (checked by the workflow).
var managedSettings = concat(
  [
    { name: 'AzureWebJobsStorage__credential', value: 'managedidentity' }
    { name: 'AzureWebJobsStorage__clientId', value: runtimeIdentity.properties.clientId }
    { name: 'AzureWebJobsStorage__blobServiceUri', value: 'https://${storageName}.blob.${storageSuffix}' }
    { name: 'AzureWebJobsStorage__queueServiceUri', value: 'https://${storageName}.queue.${storageSuffix}' }
    { name: 'AzureWebJobsStorage__tableServiceUri', value: 'https://${storageName}.table.${storageSuffix}' }
    // DefaultAzureCredential in the app's code signs in as the runtime identity.
    { name: 'AZURE_CLIENT_ID', value: runtimeIdentity.properties.clientId }
  ],
  useAppInsights
    ? [
        { name: 'APPLICATIONINSIGHTS_CONNECTION_STRING', value: appInsights!.properties.ConnectionString }
        { name: 'APPLICATIONINSIGHTS_AUTHENTICATION_STRING', value: 'Authorization=AAD;ClientId=${runtimeIdentity.properties.clientId}' }
      ]
    : []
)
var extraSettings = [
  for setting in items(appSettings): {
    name: setting.key
    value: string(setting.value)
  }
]

resource vnet 'Microsoft.Network/virtualNetworks@2025-07-01' existing = {
  name: vnetName
}

// Flex Consumption integrates through a subnet delegated to Microsoft.App/environments (not Microsoft.Web/serverFarms).
// Written on every run with the same prefix, so a re-run changes nothing.
resource integrationSubnet 'Microsoft.Network/virtualNetworks/subnets@2025-07-01' = if (createSubnet) {
  parent: vnet
  name: subnetName
  properties: {
    addressPrefix: subnetAddressPrefix
    delegations: [
      {
        name: 'flex-consumption-delegation'
        properties: {
          serviceName: 'Microsoft.App/environments'
        }
      }
    ]
  }
}

resource runtimeIdentity 'Microsoft.ManagedIdentity/userAssignedIdentities@2024-11-30' = {
  name: identityName
  location: location
  tags: resourceTags
}

// Host storage: AzureWebJobsStorage and the code package. Entra ID only (no shared keys), TLS 1.2, no public blobs.
resource hostStorage 'Microsoft.Storage/storageAccounts@2025-06-01' = {
  name: storageName
  location: location
  tags: resourceTags
  kind: 'StorageV2'
  sku: {
    name: storageSkuName
  }
  properties: {
    accessTier: 'Hot'
    allowBlobPublicAccess: false
    allowSharedKeyAccess: false
    defaultToOAuthAuthentication: true
    minimumTlsVersion: 'TLS1_2'
    supportsHttpsTrafficOnly: true
    publicNetworkAccess: 'Enabled'
    networkAcls: {
      bypass: 'AzureServices'
      defaultAction: 'Allow'
    }
  }
}

resource blobService 'Microsoft.Storage/storageAccounts/blobServices@2025-06-01' = {
  parent: hostStorage
  name: 'default'
}

resource packageContainerResource 'Microsoft.Storage/storageAccounts/blobServices/containers@2025-06-01' = {
  parent: blobService
  name: packageContainer
  properties: {
    publicAccess: 'None'
  }
}

// The runtime identity is the only principal of the host storage. Named after the identity's resource ID: the
// principal ID exists only at run time.
resource storageAccess 'Microsoft.Authorization/roleAssignments@2022-04-01' = [
  for roleId in storageRoles: {
    name: guid(hostStorage.id, runtimeIdentity.id, roleId)
    scope: hostStorage
    properties: {
      roleDefinitionId: subscriptionResourceId('Microsoft.Authorization/roleDefinitions', roleId)
      principalId: runtimeIdentity.properties.principalId
      principalType: 'ServicePrincipal'
      description: 'Function app ${functionAppName}: host storage and code package.'
    }
  }
]

// Application Insights may live in another resource group; read it there.
resource appInsights 'Microsoft.Insights/components@2020-02-02' existing = if (useAppInsights) {
  name: last(appInsightsIdParts)
  scope: resourceGroup(useAppInsights ? appInsightsIdParts[2] : subscription().subscriptionId, useAppInsights ? appInsightsIdParts[4] : resourceGroup().name)
}

// Telemetry sign-in for the runtime identity (Monitoring Metrics Publisher on the component).
module telemetryAccess 'functionAppInsightsAccess.bicep' = if (useAppInsights) {
  name: take('func-appi-access-${functionAppName}', 64)
  scope: resourceGroup(useAppInsights ? appInsightsIdParts[2] : subscription().subscriptionId, useAppInsights ? appInsightsIdParts[4] : resourceGroup().name)
  params: {
    applicationInsightsName: last(appInsightsIdParts)
    principalId: runtimeIdentity.properties.principalId
    identityResourceId: runtimeIdentity.id
  }
}

resource plan 'Microsoft.Web/serverfarms@2025-03-01' = {
  name: planName
  location: location
  tags: resourceTags
  kind: 'functionapp'
  sku: {
    name: 'FC1'
    tier: 'FlexConsumption'
  }
  properties: {
    reserved: true
    zoneRedundant: zoneRedundant
  }
}

resource site 'Microsoft.Web/sites@2025-03-01' = {
  name: functionAppName
  location: location
  tags: resourceTags
  kind: 'functionapp,linux'
  identity: {
    type: 'UserAssigned'
    userAssignedIdentities: {
      '${runtimeIdentity.id}': {}
    }
  }
  properties: {
    serverFarmId: plan.id
    httpsOnly: true
    clientAffinityEnabled: false
    publicNetworkAccess: publicNetworkAccess
    virtualNetworkSubnetId: empty(integrationSubnetId) ? null : integrationSubnetId
    // Key Vault references in app settings resolve with the runtime identity (grant it Key Vault Secrets User).
    keyVaultReferenceIdentity: runtimeIdentity.id
    // Flex Consumption takes the runtime, scale and code package here and rejects the older worker-runtime settings.
    functionAppConfig: {
      deployment: {
        storage: {
          type: 'blobContainer'
          value: '${hostStorage.properties.primaryEndpoints.blob}${packageContainer}'
          authentication: {
            type: 'UserAssignedIdentity'
            userAssignedIdentityResourceId: runtimeIdentity.id
          }
        }
      }
      runtime: {
        name: runtimeName
        version: runtimeVersion
      }
      scaleAndConcurrency: {
        maximumInstanceCount: maximumInstanceCount
        instanceMemoryMB: instanceMemoryMB
        alwaysReady: alwaysReady
      }
    }
    siteConfig: {
      minTlsVersion: '1.2'
      scmMinTlsVersion: '1.2'
      ftpsState: 'Disabled'
      remoteDebuggingEnabled: false
      http20Enabled: true
      ipSecurityRestrictions: accessRules
      ipSecurityRestrictionsDefaultAction: 'Deny'
      scmIpSecurityRestrictionsUseMain: true
      scmIpSecurityRestrictionsDefaultAction: 'Deny'
      // Replaced on every run (settings added by hand are lost).
      appSettings: concat(managedSettings, extraSettings)
    }
  }
  // The code package container and the storage grants must exist before the app first reads its package.
  dependsOn: [
    packageContainerResource
    storageAccess
    integrationSubnet
    telemetryAccess
  ]
}

// No FTP and no basic-auth (publishing profile) deployments: teams deploy with Entra ID.
resource ftpPolicy 'Microsoft.Web/sites/basicPublishingCredentialsPolicies@2025-03-01' = {
  parent: site
  name: 'ftp'
  properties: {
    allow: false
  }
}

// App Service applies one change to a site at a time, so the site's own writes run one after another.
resource scmPolicy 'Microsoft.Web/sites/basicPublishingCredentialsPolicies@2025-03-01' = {
  parent: site
  name: 'scm'
  properties: {
    allow: false
  }
  dependsOn: [
    ftpPolicy
  ]
}

resource siteDiagnostics 'Microsoft.Insights/diagnosticSettings@2021-05-01-preview' = if (!empty(diagnosticWorkspaceId)) {
  name: 'diag-${functionAppName}'
  scope: site
  properties: {
    workspaceId: diagnosticWorkspaceId
    logs: [
      {
        categoryGroup: 'allLogs'
        enabled: true
      }
    ]
    metrics: [
      {
        category: 'AllMetrics'
        enabled: true
      }
    ]
  }
}

// The plan has metrics only.
resource planDiagnostics 'Microsoft.Insights/diagnosticSettings@2021-05-01-preview' = if (!empty(diagnosticWorkspaceId)) {
  name: 'diag-${planName}'
  scope: plan
  properties: {
    workspaceId: diagnosticWorkspaceId
    metrics: [
      {
        category: 'AllMetrics'
        enabled: true
      }
    ]
  }
}

resource storageDiagnostics 'Microsoft.Insights/diagnosticSettings@2021-05-01-preview' = if (!empty(diagnosticWorkspaceId)) {
  name: 'diag-${storageName}'
  scope: hostStorage
  properties: {
    workspaceId: diagnosticWorkspaceId
    metrics: [
      {
        category: 'Transaction'
        enabled: true
      }
    ]
  }
}

output deployedResourceId string = site.id
output deployedResourceName string = site.name
@description('Globally defined GUID of the function app; its name suffix comes from it.')
output resourceGuid string = siteGuid
@description('Default host name of the app.')
output defaultHostName string = site.properties.defaultHostName
@description('Flex Consumption plan name.')
output planName string = plan.name
@description('Host storage account name.')
output storageAccountName string = hostStorage.name
@description('Resource ID of the runtime identity (grant it access to what the code calls).')
output runtimeIdentityId string = runtimeIdentity.id
@description('Principal ID of the runtime identity.')
output runtimeIdentityPrincipalId string = runtimeIdentity.properties.principalId
@description('Client ID of the runtime identity (AZURE_CLIENT_ID of the app).')
output runtimeIdentityClientId string = runtimeIdentity.properties.clientId
@description('Resource ID of the integration subnet (empty without VNet integration).')
output integrationSubnetId string = integrationSubnetId
