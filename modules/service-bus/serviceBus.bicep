// Pike naming:
//   Namespace:              sbns-pike-<env>-<suffix>     e.g. sbns-pike-dev + 6-char suffix (docs/resource-naming-standard.md)
//   Queue / topic / sub:    q-<system>-<entity> / sbt-<domain>-<event> / sbs-<target>   (named in the JSON variables)
//   Private endpoint:       pe-<namespace name>           (only when privateEndpointSubnetId is set; Premium)
//   Diagnostic setting:     diag-<namespace name>         (only when diagnosticWorkspaceId is set)
//
// Microsoft rules:
//   Namespace (Microsoft.ServiceBus/namespaces): globally unique (<name>.servicebus.windows.net), 6-50 characters,
//   letters, digits and hyphens, start with a letter, end with a letter or digit, cannot end with -sb or -mgmt.
//   Suffix = uniqueString(guid(resource group ID, resource type)): deterministic, so a re-run keeps the same name.
//
// Based on Joel's Pike-Platform modules/service-bus (main.bicep + entities.bicep + types.bicep):
//   - same entity shapes (queues, topics with subscriptions and filter rules) and the same AVM 0.17.1 defaults for
//     any entity setting left out, so an entity looks the same whichever repository declares it;
//   - same grants: send = Azure Service Bus Data Sender, receive = Azure Service Bus Data Receiver, only to managed
//     identities, at namespace, queue, topic or subscription scope; role assignment name guid(scope, principal, role);
//   - same fixed security baseline (not configurable): Entra ID only (disableLocalAuth), TLS 1.2, no Owner/Contributor.
// Differences: native resources instead of the AVM registry module (this repository has no registry access), Pike
// naming and tags, and every namespace setting (SKU, capacity, zones, public access, private endpoint, entities,
// grants, diagnostics) comes from SERVICE_BUS_* GitHub Environment variables instead of per-environment code.

@description('Environment token.')
@allowed(['dev', 'qa', 'uat', 'prod'])
param environmentName string

@description('Workload token (used for the workload tag).')
@minLength(3)
@maxLength(60)
param workload string

@description('Azure region of the namespace.')
param location string

@description('Standard (public endpoint, Entra ID only) or Premium (messaging units, private endpoint capable).')
@allowed([
  'Standard'
  'Premium'
])
param skuName string

@description('Premium messaging units. Ignored on Standard. Optional: SERVICE_BUS_CAPACITY.')
@allowed([1, 2, 4, 8, 16])
param capacity int = 1

@description('Zone redundancy (Premium). Fixed at creation. Optional: SERVICE_BUS_ZONE_REDUNDANT.')
param zoneRedundant bool = false

@description('Public network access to the namespace.')
@allowed([
  'Enabled'
  'Disabled'
])
param publicNetworkAccess string

@description('Premium only. Subnet resource ID for a namespace private endpoint. Empty: none. Optional: SERVICE_BUS_PRIVATE_ENDPOINT_SUBNET_ID.')
param privateEndpointSubnetId string = ''

@description('Resource ID of the privatelink.servicebus.windows.net private DNS zone. Required with a private endpoint. Optional: SERVICE_BUS_PRIVATE_DNS_ZONE_ID.')
param privateDnsZoneId string = ''

@description('Queues to create (JSON array). Optional: SERVICE_BUS_QUEUES.')
param queues queueType[] = []

@description('Topics to create, each with its subscriptions (JSON array). Optional: SERVICE_BUS_TOPICS.')
param topics topicType[] = []

@description('Data-plane grants to managed identities (JSON array). Optional: SERVICE_BUS_GRANTS.')
param grants grantType[] = []

@description('Resource ID of a Log Analytics workspace for logs and metrics. Empty: no diagnostic setting. Optional: LOG_ANALYTICS_WORKSPACE_ID.')
param diagnosticWorkspaceId string = ''

@description('Tags. Must contain owner, cost-center and data-class; env and workload are added here.')
param tags object

// ---------------------------------------------------------------------------------------------------------------
// Types (same shapes as Joel's modules/service-bus/types.bicep)
// ---------------------------------------------------------------------------------------------------------------

type queueType = {
  @description('Queue name, e.g. q-<system>-<entity>.')
  @minLength(1)
  @maxLength(260)
  name: string
  @description('ISO 8601 peek-lock duration, at most PT5M. Default PT1M.')
  lockDuration: string?
  @description('Deliveries before a message is dead-lettered. Default 10.')
  maxDeliveryCount: int?
  @description('Dead-letter expired messages. Default true.')
  deadLetteringOnMessageExpiration: bool?
  @description('ISO 8601 message time to live. Default P14D.')
  defaultMessageTimeToLive: string?
  @description('Sessions (ordered delivery per session ID). Creation-only. Default false.')
  requiresSession: bool?
  @description('Duplicate detection. Creation-only. Default false.')
  requiresDuplicateDetection: bool?
  @description('ISO 8601 duplicate detection window. Default PT10M.')
  duplicateDetectionHistoryTimeWindow: string?
  @description('Queue size in MB. Default 1024.')
  maxSizeInMegabytes: int?
  @description('Partitioning. Creation-only. Default false.')
  enablePartitioning: bool?
}

type ruleType = {
  @description('Rule name. $Default replaces the match-all rule Azure creates with every subscription.')
  name: string
  filterType: 'SqlFilter' | 'CorrelationFilter'
  @description('For SqlFilter, e.g. { "sqlExpression": "eventType = \'employee.updated\'" }.')
  sqlFilter: {
    sqlExpression: string
  }?
  @description('For CorrelationFilter: system and application properties to match exactly.')
  correlationFilter: object?
}

type subscriptionType = {
  @description('Subscription name, e.g. sbs-<target>.')
  @minLength(1)
  @maxLength(50)
  name: string
  lockDuration: string?
  maxDeliveryCount: int?
  deadLetteringOnMessageExpiration: bool?
  deadLetteringOnFilterEvaluationExceptions: bool?
  defaultMessageTimeToLive: string?
  requiresSession: bool?
  @description('Filter rules. None keeps Azure\'s match-all $Default rule.')
  rules: ruleType[]?
}

type topicType = {
  @description('Topic name, e.g. sbt-<domain>-<event>.')
  @minLength(1)
  @maxLength(260)
  name: string
  defaultMessageTimeToLive: string?
  requiresDuplicateDetection: bool?
  duplicateDetectionHistoryTimeWindow: string?
  maxSizeInMegabytes: int?
  enablePartitioning: bool?
  supportOrdering: bool?
  subscriptions: subscriptionType[]?
}

@discriminator('scope')
type grantType = namespaceGrantType | queueGrantType | topicGrantType | subscriptionGrantType

type namespaceGrantType = {
  @description('The whole namespace. Prefer an entity scope.')
  scope: 'namespace'
  @description('Object ID of the managed identity.')
  principalId: string
  access: 'send' | 'receive'
}

type queueGrantType = {
  scope: 'queue'
  queue: string
  principalId: string
  access: 'send' | 'receive'
}

type topicGrantType = {
  @description('receive here means every subscription of the topic.')
  scope: 'topic'
  topic: string
  principalId: string
  access: 'send' | 'receive'
}

type subscriptionGrantType = {
  @description('One subscription of a topic. Receivers only.')
  scope: 'subscription'
  topic: string
  subscription: string
  principalId: string
  access: 'receive'
}

// ---------------------------------------------------------------------------------------------------------------

var resourceTags = union(tags, { env: environmentName, workload: workload })
var resourceGuid = guid(resourceGroup().id, 'Microsoft.ServiceBus/namespaces')
var namespaceName = toLower('sbns-pike-${environmentName}-${take(uniqueString(resourceGuid), 6)}')
var isPremium = skuName == 'Premium'
var withPrivateEndpoint = !empty(privateEndpointSubnetId)

// Azure built-in role definition IDs (the same in every tenant).
var roleIds = {
  send: '69a216fc-b8fb-44d8-bc22-1f3c2cd27a39' // Azure Service Bus Data Sender
  receive: '4f6d3b9b-027b-4f4c-9142-0e5a2a2247e0' // Azure Service Bus Data Receiver
}

// Azure / AVM 0.17.1 defaults for a setting the entity leaves out (as in Joel's entities.bicep).
var queueDefaults = {
  lockDuration: 'PT1M'
  maxSizeInMegabytes: 1024
  requiresDuplicateDetection: false
  requiresSession: false
  defaultMessageTimeToLive: 'P14D'
  deadLetteringOnMessageExpiration: true
  enableBatchedOperations: true
  duplicateDetectionHistoryTimeWindow: 'PT10M'
  maxDeliveryCount: 10
  status: 'Active'
  enablePartitioning: false
  enableExpress: false
}

var topicDefaults = {
  maxSizeInMegabytes: 1024
  requiresDuplicateDetection: true
  defaultMessageTimeToLive: 'P14D'
  enableBatchedOperations: true
  duplicateDetectionHistoryTimeWindow: 'PT10M'
  supportOrdering: false
  status: 'Active'
  enablePartitioning: false
}

var subscriptionDefaults = {
  deadLetteringOnFilterEvaluationExceptions: true
  deadLetteringOnMessageExpiration: false
  defaultMessageTimeToLive: 'P14D'
  duplicateDetectionHistoryTimeWindow: 'PT10M'
  enableBatchedOperations: true
  isClientAffine: false
  lockDuration: 'PT1M'
  maxDeliveryCount: 10
  requiresSession: false
  status: 'Active'
}

// An entity's settings without its name and children.
func settingsOf(entity object, drop string[]) object =>
  toObject(filter(items(entity), i => !contains(drop, i.key)), i => i.key, i => i.value)

var subscriptionRows = flatten(map(topics, t => map(t.?subscriptions ?? [], s => { topic: t.name, subscription: s })))
var ruleRows = flatten(map(range(0, length(subscriptionRows)), i => map(subscriptionRows[i].subscription.?rules ?? [], r => {
  subscriptionIndex: i
  rule: r
})))

var namespaceGrants = filter(grants, g => g.scope == 'namespace')
var queueGrants = map(filter(grants, g => g.scope == 'queue'), g => { queue: g.?queue ?? '', principalId: g.principalId, access: g.access })
var topicGrants = map(filter(grants, g => g.scope == 'topic'), g => { topic: g.?topic ?? '', principalId: g.principalId, access: g.access })
var subscriptionGrants = map(filter(grants, g => g.scope == 'subscription'), g => {
  topic: g.?topic ?? ''
  subscription: g.?subscription ?? ''
  principalId: g.principalId
  access: g.access
})

resource namespace 'Microsoft.ServiceBus/namespaces@2024-01-01' = {
  name: namespaceName
  location: location
  tags: resourceTags
  sku: isPremium
    ? {
        name: skuName
        tier: skuName
        capacity: capacity
      }
    : {
        name: skuName
        tier: skuName
      }
  properties: {
    disableLocalAuth: true // fixed baseline: Entra ID only, SAS keys unusable
    minimumTlsVersion: '1.2' // fixed baseline
    publicNetworkAccess: publicNetworkAccess
    zoneRedundant: isPremium ? zoneRedundant : false
  }
}

resource queue 'Microsoft.ServiceBus/namespaces/queues@2024-01-01' = [
  for q in queues: {
    parent: namespace
    name: q.name
    properties: union(queueDefaults, settingsOf(q, ['name']))
  }
]

resource topic 'Microsoft.ServiceBus/namespaces/topics@2024-01-01' = [
  for t in topics: {
    parent: namespace
    name: t.name
    properties: union(topicDefaults, settingsOf(t, ['name', 'subscriptions']))
  }
]

resource subscriptionTopic 'Microsoft.ServiceBus/namespaces/topics@2024-01-01' existing = [
  for row in subscriptionRows: {
    parent: namespace
    name: row.topic
  }
]

resource subscription 'Microsoft.ServiceBus/namespaces/topics/subscriptions@2024-01-01' = [
  for (row, i) in subscriptionRows: {
    parent: subscriptionTopic[i]
    name: row.subscription.name
    properties: union(subscriptionDefaults, settingsOf(row.subscription, ['name', 'rules']))
    dependsOn: [
      topic
    ]
  }
]

resource rule 'Microsoft.ServiceBus/namespaces/topics/subscriptions/rules@2024-01-01' = [
  for row in ruleRows: {
    parent: subscription[row.subscriptionIndex]
    name: row.rule.name
    properties: {
      filterType: row.rule.filterType
      sqlFilter: row.rule.?sqlFilter == null
        ? null
        : {
            compatibilityLevel: 20
            sqlExpression: row.rule.sqlFilter!.sqlExpression
          }
      correlationFilter: row.rule.?correlationFilter
    }
  }
]

// ---------------------------------------------------------------------------------------------------------------
// Grants: Data Sender / Data Receiver to managed identities, at the narrowest scope named
// ---------------------------------------------------------------------------------------------------------------

resource namespaceRoleAssignment 'Microsoft.Authorization/roleAssignments@2022-04-01' = [
  for g in namespaceGrants: {
    name: guid(namespace.id, g.principalId, roleIds[g.access])
    scope: namespace
    properties: {
      principalId: g.principalId
      principalType: 'ServicePrincipal'
      roleDefinitionId: subscriptionResourceId('Microsoft.Authorization/roleDefinitions', roleIds[g.access])
    }
  }
]

resource grantQueue 'Microsoft.ServiceBus/namespaces/queues@2024-01-01' existing = [
  for g in queueGrants: {
    parent: namespace
    name: g.queue
  }
]

resource queueRoleAssignment 'Microsoft.Authorization/roleAssignments@2022-04-01' = [
  for (g, i) in queueGrants: {
    name: guid(grantQueue[i].id, g.principalId, roleIds[g.access])
    scope: grantQueue[i]
    properties: {
      principalId: g.principalId
      principalType: 'ServicePrincipal'
      roleDefinitionId: subscriptionResourceId('Microsoft.Authorization/roleDefinitions', roleIds[g.access])
    }
    dependsOn: [
      queue
    ]
  }
]

resource grantTopic 'Microsoft.ServiceBus/namespaces/topics@2024-01-01' existing = [
  for g in topicGrants: {
    parent: namespace
    name: g.topic
  }
]

resource topicRoleAssignment 'Microsoft.Authorization/roleAssignments@2022-04-01' = [
  for (g, i) in topicGrants: {
    name: guid(grantTopic[i].id, g.principalId, roleIds[g.access])
    scope: grantTopic[i]
    properties: {
      principalId: g.principalId
      principalType: 'ServicePrincipal'
      roleDefinitionId: subscriptionResourceId('Microsoft.Authorization/roleDefinitions', roleIds[g.access])
    }
    dependsOn: [
      topic
    ]
  }
]

resource grantSubscriptionTopic 'Microsoft.ServiceBus/namespaces/topics@2024-01-01' existing = [
  for g in subscriptionGrants: {
    parent: namespace
    name: g.topic
  }
]

resource grantSubscription 'Microsoft.ServiceBus/namespaces/topics/subscriptions@2024-01-01' existing = [
  for (g, i) in subscriptionGrants: {
    parent: grantSubscriptionTopic[i]
    name: g.subscription
  }
]

resource subscriptionRoleAssignment 'Microsoft.Authorization/roleAssignments@2022-04-01' = [
  for (g, i) in subscriptionGrants: {
    name: guid(grantSubscription[i].id, g.principalId, roleIds[g.access])
    scope: grantSubscription[i]
    properties: {
      principalId: g.principalId
      principalType: 'ServicePrincipal'
      roleDefinitionId: subscriptionResourceId('Microsoft.Authorization/roleDefinitions', roleIds[g.access])
    }
    dependsOn: [
      subscription
    ]
  }
]

// ---------------------------------------------------------------------------------------------------------------
// Private endpoint (Premium) and diagnostics
// ---------------------------------------------------------------------------------------------------------------

// Optional: the namespace private endpoint (Premium) and its zone group. The zone is supplied by ID (never created here).
module privateEndpoint '../networking/private-endpoint/privateEndpoint.bicep' = if (withPrivateEndpoint) {
  name: take('pe-${namespaceName}', 64)
  params: {
    name: 'pe-${namespaceName}'
    location: location
    tags: resourceTags
    subnetId: privateEndpointSubnetId
    targetResourceId: namespace.id
    groupId: 'namespace'
    dnsZoneConfigName: 'privatelink-servicebus-windows-net'
    privateDnsZoneId: privateDnsZoneId
  }
}

resource diagnostics 'Microsoft.Insights/diagnosticSettings@2021-05-01-preview' = if (!empty(diagnosticWorkspaceId)) {
  name: 'diag-${namespaceName}'
  scope: namespace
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

output deployedResourceId string = namespace.id
output deployedResourceName string = namespace.name
output resourceGuid string = resourceGuid
@description('Host apps connect to with their managed identity, <name>.servicebus.windows.net.')
output fullyQualifiedNamespace string = '${namespace.name}.servicebus.windows.net'
output queueNames string[] = map(queues, q => q.name)
output topicNames string[] = map(topics, t => t.name)
