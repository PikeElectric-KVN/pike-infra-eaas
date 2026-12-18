// Pike naming:
//   Logic App (Consumption workflow):   logic-pike-<purpose>-<env>     e.g. logic-pike-app-dev
//   Diagnostic setting:                 diag-<workflow name>           (only with diagnosticWorkspaceId)
//
// Microsoft rules (Microsoft.Logic/workflows): unique in the resource group, 1-43 characters, letters, digits,
// hyphens, underscores, periods and parentheses.
//
// Supported offering: Logic Apps CONSUMPTION only (multi-tenant, one workflow per resource, pay per action).
// Logic Apps STANDARD (Microsoft.Web/sites kind functionapp,workflowapp on a Workflow Standard plan with its own
// storage account, VNet integration and private endpoints) is a different architecture and is not provisioned here.
//
// Based on Srinadh's eaas modules/logic-app.bicep:
//   - Consumption workflow written once, so a definition designed in the portal is never overwritten: the workflow
//     deploys this module only while the workflow does not exist (catalogue entry alwaysSkipIfExists);
//   - an empty definition by default (the application team designs it);
//   - trigger callers limited by IP; an empty list means only other Logic Apps can call the triggers, and the inputs
//     and outputs in run history are hidden from everyone (0.0.0.0-0.0.0.0);
//   - a managed identity instead of keys for outbound calls; all logs and metrics to Log Analytics.
// Differences: Pike naming and tags; the identity type (system- or user-assigned), state, callers, an optional
// definition / definition parameters / integration account come from the LOGIC_APP GitHub Environment variable.
// Consumption has no private endpoint or VNet integration (Srinadh's documented exception): access control and
// Entra ID authorization on request triggers limit who can call it.

@description('Environment token.')
@allowed(['dev', 'qa', 'uat', 'prod'])
param environmentName string

@description('Workload token (used for the workload tag).')
@minLength(3)
@maxLength(60)
param workload string

@description('Azure region of the workflow.')
param location string

@description('Purpose token, part of the name (2-11 lowercase letters/digits).')
@minLength(2)
@maxLength(11)
param purpose string

@description('Workflow state at creation.')
@allowed([
  'Enabled'
  'Disabled'
])
param state string

@description('Managed identity of the workflow. Consumption supports one: system-assigned or a single user-assigned identity. Optional: LOGIC_APP_IDENTITY_TYPE.')
@allowed([
  'None'
  'SystemAssigned'
  'UserAssigned'
])
param identityType string = 'SystemAssigned'

@description('Resource ID of the user-assigned identity, with identityType UserAssigned. Optional: LOGIC_APP_USER_ASSIGNED_IDENTITY_ID.')
param userAssignedIdentityId string = ''

@description('Public IPs or CIDR ranges allowed to call the triggers and read run history (a bare IP becomes /32). Empty: only other Logic Apps can call; run history contents are hidden. Optional: LOGIC_APP_ALLOWED_CALLER_IP_RANGES.')
param allowedCallerIpRanges string[] = []

@description('Workflow definition (workflowdefinition.json schema). Empty: an empty workflow for the team to design. Optional: LOGIC_APP_DEFINITION.')
param definition object = {}

@description('Values for the definition parameters, {"<name>":{"value":...}}. Never put secrets here. Optional: LOGIC_APP_DEFINITION_PARAMETERS.')
param definitionParameters object = {}

@description('Resource ID of an integration account (B2B, maps, schemas). Empty: none. Optional: LOGIC_APP_INTEGRATION_ACCOUNT_ID.')
param integrationAccountId string = ''

@description('Resource ID of a Log Analytics workspace for logs and metrics. Empty: no diagnostic setting. Optional: LOG_ANALYTICS_WORKSPACE_ID.')
param diagnosticWorkspaceId string = ''

@description('Tags. Must contain owner, cost-center and data-class; env and workload are added here.')
param tags object

var resourceTags = union(tags, { env: environmentName, workload: workload })
var workflowName = 'logic-pike-${purpose}-${environmentName}'

// Logic Apps takes x.x.x.x/x or x.x.x.x-x.x.x.x, so a bare address becomes /32.
var callers = [for range in allowedCallerIpRanges: { addressRange: contains(range, '/') ? range : '${range}/32' }]

var emptyDefinition = {
  '$schema': 'https://schema.management.azure.com/providers/Microsoft.Logic/schemas/2016-06-01/workflowdefinition.json#'
  contentVersion: '1.0.0.0'
  parameters: {}
  triggers: {}
  actions: {}
  outputs: {}
}

var identity = identityType == 'None'
  ? null
  : identityType == 'SystemAssigned'
      ? { type: 'SystemAssigned' }
      : { type: 'UserAssigned', userAssignedIdentities: { '${userAssignedIdentityId}': {} } }

resource workflow 'Microsoft.Logic/workflows@2019-05-01' = {
  name: workflowName
  location: location
  tags: resourceTags
  identity: identity
  properties: {
    state: state
    definition: empty(definition) ? emptyDefinition : definition
    parameters: definitionParameters
    integrationAccount: empty(integrationAccountId) ? null : { id: integrationAccountId }
    accessControl: {
      // An empty list means that only other Logic Apps can call the triggers.
      triggers: {
        allowedCallerIpAddresses: callers
      }
      // 0.0.0.0-0.0.0.0 hides the inputs and outputs in run history from everyone.
      contents: {
        allowedCallerIpAddresses: empty(callers) ? [{ addressRange: '0.0.0.0-0.0.0.0' }] : callers
      }
    }
  }
}

resource diagnostics 'Microsoft.Insights/diagnosticSettings@2021-05-01-preview' = if (!empty(diagnosticWorkspaceId)) {
  name: 'diag-${workflowName}'
  scope: workflow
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

output deployedResourceId string = workflow.id
output deployedResourceName string = workflow.name
@description('Object ID of the system-assigned identity (empty otherwise). Grant it roles on the resources the workflow calls, for example through SERVICE_BUS.grants or EVENT_GRID.grants.')
output principalId string = identityType == 'SystemAssigned' ? (workflow.?identity.?principalId ?? '') : ''
@description('Workflow access endpoint (base URL of the trigger callback URLs; the SAS signature is not included).')
output accessEndpoint string = workflow.properties.accessEndpoint
