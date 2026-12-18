targetScope = 'subscription'

// Pike naming convention: rg-<workload>-<env>      e.g. rg-int-sap-orders-dev
// <workload> = int-<system>-<entity> | app-<name> | platform-svc | shared-infra
// Required tags: env, workload, owner, cost-center, data-class.

@description('Environment token.')
@allowed(['dev', 'qa', 'uat', 'prod'])
param environmentName string

@description('Workload token: int-<system>-<entity>, app-<name>, platform-svc or shared-infra.')
@minLength(3)
@maxLength(60)
param workload string

@description('Azure region.')
param location string

@description('Tags. Must contain owner, cost-center and data-class; env and workload are added here.')
param tags object

@description('Name seed from the workflow: a random GUID created with the resource group and kept on every run. Stored as tag pikeNameSeed and used in the Key Vault and Azure OpenAI name suffix, so a re-created resource group gets new names (soft-deleted names stay reserved). Empty = no tag (older resource groups keep their names).')
param nameSeed string = ''

var resourceGroupName = 'rg-${workload}-${environmentName}'

resource rg 'Microsoft.Resources/resourceGroups@2021-04-01' = {
  name: resourceGroupName
  location: location
  tags: union(tags, { env: environmentName, workload: workload }, empty(nameSeed) ? {} : { pikeNameSeed: nameSeed })
}

output deployedResourceId string = rg.id
output deployedResourceName string = rg.name
