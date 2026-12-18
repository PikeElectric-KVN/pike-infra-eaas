// AcrPull for the AKS kubelet identity on a container registry, deployed into the registry's resource group.
// Called only by aks.bicep when AKS.containerRegistryResourceId is set. Scope: that registry only.

@description('Name of the container registry (in this resource group).')
param registryName string

@description('Object ID of the kubelet identity (created by AKS).')
param principalId string

@description('Resource ID of the cluster (known at the start, so the assignment name is stable).')
param clusterResourceId string

// Built-in role definition ID (the same in every Azure tenant): AcrPull.
var acrPullRoleId = '7f951dda-4ed3-4680-a7ca-43fe172d538d'

resource registry 'Microsoft.ContainerRegistry/registries@2025-11-01' existing = {
  name: registryName
}

resource acrPull 'Microsoft.Authorization/roleAssignments@2022-04-01' = {
  name: guid(registry.id, clusterResourceId, acrPullRoleId)
  scope: registry
  properties: {
    roleDefinitionId: subscriptionResourceId('Microsoft.Authorization/roleDefinitions', acrPullRoleId)
    principalId: principalId
    principalType: 'ServicePrincipal'
    description: 'AKS kubelet of ${last(split(clusterResourceId, '/'))}: pull images.'
  }
}

output roleAssignmentId string = acrPull.id
