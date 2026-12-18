// Pike naming:
//   Custom topic:          evgt-pike-<purpose>-<env>-<suffix>     e.g. evgt-pike-app-dev + 6-char suffix
//   Private endpoint:      pe-<topic name>                         (only with privateEndpointSubnetId)
//   Diagnostic setting:    diag-<topic name>                       (only with diagnosticWorkspaceId)
//
// Microsoft rules (Microsoft.EventGrid/topics): unique in the region (<name>.<region>-1.eventgrid.azure.net),
// 3-50 characters, letters, digits and hyphens.
// Suffix = uniqueString(guid(resource group ID, resource type)): deterministic, so a re-run keeps the same name.
//
// Based on Srinadh's eaas modules/event-grid.bicep:
//   - Entra ID publishing only (local auth off), TLS 1.2;
//   - inbound IP rules, or a private endpoint (groupId topic);
//   - EventGrid Data Sender grants to managed identities, all logs and metrics to Log Analytics.
// Differences: Pike naming and tags; public access, IP rules, input schema, local auth, grants, private endpoint and
// diagnostics come from EVENT_GRID_* GitHub Environment variables instead of per-environment code.
// With publicNetworkAccess Enabled and no allowedIpRanges the topic accepts every address (Entra ID still required).

@description('Environment token.')
@allowed(['dev', 'qa', 'uat', 'prod'])
param environmentName string

@description('Workload token (used for the workload tag).')
@minLength(3)
@maxLength(60)
param workload string

@description('Azure region of the topic.')
param location string

@description('Purpose token, part of the name (2-11 lowercase letters/digits).')
@minLength(2)
@maxLength(11)
param purpose string

@description('Public network access to the topic.')
@allowed([
  'Enabled'
  'Disabled'
])
param publicNetworkAccess string

@description('Public IPs or CIDR ranges allowed to publish (a bare IP becomes /32). Empty: every address. Optional: EVENT_GRID_ALLOWED_IP_RANGES.')
param allowedIpRanges string[] = []

@description('Event schema the topic accepts. Fixed at creation. Optional: EVENT_GRID_INPUT_SCHEMA.')
@allowed([
  'EventGridSchema'
  'CloudEventSchemaV1_0'
  'CustomEventSchema'
])
param inputSchema string = 'EventGridSchema'

@description('Entra ID only: access keys and SAS tokens are rejected. Optional: EVENT_GRID_DISABLE_LOCAL_AUTH.')
param disableLocalAuth bool = true

@description('EventGrid Data Sender grants to managed identities, [{"principalId":"<object id>"}]. Optional: EVENT_GRID_GRANTS.')
param grants grantType[] = []

@description('Subnet resource ID for the topic private endpoint. Empty: none. Optional: EVENT_GRID_PRIVATE_ENDPOINT_SUBNET_ID.')
param privateEndpointSubnetId string = ''

@description('Resource ID of the privatelink.eventgrid.azure.net private DNS zone. Optional: EVENT_GRID_PRIVATE_DNS_ZONE_ID.')
param privateDnsZoneId string = ''

@description('Resource ID of a Log Analytics workspace for logs and metrics. Empty: no diagnostic setting. Optional: LOG_ANALYTICS_WORKSPACE_ID.')
param diagnosticWorkspaceId string = ''

@description('Tags. Must contain owner, cost-center and data-class; env and workload are added here.')
param tags object

type grantType = {
  @description('Object ID of the managed identity (service principal) that publishes events.')
  principalId: string
}

var resourceTags = union(tags, { env: environmentName, workload: workload })
var resourceGuid = guid(resourceGroup().id, 'Microsoft.EventGrid/topics')
var topicName = toLower('evgt-pike-${purpose}-${environmentName}-${take(uniqueString(resourceGuid), 6)}')

// Azure built-in role definition ID (the same in every tenant).
var eventGridDataSender = 'd5a91429-5739-47e2-a06b-3470a27159e7'

resource topic 'Microsoft.EventGrid/topics@2025-02-15' = {
  name: topicName
  location: location
  tags: resourceTags
  properties: {
    inputSchema: inputSchema
    disableLocalAuth: disableLocalAuth
    minimumTlsVersionAllowed: '1.2'
    publicNetworkAccess: publicNetworkAccess
    inboundIpRules: [for ip in allowedIpRanges: { ipMask: contains(ip, '/') ? ip : '${ip}/32', action: 'Allow' }]
  }
}

module privateEndpoint '../networking/private-endpoint/privateEndpoint.bicep' = if (!empty(privateEndpointSubnetId)) {
  name: take('pe-${topicName}', 64)
  params: {
    name: 'pe-${topicName}'
    location: location
    tags: resourceTags
    subnetId: privateEndpointSubnetId
    targetResourceId: topic.id
    groupId: 'topic'
    dnsZoneConfigName: 'privatelink-eventgrid-azure-net'
    privateDnsZoneId: privateDnsZoneId
  }
}

resource grant 'Microsoft.Authorization/roleAssignments@2022-04-01' = [
  for g in grants: {
    name: guid(topic.id, g.principalId, eventGridDataSender)
    scope: topic
    properties: {
      roleDefinitionId: subscriptionResourceId('Microsoft.Authorization/roleDefinitions', eventGridDataSender)
      principalId: g.principalId
      principalType: 'ServicePrincipal'
    }
  }
]

resource diagnostics 'Microsoft.Insights/diagnosticSettings@2021-05-01-preview' = if (!empty(diagnosticWorkspaceId)) {
  name: 'diag-${topicName}'
  scope: topic
  properties: {
    workspaceId: diagnosticWorkspaceId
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

output deployedResourceId string = topic.id
output deployedResourceName string = topic.name
output resourceGuid string = resourceGuid
@description('Publishing endpoint, https://<name>.<region>-1.eventgrid.azure.net/api/events.')
output endpoint string = topic.properties.endpoint
