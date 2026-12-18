// Pike naming:
//   Data factory:                adf-pike-<purpose>-<env>-<suffix>     e.g. adf-pike-app-dev + 6-char suffix
//   Managed virtual network:     default (fixed by Azure)
//   Integration runtime:         AutoResolveIntegrationRuntime (fixed by Azure)
//   Managed private endpoints:   mpe-<storage account name>-blob / -dfs   (only with dataLakeStorageAccountName)
//   Private endpoints:           pe-<factory name>-datafactory / -portal  (only with privateEndpointSubnetId)
//   Diagnostic setting:          diag-<factory name>                    (only with diagnosticWorkspaceId)
//
// Microsoft rules (Microsoft.DataFactory/factories): globally unique, 3-63 characters, letters, digits and hyphens,
// start and end with a letter or digit, no consecutive hyphens.
// Suffix = uniqueString(guid(resource group ID, resource type)): deterministic, so a re-run keeps the same name.
//
// Based on Srinadh's eaas modules/data-factory.bicep:
//   - system-assigned identity, managed virtual network with the AutoResolve integration runtime;
//   - managed private endpoints (blob and dfs) to a Data Lake storage account, and Storage Blob Data Contributor for
//     the factory identity on that account;
//   - private endpoints dataFactory and portal, all logs and metrics to Log Analytics.
// Differences: Pike naming and tags; every setting (public access, managed VNet, Data Lake, private endpoints,
// diagnostics) comes from DATA_FACTORY_* GitHub Environment variables instead of per-environment code, and each
// optional part is created only when its variable is set. Azure creates the managed private endpoints in the
// Pending state: approve them on the storage account (Networking -> Private endpoint connections).
// Pipelines, linked services and Git integration are the data team's content, not infrastructure.

@description('Environment token.')
@allowed(['dev', 'qa', 'uat', 'prod'])
param environmentName string

@description('Workload token (used for the workload tag).')
@minLength(3)
@maxLength(60)
param workload string

@description('Azure region of the factory.')
param location string

@description('Purpose token, part of the name (2-11 lowercase letters/digits).')
@minLength(2)
@maxLength(11)
param purpose string

@description('Public network access to the factory.')
@allowed([
  'Enabled'
  'Disabled'
])
param publicNetworkAccess string

@description('Create the managed virtual network and its AutoResolve integration runtime. Fixed once a runtime uses it. Optional: DATA_FACTORY_MANAGED_VIRTUAL_NETWORK.')
param managedVirtualNetwork bool = true

@description('Name of a Data Lake (hierarchical namespace) storage account in this resource group. Set: managed private endpoints blob + dfs and Storage Blob Data Contributor for the factory. Needs managedVirtualNetwork. Optional: DATA_FACTORY_DATA_LAKE_STORAGE_ACCOUNT_NAME.')
param dataLakeStorageAccountName string = ''

@description('Subnet resource ID for the dataFactory and portal private endpoints. Empty: none. Optional: DATA_FACTORY_PRIVATE_ENDPOINT_SUBNET_ID.')
param privateEndpointSubnetId string = ''

@description('Resource ID of the privatelink.datafactory.azure.net private DNS zone (dataFactory endpoint). Optional: DATA_FACTORY_PRIVATE_DNS_ZONE_ID.')
param privateDnsZoneId string = ''

@description('Resource ID of the privatelink.adf.azure.com private DNS zone (portal endpoint). Optional: DATA_FACTORY_PORTAL_PRIVATE_DNS_ZONE_ID.')
param portalPrivateDnsZoneId string = ''

@description('Resource ID of a Log Analytics workspace for logs and metrics. Empty: no diagnostic setting. Optional: LOG_ANALYTICS_WORKSPACE_ID.')
param diagnosticWorkspaceId string = ''

@description('Tags. Must contain owner, cost-center and data-class; env and workload are added here.')
param tags object

var resourceTags = union(tags, { env: environmentName, workload: workload })
var resourceGuid = guid(resourceGroup().id, 'Microsoft.DataFactory/factories')
var factoryName = toLower('adf-pike-${purpose}-${environmentName}-${take(uniqueString(resourceGuid), 6)}')
var withDataLake = managedVirtualNetwork && !empty(dataLakeStorageAccountName)
var withPrivateEndpoints = !empty(privateEndpointSubnetId)

// Azure built-in role definition ID (the same in every tenant).
var storageBlobDataContributor = 'ba92f5b4-2d11-453d-a403-e96b0029c9fe'

var lakeEndpoints = [
  { name: 'mpe-${dataLakeStorageAccountName}-blob', groupId: 'blob' }
  { name: 'mpe-${dataLakeStorageAccountName}-dfs', groupId: 'dfs' }
]

var privateEndpoints = [
  { groupId: 'dataFactory', suffix: 'datafactory', zoneConfig: 'privatelink-datafactory-azure-net', zoneId: privateDnsZoneId }
  { groupId: 'portal', suffix: 'portal', zoneConfig: 'privatelink-adf-azure-com', zoneId: portalPrivateDnsZoneId }
]

resource factory 'Microsoft.DataFactory/factories@2018-06-01' = {
  name: factoryName
  location: location
  tags: resourceTags
  identity: {
    type: 'SystemAssigned'
  }
  properties: {
    publicNetworkAccess: publicNetworkAccess
  }
}

// The managed VNet, its runtime and its endpoints take no tags.
resource managedVnet 'Microsoft.DataFactory/factories/managedVirtualNetworks@2018-06-01' = if (managedVirtualNetwork) {
  parent: factory
  name: 'default'
  properties: {}
}

resource runtime 'Microsoft.DataFactory/factories/integrationRuntimes@2018-06-01' = if (managedVirtualNetwork) {
  parent: factory
  name: 'AutoResolveIntegrationRuntime'
  properties: {
    type: 'Managed'
    managedVirtualNetwork: {
      referenceName: 'default'
      type: 'ManagedVirtualNetworkReference'
    }
    typeProperties: {
      computeProperties: {
        location: 'AutoResolve'
      }
    }
  }
  dependsOn: [
    managedVnet
  ]
}

resource lake 'Microsoft.Storage/storageAccounts@2023-05-01' existing = if (withDataLake) {
  name: withDataLake ? dataLakeStorageAccountName : 'none'
}

// One at a time and after the runtime: each one is a change to the same managed VNet.
@batchSize(1)
resource lakeEndpoint 'Microsoft.DataFactory/factories/managedVirtualNetworks/managedPrivateEndpoints@2018-06-01' = [
  for endpoint in (withDataLake ? lakeEndpoints : []): {
    name: '${factory.name}/default/${endpoint.name}'
    properties: {
      privateLinkResourceId: lake.id
      groupId: endpoint.groupId
    }
    dependsOn: [
      runtime
    ]
  }
]

// The factory identity reads and writes lake data.
resource lakeAccess 'Microsoft.Authorization/roleAssignments@2022-04-01' = if (withDataLake) {
  name: guid(resourceGroup().id, dataLakeStorageAccountName, factoryName, storageBlobDataContributor)
  scope: lake
  properties: {
    roleDefinitionId: subscriptionResourceId('Microsoft.Authorization/roleDefinitions', storageBlobDataContributor)
    principalId: factory.identity.principalId
    principalType: 'ServicePrincipal'
  }
}

// One at a time: both endpoints connect to the same factory.
@batchSize(1)
module privateEndpoint '../networking/private-endpoint/privateEndpoint.bicep' = [
  for endpoint in (withPrivateEndpoints ? privateEndpoints : []): {
    name: take('pe-${factoryName}-${endpoint.suffix}', 64)
    params: {
      name: 'pe-${factoryName}-${endpoint.suffix}'
      location: location
      tags: resourceTags
      subnetId: privateEndpointSubnetId
      targetResourceId: factory.id
      groupId: endpoint.groupId
      dnsZoneConfigName: endpoint.zoneConfig
      privateDnsZoneId: endpoint.zoneId
    }
  }
]

resource diagnostics 'Microsoft.Insights/diagnosticSettings@2021-05-01-preview' = if (!empty(diagnosticWorkspaceId)) {
  name: 'diag-${factoryName}'
  scope: factory
  properties: {
    workspaceId: diagnosticWorkspaceId
    logAnalyticsDestinationType: 'Dedicated'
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

output deployedResourceId string = factory.id
output deployedResourceName string = factory.name
output resourceGuid string = resourceGuid
@description('Object ID of the factory system-assigned identity.')
output principalId string = factory.identity.principalId
@description('Managed private endpoints to the Data Lake, created Pending: approve them on the storage account.')
output managedPrivateEndpointNames string[] = withDataLake ? map(lakeEndpoints, e => e.name) : []
