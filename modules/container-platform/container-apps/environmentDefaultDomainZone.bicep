// Helper called only by containerAppsEnvironment.bicep (not a plan entry of its own).
// Private DNS zone for the default domain of an INTERNAL Container Apps environment, linked to
// vnet-pike-<env>, with * and @ pointing at the environment's internal load balancer IP. Without it the
// apps of an internal environment do not resolve from the VNet.
// The zone name (the default domain) exists only after the environment is created, which is why this is a
// separate module: a resource name must be known when the deployment starts.

@description('Zone name: the default domain of the Container Apps environment.')
param zoneName string

@description('Internal load balancer IP of the environment (its staticIp).')
param staticIp string

@description('Resource ID of the VNet the zone is linked to.')
param vnetId string

@description('Name of the VNet link, link-vnet-pike-<env>.')
param linkName string

@description('Tags of the environment.')
param tags object

resource zone 'Microsoft.Network/privateDnsZones@2024-06-01' = {
  name: zoneName
  location: 'global'
  tags: tags
}

resource link 'Microsoft.Network/privateDnsZones/virtualNetworkLinks@2024-06-01' = {
  parent: zone
  name: linkName
  location: 'global'
  tags: tags
  properties: {
    registrationEnabled: false
    virtualNetwork: {
      id: vnetId
    }
  }
}

resource wildcardRecord 'Microsoft.Network/privateDnsZones/A@2024-06-01' = {
  parent: zone
  name: '*'
  properties: {
    ttl: 300
    aRecords: [
      {
        ipv4Address: staticIp
      }
    ]
  }
}

resource apexRecord 'Microsoft.Network/privateDnsZones/A@2024-06-01' = {
  parent: zone
  name: '@'
  properties: {
    ttl: 300
    aRecords: [
      {
        ipv4Address: staticIp
      }
    ]
  }
}

output zoneId string = zone.id
