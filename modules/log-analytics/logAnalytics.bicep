// Pike naming:
//   Log Analytics workspace:  log-pike-<env>        e.g. log-pike-dev   (docs/resource-naming-standard.md)
//   Diagnostic setting:       diag-<workspace name> (the workspace's own audit logs and metrics, sent to itself)
//
// Microsoft rules:
//   Workspace (Microsoft.OperationalInsights/workspaces): resource group scope, 4-63 characters, letters, digits
//   and hyphens, start and end with a letter or digit.
//
// One shared workspace per environment. It is the target of the App Insights component
// (modules/app-insights/appInsights.bicep) and of the App Service / plan diagnostic settings, and its resource ID
// is the value to store in the LOG_ANALYTICS_WORKSPACE_ID GitHub Environment variable that the other Pike modules
// (Key Vault backup, Container Apps, Container Registry, Front Door) already read.
//
// Compared with the eaas monitoring module, nothing is fixed per environment here: SKU, retention, daily cap,
// local authentication and public network access all come from LOG_ANALYTICS_* GitHub Environment variables.

@description('Environment token.')
@allowed(['dev', 'qa', 'uat', 'prod'])
param environmentName string

@description('Workload token (used for the workload tag).')
@minLength(3)
@maxLength(60)
param workload string

@description('Azure region of the workspace.')
param location string

@description('Pricing tier. PerGB2018 = pay as you go; CapacityReservation = commitment tier (see capacityReservationLevel).')
@allowed([
  'PerGB2018'
  'CapacityReservation'
])
param skuName string

@description('Commitment tier in GB/day. Used only with CapacityReservation. Optional: LOG_ANALYTICS_CAPACITY_RESERVATION_GB.')
@allowed([0, 100, 200, 300, 400, 500, 1000, 2000, 5000, 10000, 25000, 50000])
param capacityReservationLevel int = 0

@description('Days the workspace keeps data (interactive retention).')
@minValue(30)
@maxValue(730)
param retentionInDays int

@description('Daily ingestion cap in GB. -1 = no cap.')
@minValue(-1)
param dailyQuotaGb int

@description('true = Entra ID only: no shared-key ingestion or queries.')
param disableLocalAuth bool

@description('Public network access for ingestion.')
@allowed([
  'Enabled'
  'Disabled'
])
param publicNetworkAccessForIngestion string

@description('Public network access for queries.')
@allowed([
  'Enabled'
  'Disabled'
])
param publicNetworkAccessForQuery string

@description('Tags. Must contain owner, cost-center and data-class; env and workload are added here.')
param tags object

var resourceTags = union(tags, { env: environmentName, workload: workload })
var workspaceName = 'log-pike-${environmentName}'
var useReservation = skuName == 'CapacityReservation'

resource workspace 'Microsoft.OperationalInsights/workspaces@2023-09-01' = {
  name: workspaceName
  location: location
  tags: resourceTags
  properties: {
    sku: useReservation
      ? {
          name: skuName
          capacityReservationLevel: capacityReservationLevel
        }
      : {
          name: skuName
        }
    retentionInDays: retentionInDays
    workspaceCapping: {
      dailyQuotaGb: dailyQuotaGb
    }
    features: {
      disableLocalAuth: disableLocalAuth
      // Fixed baseline: readers see only the logs of resources they already have access to.
      enableLogAccessUsingOnlyResourcePermissions: true
    }
    publicNetworkAccessForIngestion: publicNetworkAccessForIngestion
    publicNetworkAccessForQuery: publicNetworkAccessForQuery
  }
}

// The workspace's own audit logs (who queried what) and metrics, kept in the workspace itself.
resource workspaceDiagnostics 'Microsoft.Insights/diagnosticSettings@2021-05-01-preview' = {
  name: 'diag-${workspace.name}'
  scope: workspace
  properties: {
    workspaceId: workspace.id
    logs: [
      {
        categoryGroup: 'allLogs'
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

output deployedResourceId string = workspace.id
output deployedResourceName string = workspace.name
@description('Workspace (customer) ID, used by agents and queries. Not a secret.')
output customerId string = workspace.properties.customerId
