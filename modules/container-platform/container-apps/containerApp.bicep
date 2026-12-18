// Pike naming:
//   Container App:            ca-<workload>-<appRole>-<env>     e.g. ca-platform-svc-backend-dev
//   Pull / runtime identity:  id-<workload>-<appRole>-<env>     (only when the module creates one)
//
// Microsoft rules (Microsoft.App/containerApps): resource group scope, 2-32 characters, lowercase letters,
// digits and hyphens, start with a letter, end with a letter or digit, no "--". The plan job in deploy.yml
// checks the real name before anything is deployed.
//
// ONE generic module for every Container App purpose. It has no purpose-specific values: backend, frontend,
// runtime worker, PostgreSQL or any future purpose differ only in their configuration object (`app`), which
// comes from the GitHub Environment variable CONTAINER_APP_<ROLE>_CONFIG. appRole only builds the name.
//
// The `app` object follows the Microsoft.App/containerApps schema, so every Container Apps feature is
// available without changing this file:
//   containers (required), initContainers, volumes            -> template (sidecars = extra containers)
//   ingress (absent, {} or {"enabled":false} = no ingress)    -> configuration.ingress
//   scale, activeRevisionsMode, maxInactiveRevisions, dapr, workloadProfileName, revisionSuffix,
//   terminationGracePeriodSeconds, identitySettings, registries, secrets (Key Vault references)
// plus three Pike conveniences:
//   identity  {"type":"None|SystemAssigned|UserAssigned|SystemAssigned,UserAssigned",
//              "userAssignedIdentityIds":[...], "createUserAssignedIdentity":true|false}
//   registry  {"useDeployedRegistry":true, "pullRoleDefinitionId":"<GUID, default AcrPull>"}
//             -> pulls from crpike<purpose><env><suffix> (containerRegistry.bicep, same resource group)
//                with the module-created identity, which gets the pull role BEFORE the app is created.
//                "{registry}" in an image is replaced by that registry's login server.
//   keyVault  {"useDeployedKeyVault":true}
//             -> grants the module-created identity "Key Vault Secrets User" on kvpike<purpose><env><suffix>
//                (modules/security/keyvault.bicep, same resource group, RBAC authorization) before the app
//                is created, so Key Vault secret references resolve on the first revision.
//                "{keyVault}" in a secret's keyVaultUrl is replaced by that vault's URI.
// In registries[].identity and secrets[].identity, "created" means the module-created identity and "system"
// the system-assigned identity.
//
// Secrets: never in input.json or in CONTAINER_APP_<ROLE>_CONFIG. Use Key Vault references
// ({"name","keyVaultUrl","identity"}) or, when a value has to come from GitHub, the optional GitHub
// Environment secret CONTAINER_APP_<ROLE>_SECRETS ({"secret-name":"value",...}), passed as a secure object.

@description('Environment token.')
@allowed(['dev', 'qa', 'uat', 'prod'])
param environmentName string

@description('Workload token (used in the name and the workload tag).')
@minLength(3)
@maxLength(60)
param workload string

@description('Deployment purpose token (input.json target.purpose). Used to find the registry and Key Vault deployed in this resource group.')
@minLength(2)
@maxLength(11)
param purpose string

@description('Azure region. Must match the Container Apps environment region.')
param location string

@description('Role token of this app, set by the workflow from the resourceTargets key, for example backend, frontend, runtime or psql. Used only in the name.')
@minLength(2)
@maxLength(12)
param appRole string

@description('App configuration (Microsoft.App/containerApps schema plus identity, registry and keyVault conveniences). From CONTAINER_APP_<ROLE>_CONFIG. Must not contain secret values.')
param app object

@secure()
@description('Secret values that must come from GitHub, as {"secret-name":"value"}. From the optional CONTAINER_APP_<ROLE>_SECRETS GitHub secret. Prefer Key Vault references in app.secrets.')
param secretValues object = {}

@description('Resource ID of the Log Analytics workspace for app metrics. Empty: no diagnostic setting. App logs flow through the environment.')
param diagnosticWorkspaceId string = ''

@description('Tags. Must contain owner, cost-center and data-class; env and workload are added here.')
param tags object

// Built-in role definition IDs (Azure built-in roles, identical in every tenant).
var acrPullRoleId = '7f951dda-4ed3-4680-a7ca-43fe172d538d'
var keyVaultSecretsUserRoleId = '4633458b-17de-408a-b874-0445c86b69e6'

var resourceTags = union(tags, { env: environmentName, workload: workload })
var containerAppName = 'ca-${workload}-${appRole}-${environmentName}'
var identityName = 'id-${workload}-${appRole}-${environmentName}'
var environmentResourceName = 'cae-pike-${environmentName}'

// Same formulas as containerRegistry.bicep and modules/security/keyvault.bicep (deterministic per resource group).
var registryNameBase = toLower('crpike${purpose}${environmentName}')
var registryName = '${registryNameBase}${take(uniqueString(guid(resourceGroup().id, 'Microsoft.ContainerRegistry/registries')), 6)}'
var keyVaultNameBase = toLower(replace(replace(replace(replace('kvpike${purpose}${environmentName}', ' ', ''), '-', ''), '_', ''), '.', ''))
// Name seed: a random GUID stored by the workflow in the resource group tag pikeNameSeed when it creates the group.
// It is part of the suffix, so a deleted and re-created resource group gets new names instead of colliding with
// soft-deleted ones. Empty (older resource groups without the tag) = the original formula, so existing names stay.
var nameSeed = string((resourceGroup().?tags ?? {}).?pikeNameSeed ?? '')
var keyVaultGuid = empty(nameSeed) ? guid(resourceGroup().id, 'Microsoft.KeyVault/vaults') : guid(resourceGroup().id, 'Microsoft.KeyVault/vaults', nameSeed)
var keyVaultName = '${keyVaultNameBase}${take(uniqueString(keyVaultGuid), min(6, 24 - length(keyVaultNameBase)))}'

var identityInput = app.?identity ?? {}
var registryInput = app.?registry ?? {}
var keyVaultInput = app.?keyVault ?? {}
var useDeployedRegistry = registryInput.?useDeployedRegistry ?? false
var useDeployedKeyVault = keyVaultInput.?useDeployedKeyVault ?? false
var pullRoleId = registryInput.?pullRoleDefinitionId ?? acrPullRoleId

// A system-assigned identity exists only after the app is created, too late for the first image pull, so a
// deployed registry or Key Vault defaults to a module-created user-assigned identity that is authorized first.
var createIdentity = identityInput.?createUserAssignedIdentity ?? (useDeployedRegistry || useDeployedKeyVault)
var requestedIdentityType = identityInput.?type ?? 'None'
var effectiveIdentityType = !createIdentity
  ? requestedIdentityType
  : (contains(requestedIdentityType, 'SystemAssigned') ? 'SystemAssigned,UserAssigned' : 'UserAssigned')
var externalIdentityIds = identityInput.?userAssignedIdentityIds ?? []

resource environment 'Microsoft.App/managedEnvironments@2026-07-01' existing = {
  name: environmentResourceName
}

resource createdIdentity 'Microsoft.ManagedIdentity/userAssignedIdentities@2024-11-30' = if (createIdentity) {
  name: identityName
  location: location
  tags: resourceTags
}

resource deployedRegistry 'Microsoft.ContainerRegistry/registries@2025-11-01' existing = if (useDeployedRegistry) {
  name: registryName
}

resource deployedKeyVault 'Microsoft.KeyVault/vaults@2024-11-01' existing = if (useDeployedKeyVault) {
  name: keyVaultName
}

resource registryPullAssignment 'Microsoft.Authorization/roleAssignments@2022-04-01' = if (useDeployedRegistry && createIdentity) {
  name: guid(registryName, identityName, pullRoleId)
  scope: deployedRegistry
  properties: {
    roleDefinitionId: subscriptionResourceId('Microsoft.Authorization/roleDefinitions', pullRoleId)
    principalId: createdIdentity!.properties.principalId
    principalType: 'ServicePrincipal'
    description: 'Image pull for ${containerAppName}'
  }
}

resource keyVaultSecretsAssignment 'Microsoft.Authorization/roleAssignments@2022-04-01' = if (useDeployedKeyVault && createIdentity) {
  name: guid(keyVaultName, identityName, keyVaultSecretsUserRoleId)
  scope: deployedKeyVault
  properties: {
    roleDefinitionId: subscriptionResourceId('Microsoft.Authorization/roleDefinitions', keyVaultSecretsUserRoleId)
    principalId: createdIdentity!.properties.principalId
    principalType: 'ServicePrincipal'
    description: 'Key Vault secret references for ${containerAppName}'
  }
}

var createdIdentityId = createIdentity ? createdIdentity.id : ''
var userAssignedIdentityIds = concat(externalIdentityIds, createIdentity ? [createdIdentityId] : [])
var registryLoginServer = useDeployedRegistry ? deployedRegistry!.properties.loginServer : ''
var keyVaultUri = useDeployedKeyVault ? 'https://${keyVaultName}${az.environment().suffixes.keyvaultDns}' : ''

// "{registry}" in an image -> login server of the deployed registry.
var containers = map(app.containers, c => union(c, { image: replace(c.image, '{registry}', registryLoginServer) }))
var initContainers = map(app.?initContainers ?? [], c => union(c, { image: replace(c.image, '{registry}', registryLoginServer) }))

// "created" -> module-created identity. Anything else ("system" or a resource ID) is passed unchanged.
var externalRegistries = map(app.?registries ?? [], r => r.?identity == 'created' ? union(r, { identity: createdIdentityId }) : r)
var registries = concat(useDeployedRegistry ? [{ server: registryLoginServer, identity: createIdentity ? createdIdentityId : 'system' }] : [], externalRegistries)

// "{keyVault}" in a keyVaultUrl -> https://<deployed vault name>.vault.azure.net (cloud-specific DNS suffix).
var keyVaultSecretReferences = map(app.?secrets ?? [], s => {
  name: s.name
  keyVaultUrl: replace(s.keyVaultUrl, '{keyVault}', keyVaultUri)
  identity: (s.?identity ?? 'system') == 'created' ? createdIdentityId : (s.?identity ?? 'system')
})

// Absent, {} or {"enabled":false} disables ingress; otherwise the object is passed through without "enabled".
var ingressInput = app.?ingress ?? {}
var ingressEnabled = !empty(ingressInput) && (ingressInput.?enabled ?? true)
var ingress = toObject(filter(items(ingressInput), i => i.key != 'enabled'), i => i.key, i => i.value)

var daprInput = app.?dapr ?? {}

resource containerApp 'Microsoft.App/containerApps@2026-07-01' = {
  name: containerAppName
  location: location
  tags: resourceTags
  identity: {
    type: effectiveIdentityType
    userAssignedIdentities: contains(effectiveIdentityType, 'UserAssigned') ? toObject(userAssignedIdentityIds, id => id, id => {}) : null
  }
  properties: {
    environmentId: environment.id
    workloadProfileName: app.?workloadProfileName
    configuration: {
      activeRevisionsMode: app.?activeRevisionsMode ?? 'Single'
      maxInactiveRevisions: app.?maxInactiveRevisions
      ingress: ingressEnabled ? ingress : null
      dapr: empty(daprInput) ? null : daprInput
      registries: empty(registries) ? null : registries
      secrets: concat(keyVaultSecretReferences, map(items(secretValues), s => { name: s.key, value: s.value }))
      identitySettings: app.?identitySettings
    }
    template: {
      containers: containers
      initContainers: empty(initContainers) ? null : initContainers
      volumes: app.?volumes
      scale: app.?scale
      revisionSuffix: app.?revisionSuffix
      terminationGracePeriodSeconds: app.?terminationGracePeriodSeconds
    }
  }
  // The identity must be able to pull the image and read Key Vault secrets before the first revision starts.
  dependsOn: [
    registryPullAssignment
    keyVaultSecretsAssignment
  ]
}

// Container Apps expose metrics only; console and system logs go through the environment's diagnostic setting.
#disable-next-line use-recent-api-versions
resource diagnostics 'Microsoft.Insights/diagnosticSettings@2021-05-01-preview' = if (!empty(diagnosticWorkspaceId)) {
  name: 'diag-${containerAppName}'
  scope: containerApp
  properties: {
    workspaceId: diagnosticWorkspaceId
    metrics: [
      {
        category: 'AllMetrics'
        enabled: true
      }
    ]
  }
}

output deployedResourceId string = containerApp.id
output deployedResourceName string = containerApp.name
output fqdn string = containerApp.properties.configuration.?ingress.?fqdn ?? ''
output latestRevisionName string = containerApp.properties.latestRevisionName
// identity is absent from the resource when its type is None, so it must be safe-dereferenced too.
output principalId string = containerApp.?identity.?principalId ?? ''
output userAssignedIdentityId string = createdIdentityId
output userAssignedIdentityPrincipalId string = createIdentity ? createdIdentity!.properties.principalId : ''
output userAssignedIdentityClientId string = createIdentity ? createdIdentity!.properties.clientId : ''
output registryLoginServer string = registryLoginServer
