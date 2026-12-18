// Pike naming:
//   NAT gateway:          ng-pike-<env>        e.g. ng-pike-dev   (one per VNet vnet-pike-<env>)
//   Public IP:            pip-ng-pike-<env>    e.g. pip-ng-pike-dev
//   Diagnostic setting:   diag-<NAT gateway name>   (only with diagnosticWorkspaceId)
//
// Microsoft rules: NAT gateway and public IP unique in the resource group, 1-80 characters, letters, digits,
// underscores, periods and hyphens; start with a letter or digit, end with a letter, digit or underscore.
//
// Based on Srinadh's eaas modules/network.bicep (NAT gateway part):
//   - Standard NAT gateway with one static Standard public IP: a fixed outbound address for the subnets that use it;
//   - no zone on the gateway (regional), so it serves subnets in every zone.
// Differences: Pike naming and tags; idle timeout, public IP zones and diagnostics come from the NAT_GATEWAY GitHub
// Environment variable. This module creates the gateway only: the module that owns a subnet attaches it
// (databricks.bicep attaches it to its host and container subnets). Outbound only: nothing on the internet can open
// a connection to the subnets through it.

@description('Environment token.')
@allowed(['dev', 'qa', 'uat', 'prod'])
param environmentName string

@description('Workload token (used for the workload tag).')
@minLength(3)
@maxLength(60)
param workload string

@description('Azure region (the same as the VNet).')
param location string

@description('Minutes an idle outbound TCP connection is kept open (4-120).')
@minValue(4)
@maxValue(120)
param idleTimeoutInMinutes int

@description('Availability zones of the public IP, for example ["1","2","3"] (zone-redundant). Empty: no zone. Fixed at creation. Optional: NAT_GATEWAY_PUBLIC_IP_ZONES.')
param publicIpZones string[] = []

@description('Resource ID of a Log Analytics workspace for metrics. Empty: no diagnostic setting. Optional: LOG_ANALYTICS_WORKSPACE_ID.')
param diagnosticWorkspaceId string = ''

@description('Tags. Must contain owner, cost-center and data-class; env and workload are added here.')
param tags object

var resourceTags = union(tags, { env: environmentName, workload: workload })
var natGatewayName = 'ng-pike-${environmentName}'
var publicIpName = 'pip-ng-pike-${environmentName}'

resource publicIp 'Microsoft.Network/publicIPAddresses@2023-09-01' = {
  name: publicIpName
  location: location
  tags: resourceTags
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

resource natGateway 'Microsoft.Network/natGateways@2023-09-01' = {
  name: natGatewayName
  location: location
  tags: resourceTags
  sku: {
    name: 'Standard'
  }
  properties: {
    idleTimeoutInMinutes: idleTimeoutInMinutes
    publicIpAddresses: [
      {
        id: publicIp.id
      }
    ]
  }
}

// Metrics only: a NAT gateway has no log categories.
resource diagnostics 'Microsoft.Insights/diagnosticSettings@2021-05-01-preview' = if (!empty(diagnosticWorkspaceId)) {
  name: 'diag-${natGatewayName}'
  scope: natGateway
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

output deployedResourceId string = natGateway.id
output deployedResourceName string = natGateway.name
@description('Outbound public IP address of every subnet that uses this NAT gateway (for allow-lists at partners).')
output publicIpAddress string = publicIp.properties.ipAddress
