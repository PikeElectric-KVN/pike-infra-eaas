// Pike naming: kvpike<purpose><env><suffix>      e.g. kvpikeappdev + 6-char suffix
//
// Microsoft rule (Microsoft.KeyVault/vaults): globally unique, 3-24 characters, alphanumerics and
// hyphens, must start with a letter, end with a letter or digit, no consecutive hyphens.
// Pike rule on top: all lowercase, no spaces, no hyphens.
//
// Globally defined GUID: resourceGuid = guid(resource group ID, resource type[, name seed]), declared here in the
// module (not in the workflow). The resource group ID already contains the subscription ID, so the GUID
// is unique across Azure. <suffix> = uniqueString(resourceGuid), so the name is derived from that GUID.
// It is deterministic, so a re-run in the same resource group gets the same name (idempotent), while another subscription / resource group gets a
// different one. A soft-deleted vault keeps its name until the retention period ends, so the name seed (resource group
// tag pikeNameSeed, new each time the workflow creates the group) gives a re-created resource group a new name.
//
// Length budget (max 24): kvpike(6) + purpose(2-11) + env(2-4) = 10-21, suffix fills the rest up to 6.
// The suffix is never shorter than 3 characters, so the name is always 13-24 characters.
//
// Secrets: the optional GitHub secret KEY_VAULT_SECRETS ({"<secret name>":"<value>",...}) is passed as the secure
// parameter secretValues and written as Key Vault secrets right after the vault, before any Container App reads them.
// Written through Azure Resource Manager (Microsoft.KeyVault/vaults/secrets), so the deployment identity needs no
// Key Vault data-plane role and the vault firewall does not apply. Values never appear in logs or deployment outputs.
// A secret left out of KEY_VAULT_SECRETS later is not deleted (incremental deployment).

@description('Environment token.')
@allowed(['dev', 'qa', 'uat', 'prod'])
param environmentName string

@description('Workload token (used for the workload tag).')
@minLength(3)
@maxLength(60)
param workload string

@description('Deployment purpose token (input.json target.purpose), lowercase letters/digits.')
@minLength(2)
@maxLength(11)
param purpose string

@description('Azure region.')
param location string

@description('Microsoft Entra tenant ID. Defaults to the tenant of the deployment.')
param tenantId string = tenant().tenantId

@description('Key Vault SKU name.')
@allowed([
  'standard'
  'premium'
])
param skuName string

@description('Key Vault SKU family.')
@allowed([
  'A'
])
param skuFamily string

@description('Use Azure RBAC for data-plane authorization.')
param enableRbacAuthorization bool

@description('Enable purge protection.')
param enablePurgeProtection bool

@description('Soft-delete retention in days.')
@minValue(7)
@maxValue(90)
param softDeleteRetentionInDays int

@description('Public network access setting.')
@allowed([
  'Enabled'
  'Disabled'
])
param publicNetworkAccess string

@description('Tags. Must contain owner, cost-center and data-class; env and workload are added here.')
param tags object

@secure()
@description('Secrets to write into the vault: {"<name>":"<value>"}. Names: 1-127 letters, digits and hyphens. Optional: GitHub secret KEY_VAULT_SECRETS. Empty: no secrets written.')
param secretValues object = {}

// Lowercase only, with no spaces, hyphens, underscores or periods, even if a caller passes such a token.
var keyVaultNameBase = toLower(replace(replace(replace(replace('kvpike${purpose}${environmentName}', ' ', ''), '-', ''), '_', ''), '.', ''))
// Name seed: a random GUID stored by the workflow in the resource group tag pikeNameSeed when it creates the group.
// It is part of the suffix, so a deleted and re-created resource group gets new names instead of colliding with
// soft-deleted ones. Empty (older resource groups without the tag) = the original formula, so existing names stay.
var nameSeed = string((resourceGroup().?tags ?? {}).?pikeNameSeed ?? '')
var resourceGuid = empty(nameSeed) ? guid(resourceGroup().id, 'Microsoft.KeyVault/vaults') : guid(resourceGroup().id, 'Microsoft.KeyVault/vaults', nameSeed)
var keyVaultNameSuffix = take(uniqueString(resourceGuid), min(6, 24 - length(keyVaultNameBase)))
var keyVaultName = '${keyVaultNameBase}${keyVaultNameSuffix}'

resource keyVault 'Microsoft.KeyVault/vaults@2023-07-01' = {
  name: keyVaultName
  location: location
  tags: union(tags, { env: environmentName, workload: workload })
  properties: {
    tenantId: tenantId
    enableRbacAuthorization: enableRbacAuthorization
    enablePurgeProtection: enablePurgeProtection
    softDeleteRetentionInDays: softDeleteRetentionInDays
    publicNetworkAccess: publicNetworkAccess
    sku: {
      name: skuName
      family: skuFamily
    }
  }
}

// One version per run: an unchanged value is written again as a new version (Key Vault keeps the history).
resource vaultSecrets 'Microsoft.KeyVault/vaults/secrets@2023-07-01' = [
  for s in items(secretValues): {
    parent: keyVault
    name: s.key
    properties: {
      value: s.value
    }
  }
]

output deployedResourceId string = keyVault.id
output deployedResourceName string = keyVault.name
output resourceGuid string = resourceGuid
