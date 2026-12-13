// Pike naming:
//   Environment:          cae-pike-<env>                       e.g. cae-pike-dev
//   Infrastructure subnet: snet-<purpose>-cae inside vnet-pike-<env> (delegated to Microsoft.App/environments)
//   Private endpoint:     pe-cae-pike-<env> (NIC nic-pe-cae-pike-<env>), optional
//   Private DNS link:     link-vnet-pike-<env>
//
// Microsoft rules (Microsoft.App/managedEnvironments): resource group scope, 2-60 characters, lowercase
// letters, digits and hyphens, start with a letter, end with a letter or digit.
//
// One environment per environment token and resource group, shared by every Container App that
// modules/container-platform/container-apps/containerApp.bicep deploys (backend, frontend, runtime,
// PostgreSQL or any other purpose).
//
// Always VNet-integrated (the same pattern as the PostgreSQL and App Service modules): the module creates
// its own delegated subnet in the existing vnet-pike-<env>. Workload-profile environments need a /27 or
// larger subnet. VNet integration, internal mode, zone redundancy and the subnet are fixed at creation.
//
// Fixed security baseline (not configurable): an internal environment always has public network access
// Disabled (Azure accepts nothing else), and app logs go through the diagnostic setting (azure-monitor), so no
// Log Analytics shared key is ever handled. Every other value comes from the GitHub Environment.

@description('Environment token.')
@allowed(['dev', 'qa', 'uat', 'prod'])
param environmentName string

@description('Workload token (used for the workload tag).')
@minLength(3)
@maxLength(60)
param workload string

@description('Deployment purpose token (input.json target.purpose), lowercase letters/digits. Used in the subnet name.')
@minLength(2)
@maxLength(11)
param purpose string

@description('Azure region. Must match the VNet region.')
param location string

@description('CIDR of the infrastructure subnet snet-<purpose>-cae (/27 or larger for workload profiles; /23 is not needed). Fixed at creation.')
param subnetAddressPrefix string

@description('true: reachable only from the VNet through an internal load balancer (no public IP). false: public ingress. Fixed at creation.')
param internal bool

@description('Spread the environment across availability zones. Needs a region with zones. Fixed at creation.')
param zoneRedundant bool

@description('Workload profiles, for example [{"name":"Consumption","workloadProfileType":"Consumption"}] or a dedicated D4 profile with minimumCount / maximumCount. At least one profile.')
@minLength(1)
param workloadProfiles array

@description('Public network access for an external environment. An internal environment is always Disabled.')
@allowed([
  'Enabled'
  'Disabled'
])
param publicNetworkAccess string

@description('Encrypt traffic between apps inside the environment.')
param peerTrafficEncryptionEnabled bool = true

@description('Mutual TLS between apps inside the environment.')
param mtlsEnabled bool = false

@description('Managed identity of the environment (used for Key Vault certificates and identity-based scale rules).')
@allowed([
  'None'
  'SystemAssigned'
])
param identityType string = 'None'

@description('Private endpoint to the environment, for example {"enabled":true,"subnetName":"snet-app","privateDnsZoneId":""}. subnetName defaults to snet-<purpose>; an empty privateDnsZoneId creates privatelink.<region>.azurecontainerapps.io in this resource group. Needs publicNetworkAccess Disabled.')
param privateEndpoint object = {
  enabled: false
}

@description('NFS Azure Files shares registered on the environment, for example [{"name":"pgdata","server":"<account>.file.core.windows.net","shareName":"/<account>/pgdata","accessMode":"ReadWrite"}]. Apps mount them with storageType NfsAzureFile.')
param nfsStorages array = []

@description('Resource ID of the Log Analytics workspace for diagnostics (logs and metrics). Empty: no diagnostic setting and no app log destination.')
param diagnosticWorkspaceId string = ''

@description('Tags. Must contain owner, cost-center and data-class; env and workload are added here.')
param tags object

var resourceTags = union(tags, { env: environmentName, workload: workload })
var environmentResourceName = 'cae-pike-${environmentName}'
var vnetName = 'vnet-pike-${environmentName}'
var subnetName = 'snet-${purpose}-cae'
var effectivePublicNetworkAccess = internal ? 'Disabled' : publicNetworkAccess
var diagnosticsEnabled = !empty(diagnosticWorkspaceId)

var privateEndpointEnabled = privateEndpoint.?enabled ?? false
var privateEndpointName = 'pe-${environmentResourceName}'
var privateEndpointSubnetName = privateEndpoint.?subnetName ?? 'snet-${purpose}'
var privateEndpointZoneId = privateEndpoint.?privateDnsZoneId ?? ''
var createPrivateEndpointZone = privateEndpointEnabled && empty(privateEndpointZoneId)
var privateEndpointZoneName = 'privatelink.${location}.azurecontainerapps.io'

resource existingVnet 'Microsoft.Network/virtualNetworks@2024-05-01' existing = {
  name: vnetName
}

resource infrastructureSubnet 'Microsoft.Network/virtualNetworks/subnets@2024-05-01' = {
  parent: existingVnet
  name: subnetName
  properties: {
    addressPrefix: subnetAddressPrefix
    delegations: [
      {
        name: 'container-apps-environment-delegation'
        properties: {
          serviceName: 'Microsoft.App/environments'
        }
      }
    ]
  }
}

resource environment 'Microsoft.App/managedEnvironments@2026-07-01' = {
  name: environmentResourceName
  location: location
  tags: resourceTags
  identity: {
    type: identityType
  }
  properties: {
    vnetConfiguration: {
      infrastructureSubnetId: infrastructureSubnet.id
      internal: internal
    }
    workloadProfiles: workloadProfiles
    zoneRedundant: zoneRedundant
    publicNetworkAccess: effectivePublicNetworkAccess
    peerTrafficConfiguration: {
      encryption: {
        enabled: peerTrafficEncryptionEnabled
      }
    }
    peerAuthentication: {
      mtls: {
        enabled: mtlsEnabled
      }
    }
    // azure-monitor: the logs go wherever the diagnostic setting below sends them; no workspace key is used.
    appLogsConfiguration: diagnosticsEnabled
      ? {
          destination: 'azure-monitor'
        }
      : null
  }
}

// NFS shares need no account key (network-level access), so no secret is ever stored on the environment.
resource storages 'Microsoft.App/managedEnvironments/storages@2026-07-01' = [
  for storage in nfsStorages: {
    parent: environment
    name: storage.name
    properties: {
      nfsAzureFile: {
        server: storage.server
        shareName: storage.shareName
        accessMode: storage.?accessMode ?? 'ReadWrite'
      }
    }
  }
]

// Internal environment: <app>.<defaultDomain> and the domain itself resolve to the internal load balancer from
// the VNet. The zone name is the environment's default domain, known only after creation, so it is a module.
module defaultDomainZone 'environmentDefaultDomainZone.bicep' = if (internal) {
  name: 'dns-${environmentResourceName}'
  params: {
    zoneName: environment.properties.defaultDomain
    staticIp: environment.properties.staticIp
    vnetId: existingVnet.id
    linkName: 'link-${vnetName}'
    tags: resourceTags
  }
}

resource existingPrivateEndpointSubnet 'Microsoft.Network/virtualNetworks/subnets@2024-05-01' existing = if (privateEndpointEnabled) {
  parent: existingVnet
  name: privateEndpointSubnetName
}

resource privateEndpointZone 'Microsoft.Network/privateDnsZones@2024-06-01' = if (createPrivateEndpointZone) {
  name: privateEndpointZoneName
  location: 'global'
  tags: resourceTags
}

resource privateEndpointZoneLink 'Microsoft.Network/privateDnsZones/virtualNetworkLinks@2024-06-01' = if (createPrivateEndpointZone) {
  parent: privateEndpointZone
  name: 'link-${vnetName}'
  location: 'global'
  tags: resourceTags
  properties: {
    registrationEnabled: false
    virtualNetwork: {
      id: existingVnet.id
    }
  }
}

resource environmentPrivateEndpoint 'Microsoft.Network/privateEndpoints@2024-05-01' = if (privateEndpointEnabled) {
  name: privateEndpointName
  location: location
  tags: resourceTags
  properties: {
    subnet: {
      id: existingPrivateEndpointSubnet.id
    }
    customNetworkInterfaceName: 'nic-${privateEndpointName}'
    privateLinkServiceConnections: [
      {
        name: privateEndpointName
        properties: {
          privateLinkServiceId: environment.id
          groupIds: [
            'managedEnvironments'
          ]
        }
      }
    ]
  }
}

resource environmentPrivateEndpointDns 'Microsoft.Network/privateEndpoints/privateDnsZoneGroups@2024-05-01' = if (privateEndpointEnabled) {
  parent: environmentPrivateEndpoint
  name: 'default'
  properties: {
    privateDnsZoneConfigs: [
      {
        name: replace(privateEndpointZoneName, '.', '-')
        properties: {
          privateDnsZoneId: createPrivateEndpointZone ? privateEndpointZone.id : privateEndpointZoneId
        }
      }
    ]
  }
  dependsOn: [
    privateEndpointZoneLink
  ]
}

#disable-next-line use-recent-api-versions
resource diagnostics 'Microsoft.Insights/diagnosticSettings@2021-05-01-preview' = if (diagnosticsEnabled) {
  name: 'diag-${environmentResourceName}'
  scope: environment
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

output deployedResourceId string = environment.id
output deployedResourceName string = environment.name
output defaultDomain string = environment.properties.defaultDomain
output staticIp string = environment.properties.staticIp
output infrastructureSubnetId string = infrastructureSubnet.id
output principalId string = environment.?identity.?principalId ?? ''
