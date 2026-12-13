// One Front Door custom domain, called by frontDoor.bicep for each entry of FRONT_DOOR_CUSTOM_DOMAINS.
//   ManagedCertificate   Front Door issues and renews the certificate after the domain is validated (DNS TXT).
//   CustomerCertificate  certificate from Key Vault (keyVaultSecretId); Front Door needs read access to that secret.
// With dnsZoneId (an Azure DNS zone), frontDoorDnsRecords.bicep writes the validation TXT record and the CNAME / apex
// alias; without it, the owner of the DNS zone creates them by hand (values in the outputs and the README).
//
// Domain object: { name, hostName, certificateType, minimumTlsVersion, keyVaultSecretId, secretVersion, dnsZoneId,
//                  createDnsRecords, dnsTtl }

@description('Name of the existing Front Door profile.')
param profileName string

@description('Custom domain settings (one entry of FRONT_DOOR_CUSTOM_DOMAINS).')
param domain object

@description('Host name of the endpoint for the CNAME record. Empty when the endpoint is not deployed.')
param endpointHostName string

@description('Resource ID of the endpoint for an apex alias record. Empty when the endpoint is not deployed.')
param endpointId string

var hostName = toLower(domain.hostName)
var customerCertificate = (domain.?certificateType ?? 'ManagedCertificate') == 'CustomerCertificate'
var zoneId = domain.?dnsZoneId ?? ''
var createDns = !empty(zoneId) && (domain.?createDnsRecords ?? true)

// /subscriptions/<sub>/resourceGroups/<rg>/providers/Microsoft.Network/dnsZones/<zone>; a placeholder keeps the
// expressions valid when no zone is given (ARM evaluates the scope of skipped modules too).
var zoneParts = split(empty(zoneId) ? '${resourceGroup().id}/providers/Microsoft.Network/dnsZones/none' : zoneId, '/')
var zoneName = toLower(last(zoneParts))
var recordName = hostName == zoneName
  ? '@'
  : (endsWith(hostName, '.${zoneName}') ? substring(hostName, 0, length(hostName) - length(zoneName) - 1) : hostName)

resource profile 'Microsoft.Cdn/profiles@2026-10-01' existing = {
  name: profileName
}

// Customer certificate: a profile secret pointing at the Key Vault secret. Without secretVersion Front Door follows
// the latest version, so a renewed certificate is picked up automatically.
resource secret 'Microsoft.Cdn/profiles/secrets@2026-10-01' = if (customerCertificate) {
  parent: profile
  name: 'cert-${domain.name}'
  properties: {
    parameters: {
      type: 'CustomerCertificate'
      secretSource: {
        id: domain.?keyVaultSecretId ?? ''
      }
      useLatestVersion: empty(domain.?secretVersion ?? '')
      secretVersion: empty(domain.?secretVersion ?? '') ? null : domain.secretVersion
    }
  }
}

resource customDomain 'Microsoft.Cdn/profiles/customDomains@2026-10-01' = {
  parent: profile
  name: domain.name
  properties: {
    hostName: hostName
    // Linking the Azure DNS zone lets Front Door read it during validation.
    azureDnsZone: empty(zoneId) ? null : { id: zoneId }
    tlsSettings: {
      certificateType: customerCertificate ? 'CustomerCertificate' : 'ManagedCertificate'
      minimumTlsVersion: domain.?minimumTlsVersion ?? 'TLS12'
      secret: customerCertificate ? { id: secret.id } : null
    }
  }
}

module dns 'frontDoorDnsRecords.bicep' = if (createDns) {
  name: take('afd-dns-${domain.name}', 64)
  scope: resourceGroup(zoneParts[2], zoneParts[4])
  params: {
    zoneName: zoneName
    recordName: recordName
    validationToken: customDomain.properties.validationProperties.validationToken
    endpointHostName: endpointHostName
    endpointId: endpointId
    ttl: domain.?dnsTtl ?? 3600
  }
}

@description('Resource ID of the custom domain.')
output customDomainId string = customDomain.id

@description('DNS records the domain owner must create when they are not managed here.')
output dnsInstructions object = {
  hostName: hostName
  validationRecord: {
    type: 'TXT'
    name: '_dnsauth.${hostName}'
    value: customDomain.properties.validationProperties.validationToken
  }
  routingRecord: empty(endpointHostName)
    ? {}
    : {
        type: hostName == zoneName ? 'A (alias to the endpoint) or ALIAS/ANAME' : 'CNAME'
        name: hostName
        value: endpointHostName
      }
  managedInAzureDns: createDns
}
