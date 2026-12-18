// Subscription-scope access of the PIM identity, called only by pimIdentity.bicep:
//   - the custom role "PIKE PIM Operator (<subscription name>)", created unless an existing role definition ID is passed;
//   - that role assigned to the identity at the subscription, the scope pim.bicep submits requests at.
// Creating the role needs Microsoft.Authorization/roleDefinitions/write and assigning it needs
// Microsoft.Authorization/roleAssignments/write on the subscription (Owner or User Access Administrator).
//
// Why not a built-in role: User Access Administrator and Role Based Access Control Administrator both include
// roleAssignments/write, so the identity could grant standing access too. This role cannot.
// Remaining risk: the role can make any principal eligible for any role in the subscription, and eligibility requests
// take no ABAC condition. Protect the GitHub Environment (required reviewers, deployment branches).

targetScope = 'subscription'

@description('Principal ID of the PIM identity.')
param principalId string

@description('Resource ID of the PIM identity (known at the start, so the assignment name is stable).')
param identityResourceId string

@description('Resource ID of an existing PIM Operator role definition. Empty: create PIKE PIM Operator.')
param pimOperatorRoleDefinitionId string

var createRole = empty(pimOperatorRoleDefinitionId)

// One definition per subscription (deterministic name): every PIKE environment in the subscription shares it.
resource pimOperator 'Microsoft.Authorization/roleDefinitions@2022-04-01' = if (createRole) {
  name: guid(subscription().id, 'pike-pim-operator')
  properties: {
    roleName: 'PIKE PIM Operator (${subscription().displayName})'
    description: 'Submit and read PIM eligibility requests for Azure roles. No standing role assignments, no resource writes, no data access. Used by the PIKE pim job.'
    type: 'CustomRole'
    permissions: [
      {
        actions: [
          // PIM eligibility: read the current state, submit requests.
          'Microsoft.Authorization/roleDefinitions/read'
          'Microsoft.Authorization/roleEligibilitySchedules/read'
          'Microsoft.Authorization/roleEligibilityScheduleInstances/read'
          'Microsoft.Authorization/roleEligibilityScheduleRequests/read'
          'Microsoft.Authorization/roleEligibilityScheduleRequests/write'
          // The request is an ARM deployment (deploy-bicep action): What-If, then create.
          'Microsoft.Resources/subscriptions/read'
          'Microsoft.Resources/deployments/read'
          'Microsoft.Resources/deployments/write'
          'Microsoft.Resources/deployments/validate/action'
          'Microsoft.Resources/deployments/whatIf/action'
          'Microsoft.Resources/deployments/operations/read'
          'Microsoft.Resources/deployments/operationstatuses/read'
        ]
        notActions: []
        dataActions: []
        notDataActions: []
      }
    ]
    assignableScopes: [
      subscription().id
    ]
  }
}

var roleDefinitionId = createRole ? pimOperator.id : pimOperatorRoleDefinitionId

resource pimOperatorAssignment 'Microsoft.Authorization/roleAssignments@2022-04-01' = {
  name: guid(subscription().id, identityResourceId, 'pike-pim-operator')
  properties: {
    roleDefinitionId: roleDefinitionId
    principalId: principalId
    // Set explicitly: without it Azure may look up the new identity before it has replicated and fail (PrincipalNotFound).
    principalType: 'ServicePrincipal'
    description: 'PIKE access management: submit PIM eligibility requests (pim job of access.yml).'
  }
}

output pimOperatorRoleDefinitionId string = roleDefinitionId
