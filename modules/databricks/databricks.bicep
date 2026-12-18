// Pike naming:
//   Workspace:                  dbw-pike-<purpose>-<env>                  e.g. dbw-pike-app-dev
//   Managed resource group:     rg-<workload>-<env>-dbw-managed           (created and owned by Databricks)
//   NSG (VNet injection):       nsg-pike-<purpose>-dbw-<env>              (only with the two subnet prefixes)
//   Subnets (VNet injection):   snet-<purpose>-dbw-host / snet-<purpose>-dbw-container in vnet-pike-<env>
//   Diagnostic setting:         diag-<workspace name>                     (only with diagnosticWorkspaceId)
//
// Microsoft rules: workspace (Microsoft.Databricks/workspaces) unique in the resource group, 3-64 characters,
// letters, digits, underscores and hyphens. Managed resource group: unique in the subscription, 1-90 characters,
// it must not exist before the workspace is created.
//
// Based on Srinadh's eaas modules/databricks.bicep:
//   - Hybrid compute mode (classic clusters), Unity Catalog as the default catalog, secure cluster connectivity
//     (no public IP on cluster nodes), NSG rules maintained by Databricks (requiredNsgRules AllRules);
//   - VNet injection into a host and a container subnet that share one NSG, both delegated to Databricks;
//   - all logs to Log Analytics (the workspace has no exportable metrics).
// Differences: Pike naming and tags; the SKU, public access, no-public-IP setting and subnet prefixes come from
// DATABRICKS_* GitHub Environment variables, and this module creates its own NSG and subnets (Srinadh's network
// module creates them). Without the two subnet prefixes the workspace uses a Databricks-managed VNet.
// Settings fixed at creation: managed resource group, VNet injection, subnets. The workflow deploys this module only
// while the workspace does not exist (afterwards the template is not re-applied), so a re-run never rewrites the
// NSG rules that Databricks maintains.
// Cluster egress with secure cluster connectivity in an injected VNet needs an explicit outbound path: the workflow
// deploys the NAT gateway ng-pike-<env> (networking/natGateway.bicep) first and passes its name, and both subnets use it.

@description('Environment token.')
@allowed(['dev', 'qa', 'uat', 'prod'])
param environmentName string

@description('Workload token (part of the managed resource group name and the workload tag).')
@minLength(3)
@maxLength(60)
param workload string

@description('Azure region of the workspace (VNet injection: the same as the VNet).')
param location string

@description('Purpose token, part of the name (2-11 lowercase letters/digits).')
@minLength(2)
@maxLength(11)
param purpose string

@description('Workspace pricing tier. Unity Catalog and most security features need premium.')
@allowed([
  'premium'
  'standard'
  'trial'
])
param skuName string

@description('Public network access to the workspace UI and REST API. Disabled needs a front-end private endpoint (not created here).')
@allowed([
  'Enabled'
  'Disabled'
])
param publicNetworkAccess string

@description('Secure cluster connectivity: cluster nodes get no public IP. Optional: DATABRICKS_NO_PUBLIC_IP.')
param noPublicIp bool = true

@description('Host (public) subnet prefix for VNet injection, at least /26, inside vnet-pike-<env>. Empty with the container prefix: Databricks-managed VNet. Optional: DATABRICKS_HOST_SUBNET_ADDRESS_PREFIX.')
param hostSubnetAddressPrefix string = ''

@description('Container (private) subnet prefix for VNet injection, at least /26, inside vnet-pike-<env>. Optional: DATABRICKS_CONTAINER_SUBNET_ADDRESS_PREFIX.')
param containerSubnetAddressPrefix string = ''

@description('Name of a NAT gateway in this resource group (networking/natGateway.bicep, ng-pike-<env>) attached to both subnets for cluster outbound access. Used with VNet injection only. Empty: none. Set by the workflow.')
param natGatewayName string = ''

@description('Resource ID of a Log Analytics workspace for logs. Empty: no diagnostic setting. Optional: LOG_ANALYTICS_WORKSPACE_ID.')
param diagnosticWorkspaceId string = ''

@description('Tags. Must contain owner, cost-center and data-class; env and workload are added here.')
param tags object

var resourceTags = union(tags, { env: environmentName, workload: workload })
var workspaceName = 'dbw-pike-${purpose}-${environmentName}'
var managedResourceGroupName = 'rg-${workload}-${environmentName}-dbw-managed'
var vnetInjection = !empty(hostSubnetAddressPrefix) && !empty(containerSubnetAddressPrefix)
var vnetName = 'vnet-pike-${environmentName}'
var nsgName = 'nsg-pike-${purpose}-dbw-${environmentName}'
var hostSubnetName = 'snet-${purpose}-dbw-host'
var containerSubnetName = 'snet-${purpose}-dbw-container'
// Outbound path for clusters without public IPs: Azure is retiring default outbound access for subnets.
var natGateway = empty(natGatewayName) ? null : { id: resourceId('Microsoft.Network/natGateways', natGatewayName) }

// Created empty: Databricks adds and maintains its rules (requiredNsgRules AllRules).
resource nsg 'Microsoft.Network/networkSecurityGroups@2023-09-01' = if (vnetInjection) {
  name: nsgName
  location: location
  tags: resourceTags
  properties: {
    securityRules: []
  }
}

resource existingVnet 'Microsoft.Network/virtualNetworks@2023-09-01' existing = if (vnetInjection) {
  name: vnetName
}

resource hostSubnet 'Microsoft.Network/virtualNetworks/subnets@2023-09-01' = if (vnetInjection) {
  parent: existingVnet
  name: hostSubnetName
  properties: {
    addressPrefix: hostSubnetAddressPrefix
    networkSecurityGroup: {
      id: nsg.id
    }
    natGateway: natGateway
    delegations: [
      {
        name: 'databricks-delegation'
        properties: {
          serviceName: 'Microsoft.Databricks/workspaces'
        }
      }
    ]
  }
}

// After the host subnet: two writes to the same VNet must not run at the same time.
resource containerSubnet 'Microsoft.Network/virtualNetworks/subnets@2023-09-01' = if (vnetInjection) {
  parent: existingVnet
  name: containerSubnetName
  properties: {
    addressPrefix: containerSubnetAddressPrefix
    networkSecurityGroup: {
      id: nsg.id
    }
    natGateway: natGateway
    delegations: [
      {
        name: 'databricks-delegation'
        properties: {
          serviceName: 'Microsoft.Databricks/workspaces'
        }
      }
    ]
  }
  dependsOn: [
    hostSubnet
  ]
}

resource workspace 'Microsoft.Databricks/workspaces@2026-01-01' = {
  name: workspaceName
  location: location
  tags: resourceTags
  sku: {
    name: skuName
  }
  properties: {
    computeMode: 'Hybrid' // classic clusters; Serverless mode does not allow VNet injection
    managedResourceGroupId: subscriptionResourceId('Microsoft.Resources/resourceGroups', managedResourceGroupName)
    publicNetworkAccess: publicNetworkAccess
    requiredNsgRules: vnetInjection ? 'AllRules' : null
    defaultCatalog: {
      initialType: 'UnityCatalog'
    }
    parameters: union(
      {
        enableNoPublicIp: {
          value: noPublicIp
        }
      },
      vnetInjection
        ? {
            customVirtualNetworkId: {
              value: existingVnet.id
            }
            customPublicSubnetName: {
              value: hostSubnetName
            }
            customPrivateSubnetName: {
              value: containerSubnetName
            }
          }
        : {}
    )
  }
  dependsOn: [
    hostSubnet
    containerSubnet
  ]
}

// Logs only: the workspace has no exportable metrics.
resource diagnostics 'Microsoft.Insights/diagnosticSettings@2021-05-01-preview' = if (!empty(diagnosticWorkspaceId)) {
  name: 'diag-${workspaceName}'
  scope: workspace
  properties: {
    workspaceId: diagnosticWorkspaceId
    logs: [
      {
        categoryGroup: 'allLogs'
        enabled: true
      }
    ]
  }
}

output deployedResourceId string = workspace.id
output deployedResourceName string = workspace.name
@description('Workspace URL host name, adb-<workspace id>.<n>.azuredatabricks.net (no scheme).')
output workspaceUrl string = workspace.properties.workspaceUrl
output managedResourceGroupName string = managedResourceGroupName
