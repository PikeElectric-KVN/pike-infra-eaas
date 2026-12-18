// Azure Bastion host and the network pieces it needs, deployed into the resource group of the virtual network.
// Called only by bastion.bicep (the module the workflow deploys), which works out that resource group and the names.
//
//   NSG                nsg-pike-bas-<env>     (only when this module creates the subnet and deployNetworkSecurityGroup)
//   Subnet             AzureBastionSubnet     (fixed name; only when subnetAddressPrefix is set)
//   Public IP          pip-bas-pike-<env>     (not for the Developer SKU or a private-only Premium host)
//   Bastion host       bas-pike-<env>
//   Diagnostics        diag-<name>            (only with diagnosticWorkspaceId)
//
// Microsoft rules: the subnet must be named AzureBastionSubnet, /26 or larger, in the same resource group as the
// host, and hold nothing else; an NSG on it is optional but, when present, must carry every rule Bastion needs.
// The public IP must be Standard and Static. The Developer SKU uses no subnet and no public IP.

@description('Bastion host name (bas-pike-<env>).')
param bastionName string

@description('Public IP name (pip-bas-pike-<env>).')
param publicIpName string

@description('NSG name for AzureBastionSubnet (nsg-pike-bas-<env>).')
param nsgName string

@description('Azure region; must be the region of the virtual network.')
param location string

@description('Tags for every resource.')
param tags object

@description('Bastion SKU.')
@allowed([
  'Developer'
  'Basic'
  'Standard'
  'Premium'
])
param skuName string

@description('Name of the existing virtual network in this resource group.')
param virtualNetworkName string

@description('AzureBastionSubnet prefix (/26 or larger). Empty: the subnet must already exist.')
param subnetAddressPrefix string

@description('Create the NSG with the full Bastion rule set and attach it to the subnet this module creates.')
param deployNetworkSecurityGroup bool

@description('Sources allowed to open HTTPS sessions to Bastion. Empty: Internet (VirtualNetwork for a private-only host).')
param allowedSourceAddressPrefixes string[]

@description('Host instances (Standard and Premium; Basic always runs 2).')
@minValue(2)
@maxValue(50)
param scaleUnits int

@description('Native client support (az network bastion ssh/rdp). Standard and Premium.')
param enableTunneling bool

@description('Connect to a VM by private IP address. Standard and Premium.')
param enableIpConnect bool

@description('Shareable links. Standard and Premium.')
param enableShareableLink bool

@description('File upload and download over native client. Standard and Premium.')
param enableFileCopy bool

@description('Block copy and paste in browser sessions. Standard and Premium.')
param disableCopyPaste bool

@description('Kerberos authentication. Basic, Standard and Premium.')
param enableKerberos bool

@description('Private-only host: no public IP, reachable from connected networks only. Premium.')
param enablePrivateOnly bool

@description('Graphical session recording (storage configured afterwards in the portal). Premium.')
param enableSessionRecording bool

@description('Availability zones of the public IP, for example ["1","2","3"]. Empty: no zone. Fixed at creation.')
param publicIpZones string[]

@description('Log Analytics workspace resource ID for diagnostics. Empty: none.')
param diagnosticWorkspaceId string

var isDeveloper = skuName == 'Developer'
// Every SKU except Developer runs in AzureBastionSubnet.
var usesSubnet = !isDeveloper
var createSubnet = usesSubnet && !empty(subnetAddressPrefix)
var createNsg = createSubnet && deployNetworkSecurityGroup
var usesPublicIp = !isDeveloper && !(skuName == 'Premium' && enablePrivateOnly)
// Features Azure accepts only on these SKUs; on the others they are left out of the request (see bastionProperties).
var standardOrHigher = skuName == 'Standard' || skuName == 'Premium'
var isPremium = skuName == 'Premium'
var httpsSources = !empty(allowedSourceAddressPrefixes)
  ? allowedSourceAddressPrefixes
  : [(isPremium && enablePrivateOnly) ? 'VirtualNetwork' : 'Internet']

// The complete rule set Azure Bastion requires (from Srinadh's eaas modules/network.bicep). A partial set breaks
// Bastion, so the rules are not configurable except the HTTPS sources.
var bastionRules = [
  {
    name: 'AllowHttpsInbound'
    priority: 120
    direction: 'Inbound'
    protocol: 'Tcp'
    sources: httpsSources
    destination: '*'
    ports: ['443']
  }
  {
    name: 'AllowGatewayManagerInbound'
    priority: 130
    direction: 'Inbound'
    protocol: 'Tcp'
    sources: ['GatewayManager']
    destination: '*'
    ports: ['443']
  }
  {
    name: 'AllowAzureLoadBalancerInbound'
    priority: 140
    direction: 'Inbound'
    protocol: 'Tcp'
    sources: ['AzureLoadBalancer']
    destination: '*'
    ports: ['443']
  }
  {
    name: 'AllowBastionHostCommunication'
    priority: 150
    direction: 'Inbound'
    protocol: '*'
    sources: ['VirtualNetwork']
    destination: 'VirtualNetwork'
    ports: ['8080', '5701']
  }
  {
    name: 'AllowSshRdpOutbound'
    priority: 100
    direction: 'Outbound'
    protocol: '*'
    sources: ['*']
    destination: 'VirtualNetwork'
    ports: ['22', '3389']
  }
  {
    name: 'AllowAzureCloudOutbound'
    priority: 110
    direction: 'Outbound'
    protocol: 'Tcp'
    sources: ['*']
    destination: 'AzureCloud'
    ports: ['443']
  }
  {
    name: 'AllowBastionCommunication'
    priority: 120
    direction: 'Outbound'
    protocol: '*'
    sources: ['VirtualNetwork']
    destination: 'VirtualNetwork'
    ports: ['8080', '5701']
  }
  {
    name: 'AllowHttpOutbound'
    priority: 130
    direction: 'Outbound'
    protocol: '*'
    sources: ['*']
    destination: 'Internet'
    ports: ['80']
  }
]

var diagnostics = {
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

resource vnet 'Microsoft.Network/virtualNetworks@2025-07-01' existing = {
  name: virtualNetworkName
}

resource nsg 'Microsoft.Network/networkSecurityGroups@2025-07-01' = if (createNsg) {
  name: nsgName
  location: location
  tags: tags
  properties: {
    securityRules: [
      for rule in bastionRules: {
        name: rule.name
        properties: {
          priority: rule.priority
          direction: rule.direction
          access: 'Allow'
          protocol: rule.protocol
          sourcePortRange: '*'
          sourceAddressPrefix: length(rule.sources) == 1 ? rule.sources[0] : null
          sourceAddressPrefixes: length(rule.sources) > 1 ? rule.sources : []
          destinationAddressPrefix: rule.destination
          destinationPortRange: length(rule.ports) == 1 ? rule.ports[0] : null
          destinationPortRanges: length(rule.ports) > 1 ? rule.ports : []
        }
      }
    ]
  }
}

// Written on every run with the same prefix and NSG, so a re-run changes nothing. Route tables are not supported
// on this subnet, and Azure keeps the platform default outbound access for it.
resource bastionSubnet 'Microsoft.Network/virtualNetworks/subnets@2025-07-01' = if (createSubnet) {
  parent: vnet
  name: 'AzureBastionSubnet'
  properties: {
    addressPrefix: subnetAddressPrefix
    networkSecurityGroup: createNsg ? { id: nsg.id } : null
  }
}

resource publicIp 'Microsoft.Network/publicIPAddresses@2025-07-01' = if (usesPublicIp) {
  name: publicIpName
  location: location
  tags: tags
  sku: {
    name: 'Standard'
    tier: 'Regional'
  }
  zones: empty(publicIpZones) ? null : publicIpZones
  properties: {
    publicIPAllocationMethod: 'Static'
    publicIPAddressVersion: 'IPv4'
  }
}

// An existing AzureBastionSubnet (subnetAddressPrefix empty) is referenced by ID only, so this template never
// rewrites a subnet that someone else manages.
var subnetId = '${vnet.id}/subnets/AzureBastionSubnet'

// Host properties per SKU. A bool or int property is always sent with its configured value, or left out of the
// request when the SKU does not support it; it is NEVER null. Microsoft.Network/bastionHosts@2025-07-01 reads
// these properties as non-nullable bool/int, so a JSON null fails the whole request before anything is checked:
//   InvalidRequestFormat "Cannot parse the request." / InvalidJson "Error converting value {null} to type
//   'System.Boolean'. Path 'properties.enablePrivateOnlyBastion'" (Test_6, Standard SKU: the Premium-only flags
//   were written as "isPremium ? value : null").
// The per-SKU property sets follow Azure Verified Modules (avm/res/network/bastion-host): a property the SKU does
// not accept is omitted, so Azure keeps its default (off); a supported feature that is turned off is sent as false.
//   Developer : scaleUnits 2, no ipConfigurations, virtualNetwork (shared infrastructure, no subnet, no public IP)
//   Basic     : ipConfigurations, scaleUnits 2 (Azure runs Basic on two fixed instances), enableKerberos
//   Standard  : Basic + scaleUnits (BASTION.scaleUnits), enableTunneling, enableIpConnect, enableShareableLink,
//               enableFileCopy, disableCopyPaste
//   Premium   : Standard + enablePrivateOnlyBastion, enableSessionRecording
// The values come from the BASTION GitHub Environment variable through bastion.bicep; nothing here is fixed except
// the two instances Azure itself fixes for Developer and Basic.
var hostIpConfiguration = {
  name: 'ipconfig1'
  properties: union(
    {
      subnet: {
        id: subnetId
      }
    },
    // Private-only Premium has no public IP: the key is omitted rather than set to null.
    usesPublicIp ? { publicIPAddress: { id: publicIp.id } } : {}
  )
}
var developerProperties = {
  scaleUnits: 2
  ipConfigurations: []
  virtualNetwork: {
    id: vnet.id
  }
}
var basicProperties = {
  ipConfigurations: [
    hostIpConfiguration
  ]
  scaleUnits: standardOrHigher ? scaleUnits : 2
  enableKerberos: enableKerberos
}
var standardProperties = {
  enableTunneling: enableTunneling
  enableIpConnect: enableIpConnect
  enableShareableLink: enableShareableLink
  enableFileCopy: enableFileCopy
  disableCopyPaste: disableCopyPaste
}
var premiumProperties = {
  enablePrivateOnlyBastion: enablePrivateOnly
  enableSessionRecording: enableSessionRecording
}
var bastionProperties = isDeveloper
  ? developerProperties
  : union(basicProperties, standardOrHigher ? standardProperties : {}, isPremium ? premiumProperties : {})

resource bastion 'Microsoft.Network/bastionHosts@2025-07-01' = {
  name: bastionName
  location: location
  tags: tags
  sku: {
    name: skuName
  }
  // The public IP dependency comes from hostIpConfiguration; the subnet is only referenced by ID, so it is explicit.
  properties: bastionProperties
  dependsOn: [
    bastionSubnet
  ]
}

resource bastionDiagnostics 'Microsoft.Insights/diagnosticSettings@2021-05-01-preview' = if (!empty(diagnosticWorkspaceId)) {
  name: 'diag-${bastionName}'
  scope: bastion
  properties: diagnostics
}

resource publicIpDiagnostics 'Microsoft.Insights/diagnosticSettings@2021-05-01-preview' = if (!empty(diagnosticWorkspaceId) && usesPublicIp) {
  name: 'diag-${publicIpName}'
  scope: publicIp
  properties: diagnostics
}

// NSGs have logs only (no metrics).
resource nsgDiagnostics 'Microsoft.Insights/diagnosticSettings@2021-05-01-preview' = if (!empty(diagnosticWorkspaceId) && createNsg) {
  name: 'diag-${nsgName}'
  scope: nsg
  properties: {
    workspaceId: diagnosticWorkspaceId
    logs: diagnostics.logs
  }
}

output bastionId string = bastion.id
output bastionName string = bastion.name
output dnsName string = bastion.properties.?dnsName ?? ''
output subnetId string = usesSubnet ? subnetId : ''
output publicIpAddress string = usesPublicIp ? publicIp!.properties.ipAddress : ''
output networkSecurityGroupId string = createNsg ? nsg.id : ''
