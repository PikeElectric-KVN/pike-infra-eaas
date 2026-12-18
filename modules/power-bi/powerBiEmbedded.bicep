// Pike naming:
//   Power BI Embedded capacity:   pbipike<purpose><env><suffix>     e.g. pbipikeappdev + 6-char suffix
//   Diagnostic setting:           diag-<capacity name>              (only with diagnosticWorkspaceId)
//
// Microsoft rule (Microsoft.PowerBIDedicated/capacities): unique in the region, 3-63 characters, lowercase letters and
// digits, starting with a letter (no hyphens). Suffix = uniqueString(guid(resource group ID, resource type)).
//
// New module (no reference implementation). What it provisions, and what it does NOT:
//   - Provisions: a Power BI Embedded capacity (A SKU, Gen2), its capacity administrators, optional Azure RBAC grants
//     on the capacity resource, and optional diagnostics (Engine logs + metrics).
//   - Does NOT provision: Power BI workspaces, reports, semantic models / datasets, workspace-to-capacity assignment,
//     tenant settings or Power BI private link. Those are Power BI service objects (Power BI REST API / Fabric REST API
//     with a Power BI admin or service principal that the tenant admin allows), not Azure Resource Manager resources.
//   - Microsoft recommends Fabric F SKUs for new capacity purchases (modules/fabric); A SKUs remain the Azure option for
//     "embed for your customers" (app-owns-data) without Fabric items. A SKUs do not run Fabric items.
// Billing: a capacity bills per hour while it is running. Pausing (suspend/resume) is an action, not a template
// property: use the portal or the REST API. Re-applying this template does not resume a paused capacity.

@description('Environment token.')
@allowed(['dev', 'qa', 'uat', 'prod'])
param environmentName string

@description('Workload token (used for the workload tag).')
@minLength(3)
@maxLength(60)
param workload string

@description('Azure region of the capacity (Power BI Embedded must be offered there).')
param location string

@description('Purpose token, part of the name (2-11 lowercase letters/digits).')
@minLength(2)
@maxLength(11)
param purpose string

@description('A SKU (v-cores / memory): A1 1/3 GB, A2 2/5 GB, A3 4/10 GB, A4 8/25 GB, A5 16/50 GB, A6 32/100 GB, A7 64/200 GB, A8 128/400 GB.')
@allowed([
  'A1'
  'A2'
  'A3'
  'A4'
  'A5'
  'A6'
  'A7'
  'A8'
])
param skuName string

@description('Capacity administrators: user principal names (user@domain) or object IDs of service principals, in the tenant of the subscription (no B2B guests). At least one.')
@minLength(1)
param administrators string[]

@description('Azure RBAC Contributor on the capacity for operators who scale, pause and resume it, [{"principalId":"<object id>","principalType":"Group"}]. Optional: POWER_BI_EMBEDDED_GRANTS.')
param grants grantType[] = []

@description('Resource ID of a Log Analytics workspace for Engine logs and metrics. Empty: no diagnostic setting. Optional: LOG_ANALYTICS_WORKSPACE_ID.')
param diagnosticWorkspaceId string = ''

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
var resourceGuid = guid(resourceGroup().id, 'Microsoft.PowerBIDedicated/capacities')
var capacityName = toLower('pbipike${purpose}${environmentName}${take(uniqueString(resourceGuid), 6)}')

// Azure built-in role definition ID (the same in every tenant).
var contributorRoleId = 'b24988ac-6180-42a0-ab88-20f7382dd24c'

resource capacity 'Microsoft.PowerBIDedicated/capacities@2021-01-01' = {
  name: capacityName
  location: location
  tags: resourceTags
  sku: {
    name: skuName
    tier: 'PBIE_Azure'
  }
  properties: {
    // Gen1 is retired; Gen2 is the only generation offered.
    mode: 'Gen2'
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

// Power BI Embedded documents the Engine log category and AllMetrics (no allLogs category group).
resource diagnostics 'Microsoft.Insights/diagnosticSettings@2021-05-01-preview' = if (!empty(diagnosticWorkspaceId)) {
  name: 'diag-${capacityName}'
  scope: capacity
  properties: {
    workspaceId: diagnosticWorkspaceId
    logs: [
      {
        category: 'Engine'
        enabled: true
      }
    ]
    metrics: [
      {
        category: 'AllMetrics'
        enabled: true
      }
    ]
  }
}

output deployedResourceId string = capacity.id
output deployedResourceName string = capacity.name
output resourceGuid string = resourceGuid
@description('Capacity state after deployment, for example Succeeded, Paused.')
output state string = capacity.properties.?state ?? ''
