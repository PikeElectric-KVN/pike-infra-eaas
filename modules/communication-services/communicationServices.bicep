// Pike naming:
//   Communication Services:          acs-pike-<purpose>-<env>-<suffix>    e.g. acs-pike-app-dev + 6-char suffix
//   Email Communication Service:     ecs-pike-<purpose>-<env>-<suffix>    (only with deployEmailService)
//   Azure-managed email domain:      AzureManagedDomain                   (name fixed by Azure; <guid>.azurecomm.net)
//   Custom email domain:             <customDomainName>                   (only with customDomainName)
//   Diagnostic setting:              diag-<acs name>                      (only with diagnosticWorkspaceId)
//
// Microsoft rules: Communication Services is global (<name>.<geo>.communication.azure.com), 1-63 characters, letters,
// digits and hyphens, no leading/trailing hyphen, no underscores. Email service: 1-63 letters, digits and hyphens.
// Suffix = uniqueString(guid(resource group ID, resource type)): deterministic, so a re-run keeps the same names.
//
// Based on Joel's Pike-Platform modules/communication-services/main.bicep (AVM communication-service 0.6.0 and
// email-service 0.4.5):
//   - a Communication Services resource, global location, data held in one data location;
//   - local (access key) auth off: senders use Entra ID with their managed identity;
//   - Communication and Email Service Owner granted only to the sender principals passed in, on this resource only;
//   - an Email Communication Service with the Azure-managed domain, engagement tracking off, linked to the resource;
//   - all logs and metrics to Log Analytics.
// Differences: Pike naming and tags; native resources instead of the public AVM registry modules (the workflow builds
// every template on a self-hosted runner without registry access); the data location is a variable instead of
// "United States" only; the email service is OPTIONAL and off by default (deployEmailService); an optional custom
// domain (CustomerManaged) that is linked only after its DNS records are verified (linkCustomDomain); optional managed
// identity. Every setting comes from the COMMUNICATION_SERVICES GitHub Environment variable.
// Networking: there is no private endpoint for sending; senders reach *.communication.azure.com over HTTPS.

@description('Environment token.')
@allowed(['dev', 'qa', 'uat', 'prod'])
param environmentName string

@description('Workload token (used for the workload tag).')
@minLength(3)
@maxLength(60)
param workload string

@description('Purpose token, part of the name (2-11 lowercase letters/digits).')
@minLength(2)
@maxLength(11)
param purpose string

@description('Where the data is held at rest, for example "United States", "Europe", "UK", "Australia". Not an Azure region. Fixed at creation. The email service uses the same value (domains link only within one geography).')
param dataLocation string

@description('Turn off access-key authentication, so callers must use Entra ID. Optional: COMMUNICATION_SERVICES_DISABLE_LOCAL_AUTH.')
param disableLocalAuth bool = true

@description('Managed identity of the resource (used by features that call other Azure resources). Optional: COMMUNICATION_SERVICES_IDENTITY_TYPE.')
@allowed([
  'None'
  'SystemAssigned'
  'UserAssigned'
  'SystemAssigned,UserAssigned'
])
param identityType string = 'None'

@description('Resource IDs of user-assigned identities, with a UserAssigned identity type. Optional: COMMUNICATION_SERVICES_USER_ASSIGNED_IDENTITY_IDS.')
param userAssignedIdentityIds string[] = []

@description('Public network access. Empty: not set (Azure default). Optional: COMMUNICATION_SERVICES_PUBLIC_NETWORK_ACCESS.')
@allowed([
  ''
  'Enabled'
  'Disabled'
  'SecuredByPerimeter'
])
param publicNetworkAccess string = ''

@description('Sender identities: Communication and Email Service Owner on this resource, [{"principalId":"<object id>"}]. Optional: COMMUNICATION_SERVICES_GRANTS.')
param grants grantType[] = []

@description('Create an Email Communication Service and link its domains. Optional: COMMUNICATION_SERVICES_DEPLOY_EMAIL_SERVICE.')
param deployEmailService bool = false

@description('With deployEmailService: add the Azure-managed domain (DoNotReply@<guid>.azurecomm.net) and link it. Optional: COMMUNICATION_SERVICES_AZURE_MANAGED_DOMAIN.')
param azureManagedDomain bool = true

@description('With deployEmailService: a custom (CustomerManaged) sender domain such as notify.example.com. Empty: none. Optional: COMMUNICATION_SERVICES_CUSTOM_DOMAIN_NAME.')
param customDomainName string = ''

@description('Link the custom domain to Communication Services. Set to true only after its DNS records are verified; Azure rejects an unverified domain. Optional: COMMUNICATION_SERVICES_LINK_CUSTOM_DOMAIN.')
param linkCustomDomain bool = false

@description('Open and click tracking on the email domains. Optional: COMMUNICATION_SERVICES_USER_ENGAGEMENT_TRACKING.')
@allowed([
  'Disabled'
  'Enabled'
])
param userEngagementTracking string = 'Disabled'

@description('Resource ID of a Log Analytics workspace for logs and metrics. Empty: no diagnostic setting. Optional: LOG_ANALYTICS_WORKSPACE_ID.')
param diagnosticWorkspaceId string = ''

@description('Tags. Must contain owner, cost-center and data-class; env and workload are added here.')
param tags object

@description('A principal that sends through this resource.')
type grantType = {
  @description('Object ID of the managed identity, group or user.')
  principalId: string

  @description('Principal type. Default ServicePrincipal (managed identity).')
  principalType: ('ServicePrincipal' | 'Group' | 'User')?
}

var resourceTags = union(tags, { env: environmentName, workload: workload })
var resourceGuid = guid(resourceGroup().id, 'Microsoft.Communication/communicationServices')
var suffix = take(uniqueString(resourceGuid), 6)
var communicationServiceName = 'acs-pike-${purpose}-${environmentName}-${suffix}'
var emailServiceName = 'ecs-pike-${purpose}-${environmentName}-${suffix}'
var withManagedDomain = deployEmailService && azureManagedDomain
var withCustomDomain = deployEmailService && !empty(customDomainName)

// Built-in "Communication and Email Service Owner": the role ID Joel's module uses (its comment records that it was
// verified in the tenant on 2026-11-16).
// The role also carries ListKeys, which disableLocalAuth makes useless.
var senderRoleId = '09976791-48a7-449e-bb21-39d1a415f350'

var userIdentities = toObject(userAssignedIdentityIds, id => id, id => {})
var identity = identityType == 'None'
  ? null
  : contains(identityType, 'UserAssigned')
      ? { type: identityType, userAssignedIdentities: userIdentities }
      : { type: identityType }

resource emailService 'Microsoft.Communication/emailServices@2026-03-18' = if (deployEmailService) {
  name: emailServiceName
  location: 'global'
  tags: resourceTags
  properties: {
    dataLocation: dataLocation
  }
}

// Azure requires exactly this name for the Azure-managed domain.
resource managedDomain 'Microsoft.Communication/emailServices/domains@2026-03-18' = if (withManagedDomain) {
  parent: emailService
  name: 'AzureManagedDomain'
  location: 'global'
  tags: resourceTags
  properties: {
    domainManagement: 'AzureManaged'
    userEngagementTracking: userEngagementTracking
  }
}

// Created unverified: add the DNS records Azure lists for it (portal, or az communication email domain show), start
// the verification, then set linkCustomDomain to true and re-run.
resource customDomain 'Microsoft.Communication/emailServices/domains@2026-03-18' = if (withCustomDomain) {
  parent: emailService
  name: withCustomDomain ? customDomainName : 'none'
  location: 'global'
  tags: resourceTags
  properties: {
    domainManagement: 'CustomerManaged'
    userEngagementTracking: userEngagementTracking
  }
}

var linkedDomains = concat(
  withManagedDomain ? [managedDomain.id] : [],
  withCustomDomain && linkCustomDomain ? [customDomain.id] : []
)

resource communicationService 'Microsoft.Communication/communicationServices@2026-03-18' = {
  name: communicationServiceName
  location: 'global'
  tags: resourceTags
  identity: identity
  properties: {
    dataLocation: dataLocation
    disableLocalAuth: disableLocalAuth
    linkedDomains: linkedDomains
    publicNetworkAccess: empty(publicNetworkAccess) ? null : publicNetworkAccess
  }
}

resource grant 'Microsoft.Authorization/roleAssignments@2022-04-01' = [
  for g in grants: {
    name: guid(communicationService.id, g.principalId, senderRoleId)
    scope: communicationService
    properties: {
      roleDefinitionId: subscriptionResourceId('Microsoft.Authorization/roleDefinitions', senderRoleId)
      principalId: g.principalId
      principalType: g.?principalType ?? 'ServicePrincipal'
    }
  }
]

resource diagnostics 'Microsoft.Insights/diagnosticSettings@2021-05-01-preview' = if (!empty(diagnosticWorkspaceId)) {
  name: 'diag-${communicationServiceName}'
  scope: communicationService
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

output deployedResourceId string = communicationService.id
output deployedResourceName string = communicationService.name
output resourceGuid string = resourceGuid
@description('Endpoint senders use, https://<name>.<geo>.communication.azure.com.')
output endpoint string = 'https://${communicationService.properties.hostName}'
@description('Object ID of the system-assigned identity (empty when there is none).')
output principalId string = contains(identityType, 'SystemAssigned') ? (communicationService.?identity.?principalId ?? '') : ''
@description('Email Communication Service name (empty when deployEmailService is false).')
output emailServiceName string = deployEmailService ? emailServiceName : ''
@description('Azure-managed sender domain, <guid>.azurecomm.net; send from DoNotReply@ it. Empty without the managed domain.')
output azureManagedSenderDomain string = withManagedDomain ? (managedDomain!.properties.?mailFromSenderDomain ?? '') : ''
@description('Email domains linked to Communication Services in this run.')
output linkedDomainIds string[] = linkedDomains
