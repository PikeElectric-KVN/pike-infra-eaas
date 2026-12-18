// Monitoring Metrics Publisher for the function app's runtime identity on its Application Insights component,
// deployed into the component's resource group. Called only by functionApp.bicep when
// FUNCTION_APP.applicationInsightsResourceId is set: with local authentication off, telemetry is accepted only from
// identities that hold this role (APPLICATIONINSIGHTS_AUTHENTICATION_STRING = Authorization=AAD).

@description('Name of the Application Insights component (in this resource group).')
param applicationInsightsName string

@description('Principal ID of the runtime identity.')
param principalId string

@description('Resource ID of the runtime identity (known at the start, so the assignment name is stable).')
param identityResourceId string

// Built-in role definition ID (the same in every Azure tenant): Monitoring Metrics Publisher.
var monitoringMetricsPublisherRoleId = '3913510d-42f4-4e42-8a64-420c390055eb'

resource appInsights 'Microsoft.Insights/components@2020-02-02' existing = {
  name: applicationInsightsName
}

resource telemetryAccess 'Microsoft.Authorization/roleAssignments@2022-04-01' = {
  name: guid(appInsights.id, identityResourceId, monitoringMetricsPublisherRoleId)
  scope: appInsights
  properties: {
    roleDefinitionId: subscriptionResourceId('Microsoft.Authorization/roleDefinitions', monitoringMetricsPublisherRoleId)
    principalId: principalId
    principalType: 'ServicePrincipal'
    description: 'Function app runtime identity: send telemetry with Entra ID authentication.'
  }
}

output roleAssignmentId string = telemetryAccess.id
