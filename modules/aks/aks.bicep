// Pike naming:
//   AKS cluster:              aks-pike-<purpose>-<env>            e.g. aks-pike-app-dev (also the API server DNS prefix)
//   Control-plane identity:   id-aks-pike-<purpose>-<env>         user-assigned; Network Contributor on the node subnet
//   Node resource group:      rg-<workload>-<env>-aks-<purpose>   created and owned by AKS; fixed at creation
//   Node subnet:              snet-<purpose>-aks                  only when AKS.subnetAddressPrefix is set
//   Diagnostic setting:       diag-<cluster name>                 only with diagnosticWorkspaceId
//
// Microsoft rules (Microsoft.ContainerService/managedClusters): unique in the resource group, 1-63 characters, letters,
// digits, underscores and hyphens, starting and ending with a letter or digit. DNS prefix 1-54 letters, digits and
// hyphens. The node resource group follows the resource group rules, at most 80 characters.
//
// Merged from the two reference implementations (comparison in README.md, section "Reference analysis"):
//   Srinadh (eaas modules/aks.bicep) - kept as the base:
//     - user-assigned control-plane identity, granted Network Contributor on the node subnet BEFORE the cluster
//       (AKS checks at creation that its identity may join the subnet);
//     - Entra ID sign-in with Azure RBAC, local accounts off; CNI overlay with the Cilium data plane and policy;
//     - API server limited to authorized IP ranges, or private (system-managed private DNS zone);
//     - patch + NodeImage auto-upgrade inside a weekly maintenance window; image cleaner; workload identity + OIDC;
//     - Key Vault CSI driver with secret rotation, Azure Policy add-on, kubelet AcrPull, optional Defender.
//   Joel (Pike-Platform modules/aks, AVM managed-cluster 0.9.0) - added:
//     - the wider control-plane log categories (configurable), Defender for Containers to Log Analytics,
//       a Free tier outside prod; the cluster never creates its own VNet (it takes a subnet).
// Differences from both: Pike naming and tags; every setting comes from the AKS GitHub Environment variable; the node
// subnet is an existing subnet (AKS.subnetId) or snet-<purpose>-aks created here in vnet-pike-<env>; the outbound type
// is configurable (Standard load balancer by default, NAT gateway or user-defined routing on request); optional user
// node pools. Container insights (Azure Monitor agent + data collection rule) is NOT deployed: see README Limitations.
//
// Value-type properties (bool, int) always carry an explicit value. Optional reference-type properties (strings,
// objects, arrays) that are not configured are sent as null, as Srinadh's module and Azure Verified Modules do.

@description('Environment token.')
@allowed(['dev', 'qa', 'uat', 'prod'])
param environmentName string

@description('Workload token (used for the workload tag and the node resource group name).')
@minLength(3)
@maxLength(60)
param workload string

@description('Azure region of the cluster; must be the region of the node subnet.')
param location string

@description('Purpose token, part of the names (2-11 lowercase letters/digits).')
@minLength(2)
@maxLength(11)
param purpose string

@description('Pricing tier: Free (no uptime SLA), Standard (uptime SLA, recommended for production) or Premium (Standard + long-term support).')
@allowed([
  'Free'
  'Standard'
  'Premium'
])
param skuTier string

@description('Kubernetes minor version, for example 1.33. Not a patch version: the patch channel moves patches forward and AKS refuses a downgrade. Empty: the AKS default version at creation, unchanged afterwards. Optional: AKS_KUBERNETES_VERSION.')
param kubernetesVersion string = ''

@description('VM size of the system node pool, for example Standard_D2s_v5 (at least 2 vCPU and 4 GiB).')
param systemNodeVmSize string

@description('Fewest system nodes the autoscaler keeps. Optional: AKS_SYSTEM_NODE_MIN_COUNT.')
@minValue(1)
@maxValue(100)
param systemNodeMinCount int = 1

@description('Most system nodes the autoscaler adds. Optional: AKS_SYSTEM_NODE_MAX_COUNT.')
@minValue(1)
@maxValue(1000)
param systemNodeMaxCount int = 3

@description('Node OS SKU of the system pool, for example AzureLinux or Ubuntu. Empty: the AKS default. Optional: AKS_SYSTEM_NODE_OS_SKU.')
param systemNodeOsSku string = ''

@description('Most pods per node (CNI overlay default 250). Optional: AKS_MAX_PODS.')
@minValue(10)
@maxValue(250)
param maxPods int = 250

@description('Availability zones of the node pools, for example ["1","2","3"]. Empty: no zones. Fixed at pool creation. Optional: AKS_AVAILABILITY_ZONES.')
param availabilityZones string[] = []

@description('Additional user node pools: [{"name":"apps","vmSize":"Standard_D4s_v5","minCount":1,"maxCount":3,"osSku":"","maxPods":250,"availabilityZones":[],"nodeLabels":{},"nodeTaints":[]}]. Linux only. Optional: AKS_USER_NODE_POOLS.')
param userNodePools array = []

@description('Resource ID of an existing subnet for the nodes (any resource group or subscription the workflow identity can write role assignments in). Empty: use AKS.subnetAddressPrefix. Optional: AKS_SUBNET_ID.')
param subnetId string = ''

@description('Address prefix of snet-<purpose>-aks, created in vnet-pike-<env> when AKS.subnetId is empty; /24 or larger is recommended (nodes only: pods use the overlay range). Optional: AKS_SUBNET_ADDRESS_PREFIX.')
param subnetAddressPrefix string = ''

@description('Data plane of the CNI overlay: cilium (eBPF) or azure. Optional: AKS_NETWORK_DATAPLANE.')
@allowed([
  'cilium'
  'azure'
])
param networkDataplane string = 'cilium'

@description('Network policy engine. cilium requires the cilium data plane. Optional: AKS_NETWORK_POLICY.')
@allowed([
  'cilium'
  'azure'
  'calico'
  'none'
])
param networkPolicy string = 'cilium'

@description('Pod CIDR of the overlay; must not overlap any network the pods reach. Optional: AKS_POD_CIDR.')
param podCidr string = '10.244.0.0/16'

@description('Kubernetes service CIDR; must not overlap the VNet or any connected network. Optional: AKS_SERVICE_CIDR.')
param serviceCidr string = '172.16.0.0/16'

@description('Cluster DNS service IP, inside serviceCidr. Optional: AKS_DNS_SERVICE_IP.')
param dnsServiceIp string = '172.16.0.10'

@description('Outbound (egress) type, fixed at creation. loadBalancer: Standard load balancer. userAssignedNATGateway: the node subnet must have a NAT gateway. userDefinedRouting: the node subnet must have a route table with a default route to a firewall. Optional: AKS_OUTBOUND_TYPE.')
@allowed([
  'loadBalancer'
  'userAssignedNATGateway'
  'userDefinedRouting'
])
param outboundType string = 'loadBalancer'

@description('NAT gateway resource ID attached to the subnet this module creates (outboundType userAssignedNATGateway). Optional: AKS_NAT_GATEWAY_RESOURCE_ID.')
param natGatewayResourceId string = ''

@description('Route table resource ID attached to the subnet this module creates (outboundType userDefinedRouting). Optional: AKS_ROUTE_TABLE_RESOURCE_ID.')
param routeTableResourceId string = ''

@description('Private API server (system-managed private DNS zone); fixed at creation. Optional: AKS_PRIVATE_CLUSTER.')
param privateCluster bool = false

@description('Public API server only: allowed addresses (bare IPv4 or CIDR; a bare address becomes /32). Empty: the API server accepts every source (Entra ID sign-in still required). Optional: AKS_AUTHORIZED_IP_RANGES.')
param authorizedIpRanges string[] = []

@description('Disable local (certificate) accounts, so only Entra ID sign-in with Azure RBAC works. Optional: AKS_DISABLE_LOCAL_ACCOUNTS.')
param disableLocalAccounts bool = true

@description('Object IDs of Entra ID groups with cluster-admin access through Entra ID integration. Optional: AKS_ADMIN_GROUP_OBJECT_IDS.')
param adminGroupObjectIds string[] = []

@description('Resource ID of a container registry the kubelet identity may pull from (AcrPull). Empty: none. Optional: AKS_CONTAINER_REGISTRY_RESOURCE_ID.')
param containerRegistryResourceId string = ''

@description('Kubernetes version auto-upgrade channel. Optional: AKS_UPGRADE_CHANNEL.')
@allowed([
  'none'
  'patch'
  'stable'
  'rapid'
  'node-image'
])
param upgradeChannel string = 'patch'

@description('Node OS auto-upgrade channel. Optional: AKS_NODE_OS_UPGRADE_CHANNEL.')
@allowed([
  'None'
  'Unmanaged'
  'SecurityPatch'
  'NodeImage'
])
param nodeOsUpgradeChannel string = 'NodeImage'

@description('Run the automatic upgrades only inside a weekly maintenance window. Optional: AKS_ENABLE_MAINTENANCE_WINDOW.')
param enableMaintenanceWindow bool = true

@description('Day of the weekly maintenance window. Optional: AKS_MAINTENANCE_DAY.')
@allowed([
  'Monday'
  'Tuesday'
  'Wednesday'
  'Thursday'
  'Friday'
  'Saturday'
  'Sunday'
])
param maintenanceDay string = 'Sunday'

@description('Start time of the maintenance window, HH:mm. Optional: AKS_MAINTENANCE_START_TIME.')
param maintenanceStartTime string = '00:00'

@description('Length of the maintenance window in hours (4-24). Optional: AKS_MAINTENANCE_DURATION_HOURS.')
@minValue(4)
@maxValue(24)
param maintenanceDurationHours int = 4

@description('UTC offset of the maintenance window, for example +00:00 or -05:00. Optional: AKS_MAINTENANCE_UTC_OFFSET.')
param maintenanceUtcOffset string = '+00:00'

@description('Image cleaner: removes unused, vulnerable images from the nodes. Optional: AKS_ENABLE_IMAGE_CLEANER.')
param enableImageCleaner bool = true

@description('Image cleaner interval in hours (24-2160). Optional: AKS_IMAGE_CLEANER_INTERVAL_HOURS.')
@minValue(24)
@maxValue(2160)
param imageCleanerIntervalHours int = 168

@description('Azure Key Vault Secrets Store CSI driver add-on, with secret rotation. Optional: AKS_ENABLE_KEY_VAULT_SECRETS_PROVIDER.')
param enableKeyVaultSecretsProvider bool = true

@description('Azure Policy add-on (Gatekeeper). Optional: AKS_ENABLE_AZURE_POLICY.')
param enableAzurePolicy bool = true

@description('Microsoft Defender for Containers sensor, reporting to diagnosticWorkspaceId (required). Optional: AKS_ENABLE_DEFENDER.')
param enableDefender bool = false

@description('Control-plane log categories sent to Log Analytics. Optional: AKS_DIAGNOSTIC_LOG_CATEGORIES.')
param diagnosticLogCategories string[] = [
  'kube-audit-admin'
  'guard'
  'cluster-autoscaler'
]

@description('Resource ID of a Log Analytics workspace for control-plane logs, metrics and Defender. Empty: no diagnostic settings. Optional: LOG_ANALYTICS_WORKSPACE_ID.')
param diagnosticWorkspaceId string = ''

@description('Tags. Must contain owner, cost-center and data-class; env and workload are added here.')
param tags object

var resourceTags = union(tags, { env: environmentName, workload: workload })
var clusterName = 'aks-pike-${purpose}-${environmentName}'
var identityName = 'id-aks-pike-${purpose}-${environmentName}'
var nodeResourceGroupName = 'rg-${workload}-${environmentName}-aks-${purpose}'
var subnetName = 'snet-${purpose}-aks'
var vnetName = 'vnet-pike-${environmentName}'

// Node subnet: the existing one, or snet-<purpose>-aks created in vnet-pike-<env> of this resource group.
// /subscriptions/<sub>/resourceGroups/<rg>/providers/Microsoft.Network/virtualNetworks/<vnet>/subnets/<subnet>
var useExistingSubnet = !empty(subnetId)
var createSubnet = !useExistingSubnet && !empty(subnetAddressPrefix)
var subnetIdParts = split(subnetId, '/')
var nodeSubnetId = useExistingSubnet ? subnetId : '${vnet.id}/subnets/${subnetName}'
var subnetSubscriptionId = useExistingSubnet ? subnetIdParts[2] : subscription().subscriptionId
var subnetResourceGroupName = useExistingSubnet ? subnetIdParts[4] : resourceGroup().name
var subnetVnetName = useExistingSubnet ? subnetIdParts[8] : vnetName
var subnetShortName = useExistingSubnet ? last(subnetIdParts) : subnetName

// The API server takes CIDR notation only, so a bare address becomes /32.
var authorizedRanges = [for range in authorizedIpRanges: contains(range, '/') ? range : '${range}/32']
var useDefender = enableDefender && !empty(diagnosticWorkspaceId)
var useRegistry = !empty(containerRegistryResourceId)
var registryIdParts = split(containerRegistryResourceId, '/')

// Maintenance windows only for the channels that are on (a schedule for a channel that is off is rejected).
var maintenanceConfigNames = concat(
  enableMaintenanceWindow && upgradeChannel != 'none' ? ['aksManagedAutoUpgradeSchedule'] : [],
  enableMaintenanceWindow && contains(['NodeImage', 'SecurityPatch'], nodeOsUpgradeChannel)
    ? ['aksManagedNodeOSUpgradeSchedule']
    : []
)

resource vnet 'Microsoft.Network/virtualNetworks@2025-07-01' existing = {
  name: vnetName
}

// Written on every run with the same prefix, NAT gateway and route table, so a re-run changes nothing. With the CNI
// overlay AKS does not change the subnet itself.
resource nodeSubnet 'Microsoft.Network/virtualNetworks/subnets@2025-07-01' = if (createSubnet) {
  parent: vnet
  name: subnetName
  properties: {
    addressPrefix: subnetAddressPrefix
    natGateway: outboundType == 'userAssignedNATGateway' && !empty(natGatewayResourceId) ? { id: natGatewayResourceId } : null
    routeTable: outboundType == 'userDefinedRouting' && !empty(routeTableResourceId) ? { id: routeTableResourceId } : null
  }
}

resource controlPlane 'Microsoft.ManagedIdentity/userAssignedIdentities@2024-11-30' = {
  name: identityName
  location: location
  tags: resourceTags
}

// AKS checks at creation that its identity may join the subnet, so this grant comes first. The subnet may sit in
// another resource group or subscription, hence the module.
module subnetAccess 'aksSubnetAccess.bicep' = {
  name: take('aks-subnet-access-${clusterName}', 64)
  scope: resourceGroup(subnetSubscriptionId, subnetResourceGroupName)
  params: {
    virtualNetworkName: subnetVnetName
    subnetName: subnetShortName
    principalId: controlPlane.properties.principalId
    identityResourceId: controlPlane.id
    clusterName: clusterName
  }
  dependsOn: [
    nodeSubnet
  ]
}

resource cluster 'Microsoft.ContainerService/managedClusters@2026-06-01' = {
  name: clusterName
  location: location
  tags: resourceTags
  sku: {
    name: 'Base'
    tier: skuTier
  }
  identity: {
    type: 'UserAssigned'
    userAssignedIdentities: {
      '${controlPlane.id}': {}
    }
  }
  properties: {
    kubernetesVersion: empty(kubernetesVersion) ? null : kubernetesVersion
    dnsPrefix: clusterName
    nodeResourceGroup: nodeResourceGroupName
    // Entra ID sign-in and Azure RBAC; with disableLocalAccounts no certificate kubeconfig exists.
    enableRBAC: true
    disableLocalAccounts: disableLocalAccounts
    aadProfile: {
      managed: true
      enableAzureRBAC: true
      adminGroupObjectIDs: adminGroupObjectIds
    }
    agentPoolProfiles: [
      {
        name: 'system'
        mode: 'System'
        type: 'VirtualMachineScaleSets'
        osType: 'Linux'
        osSKU: empty(systemNodeOsSku) ? null : systemNodeOsSku
        vmSize: systemNodeVmSize
        enableAutoScaling: true
        count: systemNodeMinCount
        minCount: systemNodeMinCount
        maxCount: systemNodeMaxCount
        maxPods: maxPods
        availabilityZones: empty(availabilityZones) ? null : availabilityZones
        vnetSubnetID: nodeSubnetId
        enableNodePublicIP: false
        tags: resourceTags
      }
    ]
    // Pods and services use ranges outside the VNet; only the nodes take addresses in the subnet.
    networkProfile: {
      networkPlugin: 'azure'
      networkPluginMode: 'overlay'
      networkDataplane: networkDataplane
      networkPolicy: networkPolicy
      podCidr: podCidr
      serviceCidr: serviceCidr
      dnsServiceIP: dnsServiceIp
      outboundType: outboundType
      loadBalancerSku: 'standard'
    }
    apiServerAccessProfile: privateCluster
      ? {
          enablePrivateCluster: true
          privateDNSZone: 'system'
        }
      : {
          enablePrivateCluster: false
          authorizedIPRanges: authorizedRanges
        }
    autoUpgradeProfile: {
      upgradeChannel: upgradeChannel
      nodeOSUpgradeChannel: nodeOsUpgradeChannel
    }
    oidcIssuerProfile: {
      enabled: true
    }
    securityProfile: {
      workloadIdentity: {
        enabled: true
      }
      imageCleaner: {
        enabled: enableImageCleaner
        intervalHours: imageCleanerIntervalHours
      }
      defender: useDefender
        ? {
            logAnalyticsWorkspaceResourceId: diagnosticWorkspaceId
            securityMonitoring: {
              enabled: true
            }
          }
        : null
    }
    addonProfiles: {
      azureKeyvaultSecretsProvider: {
        enabled: enableKeyVaultSecretsProvider
        config: enableKeyVaultSecretsProvider
          ? {
              enableSecretRotation: 'true'
              rotationPollInterval: '2m'
            }
          : null
      }
      azurepolicy: {
        enabled: enableAzurePolicy
      }
    }
  }
  dependsOn: [
    subnetAccess
  ]
}

// Automatic upgrades run only inside the window. One write at a time: AKS accepts one operation per cluster.
@batchSize(1)
resource maintenance 'Microsoft.ContainerService/managedClusters/maintenanceConfigurations@2026-06-01' = [
  for configName in maintenanceConfigNames: {
    parent: cluster
    name: configName
    properties: {
      maintenanceWindow: {
        schedule: {
          weekly: {
            intervalWeeks: 1
            dayOfWeek: maintenanceDay
          }
        }
        durationHours: maintenanceDurationHours
        startTime: maintenanceStartTime
        utcOffset: maintenanceUtcOffset
      }
    }
  }
]

// User node pools after the maintenance windows, one at a time (AKS accepts one operation per cluster).
@batchSize(1)
resource userPools 'Microsoft.ContainerService/managedClusters/agentPools@2026-06-01' = [
  for pool in userNodePools: {
    parent: cluster
    name: pool.name
    properties: {
      mode: 'User'
      type: 'VirtualMachineScaleSets'
      osType: 'Linux'
      osSKU: empty(pool.?osSku ?? '') ? null : pool.osSku
      vmSize: pool.vmSize
      enableAutoScaling: true
      count: pool.minCount
      minCount: pool.minCount
      maxCount: pool.maxCount
      maxPods: pool.?maxPods ?? maxPods
      availabilityZones: empty(pool.?availabilityZones ?? availabilityZones) ? null : (pool.?availabilityZones ?? availabilityZones)
      vnetSubnetID: nodeSubnetId
      enableNodePublicIP: false
      nodeLabels: pool.?nodeLabels ?? {}
      nodeTaints: pool.?nodeTaints ?? []
      tags: resourceTags
    }
    dependsOn: [
      maintenance
    ]
  }
]

// AKS creates the kubelet identity, so the assignment is named after the cluster ID (known at the start).
module registryAccess 'aksRegistryAccess.bicep' = if (useRegistry) {
  name: take('aks-acrpull-${clusterName}', 64)
  scope: resourceGroup(useRegistry ? registryIdParts[2] : subscription().subscriptionId, useRegistry ? registryIdParts[4] : resourceGroup().name)
  params: {
    registryName: last(registryIdParts)
    principalId: cluster.properties.identityProfile.kubeletidentity.objectId
    clusterResourceId: cluster.id
  }
}

// Resource-specific tables (Dedicated). kube-audit is not in the default list: it is the highest-volume category.
resource clusterDiagnostics 'Microsoft.Insights/diagnosticSettings@2021-05-01-preview' = if (!empty(diagnosticWorkspaceId)) {
  name: 'diag-${clusterName}'
  scope: cluster
  properties: {
    workspaceId: diagnosticWorkspaceId
    logAnalyticsDestinationType: 'Dedicated'
    logs: [
      for category in diagnosticLogCategories: {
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

output deployedResourceId string = cluster.id
output deployedResourceName string = cluster.name
@description('OIDC issuer URL, for the federated credentials of workload identities.')
output oidcIssuerUrl string = cluster.properties.oidcIssuerProfile.issuerURL
@description('Object ID of the kubelet identity (AcrPull, Key Vault access for the CSI driver).')
output kubeletIdentityObjectId string = cluster.properties.identityProfile.kubeletidentity.objectId
@description('Resource ID of the control-plane user-assigned identity.')
output controlPlaneIdentityId string = controlPlane.id
@description('Principal ID of the control-plane identity.')
output controlPlaneIdentityPrincipalId string = controlPlane.properties.principalId
@description('Resource group AKS created for the nodes.')
output nodeResourceGroupName string = nodeResourceGroupName
@description('Resource ID of the node subnet.')
output nodeSubnetId string = nodeSubnetId
@description('API server FQDN (private FQDN for a private cluster).')
output apiServerFqdn string = privateCluster ? (cluster.properties.?privateFQDN ?? '') : (cluster.properties.?fqdn ?? '')
