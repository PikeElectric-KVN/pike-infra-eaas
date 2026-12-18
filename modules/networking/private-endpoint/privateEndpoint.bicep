// Private endpoint to one resource (container registry, Service Bus namespace, Container Apps environment, ...).
// Shared module: a parent module calls it only when that module's private endpoint setting is enabled, so it is
// never deployed unless the parent asks for it. The NIC is named nic-<name>.
//
//   Endpoint        <name>
//   DNS zone group  default (one zone config), only when privateDnsZoneId is set

@description('Private endpoint name, for example pe-<resource name>.')
param name string

@description('Azure region of the endpoint (the same as the target resource).')
param location string

@description('Tags. Pass the parent resource tags (empty: no tags).')
param tags object = {}

@description('Subnet resource ID where the endpoint gets its IP address.')
param subnetId string

@description('Resource ID of the target resource (registry, namespace, environment, ...).')
param targetResourceId string

@description('Sub-resource group ID to connect, for example registry, namespace or managedEnvironments.')
param groupId string

@description('Name of the zone config inside the zone group, for example privatelink-azurecr-io.')
param dnsZoneConfigName string = 'default'

@description('Private DNS zone resource ID that holds the endpoint A records. Empty: no zone group.')
param privateDnsZoneId string = ''

resource endpoint 'Microsoft.Network/privateEndpoints@2024-05-01' = {
  name: name
  location: location
  tags: tags
  properties: {
    subnet: {
      id: subnetId
    }
    customNetworkInterfaceName: 'nic-${name}'
    privateLinkServiceConnections: [
      {
        name: name
        properties: {
          privateLinkServiceId: targetResourceId
          groupIds: [
            groupId
          ]
        }
      }
    ]
  }
}

resource dnsZoneGroup 'Microsoft.Network/privateEndpoints/privateDnsZoneGroups@2024-05-01' = if (!empty(privateDnsZoneId)) {
  parent: endpoint
  name: 'default'
  properties: {
    privateDnsZoneConfigs: [
      {
        name: dnsZoneConfigName
        properties: {
          privateDnsZoneId: privateDnsZoneId
        }
      }
    ]
  }
}

output id string = endpoint.id
