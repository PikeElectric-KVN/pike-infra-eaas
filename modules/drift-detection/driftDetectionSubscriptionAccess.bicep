// Subscription-scope access of the drift identity, called only by driftDetection.bicep:
//   - the custom role "PIKE What-If Operator (<subscription name>)" with exactly the two actions of Joel's
//     "Pike IaC What-If Operator" (Microsoft.Resources/deployments/whatIf/action and validate/action), created unless an
//     existing role definition ID is passed;
//   - that role assigned at the subscription (What-If of the resource group entry runs at subscription scope, the other
//     entries inherit it in their resource group);
//   - Reader at the subscription, only when grantReader is true (DRIFT_DETECTION.readerScope = subscription).
// Creating the role needs Microsoft.Authorization/roleDefinitions/write on the subscription (Owner or User Access
// Administrator); assigning it needs Microsoft.Authorization/roleAssignments/write there.

targetScope = 'subscription'

@description('Principal ID of the drift identity.')
param principalId string

@description('Resource ID of the drift identity (known at the start, so the assignment names are stable).')
param identityResourceId string

@description('Also grant Reader at the subscription.')
param grantReader bool

@description('Resource ID of an existing What-If Operator role definition. Empty: create PIKE What-If Operator.')
param whatIfRoleDefinitionId string

// Built-in role definition ID (the same in every Azure tenant): Reader.
var readerRoleId = 'acdd72a7-3385-48ef-bd42-f606fba81ae7'
var createRole = empty(whatIfRoleDefinitionId)

// One definition per subscription (deterministic name): every PIKE environment in the subscription shares it.
resource whatIfOperator 'Microsoft.Authorization/roleDefinitions@2022-04-01' = if (createRole) {
  name: guid(subscription().id, 'pike-what-if-operator')
  properties: {
    roleName: 'PIKE What-If Operator (${subscription().displayName})'
    description: 'Preview (What-If) and validate ARM deployments. Cannot create, change or delete resources. Used by PIKE drift detection.'
    type: 'CustomRole'
    permissions: [
      {
        actions: [
          'Microsoft.Resources/deployments/whatIf/action'
          'Microsoft.Resources/deployments/validate/action'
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

var roleDefinitionId = createRole ? whatIfOperator.id : whatIfRoleDefinitionId

resource whatIfAssignment 'Microsoft.Authorization/roleAssignments@2022-04-01' = {
  name: guid(subscription().id, identityResourceId, 'pike-what-if-operator')
  properties: {
    roleDefinitionId: roleDefinitionId
    principalId: principalId
    principalType: 'ServicePrincipal'
    description: 'PIKE drift detection: run What-If (read-only preview).'
  }
}

resource readerAssignment 'Microsoft.Authorization/roleAssignments@2022-04-01' = if (grantReader) {
  name: guid(subscription().id, identityResourceId, readerRoleId)
  properties: {
    roleDefinitionId: subscriptionResourceId('Microsoft.Authorization/roleDefinitions', readerRoleId)
    principalId: principalId
    principalType: 'ServicePrincipal'
    description: 'PIKE drift detection: read the resources What-If compares.'
  }
}

output whatIfRoleDefinitionId string = roleDefinitionId
