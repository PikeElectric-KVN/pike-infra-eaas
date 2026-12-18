// Pike naming:
//   Bastion host:          bas-pike-<env>          e.g. bas-pike-dev      (one per virtual network)
//   Public IP:             pip-bas-pike-<env>      e.g. pip-bas-pike-dev  (not for Developer or private-only Premium)
//   NSG:                   nsg-pike-bas-<env>      e.g. nsg-pike-bas-dev  (only when this module creates the subnet)
//   Subnet:                AzureBastionSubnet      (name fixed by Azure; only when subnetAddressPrefix is set)
//   Diagnostic settings:   diag-<resource name>    (only with diagnosticWorkspaceId)
//
// Microsoft rules (Microsoft.Network/bastionHosts, publicIPAddresses, networkSecurityGroups): unique in the resource
// group, 1-80 characters, letters, digits, underscores, periods and hyphens; start with a letter or digit, end with a
// letter, digit or underscore.
//
// Based on Srinadh's eaas modules/bastion.bicep and the Bastion part of modules/network.bicep:
//   - Standard SKU with native-client tunnelling, shareable links / IP connect / file copy off, 2 scale units;
//   - zone-capable Standard static public IP;
//   - the complete NSG rule set Bastion needs on AzureBastionSubnet;
//   - all logs and metrics of the host and the public IP to Log Analytics.
// Differences: Pike naming and tags; the SKU (Developer, Basic, Standard, Premium), every feature flag, the subnet
// prefix, the HTTPS sources and the public IP zones come from the BASTION GitHub Environment variable. Srinadh's
// network module owned the VNet and subnet; here the virtual network is never created by this module (the workflow
// deploys it first, as Bastion's prerequisite):
//   - virtualNetworkResourceId empty   -> vnet-pike-<env> in this resource group (deployed by networking/vnet.bicep
//                                         earlier in the same run, created when missing);
//   - virtualNetworkResourceId set     -> that existing VNet (any resource group of a subscription the workflow identity
//                                         can write to). Azure requires AzureBastionSubnet, and therefore the host, in
//                                         the VNet's resource group, so everything is deployed there.
//   - subnetAddressPrefix set          -> this module creates AzureBastionSubnet (+ NSG) in that VNet;
//     subnetAddressPrefix empty        -> AzureBastionSubnet must already exist and is used as it is.
// The Developer SKU needs neither a subnet nor a public IP; Premium with enablePrivateOnly needs no public IP.

@description('Environment token.')
@allowed(['dev', 'qa', 'uat', 'prod'])
param environmentName string

@description('Workload token (used for the workload tag).')
@minLength(3)
@maxLength(60)
param workload string

@description('Azure region; must be the region of the virtual network.')
param location string

@description('Bastion SKU. Developer: free, shared, no subnet or public IP (limited regions). Basic: fixed 2 instances, no native client. Standard: native client, scaling, IP connect, links, file copy. Premium: Standard + private-only and session recording.')
@allowed([
  'Developer'
  'Basic'
  'Standard'
  'Premium'
])
param skuName string

@description('Resource ID of an existing virtual network. Empty: vnet-pike-<env> in this resource group. Optional: BASTION_VIRTUAL_NETWORK_RESOURCE_ID.')
param virtualNetworkResourceId string = ''

@description('AzureBastionSubnet prefix, /26 or larger, inside the VNet. Empty: the subnet must already exist (not used by Developer). Optional: BASTION_SUBNET_ADDRESS_PREFIX.')
param subnetAddressPrefix string = ''

@description('Create nsg-pike-bas-<env> with the full Bastion rule set and attach it to the subnet this module creates. Optional: BASTION_DEPLOY_NETWORK_SECURITY_GROUP.')
param deployNetworkSecurityGroup bool = true

@description('Public IPs / CIDR ranges or service tags allowed to open HTTPS sessions (NSG). Empty: Internet (VirtualNetwork when private-only). Optional: BASTION_ALLOWED_SOURCE_ADDRESS_PREFIXES.')
param allowedSourceAddressPrefixes string[] = []

@description('Host instances, 2-50 (Standard and Premium). Optional: BASTION_SCALE_UNITS.')
@minValue(2)
@maxValue(50)
param scaleUnits int = 2

@description('Native client support (SSH/RDP from az CLI, Entra ID sign-in). Standard and Premium. Optional: BASTION_ENABLE_TUNNELING.')
param enableTunneling bool = true

@description('Connect by private IP address. Standard and Premium. Optional: BASTION_ENABLE_IP_CONNECT.')
param enableIpConnect bool = false

@description('Shareable links. Standard and Premium. Optional: BASTION_ENABLE_SHAREABLE_LINK.')
param enableShareableLink bool = false

@description('File copy over native client. Standard and Premium. Optional: BASTION_ENABLE_FILE_COPY.')
param enableFileCopy bool = false

@description('Block copy and paste in browser sessions. Standard and Premium. Optional: BASTION_DISABLE_COPY_PASTE.')
param disableCopyPaste bool = false

@description('Kerberos authentication to domain-joined VMs. Basic, Standard and Premium. Optional: BASTION_ENABLE_KERBEROS.')
param enableKerberos bool = false

@description('Private-only Bastion: no public IP. Premium only; fixed at creation. Optional: BASTION_ENABLE_PRIVATE_ONLY.')
param enablePrivateOnly bool = false

@description('Graphical session recording (the storage container is set afterwards in the portal). Premium only. Optional: BASTION_ENABLE_SESSION_RECORDING.')
param enableSessionRecording bool = false

@description('Availability zones of the public IP, for example ["1","2","3"]. Empty: no zone. Fixed at creation. Optional: BASTION_PUBLIC_IP_ZONES.')
param publicIpZones string[] = []

@description('Resource ID of a Log Analytics workspace for logs and metrics. Empty: no diagnostic settings. Optional: LOG_ANALYTICS_WORKSPACE_ID.')
param diagnosticWorkspaceId string = ''

@description('Tags. Must contain owner, cost-center and data-class; env and workload are added here.')
param tags object

var resourceTags = union(tags, { env: environmentName, workload: workload })
var bastionName = 'bas-pike-${environmentName}'
var publicIpName = 'pip-bas-pike-${environmentName}'
var nsgName = 'nsg-pike-bas-${environmentName}'

// /subscriptions/<sub>/resourceGroups/<rg>/providers/Microsoft.Network/virtualNetworks/<name>
var vnetIdParts = split(virtualNetworkResourceId, '/')
var useExternalVnet = !empty(virtualNetworkResourceId)
var vnetSubscriptionId = useExternalVnet ? vnetIdParts[2] : subscription().subscriptionId
var vnetResourceGroupName = useExternalVnet ? vnetIdParts[4] : resourceGroup().name
var vnetName = useExternalVnet ? last(vnetIdParts) : 'vnet-pike-${environmentName}'

module host 'bastionHost.bicep' = {
  name: take('bastion-${bastionName}', 64)
  scope: resourceGroup(vnetSubscriptionId, vnetResourceGroupName)
  params: {
    bastionName: bastionName
    publicIpName: publicIpName
    nsgName: nsgName
    location: location
    tags: resourceTags
    skuName: skuName
    virtualNetworkName: vnetName
    subnetAddressPrefix: subnetAddressPrefix
    deployNetworkSecurityGroup: deployNetworkSecurityGroup
    allowedSourceAddressPrefixes: allowedSourceAddressPrefixes
    scaleUnits: scaleUnits
    enableTunneling: enableTunneling
    enableIpConnect: enableIpConnect
    enableShareableLink: enableShareableLink
    enableFileCopy: enableFileCopy
    disableCopyPaste: disableCopyPaste
    enableKerberos: enableKerberos
    enablePrivateOnly: enablePrivateOnly
    enableSessionRecording: enableSessionRecording
    publicIpZones: publicIpZones
    diagnosticWorkspaceId: diagnosticWorkspaceId
  }
}

output deployedResourceId string = host.outputs.bastionId
output deployedResourceName string = host.outputs.bastionName
@description('Resource group that holds the host (the VNet\'s resource group).')
output bastionResourceGroupName string = vnetResourceGroupName
@description('Resource ID of AzureBastionSubnet (empty for the Developer SKU).')
output bastionSubnetId string = host.outputs.subnetId
@description('Public IP address of the host (empty for Developer and private-only Premium).')
output publicIpAddress string = host.outputs.publicIpAddress
@description('Host DNS name used by the portal and native client.')
output dnsName string = host.outputs.dnsName
@description('NSG attached to AzureBastionSubnet by this module (empty when none was created).')
output networkSecurityGroupId string = host.outputs.networkSecurityGroupId
