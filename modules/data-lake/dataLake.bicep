// Pike naming:
//   Data Lake (ADLS Gen2 storage account):  dlspike<purpose><env><suffix>     e.g. dlspikeappdev + 6-char suffix
//   File systems (containers):              from fileSystems                  e.g. raw, curated
//   Private endpoints:                      pe-<account>-blob, pe-<account>-dfs   (only with privateEndpointSubnetId)
//   Diagnostic settings:                    diag-<account>, diag-<account>-blob   (only with diagnosticWorkspaceId)
//
// Microsoft rule (Microsoft.Storage/storageAccounts): globally unique, 3-24 characters, lowercase letters and digits.
// Length budget (max 24): dlspike(7) + purpose(2-11) + env(2-4) = 11-22; the suffix fills the rest up to 6 and is
// never shorter than 3, so purpose + env may be at most 14 characters (the plan job checks this before deploying).
// resourceGuid = guid(resource group ID, resource type, 'dataLake'): deterministic, and different from the general
// storage account module (modules/storage), so both can live in one resource group.
//
// Why a separate module from modules/storage/storageAccount.bicep (Hexaware): that module creates a general-purpose
// blob account without hierarchical namespace (documented as not supported there) and is left unchanged. The Data
// Lake keeps its naming pattern, suffix rule, tags and outputs, and adds the Data Lake features below.
//
// Based on Srinadh's eaas modules/storage-account.bicep (the "dls" row, isHnsEnabled: true):
//   - StorageV2 with hierarchical namespace (fixed at creation), blob versioning never on with it;
//   - Entra ID only: shared key off by default, OAuth by default in the portal, no anonymous access, no cross-tenant
//     replication, TLS 1.2, HTTPS only, infrastructure (double) encryption;
//   - firewall that denies by default: allowed IP ranges and subnets, trusted Azure services bypass;
//   - blob and container soft delete; private file systems;
//   - Storage Blob Data role grants on the account; private endpoints blob + dfs; diagnostics.
// Differences: Pike naming and tags; every setting comes from the DATA_LAKE GitHub Environment variable; grants take
// the role name and principal type; Premium (BlockBlobStorage) SKUs are supported as well.

@description('Environment token.')
@allowed(['dev', 'qa', 'uat', 'prod'])
param environmentName string

@description('Workload token (used for the workload tag).')
@minLength(3)
@maxLength(60)
param workload string

@description('Azure region.')
param location string

@description('Purpose token, part of the name (2-11 lowercase letters/digits).')
@minLength(2)
@maxLength(11)
param purpose string

@description('Redundancy. Standard_* gives a StorageV2 account; Premium_* a BlockBlobStorage (premium Data Lake) account.')
@allowed([
  'Standard_LRS'
  'Standard_ZRS'
  'Standard_GRS'
  'Standard_RAGRS'
  'Standard_GZRS'
  'Standard_RAGZRS'
  'Premium_LRS'
  'Premium_ZRS'
])
param skuName string

@description('Public network access. Enabled: the firewall below decides; Disabled: private endpoints only.')
@allowed([
  'Enabled'
  'Disabled'
])
param publicNetworkAccess string

@description('Default access tier (Standard SKUs only). Optional: DATA_LAKE_ACCESS_TIER.')
@allowed([
  'Hot'
  'Cool'
  'Cold'
])
param accessTier string = 'Hot'

@description('File systems (containers) to create, 3-63 lowercase letters, digits and hyphens. Optional: DATA_LAKE_FILE_SYSTEMS.')
param fileSystems string[] = []

@description('Firewall default action when public network access is Enabled. Deny: only allowedIpRanges, allowedSubnetIds and the bypass. Optional: DATA_LAKE_NETWORK_DEFAULT_ACTION.')
@allowed([
  'Allow'
  'Deny'
])
param networkDefaultAction string = 'Deny'

@description('Firewall bypass: None, or a comma-separated combination of AzureServices, Logging, Metrics. Optional: DATA_LAKE_NETWORK_BYPASS.')
param networkBypass string = 'AzureServices'

@description('Public IPs or CIDR ranges allowed through the firewall (a /32 is sent as a bare address; /31 is not allowed). Optional: DATA_LAKE_ALLOWED_IP_RANGES.')
param allowedIpRanges string[] = []

@description('Subnet resource IDs allowed through the firewall (each needs the Microsoft.Storage service endpoint). Optional: DATA_LAKE_ALLOWED_SUBNET_IDS.')
param allowedSubnetIds string[] = []

@description('Allow account-key and SAS access. false: Entra ID only. Optional: DATA_LAKE_ALLOW_SHARED_KEY_ACCESS.')
param allowSharedKeyAccess bool = false

@description('Second layer of encryption at the infrastructure level. Fixed at creation. Optional: DATA_LAKE_INFRASTRUCTURE_ENCRYPTION.')
param infrastructureEncryption bool = true

@description('Days a deleted blob, directory or file system can be restored (1-365). 0: soft delete off. Optional: DATA_LAKE_SOFT_DELETE_RETENTION_DAYS.')
@minValue(0)
@maxValue(365)
param softDeleteRetentionDays int = 7

@description('Data-plane role grants on the account, [{"principalId":"<object id>","role":"StorageBlobDataContributor","principalType":"ServicePrincipal"}]. Optional: DATA_LAKE_GRANTS.')
param grants grantType[] = []

@description('Subnet resource ID for the blob and dfs private endpoints. Empty: none. Optional: DATA_LAKE_PRIVATE_ENDPOINT_SUBNET_ID.')
param privateEndpointSubnetId string = ''

@description('Resource ID of the privatelink.blob.core.windows.net private DNS zone. Optional: DATA_LAKE_BLOB_PRIVATE_DNS_ZONE_ID.')
param blobPrivateDnsZoneId string = ''

@description('Resource ID of the privatelink.dfs.core.windows.net private DNS zone. Optional: DATA_LAKE_DFS_PRIVATE_DNS_ZONE_ID.')
param dfsPrivateDnsZoneId string = ''

@description('Resource ID of a Log Analytics workspace for logs and metrics. Empty: no diagnostic settings. Optional: LOG_ANALYTICS_WORKSPACE_ID.')
param diagnosticWorkspaceId string = ''

@description('Tags. Must contain owner, cost-center and data-class; env and workload are added here.')
param tags object

@description('A Storage Blob Data role for one principal, granted on the account.')
type grantType = {
  @description('Object ID of the managed identity, group or user.')
  principalId: string

  @description('Built-in data role.')
  role: ('StorageBlobDataReader' | 'StorageBlobDataContributor' | 'StorageBlobDataOwner')

  @description('Principal type. Default ServicePrincipal (managed identity).')
  principalType: ('ServicePrincipal' | 'Group' | 'User')?
}

// Azure built-in role definition IDs (the same in every tenant).
var roleIds = {
  StorageBlobDataReader: '2a2b9908-6ea1-4ae2-8e65-a410df84e7d1'
  StorageBlobDataContributor: 'ba92f5b4-2d11-453d-a403-e96b0029c9fe'
  StorageBlobDataOwner: 'b7e6dc6d-f1e8-4753-8033-0f276bb0955b'
}

var resourceTags = union(tags, { env: environmentName, workload: workload })
var nameBase = toLower('dlspike${purpose}${environmentName}')
var resourceGuid = guid(resourceGroup().id, 'Microsoft.Storage/storageAccounts', 'dataLake')
// take(..., 24) never shortens the name (the suffix already stops at 24); it only tells Bicep the maximum length.
var accountName = take('${nameBase}${take(uniqueString(resourceGuid), min(6, 24 - length(nameBase)))}', 24)
var isPremium = startsWith(skuName, 'Premium')
var withPrivateEndpoints = !empty(privateEndpointSubnetId)

resource account 'Microsoft.Storage/storageAccounts@2025-06-01' = {
  name: accountName
  location: location
  tags: resourceTags
  kind: isPremium ? 'BlockBlobStorage' : 'StorageV2'
  sku: {
    name: skuName
  }
  properties: {
    isHnsEnabled: true
    accessTier: isPremium ? null : accessTier
    allowSharedKeyAccess: allowSharedKeyAccess
    defaultToOAuthAuthentication: true
    allowBlobPublicAccess: false
    allowCrossTenantReplication: false
    minimumTlsVersion: 'TLS1_2'
    supportsHttpsTrafficOnly: true
    publicNetworkAccess: publicNetworkAccess
    encryption: {
      keySource: 'Microsoft.Storage'
      requireInfrastructureEncryption: infrastructureEncryption
      services: {
        blob: {
          enabled: true
          keyType: 'Account'
        }
        file: {
          enabled: true
          keyType: 'Account'
        }
      }
    }
    networkAcls: {
      defaultAction: networkDefaultAction
      bypass: networkBypass
      ipRules: [
        // The storage firewall rejects /31 and /32 prefixes, so a single address is sent bare.
        for range in allowedIpRanges: {
          value: endsWith(range, '/32') ? split(range, '/')[0] : range
          action: 'Allow'
        }
      ]
      virtualNetworkRules: [
        for subnetId in allowedSubnetIds: {
          id: subnetId
          action: 'Allow'
        }
      ]
    }
  }
}

resource blobService 'Microsoft.Storage/storageAccounts/blobServices@2025-06-01' = {
  parent: account
  name: 'default'
  properties: {
    deleteRetentionPolicy: softDeleteRetentionDays > 0
      ? {
          enabled: true
          days: max(1, softDeleteRetentionDays)
        }
      : {
          enabled: false
        }
    containerDeleteRetentionPolicy: softDeleteRetentionDays > 0
      ? {
          enabled: true
          days: max(1, softDeleteRetentionDays)
        }
      : {
          enabled: false
        }
    // Blob versioning is not supported with a hierarchical namespace.
    isVersioningEnabled: false
  }
}

// A Data Lake file system is a blob container on an account with hierarchical namespace. Directories and POSIX ACLs
// inside it are data-plane objects and are not created by ARM.
resource fileSystem 'Microsoft.Storage/storageAccounts/blobServices/containers@2025-06-01' = [
  for name in fileSystems: {
    parent: blobService
    name: name
    properties: {
      publicAccess: 'None'
    }
  }
]

resource grant 'Microsoft.Authorization/roleAssignments@2022-04-01' = [
  for g in grants: {
    name: guid(account.id, g.principalId, roleIds[g.role])
    scope: account
    properties: {
      roleDefinitionId: subscriptionResourceId('Microsoft.Authorization/roleDefinitions', roleIds[g.role])
      principalId: g.principalId
      principalType: g.?principalType ?? 'ServicePrincipal'
    }
  }
]

// blob first, then dfs: two private endpoint operations on one account do not run at the same time. Both are needed:
// dfs carries the Data Lake API, blob the Blob API that many tools (and the dfs endpoint itself) also use.
module blobEndpoint '../networking/private-endpoint/privateEndpoint.bicep' = if (withPrivateEndpoints) {
  name: take('pe-${accountName}-blob', 64)
  params: {
    name: 'pe-${accountName}-blob'
    location: location
    tags: resourceTags
    subnetId: privateEndpointSubnetId
    targetResourceId: account.id
    groupId: 'blob'
    dnsZoneConfigName: 'privatelink-blob-core-windows-net'
    privateDnsZoneId: blobPrivateDnsZoneId
  }
}

module dfsEndpoint '../networking/private-endpoint/privateEndpoint.bicep' = if (withPrivateEndpoints) {
  name: take('pe-${accountName}-dfs', 64)
  params: {
    name: 'pe-${accountName}-dfs'
    location: location
    tags: resourceTags
    subnetId: privateEndpointSubnetId
    targetResourceId: account.id
    groupId: 'dfs'
    dnsZoneConfigName: 'privatelink-dfs-core-windows-net'
    privateDnsZoneId: dfsPrivateDnsZoneId
  }
  dependsOn: [
    blobEndpoint
  ]
}

// The account has capacity and transaction metrics only; the blob service carries the data-plane logs.
resource accountDiagnostics 'Microsoft.Insights/diagnosticSettings@2021-05-01-preview' = if (!empty(diagnosticWorkspaceId)) {
  name: 'diag-${accountName}'
  scope: account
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

resource blobDiagnostics 'Microsoft.Insights/diagnosticSettings@2021-05-01-preview' = if (!empty(diagnosticWorkspaceId)) {
  name: 'diag-${accountName}-blob'
  scope: blobService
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
        category: 'Transaction'
        enabled: true
      }
    ]
  }
}

output deployedResourceId string = account.id
output deployedResourceName string = account.name
output resourceGuid string = resourceGuid
@description('Data Lake (dfs) endpoint, https://<name>.dfs.core.windows.net/.')
output dfsEndpoint string = account.properties.primaryEndpoints.dfs
@description('Blob endpoint, https://<name>.blob.core.windows.net/.')
output blobEndpoint string = account.properties.primaryEndpoints.blob
@description('File systems created by this run.')
output fileSystemNames string[] = fileSystems
