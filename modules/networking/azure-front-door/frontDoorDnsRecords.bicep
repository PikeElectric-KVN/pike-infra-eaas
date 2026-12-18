// DNS records for one Front Door custom domain in an Azure DNS zone (public). Deployed by frontDoorCustomDomain.bicep at
// the zone's resource group, which can be in another resource group or subscription than Front Door.
//   _dnsauth.<name>  TXT    domain ownership validation token (Front Door validates the domain with it)
//   <name>           CNAME  -> the endpoint host name (subdomains), only when the endpoint is deployed
//   @ (apex)         A      alias -> the endpoint resource (a CNAME is not allowed at the zone apex)
// API version: Microsoft.Network/dnsZones 2018-05-01 is the newest GA version (later versions are previews).

@description('Name of the existing Azure DNS zone, for example contoso.com.')
param zoneName string

@description('Record name relative to the zone: "@" for the apex, otherwise for example "www" or "api.dev".')
param recordName string

@description('Domain validation token of the Front Door custom domain.')
param validationToken string

@description('Host name of the Front Door endpoint (CNAME target). Empty: no routing record.')
param endpointHostName string

@description('Resource ID of the Front Door endpoint (apex alias target). Empty: no routing record.')
param endpointId string

@description('TTL of the records in seconds.')
param ttl int = 3600

var isApex = recordName == '@'
var routeRecord = !empty(endpointHostName) && !empty(endpointId)

resource zone 'Microsoft.Network/dnsZones@2018-05-01' existing = {
  name: zoneName
}

resource validation 'Microsoft.Network/dnsZones/TXT@2018-05-01' = {
  parent: zone
  name: isApex ? '_dnsauth' : '_dnsauth.${recordName}'
  properties: {
    TTL: ttl
    TXTRecords: [
      {
        value: [validationToken]
      }
    ]
  }
}

resource cname 'Microsoft.Network/dnsZones/CNAME@2018-05-01' = if (routeRecord && !isApex) {
  parent: zone
  name: isApex ? 'none' : recordName
  properties: {
    TTL: ttl
    CNAMERecord: {
      cname: endpointHostName
    }
  }
}

resource apexAlias 'Microsoft.Network/dnsZones/A@2018-05-01' = if (routeRecord && isApex) {
  parent: zone
  name: '@'
  properties: {
    TTL: ttl
    targetResource: {
      id: endpointId
    }
  }
}
