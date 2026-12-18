// Pike naming:
//   Application Insights:  appi-<workload>-<env>        e.g. appi-platform-svc-dev   (docs/resource-naming-standard.md)
//   Workspace (target):    log-pike-<env>               from modules/log-analytics/logAnalytics.bicep, or the
//                          workspace in LOG_ANALYTICS_WORKSPACE_ID when that GitHub Environment variable is set
//
// Microsoft rules:
//   Component (Microsoft.Insights/components): resource group scope, 1-260 characters, no % & \ ? / and cannot end
//   with a space or period.
//
// Workspace-based App Insights: telemetry is stored in the Log Analytics workspace (IngestionMode LogAnalytics), so
// retention and the daily cap are the workspace's.
//
// App Service integration (connectAppService = true), the eaas App Service recommendation:
//   - the web app and plan are the ones modules/appservice/appService.bicep creates in this resource group. Their
//     names are rebuilt here with the same formula (asp-pike-<purpose>-<env>, app-pike-<purpose>-<env>-<suffix>,
//     suffix = uniqueString(guid(resource group ID, 'Microsoft.Web/sites'))), so nothing is passed in by hand;
//   - APPLICATIONINSIGHTS_CONNECTION_STRING (+ APPLICATIONINSIGHTS_AUTHENTICATION_STRING when local auth is off)
//     and ApplicationInsightsAgent_EXTENSION_VERSION are MERGED into the app's existing app settings;
//   - the web app's system-assigned identity gets Monitoring Metrics Publisher on the component (needed to send
//     telemetry with Entra ID when local auth is off);
//   - diagnostic settings: web app = all logs + metrics, plan = metrics, both to the workspace.
//
// Note: appService.bicep replaces ALL app settings with APP_SERVICE_APP_SETTINGS on every run. Re-run this module
// after an App Service deployment (or add the same keys to APP_SERVICE_APP_SETTINGS) to keep the telemetry settings.

@description('Environment token.')
@allowed(['dev', 'qa', 'uat', 'prod'])
param environmentName string

@description('Workload token (part of the App Insights name and the workload tag).')
@minLength(3)
@maxLength(60)
param workload string

@description('Deployment purpose token (input.json target.purpose). Used to find the App Service of this resource group.')
@minLength(2)
@maxLength(11)
param purpose string

@description('Azure region of the component (normally the workspace region).')
param location string

@description('Resource ID of the Log Analytics workspace. Empty: log-pike-<env> in this resource group. Optional: LOG_ANALYTICS_WORKSPACE_ID.')
param workspaceResourceId string = ''

@description('Application type shown in the portal.')
@allowed([
  'web'
  'other'
])
param applicationType string

@description('true = Entra ID only: senders need a token and Monitoring Metrics Publisher (no instrumentation-key ingestion).')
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

@description('Percentage of telemetry kept by ingestion sampling (100 = keep everything).')
@minValue(1)
@maxValue(100)
param samplingPercentage int

@description('Connect the App Service of this resource group (input.json resourceTargets.appServiceIntegration).')
param connectAppService bool

@description('ApplicationInsightsAgent_EXTENSION_VERSION for the web app (auto-instrumentation), for example ~3. Used only when connectAppService is true.')
param agentExtensionVersion string = ''

@description('Tags. Must contain owner, cost-center and data-class; env and workload are added here.')
param tags object

var resourceTags = union(tags, { env: environmentName, workload: workload })
var appInsightsName = 'appi-${workload}-${environmentName}'
var workspaceId = empty(workspaceResourceId)
  ? resourceId('Microsoft.OperationalInsights/workspaces', 'log-pike-${environmentName}')
  : workspaceResourceId

// Same formula as modules/appservice/appService.bicep.
var webAppName = toLower('app-pike-${purpose}-${environmentName}-${take(uniqueString(guid(resourceGroup().id, 'Microsoft.Web/sites')), 6)}')
var planName = 'asp-pike-${purpose}-${environmentName}'
var monitoringMetricsPublisherRoleId = '3913510d-42f4-4e42-8a64-420c390055eb' // Azure built-in role, same ID in every tenant

resource appInsights 'Microsoft.Insights/components@2020-02-02' = {
  name: appInsightsName
  location: location
  tags: resourceTags
  kind: applicationType
  properties: {
    Application_Type: applicationType
    WorkspaceResourceId: workspaceId
    IngestionMode: 'LogAnalytics'
    DisableLocalAuth: disableLocalAuth
    SamplingPercentage: samplingPercentage
    publicNetworkAccessForIngestion: publicNetworkAccessForIngestion
    publicNetworkAccessForQuery: publicNetworkAccessForQuery
  }
}

// Metrics only: the telemetry itself is already in the workspace, so allLogs would duplicate it.
resource appInsightsDiagnostics 'Microsoft.Insights/diagnosticSettings@2021-05-01-preview' = {
  name: 'diag-${appInsights.name}'
  scope: appInsights
  properties: {
    workspaceId: workspaceId
    metrics: [
      {
        category: 'AllMetrics'
        enabled: true
      }
    ]
  }
}

// ---------------------------------------------------------------------------------------------------------------
// App Service integration
// ---------------------------------------------------------------------------------------------------------------

resource webApp 'Microsoft.Web/sites@2023-12-01' existing = if (connectAppService) {
  name: webAppName
}

resource plan 'Microsoft.Web/serverfarms@2023-12-01' existing = if (connectAppService) {
  name: planName
}

resource metricsPublisher 'Microsoft.Authorization/roleAssignments@2022-04-01' = if (connectAppService && disableLocalAuth) {
  name: guid(appInsights.id, resourceId('Microsoft.Web/sites', webAppName), monitoringMetricsPublisherRoleId)
  scope: appInsights
  properties: {
    roleDefinitionId: subscriptionResourceId('Microsoft.Authorization/roleDefinitions', monitoringMetricsPublisherRoleId)
    principalId: webApp!.identity.principalId
    principalType: 'ServicePrincipal'
    description: 'App Service ${webAppName} sends telemetry to ${appInsightsName} with Entra ID.'
  }
}

var telemetrySettings = union(
  {
    APPLICATIONINSIGHTS_CONNECTION_STRING: appInsights.properties.ConnectionString
    ApplicationInsightsAgent_EXTENSION_VERSION: agentExtensionVersion
  },
  // System-assigned identity: no ClientId in the authentication string.
  disableLocalAuth ? { APPLICATIONINSIGHTS_AUTHENTICATION_STRING: 'Authorization=AAD' } : {}
)

resource currentAppSettings 'Microsoft.Web/sites/config@2023-12-01' existing = if (connectAppService) {
  parent: webApp
  name: 'appsettings'
}

// Existing app settings + telemetry settings (telemetry wins), so APP_SERVICE_APP_SETTINGS values are kept.
resource webAppSettings 'Microsoft.Web/sites/config@2023-12-01' = if (connectAppService) {
  parent: webApp
  name: 'appsettings'
  properties: union(currentAppSettings!.list().properties, telemetrySettings)
  dependsOn: [
    metricsPublisher
  ]
}

resource webAppDiagnostics 'Microsoft.Insights/diagnosticSettings@2021-05-01-preview' = if (connectAppService) {
  name: 'diag-${webAppName}'
  scope: webApp
  properties: {
    workspaceId: workspaceId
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

// The plan has metrics only.
resource planDiagnostics 'Microsoft.Insights/diagnosticSettings@2021-05-01-preview' = if (connectAppService) {
  name: 'diag-${planName}'
  scope: plan
  properties: {
    workspaceId: workspaceId
    metrics: [
      {
        category: 'AllMetrics'
        enabled: true
      }
    ]
  }
}

output deployedResourceId string = appInsights.id
output deployedResourceName string = appInsights.name
output workspaceResourceId string = workspaceId
@description('Name of the App Service connected to this component; empty when connectAppService is false.')
output connectedWebAppName string = connectAppService ? webAppName : ''
