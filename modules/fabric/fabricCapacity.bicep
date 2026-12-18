// Pike naming:
//   Fabric capacity:   fcpike<purpose><env><suffix>     e.g. fcpikeappdev + 6-char suffix
//
// Microsoft rule (Microsoft.Fabric/capacities, from the resource schema): 3-63 characters, lowercase letters and
// digits, starting with a letter (no hyphens). Suffix = uniqueString(guid(resource group ID, resource type)).
//
// New module (no reference implementation). API version 2023-11-01 is the only generally available version of
// Microsoft.Fabric/capacities; the 2025/2026 previews add capacity overage settings, which are therefore not offered.
// What it provisions, and what it does NOT:
//   - Provisions: a Microsoft Fabric capacity (F SKU) in the target region, its Fabric capacity administrators, and
//     optional Azure RBAC grants on the capacity resource (operators who scale, pause and resume it).
//   - Does NOT provision: Fabric workspaces, Lakehouses, Warehouses, notebooks, pipelines, semantic models, workspace
//     identities, workspace-to-capacity assignment or tenant settings. Those are Fabric items created with the Fabric
//     REST API / Fabric Terraform provider / Fabric CLI by an identity the Fabric tenant admin allows, not ARM resources.
//     A capacity on its own creates no workspace.
//   - The capacity resource has no managed identity, no network settings (Fabric private link is a tenant-level
//     setting) and no Azure Monitor diagnostic settings (use the Fabric Capacity Metrics app).
// Billing: a capacity bills per second while it is running. Pausing (suspend/resume) is an action, not a template
// property: use the portal, az fabric capacity suspend/resume or the REST API.

@description('Environment token.')
@allowed(['dev', 'qa', 'uat', 'prod'])
param environmentName string

@description('Workload token (used for the workload tag).')
@minLength(3)
@maxLength(60)
param workload string

@description('Azure region of the capacity. It must offer Fabric, and the subscription needs Fabric CU quota there.')
param location string

@description('Purpose token, part of the name (2-11 lowercase letters/digits).')
@minLength(2)
@maxLength(11)
param purpose string

@description('F SKU (capacity units). F64 and larger let viewers with a free licence read Power BI content.')
@allowed([
  'F2'
  'F4'
  'F8'
  'F16'
  'F32'
  'F64'
  'F128'
  'F256'
  'F512'
  'F1024'
  'F2048'
])
param skuName string

@description('Fabric capacity administrators: user principal names (user@domain) for users, object IDs for service principals, in the tenant of the subscription (no B2B guests). At least one.')
@minLength(1)
param administrators string[]

@description('Azure RBAC Contributor on the capacity for operators who scale, pause and resume it, [{"principalId":"<object id>","principalType":"Group"}]. Optional: FABRIC_CAPACITY_GRANTS.')
param grants grantType[] = []

@description('Tags. Must contain owner, cost-center and data-class; env and workload are added here.')
param tags object

@description('A principal that operates the capacity (Azure Contributor on the capacity resource only).')
type grantType = {
  @description('Object ID of the group, user or service principal.')
  principalId: string

  @description('Principal type.')
  principalType: ('Group' | 'User' | 'ServicePrincipal')
}

var resourceTags = union(tags, { env: environmentName, workload: workload })
var resourceGuid = guid(resourceGroup().id, 'Microsoft.Fabric/capacities')
var capacityName = toLower('fcpike${purpose}${environmentName}${take(uniqueString(resourceGuid), 6)}')

// Azure built-in role definition ID (the same in every tenant).
var contributorRoleId = 'b24988ac-6180-42a0-ab88-20f7382dd24c'

resource capacity 'Microsoft.Fabric/capacities@2023-11-01' = {
  name: capacityName
  location: location
  tags: resourceTags
  sku: {
    name: skuName
    tier: 'Fabric'
  }
  properties: {
    administration: {
      members: administrators
    }
  }
}

resource grant 'Microsoft.Authorization/roleAssignments@2022-04-01' = [
  for g in grants: {
    name: guid(capacity.id, g.principalId, contributorRoleId)
    scope: capacity
    properties: {
      roleDefinitionId: subscriptionResourceId('Microsoft.Authorization/roleDefinitions', contributorRoleId)
      principalId: g.principalId
      principalType: g.principalType
    }
  }
]

output deployedResourceId string = capacity.id
output deployedResourceName string = capacity.name
output resourceGuid string = resourceGuid
@description('Capacity state after deployment, for example Active or Paused.')
output state string = capacity.properties.?state ?? ''
