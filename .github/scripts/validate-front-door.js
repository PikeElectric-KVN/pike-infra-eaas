'use strict';
// Azure Front Door configuration checks that Bicep cannot express (cross-references, SKU compatibility, ranges inside
// JSON variables). Used in two ways:
//   1. By the deploy-bicep action for modules/networking/azure-front-door/frontDoor.bicep, after the GitHub Environment
//      variables are read and typed and before What-If: any error fails the entry, warnings go to the log.
//   2. Locally, against a JSON file of GitHub Environment variables (no Azure access, nothing deployed):
//        node .github/scripts/validate-front-door.js <variables.json> [--endpoint yes|no] [--waf yes|no] [--report <file.md>]
//      Exit code 0 = valid, 1 = errors, 2 = the file could not be read.

// Module parameter -> GitHub Environment variable. deploy.yml maps the same names (a local test checks they match).
const VARIABLES = {
  required: { skuName: 'FRONT_DOOR_SKU', tags: 'RESOURCE_TAGS' },
  optional: {
    originResponseTimeoutSeconds: 'FRONT_DOOR_RESPONSE_TIMEOUT_SECONDS', originGroups: 'FRONT_DOOR_ORIGIN_GROUPS',
    routes: 'FRONT_DOOR_ROUTES', customDomains: 'FRONT_DOOR_CUSTOM_DOMAINS', ruleSets: 'FRONT_DOOR_RULE_SETS',
    wafPolicy: 'FRONT_DOOR_WAF_POLICY', diagnosticWorkspaceId: 'LOG_ANALYTICS_WORKSPACE_ID'
  }
};
const JSON_PARAMS = ['tags', 'originGroups', 'routes', 'customDomains', 'ruleSets', 'wafPolicy'];
const INT_PARAMS = ['originResponseTimeoutSeconds'];

const SKUS = ['Standard_AzureFrontDoor', 'Premium_AzureFrontDoor'];
const CHILD_NAME = /^[a-zA-Z0-9](?:[a-zA-Z0-9-]{0,88}[a-zA-Z0-9])?$/; // origin groups, origins, routes, custom domains
const RULE_NAME = /^[a-zA-Z][a-zA-Z0-9]{0,59}$/; // rule sets and rules: letters and digits, start with a letter
const WAF_RULE_NAME = /^[a-zA-Z][a-zA-Z0-9]{0,127}$/;
const FQDN = /^(?=.{1,253}$)(?!-)[a-z0-9-]{1,63}(?<!-)(\.(?!-)[a-z0-9-]{1,63}(?<!-))+$/i;
const IPV4 = /^(25[0-5]|2[0-4]\d|1?\d?\d)(\.(25[0-5]|2[0-4]\d|1?\d?\d)){3}$/;
const CIDR = /^((25[0-5]|2[0-4]\d|1?\d?\d)(\.(25[0-5]|2[0-4]\d|1?\d?\d)){3}(\/([0-9]|[12]\d|3[0-2]))?|[0-9a-f:]+:[0-9a-f:]*(\/\d{1,3})?)$/i;
const ARM_ID = /^\/subscriptions\/[^/]+\/resourceGroups\/[^/]+\/providers\/[^/]+\/[^/]+\/[^/]+/i;
const DNS_ZONE_ID = /^\/subscriptions\/[^/]+\/resourceGroups\/[^/]+\/providers\/Microsoft\.Network\/dnszones\/[^/]+$/i;
const KV_SECRET_ID = /^\/subscriptions\/[^/]+\/resourceGroups\/[^/]+\/providers\/Microsoft\.KeyVault\/vaults\/[^/]+\/secrets\/[^/]+$/i;
const RESERVED_WAF_PRIORITIES = 99; // 1-99: rules generated from the convenience settings (frontDoorWaf.bicep)

const isObj = v => v !== null && typeof v === 'object' && !Array.isArray(v);
const active = v => String(v?.deploy ?? 'yes').trim().toLowerCase() !== 'no';
const isInt = (v, min, max) => Number.isInteger(v) && v >= min && v <= max;

function validateFrontDoor(params, flags = {}) {
  const errors = [], warnings = [];
  const deployEndpoint = flags.deployEndpoint ?? params.deployEndpoint ?? true;
  const deployWaf = flags.deployWaf ?? params.deployWaf ?? false;
  const sku = params.skuName;
  const premium = sku === 'Premium_AzureFrontDoor';
  const err = m => errors.push(m), warn = m => warnings.push(m);
  const oneOf = (where, value, allowed) => { if (value !== undefined && !allowed.includes(value)) err(`${where} must be one of ${allowed.join(', ')} (found "${value}").`); };
  const flag = (where, value) => { if (value !== undefined && !['yes', 'no'].includes(String(value).trim().toLowerCase())) err(`${where}.deploy must be "yes" or "no" (found "${value}").`); };
  const list = (name, value) => {
    if (value === undefined) return [];
    if (!Array.isArray(value)) { err(`${name} must be a JSON array.`); return []; }
    return value;
  };

  // ---- Profile ------------------------------------------------------------------------------------------------
  if (!SKUS.includes(sku)) err(`FRONT_DOOR_SKU must be one of ${SKUS.join(', ')} (found "${sku}").`);
  if (params.originResponseTimeoutSeconds !== undefined && !isInt(params.originResponseTimeoutSeconds, 16, 240)) {
    err(`FRONT_DOOR_RESPONSE_TIMEOUT_SECONDS must be a whole number from 16 to 240 (found "${params.originResponseTimeoutSeconds}").`);
  }

  // ---- Origin groups and origins ------------------------------------------------------------------------------
  const groups = list('FRONT_DOOR_ORIGIN_GROUPS', params.originGroups);
  const groupInfo = {};
  for (const [i, g] of groups.entries()) {
    const at = `FRONT_DOOR_ORIGIN_GROUPS[${i}]`;
    if (!isObj(g)) { err(`${at} must be an object.`); continue; }
    flag(at, g.deploy);
    if (!CHILD_NAME.test(String(g.name ?? ''))) { err(`${at}.name must be 1-90 letters, digits and hyphens, starting and ending with a letter or digit (found "${g.name}").`); continue; }
    if (groupInfo[g.name]) { err(`Origin group "${g.name}" is defined twice.`); continue; }
    const hp = g.healthProbe ?? {};
    if (!isObj(hp)) err(`${at}.healthProbe must be an object.`);
    else {
      oneOf(`${at}.healthProbe.protocol`, hp.protocol, ['Http', 'Https']);
      oneOf(`${at}.healthProbe.requestType`, hp.requestType, ['GET', 'HEAD']);
      if (hp.path !== undefined && !/^\/\S*$/.test(String(hp.path))) err(`${at}.healthProbe.path must start with "/" (found "${hp.path}").`);
      if (hp.intervalInSeconds !== undefined && !isInt(hp.intervalInSeconds, 1, 255)) err(`${at}.healthProbe.intervalInSeconds must be a whole number from 1 to 255 (found "${hp.intervalInSeconds}").`);
      if (hp.enabled !== undefined && typeof hp.enabled !== 'boolean') err(`${at}.healthProbe.enabled must be true or false.`);
    }
    const lb = g.loadBalancing ?? {};
    if (!isObj(lb)) err(`${at}.loadBalancing must be an object.`);
    else {
      const sample = lb.sampleSize ?? 4, ok = lb.successfulSamplesRequired ?? 3;
      if (!isInt(sample, 1, 255)) err(`${at}.loadBalancing.sampleSize must be a whole number from 1 to 255 (found "${lb.sampleSize}").`);
      if (!isInt(ok, 1, 255)) err(`${at}.loadBalancing.successfulSamplesRequired must be a whole number from 1 to 255 (found "${lb.successfulSamplesRequired}").`);
      else if (Number.isInteger(sample) && ok > sample) err(`${at}.loadBalancing.successfulSamplesRequired (${ok}) cannot be larger than sampleSize (${sample}).`);
      if (lb.additionalLatencyInMilliseconds !== undefined && !isInt(lb.additionalLatencyInMilliseconds, 0, 1000)) err(`${at}.loadBalancing.additionalLatencyInMilliseconds must be a whole number from 0 to 1000.`);
    }
    oneOf(`${at}.sessionAffinity`, g.sessionAffinity, ['Enabled', 'Disabled']);

    const origins = list(`${at}.origins`, g.origins);
    const names = new Set();
    let enabledOrigins = 0, privateOrigins = 0, publicOrigins = 0;
    for (const [j, o] of origins.entries()) {
      const ot = `${at}.origins[${j}]`;
      if (!isObj(o)) { err(`${ot} must be an object.`); continue; }
      flag(ot, o.deploy);
      if (!CHILD_NAME.test(String(o.name ?? ''))) err(`${ot}.name must be 1-90 letters, digits and hyphens (found "${o.name}").`);
      else if (names.has(o.name)) err(`Origin "${o.name}" is defined twice in origin group "${g.name}".`);
      names.add(o.name);
      const host = String(o.hostName ?? '').trim();
      if (!host) err(`${ot}.hostName is required (the origin's host name, for example app-pike-app-dev-abc123.azurewebsites.net).`);
      else if (!FQDN.test(host) && !IPV4.test(host)) err(`${ot}.hostName must be a host name or IPv4 address without scheme or path (found "${host}").`);
      if (o.hostHeader !== undefined && o.hostHeader !== '' && !FQDN.test(String(o.hostHeader))) err(`${ot}.hostHeader must be a host name (found "${o.hostHeader}").`);
      for (const port of ['httpPort', 'httpsPort']) if (o[port] !== undefined && !isInt(o[port], 1, 65535)) err(`${ot}.${port} must be a whole number from 1 to 65535.`);
      if (o.priority !== undefined && !isInt(o.priority, 1, 5)) err(`${ot}.priority must be a whole number from 1 to 5 (found "${o.priority}").`);
      if (o.weight !== undefined && !isInt(o.weight, 1, 1000)) err(`${ot}.weight must be a whole number from 1 to 1000 (found "${o.weight}").`);
      for (const b of ['enabled', 'certificateNameCheck']) if (o[b] !== undefined && typeof o[b] !== 'boolean') err(`${ot}.${b} must be true or false.`);
      if (o.certificateNameCheck === false) warn(`${ot}: certificateNameCheck is false; Front Door will accept any certificate from "${host}".`);
      if (o.privateLink !== undefined && !(isObj(o.privateLink) && Object.keys(o.privateLink).length === 0)) {
        const pl = o.privateLink;
        if (!isObj(pl)) err(`${ot}.privateLink must be an object.`);
        else {
          if (!premium) err(`${ot}.privateLink requires FRONT_DOOR_SKU = Premium_AzureFrontDoor (found "${sku}").`);
          if (!ARM_ID.test(String(pl.resourceId ?? ''))) err(`${ot}.privateLink.resourceId must be the resource ID of the origin resource or Private Link service.`);
          if (!/^[a-z0-9]+$/.test(String(pl.location ?? ''))) err(`${ot}.privateLink.location must be the Azure region of the origin, for example eastus.`);
          if (/Microsoft\.Network\/privateLinkServices/i.test(String(pl.resourceId ?? ''))) { if (pl.groupId) warn(`${ot}.privateLink.groupId is ignored for a Private Link service.`); }
          else if (!String(pl.groupId ?? '').trim()) err(`${ot}.privateLink.groupId is required for this resource type (sites, blob, web, Gateway, managedEnvironments, ...).`);
        }
        if (active(o)) privateOrigins++;
      } else if (active(o)) publicOrigins++;
      if (active(o) && o.enabled !== false) enabledOrigins++;
    }
    if (privateOrigins && publicOrigins) warn(`Origin group "${g.name}" mixes Private Link and public origins; keep them in separate groups.`);
    if (active(g) && !enabledOrigins) warn(`Origin group "${g.name}" has no enabled origin.`);
    if ((hp.enabled === false) && origins.filter(active).length > 1) err(`Origin group "${g.name}": the health probe can be disabled only when the group has a single origin.`);
    groupInfo[g.name] = { active: active(g), enabledOrigins };
  }

  // ---- Rule sets ----------------------------------------------------------------------------------------------
  const ruleSets = list('FRONT_DOOR_RULE_SETS', params.ruleSets);
  const ruleSetNames = new Set();
  for (const [i, s] of ruleSets.entries()) {
    const at = `FRONT_DOOR_RULE_SETS[${i}]`;
    if (!isObj(s)) { err(`${at} must be an object.`); continue; }
    flag(at, s.deploy);
    if (!RULE_NAME.test(String(s.name ?? ''))) { err(`${at}.name must be 1-60 letters and digits, starting with a letter (found "${s.name}").`); continue; }
    if (ruleSetNames.has(s.name)) err(`Rule set "${s.name}" is defined twice.`);
    if (active(s)) ruleSetNames.add(s.name);
    const orders = new Set(), rnames = new Set();
    for (const [j, r] of list(`${at}.rules`, s.rules).entries()) {
      const rt = `${at}.rules[${j}]`;
      if (!isObj(r)) { err(`${rt} must be an object.`); continue; }
      if (!RULE_NAME.test(String(r.name ?? ''))) err(`${rt}.name must be 1-60 letters and digits, starting with a letter (found "${r.name}").`);
      else if (rnames.has(r.name)) err(`Rule "${r.name}" is defined twice in rule set "${s.name}".`);
      rnames.add(r.name);
      if (!isInt(r.order, 0, 1000)) err(`${rt}.order must be a whole number (0-1000).`);
      else if (orders.has(r.order)) err(`${rt}.order ${r.order} is used twice in rule set "${s.name}".`);
      orders.add(r.order);
      if (!Array.isArray(r.actions) || !r.actions.length) err(`${rt}.actions must be a non-empty array of Front Door rule actions.`);
      if (r.conditions !== undefined && !Array.isArray(r.conditions)) err(`${rt}.conditions must be an array.`);
      oneOf(`${rt}.matchProcessingBehavior`, r.matchProcessingBehavior, ['Continue', 'Stop']);
    }
  }

  // ---- Custom domains -----------------------------------------------------------------------------------------
  const domains = list('FRONT_DOOR_CUSTOM_DOMAINS', params.customDomains);
  const domainNames = new Set(), hostNames = new Set();
  for (const [i, d] of domains.entries()) {
    const at = `FRONT_DOOR_CUSTOM_DOMAINS[${i}]`;
    if (!isObj(d)) { err(`${at} must be an object.`); continue; }
    flag(at, d.deploy);
    if (!CHILD_NAME.test(String(d.name ?? ''))) err(`${at}.name must be 1-90 letters, digits and hyphens (found "${d.name}"), for example www-contoso-com.`);
    else if (domainNames.has(d.name)) err(`Custom domain "${d.name}" is defined twice.`);
    const host = String(d.hostName ?? '').trim().toLowerCase();
    if (!FQDN.test(host)) err(`${at}.hostName must be a fully qualified domain name, for example www.contoso.com (found "${d.hostName}").`);
    else if (hostNames.has(host)) err(`Custom domain host "${host}" is defined twice.`);
    else if (/\.azurefd\.net$/.test(host)) err(`${at}.hostName cannot be an azurefd.net name.`);
    if (active(d)) { domainNames.add(d.name); hostNames.add(host); }
    const cert = d.certificateType ?? 'ManagedCertificate';
    oneOf(`${at}.certificateType`, cert, ['ManagedCertificate', 'CustomerCertificate']);
    oneOf(`${at}.minimumTlsVersion`, d.minimumTlsVersion, ['TLS12', 'TLS13']);
    if (cert === 'CustomerCertificate' && !KV_SECRET_ID.test(String(d.keyVaultSecretId ?? ''))) {
      err(`${at}.keyVaultSecretId must be the resource ID of the Key Vault secret holding the certificate (/subscriptions/.../providers/Microsoft.KeyVault/vaults/<vault>/secrets/<name>).`);
    }
    if (cert === 'ManagedCertificate' && d.keyVaultSecretId) warn(`${at}.keyVaultSecretId is ignored with ManagedCertificate.`);
    if (d.dnsZoneId) {
      if (!DNS_ZONE_ID.test(String(d.dnsZoneId))) err(`${at}.dnsZoneId must be the resource ID of a public Azure DNS zone (Microsoft.Network/dnszones).`);
      else {
        const zone = String(d.dnsZoneId).split('/').pop().toLowerCase();
        if (host !== zone && !host.endsWith(`.${zone}`)) err(`${at}.hostName "${host}" is not in the DNS zone "${zone}".`);
        else if (host === zone && !deployEndpoint) warn(`${at}: apex domain without an endpoint; only the TXT validation record is created.`);
      }
    }
    if (d.dnsTtl !== undefined && !isInt(d.dnsTtl, 60, 86400)) err(`${at}.dnsTtl must be a whole number from 60 to 86400.`);
  }

  // ---- Routes -------------------------------------------------------------------------------------------------
  const routes = list('FRONT_DOOR_ROUTES', params.routes);
  const routeNames = new Set(), patternOwner = {};
  for (const [i, r] of routes.entries()) {
    const at = `FRONT_DOOR_ROUTES[${i}]`;
    if (!isObj(r)) { err(`${at} must be an object.`); continue; }
    flag(at, r.deploy);
    if (!CHILD_NAME.test(String(r.name ?? ''))) err(`${at}.name must be 1-90 letters, digits and hyphens (found "${r.name}").`);
    else if (routeNames.has(r.name)) err(`Route "${r.name}" is defined twice.`);
    routeNames.add(r.name);
    if (!active(r)) continue;
    const g = groupInfo[r.originGroup];
    if (!g) err(`${at}.originGroup "${r.originGroup}" is not defined in FRONT_DOOR_ORIGIN_GROUPS.`);
    else if (!g.active) err(`${at}.originGroup "${r.originGroup}" has deploy = "no".`);
    else if (!g.enabledOrigins) err(`${at}.originGroup "${r.originGroup}" has no enabled origin; a route needs at least one.`);
    const patterns = r.patternsToMatch ?? ['/*'];
    if (!Array.isArray(patterns) || !patterns.length) err(`${at}.patternsToMatch must be a non-empty array.`);
    else for (const p of patterns) if (!/^\/\S*$/.test(String(p))) err(`${at}.patternsToMatch entry "${p}" must start with "/".`);
    const protocols = r.supportedProtocols ?? ['Http', 'Https'];
    if (!Array.isArray(protocols) || !protocols.length || protocols.some(p => !['Http', 'Https'].includes(p))) err(`${at}.supportedProtocols must be a non-empty array of Http and/or Https.`);
    oneOf(`${at}.httpsRedirect`, r.httpsRedirect, ['Enabled', 'Disabled']);
    oneOf(`${at}.forwardingProtocol`, r.forwardingProtocol, ['HttpOnly', 'HttpsOnly', 'MatchRequest']);
    oneOf(`${at}.linkToDefaultDomain`, r.linkToDefaultDomain, ['Enabled', 'Disabled']);
    if ((r.httpsRedirect ?? 'Enabled') === 'Enabled' && Array.isArray(protocols) && !protocols.includes('Https')) err(`${at}: httpsRedirect = Enabled requires Https in supportedProtocols.`);
    if (r.forwardingProtocol === 'HttpOnly') warn(`${at}: forwardingProtocol HttpOnly sends traffic to the origin unencrypted.`);
    if (r.originPath !== undefined && !/^\/\S*$/.test(String(r.originPath))) err(`${at}.originPath must start with "/".`);
    const cds = r.customDomains ?? [];
    if (!Array.isArray(cds)) err(`${at}.customDomains must be an array of custom domain names.`);
    else for (const c of cds) if (!domainNames.has(c)) err(`${at}.customDomains: "${c}" is not an active entry of FRONT_DOOR_CUSTOM_DOMAINS.`);
    if ((r.linkToDefaultDomain ?? 'Enabled') === 'Disabled' && Array.isArray(cds) && !cds.length) err(`${at}: a route must use the default domain or at least one custom domain.`);
    const rs = r.ruleSets ?? [];
    if (!Array.isArray(rs)) err(`${at}.ruleSets must be an array of rule set names.`);
    else for (const s of rs) if (!ruleSetNames.has(s)) err(`${at}.ruleSets: "${s}" is not an active entry of FRONT_DOOR_RULE_SETS.`);
    const cache = r.cache ?? {};
    if (!isObj(cache)) err(`${at}.cache must be an object.`);
    else if (cache.enabled === true) {
      const q = cache.queryStringCachingBehavior ?? 'IgnoreQueryString';
      oneOf(`${at}.cache.queryStringCachingBehavior`, q, ['IgnoreQueryString', 'UseQueryString', 'IgnoreSpecifiedQueryStrings', 'IncludeSpecifiedQueryStrings']);
      const specified = ['IgnoreSpecifiedQueryStrings', 'IncludeSpecifiedQueryStrings'].includes(q);
      if (specified && !(Array.isArray(cache.queryParameters) && cache.queryParameters.length)) err(`${at}.cache.queryParameters must list the query string names for ${q}.`);
      if (cache.compression !== undefined && !isObj(cache.compression)) err(`${at}.cache.compression must be an object.`);
    }
    // Front Door rejects the same path pattern twice on one domain.
    const hosts = [...((r.linkToDefaultDomain ?? 'Enabled') === 'Enabled' ? ['(endpoint default domain)'] : []), ...(Array.isArray(cds) ? cds : [])];
    if (Array.isArray(patterns)) for (const h of hosts) for (const p of patterns) {
      const key = `${h} ${String(p).toLowerCase()}`;
      if (patternOwner[key]) err(`Routes "${patternOwner[key]}" and "${r.name}" both match "${p}" on ${h}.`);
      else patternOwner[key] = r.name;
    }
  }
  if (!deployEndpoint && routes.some(active)) warn('resourceTargets.azureFrontDoor.endpoint.deploy is "no": the routes in FRONT_DOOR_ROUTES are not deployed.');
  if (deployEndpoint && !routes.some(active)) warn('The endpoint has no route: it answers 404 until FRONT_DOOR_ROUTES is set.');

  // ---- WAF ----------------------------------------------------------------------------------------------------
  const waf = params.wafPolicy;
  if (waf !== undefined && !isObj(waf)) err('FRONT_DOOR_WAF_POLICY must be a JSON object.');
  else if (deployWaf) {
    const w = waf ?? {};
    oneOf('FRONT_DOOR_WAF_POLICY.mode', w.mode, ['Detection', 'Prevention']);
    oneOf('FRONT_DOOR_WAF_POLICY.enabledState', w.enabledState, ['Enabled', 'Disabled']);
    oneOf('FRONT_DOOR_WAF_POLICY.requestBodyCheck', w.requestBodyCheck, ['Enabled', 'Disabled']);
    oneOf('FRONT_DOOR_WAF_POLICY.ipMatchVariable', w.ipMatchVariable, ['SocketAddr', 'RemoteAddr']);
    if (w.mode === 'Detection') warn('FRONT_DOOR_WAF_POLICY.mode is Detection: matching requests are logged, not blocked.');
    if (w.customBlockResponseStatusCode !== undefined && ![200, 403, 405, 406, 429].includes(w.customBlockResponseStatusCode)) err('FRONT_DOOR_WAF_POLICY.customBlockResponseStatusCode must be 200, 403, 405, 406 or 429.');
    if (w.customBlockResponseBody !== undefined && !/^[A-Za-z0-9+/]*={0,2}$/.test(String(w.customBlockResponseBody))) err('FRONT_DOOR_WAF_POLICY.customBlockResponseBody must be base64-encoded.');
    if (w.managedRuleSets !== undefined) {
      if (!Array.isArray(w.managedRuleSets)) err('FRONT_DOOR_WAF_POLICY.managedRuleSets must be an array.');
      else {
        if (w.managedRuleSets.length && !premium) err('Managed WAF rule sets (Default Rule Set, Bot Manager) require FRONT_DOOR_SKU = Premium_AzureFrontDoor; Standard supports custom rules only.');
        for (const [i, m] of w.managedRuleSets.entries()) if (!isObj(m) || !m.ruleSetType || !m.ruleSetVersion) err(`FRONT_DOOR_WAF_POLICY.managedRuleSets[${i}] needs ruleSetType and ruleSetVersion.`);
      }
    } else if (!premium) warn('Standard SKU: the WAF policy has custom rules only (no managed rule sets).');
    for (const key of ['allowedIpRanges', 'blockedIpRanges']) {
      const v = w[key];
      if (v === undefined) continue;
      if (!Array.isArray(v)) err(`FRONT_DOOR_WAF_POLICY.${key} must be an array of IP addresses or CIDR ranges.`);
      else for (const ip of v) if (!CIDR.test(String(ip))) err(`FRONT_DOOR_WAF_POLICY.${key} entry "${ip}" is not an IP address or CIDR range.`);
    }
    for (const key of ['allowedCountries', 'blockedCountries']) {
      const v = w[key];
      if (v === undefined) continue;
      if (!Array.isArray(v) || v.some(c => !/^[A-Z]{2}$/.test(String(c)))) err(`FRONT_DOOR_WAF_POLICY.${key} must be an array of two-letter ISO country codes in upper case, for example ["US","CA"].`);
    }
    if (Array.isArray(w.allowedCountries) && w.allowedCountries.length && Array.isArray(w.blockedCountries) && w.blockedCountries.length) warn('FRONT_DOOR_WAF_POLICY sets both allowedCountries and blockedCountries; usually one is enough.');
    if (w.rateLimit !== undefined) {
      const rl = w.rateLimit;
      if (!isObj(rl)) err('FRONT_DOOR_WAF_POLICY.rateLimit must be an object { threshold, durationInMinutes, pathPrefix }.');
      else {
        if (rl.threshold !== undefined && !isInt(rl.threshold, 10, 1000000)) err('FRONT_DOOR_WAF_POLICY.rateLimit.threshold must be a whole number of at least 10.');
        if (rl.durationInMinutes !== undefined && ![1, 5].includes(rl.durationInMinutes)) err('FRONT_DOOR_WAF_POLICY.rateLimit.durationInMinutes must be 1 or 5.');
        if (rl.pathPrefix !== undefined && !/^\//.test(String(rl.pathPrefix))) err('FRONT_DOOR_WAF_POLICY.rateLimit.pathPrefix must start with "/".');
      }
    }
    if (w.customRules !== undefined) {
      if (!Array.isArray(w.customRules)) err('FRONT_DOOR_WAF_POLICY.customRules must be an array.');
      else {
        const prios = new Set(), names = new Set();
        for (const [i, c] of w.customRules.entries()) {
          const at = `FRONT_DOOR_WAF_POLICY.customRules[${i}]`;
          if (!isObj(c)) { err(`${at} must be an object.`); continue; }
          if (!WAF_RULE_NAME.test(String(c.name ?? ''))) err(`${at}.name must be letters and digits, starting with a letter (found "${c.name}").`);
          else if (names.has(c.name)) err(`WAF custom rule "${c.name}" is defined twice.`);
          names.add(c.name);
          if (!isInt(c.priority, RESERVED_WAF_PRIORITIES + 1, 1000000)) err(`${at}.priority must be ${RESERVED_WAF_PRIORITIES + 1} or higher (1-${RESERVED_WAF_PRIORITIES} are used by the generated IP, geo and rate-limit rules).`);
          else if (prios.has(c.priority)) err(`${at}.priority ${c.priority} is used twice.`);
          prios.add(c.priority);
          oneOf(`${at}.ruleType`, c.ruleType, ['MatchRule', 'RateLimitRule']);
          oneOf(`${at}.action`, c.action, ['Allow', 'Block', 'Log', 'Redirect', 'JSChallenge', 'CAPTCHA']);
          if (!Array.isArray(c.matchConditions) || !c.matchConditions.length) err(`${at}.matchConditions must be a non-empty array.`);
        }
      }
    }
    if (!deployEndpoint && !domains.some(active)) warn('The WAF policy is created but not linked: there is no endpoint and no custom domain to protect.');
  } else if (waf !== undefined && Object.keys(waf).length) warn('FRONT_DOOR_WAF_POLICY is set but resourceTargets.azureFrontDoor.waf.deploy is "no": no WAF is deployed.');

  return { errors, warnings };
}

// Turns GitHub Environment variable strings into typed module parameters (the deploy action does the same).
function paramsFromVariables(vars) {
  const params = {}, errors = [];
  const read = (p, name, required) => {
    const raw = vars[name];
    if (raw === undefined || raw === null || String(raw).trim() === '') { if (required) errors.push(`GitHub Environment variable '${name}' is required.`); return; }
    const s = String(raw).trim();
    try {
      if (JSON_PARAMS.includes(p)) params[p] = JSON.parse(s);
      else if (INT_PARAMS.includes(p)) { if (!/^-?\d+$/.test(s)) throw new Error('expected a whole number'); params[p] = parseInt(s, 10); }
      else params[p] = s;
    } catch (e) { errors.push(`GitHub Environment variable '${name}' is invalid: ${e.message}.`); }
  };
  for (const [p, n] of Object.entries(VARIABLES.required)) read(p, n, true);
  for (const [p, n] of Object.entries(VARIABLES.optional)) read(p, n, false);
  return { params, errors };
}

module.exports = { VARIABLES, validateFrontDoor, paramsFromVariables };

if (require.main === module) {
  const fs = require('fs');
  const args = process.argv.slice(2);
  const opt = n => { const i = args.indexOf(n); return i >= 0 ? args[i + 1] : undefined; };
  const file = args.find(a => !a.startsWith('--') && a !== opt('--endpoint') && a !== opt('--waf') && a !== opt('--report'));
  if (!file) { console.error('Usage: node validate-front-door.js <variables.json> [--endpoint yes|no] [--waf yes|no] [--report <file.md>]'); process.exit(2); }
  let vars;
  try { vars = JSON.parse(fs.readFileSync(file, 'utf8')); } catch (e) { console.error(`Cannot read ${file}: ${e.message}`); process.exit(2); }
  const flags = { deployEndpoint: (opt('--endpoint') ?? 'yes') === 'yes', deployWaf: (opt('--waf') ?? 'no') === 'yes' };
  const { params, errors: readErrors } = paramsFromVariables(vars);
  const { errors, warnings } = readErrors.length ? { errors: [], warnings: [] } : validateFrontDoor(params, flags);
  const all = [...readErrors, ...errors];
  const lines = [`# Front Door validation: ${file}`, '', `endpoint.deploy = ${flags.deployEndpoint ? 'yes' : 'no'}, waf.deploy = ${flags.deployWaf ? 'yes' : 'no'}`, '',
    `**Result:** ${all.length ? `❌ ${all.length} error(s)` : '✅ valid'}, ${warnings.length} warning(s)`, '',
    ...(all.length ? ['## Errors', '', ...all.map(e => `- ${e}`), ''] : []), ...(warnings.length ? ['## Warnings', '', ...warnings.map(w => `- ${w}`), ''] : [])];
  const report = lines.join('\n');
  console.log(report);
  if (opt('--report')) fs.writeFileSync(opt('--report'), report + '\n');
  process.exit(all.length ? 1 : 0);
}
