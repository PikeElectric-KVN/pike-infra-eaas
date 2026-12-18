// Azure Front Door Standard/Premium (Microsoft.Cdn) for one PIKE deployment. One generic module: every origin, route,
// domain and WAF setting is data (GitHub Environment variables FRONT_DOOR_*), so the same file serves every client and
// environment without code changes.
//
//   Profile          afd-pike-<env>                 (PIKE naming sheet; one profile per resource group and environment)
//   Endpoint         fde-pike-<purpose>-<env>       (deployed with resourceTargets.azureFrontDoor = "yes")
//   WAF policy       fdfppike<purpose><env>         (deployed with resourceTargets.azureFrontDoor = "yes", frontDoorWaf.bicep)
//   Security policy  sp-fdfppike<purpose><env>      links the WAF to the endpoint and the custom domains
//   Origin groups / origins / routes / rule sets / custom domains: names from the configuration
//   Diagnostic setting diag-<profile>               (LOG_ANALYTICS_WORKSPACE_ID)
//
// Deployment order inside this template:
//   profile -> rule sets -> origin groups -> origins -> endpoint -> custom domains (+ DNS) -> WAF + security policy
//   -> routes. Routes come last: a route needs an origin in its group, and the WAF is linked before traffic flows.
// When the endpoint is disabled, the routes, the endpoint CNAME records and the endpoint WAF association are skipped;
// the profile, origin groups, origins, rule sets and custom domains are still deployed.
//
// API versions (newest GA versions with Bicep types, checked with Bicep CLI 0.49.2): Microsoft.Cdn 2026-10-01,
// FrontDoorWebApplicationFirewallPolicies 2026-04-01, Microsoft.Network/dnsZones 2018-05-01.

@description('Environment token.')
@allowed(['dev', 'qa', 'uat', 'stg', 'prod'])
param environmentName string

@description('Workload token (workload tag).')
@minLength(3)
@maxLength(60)
param workload string

@description('Deployment purpose token (input.json target.purpose): endpoint and WAF policy names.')
@minLength(2)
@maxLength(11)
param purpose string

@description('Tags. Must contain owner, cost-center and data-class; env and workload are added here.')
param tags object

@description('Front Door SKU (FRONT_DOOR_SKU). Premium adds Private Link origins and managed WAF rule sets.')
@allowed(['Standard_AzureFrontDoor', 'Premium_AzureFrontDoor'])
param skuName string

@description('Seconds Front Door waits for an origin response (FRONT_DOOR_RESPONSE_TIMEOUT_SECONDS).')
@minValue(16)
@maxValue(240)
param originResponseTimeoutSeconds int = 60

@description('Deploy the endpoint and its routes. The pipeline always passes true: input.json resourceTargets.azureFrontDoor = "yes" deploys the endpoint.')
param deployEndpoint bool = true

@description('Deploy the WAF policy and the security policy. The pipeline always passes true: input.json resourceTargets.azureFrontDoor = "yes" deploys the WAF.')
param deployWaf bool = false

@description('Origin groups with their origins (FRONT_DOOR_ORIGIN_GROUPS). See the README for the schema.')
param originGroups array = []

@description('Routes (FRONT_DOOR_ROUTES).')
param routes array = []

@description('Custom domains (FRONT_DOOR_CUSTOM_DOMAINS).')
param customDomains array = []

@description('Rule sets with their rules (FRONT_DOOR_RULE_SETS).')
param ruleSets array = []

@description('WAF settings (FRONT_DOOR_WAF_POLICY). Used only when deployWaf is true.')
param wafPolicy object = {}

@description('Resource ID of the Log Analytics workspace (LOG_ANALYTICS_WORKSPACE_ID). Empty: no diagnostic setting.')
param diagnosticWorkspaceId string = ''

var profileName = 'afd-pike-${environmentName}'
var endpointName = 'fde-pike-${purpose}-${environmentName}'
var wafPolicyName = 'fdfppike${purpose}${environmentName}'
var resourceTags = union(tags, { env: environmentName, workload: workload })

// Items whose optional "deploy" is "no" are left out (default "yes").
var activeGroups = filter(originGroups, g => toLower(string(g.?deploy ?? 'yes')) != 'no')
var activeRoutes = filter(routes, r => toLower(string(r.?deploy ?? 'yes')) != 'no')
var activeDomains = filter(customDomains, d => toLower(string(d.?deploy ?? 'yes')) != 'no')
var activeRuleSets = filter(ruleSets, s => toLower(string(s.?deploy ?? 'yes')) != 'no')

// Origins are nested in their group in the configuration; ARM needs one flat list.
var originList = flatten(map(
  activeGroups,
  g => map(filter(g.?origins ?? [], o => toLower(string(o.?deploy ?? 'yes')) != 'no'), o => union(o, { originGroupName: g.name }))
))
var ruleList = flatten(map(activeRuleSets, s => map(s.?rules ?? [], r => union(r, { ruleSetName: s.name }))))

var endpointResourceId = resourceId('Microsoft.Cdn/profiles/afdEndpoints', profileName, endpointName)
// The WAF protects the endpoint's default domain (when deployed) and every custom domain.
var wafDomains = concat(
  deployEndpoint ? [{ id: endpointResourceId }] : [],
  map(activeDomains, d => { id: resourceId('Microsoft.Cdn/profiles/customDomains', profileName, d.name) })
)

resource profile 'Microsoft.Cdn/profiles@2026-10-01' = {
  name: profileName
  location: 'global'
  tags: resourceTags
  sku: {
    name: skuName
  }
  properties: {
    originResponseTimeoutSeconds: originResponseTimeoutSeconds
  }
}

resource ruleSet 'Microsoft.Cdn/profiles/ruleSets@2026-10-01' = [
  for s in activeRuleSets: {
    parent: profile
    name: s.name
  }
]

// Rules of one rule set are written one at a time (concurrent writes to a rule set conflict).
@batchSize(1)
resource rule 'Microsoft.Cdn/profiles/ruleSets/rules@2026-10-01' = [
  for r in ruleList: {
    name: '${profileName}/${r.ruleSetName}/${r.name}'
    properties: {
      order: r.order
      conditions: r.?conditions ?? []
      actions: r.actions
      matchProcessingBehavior: r.?matchProcessingBehavior ?? 'Continue'
    }
    dependsOn: [ruleSet]
  }
]

resource originGroup 'Microsoft.Cdn/profiles/originGroups@2026-10-01' = [
  for g in activeGroups: {
    parent: profile
    name: g.name
    properties: {
      // A disabled probe (healthProbe.enabled = false) is allowed only for groups with a single origin.
      healthProbeSettings: (g.?healthProbe.?enabled ?? true)
        ? {
            probePath: g.?healthProbe.?path ?? '/'
            probeProtocol: g.?healthProbe.?protocol ?? 'Https'
            probeRequestType: g.?healthProbe.?requestType ?? 'HEAD'
            probeIntervalInSeconds: g.?healthProbe.?intervalInSeconds ?? 100
          }
        : null
      loadBalancingSettings: {
        sampleSize: g.?loadBalancing.?sampleSize ?? 4
        successfulSamplesRequired: g.?loadBalancing.?successfulSamplesRequired ?? 3
        additionalLatencyInMilliseconds: g.?loadBalancing.?additionalLatencyInMilliseconds ?? 50
      }
      sessionAffinityState: g.?sessionAffinity ?? 'Disabled'
    }
  }
]

// Any host Front Door can reach: App Service / Function default host names, Container Apps FQDNs, Storage (blob or
// static website) endpoints, API Management gateways, or custom hosts. Private Link (Premium) connects to the origin's
// private endpoint service instead of its public endpoint; the origin owner must approve the connection.
@batchSize(1)
resource origin 'Microsoft.Cdn/profiles/originGroups/origins@2026-10-01' = [
  for o in originList: {
    name: '${profileName}/${o.originGroupName}/${o.name}'
    properties: {
      hostName: o.hostName
      originHostHeader: o.?hostHeader ?? o.hostName
      httpPort: o.?httpPort ?? 80
      httpsPort: o.?httpsPort ?? 443
      priority: o.?priority ?? 1
      weight: o.?weight ?? 1000
      enabledState: (o.?enabled ?? true) ? 'Enabled' : 'Disabled'
      enforceCertificateNameCheck: o.?certificateNameCheck ?? true
      sharedPrivateLinkResource: empty(o.?privateLink ?? {})
        ? null
        : {
            privateLink: {
              id: o.privateLink.resourceId
            }
            // Sub-resource: sites (App Service / Functions), blob or web (Storage), Gateway (API Management),
            // managedEnvironments (Container Apps); empty for a Private Link service (internal load balancer).
            groupId: o.privateLink.?groupId
            privateLinkLocation: o.privateLink.location
            requestMessage: o.privateLink.?requestMessage ?? 'Azure Front Door ${profileName} (${purpose})'
          }
    }
    dependsOn: [originGroup]
  }
]

resource endpoint 'Microsoft.Cdn/profiles/afdEndpoints@2026-10-01' = if (deployEndpoint) {
  parent: profile
  name: endpointName
  location: 'global'
  tags: resourceTags
  properties: {
    enabledState: 'Enabled'
    // The generated host name (fde-...-<hash>.z01.azurefd.net) stays the same when the endpoint is re-created in
    // this tenant, so DNS CNAME records keep working.
    autoGeneratedDomainNameLabelScope: 'TenantReuse'
  }
}

module domain 'frontDoorCustomDomain.bicep' = [
  for d in activeDomains: {
    name: take('afd-cd-${d.name}', 64)
    params: {
      profileName: profile.name // implicit dependency on the profile
      domain: d
      endpointHostName: deployEndpoint ? endpoint!.properties.hostName : ''
      endpointId: deployEndpoint ? endpointResourceId : ''
    }
  }
]

module waf 'frontDoorWaf.bicep' = if (deployWaf) {
  name: take('afd-waf-${wafPolicyName}', 64)
  params: {
    name: wafPolicyName
    skuName: skuName
    policy: wafPolicy
    tags: resourceTags
  }
}

// Linked before the routes exist, so no request reaches an origin without passing the WAF.
resource securityPolicy 'Microsoft.Cdn/profiles/securityPolicies@2026-10-01' = if (deployWaf && !empty(wafDomains)) {
  parent: profile
  name: 'sp-${wafPolicyName}'
  properties: {
    parameters: {
      type: 'WebApplicationFirewall'
      wafPolicy: {
        id: waf!.outputs.wafPolicyId
      }
      associations: [
        {
          domains: wafDomains
          patternsToMatch: ['/*']
        }
      ]
    }
  }
  dependsOn: [endpoint, domain]
}

// Routes on one endpoint are written one at a time.
@batchSize(1)
resource route 'Microsoft.Cdn/profiles/afdEndpoints/routes@2026-10-01' = [
  for r in activeRoutes: if (deployEndpoint) {
    parent: endpoint
    name: r.name
    properties: {
      originGroup: {
        id: resourceId('Microsoft.Cdn/profiles/originGroups', profileName, r.originGroup)
      }
      originPath: r.?originPath
      patternsToMatch: r.?patternsToMatch ?? ['/*']
      supportedProtocols: r.?supportedProtocols ?? ['Http', 'Https']
      httpsRedirect: r.?httpsRedirect ?? 'Enabled'
      forwardingProtocol: r.?forwardingProtocol ?? 'HttpsOnly'
      linkToDefaultDomain: r.?linkToDefaultDomain ?? 'Enabled'
      enabledState: (r.?enabled ?? true) ? 'Enabled' : 'Disabled'
      customDomains: map(r.?customDomains ?? [], d => { id: resourceId('Microsoft.Cdn/profiles/customDomains', profileName, d) })
      ruleSets: map(r.?ruleSets ?? [], s => { id: resourceId('Microsoft.Cdn/profiles/ruleSets', profileName, s) })
      // Caching is off unless cache.enabled is true; compression applies only to cached responses.
      cacheConfiguration: (r.?cache.?enabled ?? false)
        ? {
            queryStringCachingBehavior: r.?cache.?queryStringCachingBehavior ?? 'IgnoreQueryString'
            queryParameters: empty(r.?cache.?queryParameters ?? []) ? null : join(r.cache.queryParameters, ',')
            compressionSettings: {
              isCompressionEnabled: r.?cache.?compression.?enabled ?? true
              contentTypesToCompress: r.?cache.?compression.?contentTypes ?? [
                'text/html'
                'text/css'
                'text/plain'
                'text/javascript'
                'application/javascript'
                'application/json'
                'application/xml'
                'image/svg+xml'
              ]
            }
          }
        : null
    }
    dependsOn: [origin, domain, rule, securityPolicy]
  }
]

// Access, health probe and WAF logs plus metrics. Front Door is global; the diagnostic setting is on the profile.
resource diagnostics 'Microsoft.Insights/diagnosticSettings@2021-05-01-preview' = if (!empty(diagnosticWorkspaceId)) {
  name: 'diag-${profileName}'
  scope: profile
  properties: {
    workspaceId: diagnosticWorkspaceId
    logs: [
      for category in ['FrontDoorAccessLog', 'FrontDoorHealthProbeLog', 'FrontDoorWebApplicationFirewallLog']: {
        category: category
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

@description('Resource ID of the Front Door profile.')
output deployedResourceId string = profile.id

@description('Name of the Front Door profile.')
output deployedResourceName string = profile.name

@description('Front Door ID: origins can admit only requests whose X-Azure-FDID header carries it.')
output frontDoorId string = profile.properties.frontDoorId

@description('Host name of the endpoint (fde-pike-<purpose>-<env>-<hash>.<zone>.azurefd.net); empty when not deployed.')
output endpointHostName string = deployEndpoint ? endpoint!.properties.hostName : ''

@description('Resource ID of the WAF policy; empty when not deployed.')
output wafPolicyId string = deployWaf ? waf!.outputs.wafPolicyId : ''

@description('DNS validation (TXT) and routing (CNAME/alias) records for each custom domain.')
output customDomainDns array = [for (d, i) in activeDomains: domain[i].outputs.dnsInstructions]
