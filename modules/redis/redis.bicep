// Pike naming:
//   Cluster (Azure Managed Redis):  redis-pike-<purpose>-<env>-<suffix>   e.g. redis-pike-app-dev + 6-char suffix
//   Database:                       default (the only database a cluster can have)
//   Private endpoint:               pe-<cluster name>                     (only with privateEndpointSubnetId)
//   Diagnostic settings:            diag-<cluster name> (metrics) and diag-<cluster name>-db (connection logs)
//
// Microsoft rules (Microsoft.Cache/redisEnterprise): globally unique (<name>.<region>.redis.azure.net),
// 1-60 characters, letters, digits and hyphens, start and end with a letter or digit, no consecutive hyphens.
// Suffix = uniqueString(guid(resource group ID, resource type)): deterministic, so a re-run keeps the same name.
//
// Based on Srinadh's eaas modules/redis.bicep (Azure Managed Redis, the successor of Azure Cache for Redis):
//   - Entra ID only (access keys off), TLS 1.2, TLS clients on port 10000;
//   - default data access policy for managed identities, private endpoint (groupId redisEnterprise);
//   - cluster metrics and database connection logs to Log Analytics.
// Differences: Pike naming and tags; SKU, high availability, public access, eviction and clustering policy, access
// principals, private endpoint and diagnostics come from REDIS_* GitHub Environment variables instead of
// per-environment code. Azure Managed Redis has no IP firewall: public access relies on Entra ID alone.

@description('Environment token.')
@allowed(['dev', 'qa', 'uat', 'prod'])
param environmentName string

@description('Workload token (used for the workload tag).')
@minLength(3)
@maxLength(60)
param workload string

@description('Azure region of the cluster.')
param location string

@description('Purpose token, part of the name (2-11 lowercase letters/digits).')
@minLength(2)
@maxLength(11)
param purpose string

@description('Azure Managed Redis SKU, for example Balanced_B0, Balanced_B1, MemoryOptimized_M10 or ComputeOptimized_X3.')
@minLength(1)
param skuName string

@description('Replicated, zone-redundant data. It can be turned on later but never off again.')
param highAvailability bool

@description('Public network access to the cluster (Entra ID is always required).')
@allowed([
  'Enabled'
  'Disabled'
])
param publicNetworkAccess string

@description('What Redis removes when memory is full. Optional: REDIS_EVICTION_POLICY.')
@allowed([
  'AllKeysLFU'
  'AllKeysLRU'
  'AllKeysRandom'
  'VolatileLRU'
  'VolatileLFU'
  'VolatileTTL'
  'VolatileRandom'
  'NoEviction'
])
param evictionPolicy string = 'VolatileLRU'

@description('Clustering policy of the database. Fixed at creation. Optional: REDIS_CLUSTERING_POLICY.')
@allowed([
  'OSSCluster'
  'EnterpriseCluster'
])
param clusteringPolicy string = 'OSSCluster'

@description('Object IDs of managed identities that get the default data access policy (Entra groups are not supported). Optional: REDIS_ACCESS_PRINCIPAL_IDS.')
param accessPrincipalIds string[] = []

@description('Subnet resource ID for the cluster private endpoint. Empty: none. Optional: REDIS_PRIVATE_ENDPOINT_SUBNET_ID.')
param privateEndpointSubnetId string = ''

@description('Resource ID of the privatelink.redis.azure.net private DNS zone. Optional: REDIS_PRIVATE_DNS_ZONE_ID.')
param privateDnsZoneId string = ''

@description('Resource ID of a Log Analytics workspace for metrics and logs. Empty: no diagnostic settings. Optional: LOG_ANALYTICS_WORKSPACE_ID.')
param diagnosticWorkspaceId string = ''

@description('Tags. Must contain owner, cost-center and data-class; env and workload are added here.')
param tags object

var resourceTags = union(tags, { env: environmentName, workload: workload })
var resourceGuid = guid(resourceGroup().id, 'Microsoft.Cache/redisEnterprise')
var clusterName = toLower('redis-pike-${purpose}-${environmentName}-${take(uniqueString(resourceGuid), 6)}')

resource cluster 'Microsoft.Cache/redisEnterprise@2025-07-01' = {
  name: clusterName
  location: location
  tags: resourceTags
  sku: {
    name: skuName
  }
  properties: {
    highAvailability: highAvailability ? 'Enabled' : 'Disabled'
    minimumTlsVersion: '1.2'
    publicNetworkAccess: publicNetworkAccess
  }
}

// TLS clients on port 10000, Entra ID tokens only.
resource database 'Microsoft.Cache/redisEnterprise/databases@2025-07-01' = {
  parent: cluster
  name: 'default'
  properties: {
    clientProtocol: 'Encrypted'
    port: 10000
    clusteringPolicy: clusteringPolicy
    evictionPolicy: evictionPolicy
    accessKeysAuthentication: 'Disabled'
  }
}

// One at a time: the cluster accepts one update at a time. Names allow only letters and digits.
@batchSize(1)
resource accessAssignments 'Microsoft.Cache/redisEnterprise/databases/accessPolicyAssignments@2025-07-01' = [
  for principalId in accessPrincipalIds: {
    parent: database
    name: replace(principalId, '-', '')
    properties: {
      accessPolicyName: 'default'
      user: {
        objectId: principalId
      }
    }
  }
]

module privateEndpoint '../networking/private-endpoint/privateEndpoint.bicep' = if (!empty(privateEndpointSubnetId)) {
  name: take('pe-${clusterName}', 64)
  params: {
    name: 'pe-${clusterName}'
    location: location
    tags: resourceTags
    subnetId: privateEndpointSubnetId
    targetResourceId: cluster.id
    groupId: 'redisEnterprise'
    dnsZoneConfigName: 'privatelink-redis-azure-net'
    privateDnsZoneId: privateDnsZoneId
  }
  dependsOn: [
    database
    accessAssignments
  ]
}

// The cluster has metrics only; the database has the connection logs only.
resource clusterDiagnostics 'Microsoft.Insights/diagnosticSettings@2021-05-01-preview' = if (!empty(diagnosticWorkspaceId)) {
  name: 'diag-${clusterName}'
  scope: cluster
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

resource databaseDiagnostics 'Microsoft.Insights/diagnosticSettings@2021-05-01-preview' = if (!empty(diagnosticWorkspaceId)) {
  name: 'diag-${clusterName}-db'
  scope: database
  properties: {
    workspaceId: diagnosticWorkspaceId
    logs: [
      {
        categoryGroup: 'allLogs'
        enabled: true
      }
    ]
  }
}

output deployedResourceId string = cluster.id
output deployedResourceName string = cluster.name
output resourceGuid string = resourceGuid
@description('Host name clients connect to over TLS on port 10000.')
output hostName string = cluster.properties.hostName
