// Pike naming:
//   Action group:          ag-pike-<purpose>-<env>               e.g. ag-pike-app-dev (location global; short name <= 12)
//   Metric alert rule:     alert-pike-<purpose>-<name>-<env>     one per MONITOR_ALERTS.metricAlerts item
//   Log search alert rule: alert-pike-<purpose>-<name>-<env>     one per MONITOR_ALERTS.logAlerts item
//   Activity log alert:    alert-pike-<purpose>-<name>-<env>     one per MONITOR_ALERTS.activityLogAlerts item
//
// Microsoft rules: action group and alert rule names are unique in the resource group, 1-260 characters, and cannot
// contain * # & + : < > ? @ % { } \ / or control characters; an action group short name is at most 12 characters.
// <name> is 1-60 lowercase letters, digits and hyphens (checked by the workflow before deployment).
//
// Based on Joel's Pike-Platform alerting modules:
//   - modules/action-group: one action group per workload, email receivers with the common alert schema (a team
//     distribution list, not individuals), an optional webhook, short name = first 12 characters;
//   - modules/alerts-database, alerts-service-bus, alerts-container-apps*: metric alerts with static thresholds
//     (severity 2, PT5M-PT15M evaluation) and log search alerts (scheduled query rules) on Log Analytics;
//   - modules/iac-onboard-nonprod-grant/alert.bicep: activity log alerts on administrative operations.
// Differences: one generic module instead of one module per resource type - every rule is data in the MONITOR_ALERTS
// GitHub Environment variable, so new rules need no code; webhook URLs (which embed a token) come from the optional
// MONITOR_ALERTS_WEBHOOKS GitHub secret, never from a variable; existing action groups can be notified as well.
// Alert processing rules (suppression windows) are not part of Joel's reference and are not created here.

@description('Environment token.')
@allowed(['dev', 'qa', 'uat', 'prod'])
param environmentName string

@description('Workload token (used for the workload tag).')
@minLength(3)
@maxLength(60)
param workload string

@description('Azure region of the log search alert rules (the region of the queried resources). Action groups, metric alerts and activity log alerts are global.')
param location string

@description('Purpose token, part of the names (2-11 lowercase letters/digits).')
@minLength(2)
@maxLength(11)
param purpose string

@description('Create the action group ag-pike-<purpose>-<env>. false: the rules notify only existingActionGroupIds. Optional: MONITOR_ALERTS_DEPLOY_ACTION_GROUP.')
param deployActionGroup bool = true

@description('Action group short name, shown in SMS and email (1-12 characters). Empty: pike<purpose><env>, cut to 12. Optional: MONITOR_ALERTS_ACTION_GROUP_SHORT_NAME.')
@maxLength(12)
param actionGroupShortName string = ''

@description('Email addresses the action group notifies (use a team distribution list). Optional: MONITOR_ALERTS_EMAIL_RECEIVERS.')
param emailReceivers string[] = []

@description('Webhook receivers {"<receiver name>":"https://..."}; the URL usually embeds a token, so this is a GitHub secret. Optional secret: MONITOR_ALERTS_WEBHOOKS.')
@secure()
param webhookReceivers object = {}

@description('Resource IDs of existing action groups every rule also notifies. Optional: MONITOR_ALERTS_EXISTING_ACTION_GROUP_IDS.')
param existingActionGroupIds string[] = []

@description('Metric alert rules (static thresholds). Optional: MONITOR_ALERTS_METRIC_ALERTS.')
param metricAlerts metricAlertType[] = []

@description('Log search alert rules (scheduled query rules on Log Analytics or Application Insights). Optional: MONITOR_ALERTS_LOG_ALERTS.')
param logAlerts logAlertType[] = []

@description('Activity log alert rules (administrative operations, service health, resource health). Optional: MONITOR_ALERTS_ACTIVITY_LOG_ALERTS.')
param activityLogAlerts activityLogAlertType[] = []

@description('Tags. Must contain owner, cost-center and data-class; env and workload are added here.')
param tags object

// ---------------------------------------------------------------------------------------------------------------
// Types (shapes of the MONITOR_ALERTS lists; ARM checks them before anything is created)
// ---------------------------------------------------------------------------------------------------------------

type dimensionType = {
  @description('Dimension name, for example EntityName.')
  name: string
  operator: 'Include' | 'Exclude'
  @description('Values; ["*"] = every value.')
  values: string[]
}

type metricAlertType = {
  @description('Short name, part of the rule name alert-pike-<purpose>-<name>-<env>.')
  @minLength(1)
  @maxLength(60)
  name: string
  description: string?
  @description('0 critical, 1 error, 2 warning, 3 informational, 4 verbose. Default 2.')
  severity: (0 | 1 | 2 | 3 | 4)?
  @description('Default true.')
  enabled: bool?
  @description('Resource IDs the rule watches. Several resources (or a resource group / subscription) need targetResourceType and targetResourceRegion.')
  scopes: string[]
  @description('Metric namespace, for example Microsoft.ContainerService/managedClusters. Default: the namespace of the resource type.')
  metricNamespace: string?
  @description('Metric name, for example node_cpu_usage_percentage.')
  metricName: string
  operator: 'Equals' | 'GreaterThan' | 'GreaterThanOrEqual' | 'LessThan' | 'LessThanOrEqual'
  threshold: int
  timeAggregation: 'Average' | 'Count' | 'Maximum' | 'Minimum' | 'Total'
  @description('ISO 8601 window, for example PT15M. Default PT15M.')
  windowSize: string?
  @description('ISO 8601 frequency, for example PT5M. Default PT5M.')
  evaluationFrequency: string?
  dimensions: dimensionType[]?
  @description('Resolve the alert automatically when the condition clears. Default true.')
  autoMitigate: bool?
  @description('Resource type of the scopes, required for several resources, a resource group or a subscription.')
  targetResourceType: string?
  @description('Region of the scopes, required with targetResourceType.')
  targetResourceRegion: string?
}

type logAlertType = {
  @description('Short name, part of the rule name alert-pike-<purpose>-<name>-<env>.')
  @minLength(1)
  @maxLength(60)
  name: string
  description: string?
  @description('0 critical, 1 error, 2 warning, 3 informational, 4 verbose. Default 2.')
  severity: (0 | 1 | 2 | 3 | 4)?
  @description('Default true.')
  enabled: bool?
  @description('Resource IDs the query runs against: a Log Analytics workspace, an Application Insights component or a resource.')
  scopes: string[]
  @description('KQL query.')
  query: string
  @description('Default Count (number of rows).')
  timeAggregation: ('Average' | 'Count' | 'Maximum' | 'Minimum' | 'Total')?
  @description('Column to aggregate, required for Average, Maximum, Minimum and Total.')
  metricMeasureColumn: string?
  operator: 'Equals' | 'GreaterThan' | 'GreaterThanOrEqual' | 'LessThan' | 'LessThanOrEqual'
  threshold: int
  dimensions: dimensionType[]?
  @description('ISO 8601 window, for example PT15M. Default PT15M.')
  windowSize: string?
  @description('ISO 8601 frequency, for example PT5M. Default PT5M.')
  evaluationFrequency: string?
  @description('Evaluation periods looked at. Default 1.')
  numberOfEvaluationPeriods: int?
  @description('Failing periods that fire the alert. Default 1.')
  minFailingPeriodsToAlert: int?
  @description('Resolve the alert automatically when the condition clears. Default true.')
  autoMitigate: bool?
  @description('ISO 8601 time to mute notifications after a fire (only with autoMitigate false), for example PT1H.')
  muteActionsDuration: string?
}

type activityLogConditionType = {
  @description('Activity log field, for example category, operationName, resourceType, status, caller.')
  field: string
  equals: string?
  containsAny: string[]?
}

type activityLogAlertType = {
  @description('Short name, part of the rule name alert-pike-<purpose>-<name>-<env>.')
  @minLength(1)
  @maxLength(60)
  name: string
  description: string?
  @description('Default true.')
  enabled: bool?
  @description('Subscription, resource group or resource IDs. Default: this resource group.')
  scopes: string[]?
  @description('All conditions must match, for example [{"field":"category","equals":"Administrative"},{"field":"operationName","equals":"Microsoft.Resources/subscriptions/resourceGroups/delete"}].')
  conditions: activityLogConditionType[]
}

var resourceTags = union(tags, { env: environmentName, workload: workload })
var actionGroupName = 'ag-pike-${purpose}-${environmentName}'
var shortName = empty(actionGroupShortName) ? take('pike${purpose}${environmentName}', 12) : actionGroupShortName
// Rule names: alert-pike-<purpose>-<name>-<env>.
var rulePrefix = 'alert-pike-${purpose}-'
var ruleSuffix = '-${environmentName}'

resource actionGroup 'Microsoft.Insights/actionGroups@2023-01-01' = if (deployActionGroup) {
  name: actionGroupName
  location: 'global'
  tags: resourceTags
  properties: {
    groupShortName: shortName
    enabled: true
    emailReceivers: [
      for (address, i) in emailReceivers: {
        name: 'email-${i}'
        emailAddress: address
        useCommonAlertSchema: true
      }
    ]
    webhookReceivers: [
      for hook in items(webhookReceivers): {
        name: hook.key
        serviceUri: hook.value
        useCommonAlertSchema: true
      }
    ]
  }
}

// Every rule notifies the new action group (when created) and the existing ones.
var actionGroupIds = concat(deployActionGroup ? [actionGroup.id] : [], existingActionGroupIds)

resource metricRules 'Microsoft.Insights/metricAlerts@2026-01-01' = [
  for a in metricAlerts: {
    name: '${rulePrefix}${a.name}${ruleSuffix}'
    location: 'global'
    tags: resourceTags
    properties: {
      description: a.?description ?? ''
      severity: a.?severity ?? 2
      enabled: a.?enabled ?? true
      scopes: a.scopes
      evaluationFrequency: a.?evaluationFrequency ?? 'PT5M'
      windowSize: a.?windowSize ?? 'PT15M'
      autoMitigate: a.?autoMitigate ?? true
      targetResourceType: a.?targetResourceType
      targetResourceRegion: a.?targetResourceRegion
      // One resource: SingleResourceMultipleMetricCriteria. Several resources, a resource group or a subscription:
      // MultipleResourceMultipleMetricCriteria with targetResourceType and targetResourceRegion.
      criteria: length(a.scopes) == 1 && empty(a.?targetResourceType ?? '')
        ? {
            'odata.type': 'Microsoft.Azure.Monitor.SingleResourceMultipleMetricCriteria'
            allOf: [
              {
                criterionType: 'StaticThresholdCriterion'
                name: 'criterion1'
                metricNamespace: a.?metricNamespace
                metricName: a.metricName
                operator: a.operator
                threshold: a.threshold
                timeAggregation: a.timeAggregation
                dimensions: a.?dimensions ?? []
              }
            ]
          }
        : {
            'odata.type': 'Microsoft.Azure.Monitor.MultipleResourceMultipleMetricCriteria'
            allOf: [
              {
                criterionType: 'StaticThresholdCriterion'
                name: 'criterion1'
                // Several resources: the namespace defaults to their resource type.
                metricNamespace: a.?metricNamespace ?? a.?targetResourceType
                metricName: a.metricName
                operator: a.operator
                threshold: a.threshold
                timeAggregation: a.timeAggregation
                dimensions: a.?dimensions ?? []
              }
            ]
          }
      actions: [
        for id in actionGroupIds: {
          actionGroupId: id
        }
      ]
    }
  }
]

resource logRules 'Microsoft.Insights/scheduledQueryRules@2026-03-01' = [
  for a in logAlerts: {
    name: '${rulePrefix}${a.name}${ruleSuffix}'
    location: location
    tags: resourceTags
    kind: 'LogAlert'
    properties: {
      displayName: '${rulePrefix}${a.name}${ruleSuffix}'
      description: a.?description ?? ''
      severity: a.?severity ?? 2
      enabled: a.?enabled ?? true
      scopes: a.scopes
      evaluationFrequency: a.?evaluationFrequency ?? 'PT5M'
      windowSize: a.?windowSize ?? 'PT15M'
      autoMitigate: a.?autoMitigate ?? true
      muteActionsDuration: a.?muteActionsDuration
      criteria: {
        allOf: [
          {
            query: a.query
            timeAggregation: a.?timeAggregation ?? 'Count'
            metricMeasureColumn: a.?metricMeasureColumn
            operator: a.operator
            threshold: a.threshold
            dimensions: a.?dimensions ?? []
            failingPeriods: {
              numberOfEvaluationPeriods: a.?numberOfEvaluationPeriods ?? 1
              minFailingPeriodsToAlert: a.?minFailingPeriodsToAlert ?? 1
            }
          }
        ]
      }
      actions: {
        actionGroups: actionGroupIds
      }
    }
  }
]

resource activityRules 'Microsoft.Insights/activityLogAlerts@2026-01-01' = [
  for a in activityLogAlerts: {
    name: '${rulePrefix}${a.name}${ruleSuffix}'
    location: 'global'
    tags: resourceTags
    properties: {
      description: a.?description ?? ''
      enabled: a.?enabled ?? true
      scopes: a.?scopes ?? [resourceGroup().id]
      condition: {
        allOf: a.conditions
      }
      actions: {
        actionGroups: [
          for id in actionGroupIds: {
            actionGroupId: id
          }
        ]
      }
    }
  }
]

output deployedResourceId string = deployActionGroup ? actionGroup.id : ''
output deployedResourceName string = deployActionGroup ? actionGroup.name : ''
@description('Action groups every rule notifies.')
output actionGroupIds string[] = actionGroupIds
@description('Names of the alert rules created (metric, log search, activity log).')
output alertRuleNames string[] = concat(
  map(metricAlerts, a => '${rulePrefix}${a.name}${ruleSuffix}'),
  map(logAlerts, a => '${rulePrefix}${a.name}${ruleSuffix}'),
  map(activityLogAlerts, a => '${rulePrefix}${a.name}${ruleSuffix}')
)
