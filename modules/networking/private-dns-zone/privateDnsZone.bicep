// Private DNS zone (for example privatelink.azurecr.io) with one virtual network link. Shared module: a parent module
// calls it only when the parent creates the zone itself. It is not deployed by the pipeline on its own.
//
//   Zone      <zoneName>          (global)
//   Link      <linkName>          (registration disabled: the zone only resolves private endpoint records)

@description('Private DNS zone name, for example privatelink.azurecr.io.')
param zoneName string

@description('Resource ID of the virtual network to link the zone to.')
param virtualNetworkId string

@description('Name of the virtual network link, for example link-vnet-pike-dev.')
param linkName string

@description('Tags. Pass the parent resource tags (empty: no tags).')
param tags object = {}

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
      id: virtualNetworkId
    }
  }
}

output zoneId string = zone.id
output zoneName string = zone.name
