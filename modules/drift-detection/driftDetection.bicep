// Pike naming:
//   Drift identity:          id-drift-pike-<env>                  user-assigned; read-only (Reader + What-If Operator)
//   Federated credential:    github-<env>                         GitHub Actions OIDC, this repository + GitHub Environment <env>
//   What-If Operator role:   PIKE What-If Operator (<subscription name>)   custom role, one per subscription (when created here)
//
// Microsoft rules: user-assigned identity 3-128 letters, digits, hyphens and underscores, starting with a letter or digit;
// federated identity credential 3-120 letters, digits, hyphens and underscores, starting with a letter or digit, at most
// 20 per identity; custom role names are unique in the tenant.
//
// Based on Joel's Pike-Platform drift detection (.github/workflows/drift-detect.yml, ADR-0008 / ADR-0010, runbook
// plan-identity-grant.md): drift is found by `az deployment ... what-if`, which changes nothing, run by a READ-ONLY
// identity that holds only Reader and the custom "What-If Operator" role (exactly Microsoft.Resources/deployments/
// whatIf/action and Microsoft.Resources/deployments/validate/action), federated to GitHub Actions, with
// --validation-level ProviderNoRbac (so What-If does not require write permission).
// Differences: Pike naming and tags; deployed by the normal PIKE workflow (input.json driftDetection = yes); the identity
// is optional - without it drift detection signs in with the existing AZURE_CLIENT_ID secret; Reader is granted on this
// resource group by default (DRIFT_DETECTION.readerScope = subscription for VM / PostgreSQL SKU checks and resources in
// other resource groups); the role is created here unless DRIFT_DETECTION.whatIfRoleDefinitionId names an existing one
// (for example Joel's "Pike IaC What-If Operator"). No remediation: nothing in Joel's reference changes Azure, so the
// identity cannot either.

@description('Environment token.')
@allowed(['dev', 'qa', 'uat', 'prod'])
param environmentName string

@description('Workload token (used for the workload tag).')
@minLength(3)
@maxLength(60)
param workload string

@description('Azure region of the identity.')
param location string

@description('GitHub repository <owner>/<name> whose workflows may sign in as the identity (set by the workflow from the run context).')
param githubRepository string

@description('Subject of the federated credential. Empty: repo:<githubRepository>:environment:<environmentName>, the subject GitHub issues to the jobs of this workflow (they run in the GitHub Environment named by input.json). Set it only when the organization customizes the OIDC subject claim. Optional: DRIFT_DETECTION_FEDERATED_SUBJECT.')
param federatedSubject string = ''

@description('Where Reader is granted: resourceGroup (this resource group only) or subscription (also VM / PostgreSQL SKU checks and resources the modules reference in other resource groups). Optional: DRIFT_DETECTION_READER_SCOPE.')
@allowed([
  'resourceGroup'
  'subscription'
])
param readerScope string = 'resourceGroup'

@description('Resource ID of an existing custom role with Microsoft.Resources/deployments/whatIf/action and validate/action, assignable at this subscription. Empty: the role PIKE What-If Operator is created (needs Owner or User Access Administrator on the subscription). Optional: DRIFT_DETECTION_WHAT_IF_ROLE_DEFINITION_ID.')
param whatIfRoleDefinitionId string = ''

@description('Tags. Must contain owner, cost-center and data-class; env and workload are added here.')
param tags object

var resourceTags = union(tags, { env: environmentName, workload: workload })
var identityName = 'id-drift-pike-${environmentName}'
var subject = empty(federatedSubject) ? 'repo:${githubRepository}:environment:${environmentName}' : federatedSubject
// Built-in role definition ID (the same in every Azure tenant): Reader.
var readerRoleId = 'acdd72a7-3385-48ef-bd42-f606fba81ae7'

resource driftIdentity 'Microsoft.ManagedIdentity/userAssignedIdentities@2024-11-30' = {
  name: identityName
  location: location
  tags: resourceTags
}

// GitHub Actions OIDC: only jobs of this repository that run in this GitHub Environment can sign in. No client secret.
resource gitHubCredential 'Microsoft.ManagedIdentity/userAssignedIdentities/federatedIdentityCredentials@2024-11-30' = {
  parent: driftIdentity
  name: 'github-${environmentName}'
  properties: {
    issuer: 'https://token.actions.githubusercontent.com'
    subject: subject
    audiences: [
      'api://AzureADTokenExchange'
    ]
  }
}

// Reader on this resource group (readerScope = resourceGroup). Named after the identity's resource ID: the principal
// ID exists only at run time.
resource readerOnResourceGroup 'Microsoft.Authorization/roleAssignments@2022-04-01' = if (readerScope == 'resourceGroup') {
  name: guid(resourceGroup().id, driftIdentity.id, readerRoleId)
  properties: {
    roleDefinitionId: subscriptionResourceId('Microsoft.Authorization/roleDefinitions', readerRoleId)
    principalId: driftIdentity.properties.principalId
    principalType: 'ServicePrincipal'
    description: 'PIKE drift detection: read the resources What-If compares.'
  }
}

// What-If Operator (and Reader with readerScope = subscription) at the subscription: the resource group entry of the
// plan is checked with a subscription-scope What-If. What-If and validate cannot change anything.
module subscriptionAccess 'driftDetectionSubscriptionAccess.bicep' = {
  name: take('drift-access-${identityName}', 64)
  scope: subscription()
  params: {
    principalId: driftIdentity.properties.principalId
    identityResourceId: driftIdentity.id
    grantReader: readerScope == 'subscription'
    whatIfRoleDefinitionId: whatIfRoleDefinitionId
  }
}

output deployedResourceId string = driftIdentity.id
output deployedResourceName string = driftIdentity.name
@description('Client ID of the drift identity: set it as DRIFT_DETECTION.clientId so drift detection signs in with it.')
output clientId string = driftIdentity.properties.clientId
@description('Principal ID of the drift identity.')
output principalId string = driftIdentity.properties.principalId
@description('Subject of the federated credential (repo:<owner>/<name>:environment:<GitHub Environment>).')
output federatedSubject string = subject
@description('Resource ID of the What-If Operator role definition assigned to the identity.')
output whatIfRoleDefinitionId string = subscriptionAccess.outputs.whatIfRoleDefinitionId
