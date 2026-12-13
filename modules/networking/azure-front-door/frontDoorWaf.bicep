// Front Door WAF policy (Microsoft.Network/FrontDoorWebApplicationFirewallPolicies), called by frontDoor.bicep when
// resourceTargets.azureFrontDoor.waf.deploy = "yes". frontDoor.bicep links it to the endpoint and custom domains with a security policy.
//
// The policy is built from one object (GitHub Environment variable FRONT_DOOR_WAF_POLICY):
//   mode, enabledState, requestBodyCheck, redirectUrl, customBlockResponseStatusCode, customBlockResponseBody
//   managedRuleSets   managed rule sets as Azure expects them; left out = secure default (Premium only, see below)
//   customRules       custom rules as Azure expects them; priorities 100 and above (1-99 are reserved below)
//   blockedIpRanges / allowedIpRanges, blockedCountries / allowedCountries, ipMatchVariable, rateLimit
//     convenience settings turned into custom rules with priorities 10-40
//
// SKU rules: the policy SKU must equal the profile SKU. Managed rule sets (Default Rule Set, Bot Manager) need
// Premium; Standard supports custom rules only. .github/scripts/validate-front-door.js rejects other combinations.

@description('WAF policy name: letters and digits only, starting with a letter (fdfppike<purpose><env>).')
@minLength(1)
@maxLength(128)
param name string

@description('Front Door SKU of the profile; the WAF policy SKU must match it.')
@allowed(['Standard_AzureFrontDoor', 'Premium_AzureFrontDoor'])
param skuName string

@description('WAF settings object (FRONT_DOOR_WAF_POLICY). See the module README for the schema.')
param policy object

@description('Tags.')
param tags object

var isPremium = skuName == 'Premium_AzureFrontDoor'
var ipVariable = policy.?ipMatchVariable ?? 'SocketAddr'

// Secure default: Premium gets the Microsoft Default Rule Set and the Bot Manager rule set; Standard cannot use
// managed rules. An explicit managedRuleSets value (even []) replaces the default.
var defaultManagedRuleSets = isPremium
  ? [
      {
        ruleSetType: 'Microsoft_DefaultRuleSet'
        ruleSetVersion: '2.1'
        ruleSetAction: 'Block'
      }
      {
        ruleSetType: 'Microsoft_BotManagerRuleSet'
        ruleSetVersion: '1.0'
      }
    ]
  : []
var managedRuleSets = policy.?managedRuleSets ?? defaultManagedRuleSets

var blockedIps = policy.?blockedIpRanges ?? []
var allowedIps = policy.?allowedIpRanges ?? []
var blockedCountries = policy.?blockedCountries ?? []
var allowedCountries = policy.?allowedCountries ?? []
var rateLimit = policy.?rateLimit ?? {}

// Convenience rules, evaluated before the custom rules (lower priority number first).
var blockIpRule = {
  name: 'BlockIpRanges'
  priority: 10
  enabledState: 'Enabled'
  ruleType: 'MatchRule'
  action: 'Block'
  matchConditions: [
    {
      matchVariable: ipVariable
      operator: 'IPMatch'
      negateCondition: false
      matchValue: blockedIps
    }
  ]
}
// Only the listed clients get through: everything that does NOT match is blocked.
var allowIpRule = {
  name: 'AllowIpRangesOnly'
  priority: 20
  enabledState: 'Enabled'
  ruleType: 'MatchRule'
  action: 'Block'
  matchConditions: [
    {
      matchVariable: ipVariable
      operator: 'IPMatch'
      negateCondition: true
      matchValue: allowedIps
    }
  ]
}
var blockGeoRule = {
  name: 'BlockCountries'
  priority: 30
  enabledState: 'Enabled'
  ruleType: 'MatchRule'
  action: 'Block'
  matchConditions: [
    {
      matchVariable: ipVariable
      operator: 'GeoMatch'
      negateCondition: false
      matchValue: blockedCountries
    }
  ]
}
var allowGeoRule = {
  name: 'AllowCountriesOnly'
  priority: 31
  enabledState: 'Enabled'
  ruleType: 'MatchRule'
  action: 'Block'
  matchConditions: [
    {
      matchVariable: ipVariable
      operator: 'GeoMatch'
      negateCondition: true
      matchValue: allowedCountries
    }
  ]
}
// Requests per client IP per window; the path prefix limits the rule to part of the site ('/' = everything).
var rateLimitRule = {
  name: 'RateLimit'
  priority: 40
  enabledState: 'Enabled'
  ruleType: 'RateLimitRule'
  action: 'Block'
  rateLimitThreshold: rateLimit.?threshold ?? 1000
  rateLimitDurationInMinutes: rateLimit.?durationInMinutes ?? 1
  groupBy: [
    {
      variableName: 'SocketAddr'
    }
  ]
  matchConditions: [
    {
      matchVariable: 'RequestUri'
      operator: 'BeginsWith'
      negateCondition: false
      matchValue: [rateLimit.?pathPrefix ?? '/']
      transforms: ['Lowercase']
    }
  ]
}

var generatedRules = concat(
  empty(blockedIps) ? [] : [blockIpRule],
  empty(allowedIps) ? [] : [allowIpRule],
  empty(blockedCountries) ? [] : [blockGeoRule],
  empty(allowedCountries) ? [] : [allowGeoRule],
  empty(rateLimit) ? [] : [rateLimitRule]
)

resource waf 'Microsoft.Network/FrontDoorWebApplicationFirewallPolicies@2026-04-01' = {
  name: name
  location: 'Global'
  tags: tags
  sku: {
    name: skuName
  }
  properties: {
    policySettings: {
      enabledState: policy.?enabledState ?? 'Enabled'
      // Detection logs matches only; Prevention blocks them.
      mode: policy.?mode ?? 'Prevention'
      requestBodyCheck: policy.?requestBodyCheck ?? 'Enabled'
      redirectUrl: policy.?redirectUrl
      customBlockResponseStatusCode: policy.?customBlockResponseStatusCode
      customBlockResponseBody: policy.?customBlockResponseBody
    }
    customRules: {
      rules: concat(generatedRules, policy.?customRules ?? [])
    }
    managedRules: {
      managedRuleSets: managedRuleSets
    }
  }
}

@description('Resource ID of the WAF policy.')
output wafPolicyId string = waf.id

@description('Name of the WAF policy.')
output wafPolicyName string = waf.name
