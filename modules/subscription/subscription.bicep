// Stage 1 of 2: creates an Azure subscription through the Microsoft.Subscription alias API.
//
// Pike naming: sub-pike-<workload>-<env>      e.g. sub-pike-shared-infra-dev (also the alias name)
//
// Deployment scope: management group, with the alias itself at tenant scope. This is Microsoft's documented pattern.
// A subscription cannot be created by a resource group or subscription deployment, because it does not exist yet.
// Joel's Pike-Platform subscription-alias.bicep creates the same resource with targetScope 'tenant'; that needs
// deployment rights at the tenant root (/), so it was not copied.
//
// Creation is authorized by BILLING roles (owner, contributor or Azure subscription creator on the invoice section),
// not by Azure RBAC. The subscription belongs to the tenant of the identity that creates it.
//
// Everything else (management group, tags, RBAC) is in subscriptionConfig.bicep: a new subscription can take many
// minutes before it accepts deployments, so it cannot be configured in the same deployment.

targetScope = 'managementGroup'

@description('Environment token.')
@allowed(['dev', 'qa', 'uat', 'prod'])
param environmentName string

@description('Workload token: int-<system>-<entity>, app-<name>, platform-svc or shared-infra.')
@minLength(3)
@maxLength(45)
param workload string

@description('Display name of the subscription. Empty: sub-pike-<workload>-<env>. Optional: SUBSCRIPTION_DISPLAY_NAME.')
@maxLength(63)
param displayName string = ''

@description('Resource ID of the billing scope. Microsoft Customer Agreement: /providers/Microsoft.Billing/billingAccounts/<account>/billingProfiles/<profile>/invoiceSections/<section>. From the secret AZURE_BILLING_SCOPE; never stored in the repository.')
@secure()
param billingScope string

@description('Offer type: DevTest (non-production pricing) or Production. SUBSCRIPTION_WORKLOAD_TYPE.')
@allowed(['DevTest', 'Production'])
param workloadType string

// The alias is the key that makes a re-run find the same subscription, so it never uses the optional display name.
var aliasName = 'sub-pike-${workload}-${environmentName}'

resource subscriptionAlias 'Microsoft.Subscription/aliases@2021-10-01' = {
  scope: tenant()
  name: aliasName
  properties: {
    displayName: empty(displayName) ? aliasName : displayName
    billingScope: billingScope
    workload: workloadType
  }
}

output deployedResourceId string = '/subscriptions/${subscriptionAlias.properties.subscriptionId}'
output deployedResourceName string = subscriptionAlias.name
@description('ID of the new subscription: the target of subscriptionConfig.bicep.')
output subscriptionId string = subscriptionAlias.properties.subscriptionId
