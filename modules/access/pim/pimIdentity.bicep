// Pike naming:
//   PIM identity:          id-pim-pike-<env>                      user-assigned; signs in the pim job of access.yml
//   Federated credential:  github-<env>                           GitHub Actions OIDC, this repository + GitHub Environment <env>
//   PIM Operator role:     PIKE PIM Operator (<subscription name>)   custom role, one per subscription (when created here)
//
// Why this exists: pim.bicep submits an eligibility request, and creating a managed identity grants nothing by itself.
// The identity that submits the request needs Microsoft.Authorization/roleEligibilityScheduleRequests/write at the
// subscription. Without this module that identity is AZURE_CLIENT_ID, which would need Owner or User Access Administrator.
//
// Based on Joel's Pike-Platform modules iac-pim-identity, iac-pim-operator-role and iac-pim-operator-grant: a dedicated
// identity, a custom role limited to PIM eligibility, and one role assignment per subscription.
// Differences: Pike naming and tags; one deployment instead of three; the role has no roleManagementPolicies rights
// (access.yml does not write PIM role settings) and adds the deployment actions pim.bicep needs, because this repository
// submits the request through an ARM deployment and Joel's script calls the REST API directly.
//
// The role assignment is ACTIVE, not eligible: Azure does not allow eligible assignments for managed identities or
// service principals, because they cannot perform the activation step.
//
// Deployed once by a subscription Owner, not by the workflow (see README.md): it creates a role definition, and giving
// the workflow identity the right to do that would defeat the purpose of a separate PIM identity.

@description('Environment token.')
@allowed(['dev', 'qa', 'uat', 'prod'])
param environmentName string

@description('Workload token (used for the workload tag).')
@minLength(3)
@maxLength(60)
param workload string

@description('Azure region of the identity. Default: the region of the resource group.')
param location string = resourceGroup().location

@description('GitHub repository <owner>/<name> whose workflows may sign in as the identity.')
param githubRepository string

@description('Subject of the federated credential. Empty: repo:<githubRepository>:environment:<environmentName>, the subject GitHub issues to the pim job. Set it only when the organization customizes the OIDC subject claim.')
param federatedSubject string = ''

@description('Resource ID of an existing custom role to assign instead of creating one. It needs the actions listed in pimIdentitySubscriptionAccess.bicep. Empty: the role PIKE PIM Operator is created.')
param pimOperatorRoleDefinitionId string = ''

@description('Tags. Must contain owner, cost-center and data-class; env and workload are added here.')
param tags object

var resourceTags = union(tags, { env: environmentName, workload: workload })
var identityName = 'id-pim-pike-${environmentName}'
var subject = empty(federatedSubject) ? 'repo:${githubRepository}:environment:${environmentName}' : federatedSubject

resource pimIdentity 'Microsoft.ManagedIdentity/userAssignedIdentities@2024-11-30' = {
  name: identityName
  location: location
  tags: resourceTags
}

// GitHub Actions OIDC: only jobs of this repository that run in this GitHub Environment can sign in. No client secret.
resource gitHubCredential 'Microsoft.ManagedIdentity/userAssignedIdentities/federatedIdentityCredentials@2024-11-30' = {
  parent: pimIdentity
  name: 'github-${environmentName}'
  properties: {
    issuer: 'https://token.actions.githubusercontent.com'
    subject: subject
    audiences: [
      'api://AzureADTokenExchange'
    ]
  }
}

// The actual access. The principal ID is read from the identity, so it is never typed in or stored, and the reference
// makes the identity deploy first.
module subscriptionAccess 'pimIdentitySubscriptionAccess.bicep' = {
  name: take('pim-access-${identityName}', 64)
  scope: subscription()
  params: {
    principalId: pimIdentity.properties.principalId
    identityResourceId: pimIdentity.id
    pimOperatorRoleDefinitionId: pimOperatorRoleDefinitionId
  }
}

output deployedResourceId string = pimIdentity.id
output deployedResourceName string = pimIdentity.name
@description('Client ID of the PIM identity: set it as RBAC_CONFIG.pimClientId so the pim job signs in with it.')
output clientId string = pimIdentity.properties.clientId
@description('Principal ID of the PIM identity.')
output principalId string = pimIdentity.properties.principalId
@description('Subject of the federated credential (repo:<owner>/<name>:environment:<GitHub Environment>).')
output federatedSubject string = subject
@description('Resource ID of the role definition assigned to the identity.')
output pimOperatorRoleDefinitionId string = subscriptionAccess.outputs.pimOperatorRoleDefinitionId
