// Network Contributor for the AKS control-plane identity on the node subnet, deployed into the subnet's resource group.
// Called only by aks.bicep. AKS checks at creation that its identity may join the subnet, so this runs before the
// cluster. Scope: the subnet only (least privilege; Srinadh's eaas modules/aks.bicep grants the same role there).

@description('Name of the virtual network that holds the subnet (in this resource group).')
param virtualNetworkName string

@description('Name of the node subnet.')
param subnetName string

@description('Principal ID of the control-plane user-assigned identity.')
param principalId string

@description('Resource ID of the control-plane identity (known at the start, so the assignment name is stable).')
param identityResourceId string

@description('Cluster name, for the assignment description.')
param clusterName string

// Built-in role definition ID (the same in every Azure tenant): Network Contributor.
var networkContributorRoleId = '4d97b98b-1d4f-4787-a291-c67834d212e7'

resource vnet 'Microsoft.Network/virtualNetworks@2025-07-01' existing = {
  name: virtualNetworkName
}

resource subnet 'Microsoft.Network/virtualNetworks/subnets@2025-07-01' existing = {
  parent: vnet
  name: subnetName
}

resource subnetAccess 'Microsoft.Authorization/roleAssignments@2022-04-01' = {
  name: guid(subnet.id, identityResourceId, networkContributorRoleId)
  scope: subnet
  properties: {
    roleDefinitionId: subscriptionResourceId('Microsoft.Authorization/roleDefinitions', networkContributorRoleId)
    principalId: principalId
    principalType: 'ServicePrincipal'
    description: 'AKS control plane of ${clusterName}: join and manage the node subnet.'
  }
}

output roleAssignmentId string = subnetAccess.id
