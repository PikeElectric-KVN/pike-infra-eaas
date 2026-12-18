// Stage 2 of 2: configures the subscription created by subscription.bicep. Deployed AT that subscription.
//   1. management group association
//   2. tags
//   3. owner and additional role assignments (the existing modules/access/rbac/RBAC_subscription.bicep)
// Every part is idempotent, so the workflow applies it again on a re-run.

targetScope = 'subscription'

@description('Environment token.')
@allowed(['dev', 'qa', 'uat', 'prod'])
param environmentName string

@description('Workload token (used for the workload tag).')
@minLength(3)
@maxLength(45)
param workload string

@description('ID (name, not display name) of the management group the subscription is placed under. SUBSCRIPTION_MANAGEMENT_GROUP_ID.')
param managementGroupId string

@description('Microsoft Entra object ID of the subscription owner. Resolved by the workflow from input.json subscriptionRequest.ownerEmail.')
param ownerPrincipalId string

@description('Principal type of the owner.')
@allowed(['User', 'Group', 'ServicePrincipal'])
param ownerPrincipalType string = 'User'

@description('GUID of the role the owner receives, for example Owner or Contributor. SUBSCRIPTION_OWNER_ROLE_DEFINITION_ID.')
param ownerRoleDefinitionGuid string

@description('More role assignments at the subscription. Optional: SUBSCRIPTION_ROLE_ASSIGNMENTS.')
param roleAssignments {
  principalId: string
  principalType: 'User' | 'Group' | 'ServicePrincipal'
  roleDefinitionGuid: string
}[] = []

@description('Tags. Must contain owner, cost-center and data-class; env and workload are added here.')
param tags object

// A tenant-scope resource: the management group and the subscription are its name.
resource managementGroupAssociation 'Microsoft.Management/managementGroups/subscriptions@2021-04-01' = {
  scope: tenant()
  name: '${managementGroupId}/${subscription().subscriptionId}'
}

resource subscriptionTags 'Microsoft.Resources/tags@2024-03-01' = {
  name: 'default'
  properties: {
    tags: union(tags, { env: environmentName, workload: workload })
  }
}

// Roles are assigned after the move, so a management group the identity cannot write to fails before access is given.
module ownerAssignment '../access/rbac/RBAC_subscription.bicep' = {
  name: 'sub-owner'
  params: {
    principalId: ownerPrincipalId
    principalType: ownerPrincipalType
    roleDefinitionGuid: ownerRoleDefinitionGuid
  }
  dependsOn: [
    managementGroupAssociation
  ]
}

module additionalAssignments '../access/rbac/RBAC_subscription.bicep' = [for (assignment, i) in roleAssignments: {
  name: 'sub-role-${i}'
  params: {
    principalId: assignment.principalId
    principalType: assignment.principalType
    roleDefinitionGuid: assignment.roleDefinitionGuid
  }
  dependsOn: [
    managementGroupAssociation
  ]
}]

output deployedResourceId string = subscription().id
output deployedResourceName string = subscription().displayName
@description('Management group the subscription was placed under.')
output managementGroupId string = managementGroupId
@description('Resource ID of the owner role assignment.')
output ownerRoleAssignmentId string = ownerAssignment.outputs.roleAssignmentId
