# ☸️ Azure Kubernetes Service module — `aks.bicep`

Creates an **AKS cluster** `aks-pike-<purpose>-<env>`. It merges Srinadh's and Joel's reference implementations; the comparison is in [Reference analysis](#reference-analysis). Key properties:
- **Sign-in:** Entra ID with Azure RBAC; local accounts are off.
- **Network:** Azure CNI overlay with the Cilium data plane.
- **Identity:** a user-assigned control-plane identity.
- **System pool:** an autoscaling pool, plus optional user pools.
- **Upgrades:** automatic, inside a weekly maintenance window.
- **Add-ons:** workload identity, Key Vault CSI driver, Azure Policy, image cleaner, optional Defender and diagnostics.

The nodes use **an existing subnet** (`AKS.subnetId`) or **`snet-<purpose>-aks`**, which the module creates in `vnet-pike-<env>`. With an existing subnet, the workflow creates no VNet and no subnet.

| | |
|---|---|
| **Files** | [aks.bicep](aks.bicep) (deployed by the workflow) → [aksSubnetAccess.bicep](aksSubnetAccess.bicep) (subnet's resource group) and [aksRegistryAccess.bicep](aksRegistryAccess.bicep) (registry's resource group) |
| **Azure resources** | `Microsoft.ContainerService/managedClusters@2026-06-01` (+ `maintenanceConfigurations`, `agentPools`); `Microsoft.ManagedIdentity/userAssignedIdentities@2024-11-30`; `Microsoft.Network/virtualNetworks/subnets@2025-07-01` (optional); `Microsoft.Authorization/roleAssignments@2022-04-01`; `Microsoft.Insights/diagnosticSettings` (optional) |
| **Deployment scope** | Resource group `rg-<workload>-<env>`; role assignments in the subnet's and the registry's resource groups (any subscription) |
| **`input.json` key** | `resourceTargets.aks` |
| **Names** | `aks-pike-<purpose>-<env>` (also the API server DNS prefix), `id-aks-pike-<purpose>-<env>`, node resource group `rg-<workload>-<env>-aks-<purpose>`, `snet-<purpose>-aks`, `diag-aks-pike-<purpose>-<env>` |
| **References** | Srinadh's eaas `modules/aks.bicep` (base) + Joel's Pike-Platform `modules/aks/main.bicep` (AVM managed-cluster 0.9.0) |
| **Status** | Builds and lints clean; offline snapshots checked; not deployed to Azure in this task |

## 1. Overview

| Decision | Behaviour |
|---|---|
| Node subnet | `AKS.subnetId` set: that subnet (any resource group or subscription). Empty: `snet-<purpose>-aks` from `AKS.subnetAddressPrefix` in `vnet-pike-<env>`. One of the two is required (checked before deployment) |
| VNet | `vnet-pike-<env>` is a conditional prerequisite: deployed first only when the module creates the subnet; skipped (*not needed*) when `AKS.subnetId` is set |
| Egress | `loadBalancer` (default), `userAssignedNATGateway` or `userDefinedRouting`; fixed at creation |
| API server | Public, limited to `AKS.authorizedIpRanges`, or private (`AKS.privateCluster`, system-managed private DNS zone) |
| Access | Entra ID + Azure RBAC only (`disableLocalAccounts` = true by default); `AKS.adminGroupObjectIds` get cluster-admin |
| Upgrades | Kubernetes `patch` channel and node OS `NodeImage` channel, both only inside the weekly maintenance window |

The cluster runs **no workloads** after deployment. Applications are deployed by their own pipelines (GitOps or kubectl/Helm with workload identity).

## 2. Architecture diagram

```mermaid
flowchart LR
    subgraph GH["GitHub Actions · deploy.yml"]
      PLAN["Plan<br/>aks = yes"]
    end
    subgraph RG["rg-&lt;workload&gt;-&lt;env&gt;"]
      ID["id-aks-pike-&lt;purpose&gt;-&lt;env&gt;<br/>control-plane identity"]
      AKS["aks-pike-&lt;purpose&gt;-&lt;env&gt;<br/>system pool (autoscaling)"]
      MC["Maintenance windows<br/>auto-upgrade · node OS"]
      UP["User node pools<br/>AKS.userNodePools"]
      subgraph VNET["vnet-pike-&lt;env&gt; · skipped when AKS.subnetId is set"]
        SN["snet-&lt;purpose&gt;-aks<br/>AKS.subnetAddressPrefix"]
      end
    end
    subgraph NRG["rg-&lt;workload&gt;-&lt;env&gt;-aks-&lt;purpose&gt; · created and owned by AKS"]
      NODES["Node scale sets<br/>kubelet identity · load balancer"]
    end
    subgraph EXT["Existing resources (any resource group / subscription)"]
      ESN["Node subnet<br/>AKS.subnetId"]
      ACR["Container registry<br/>AKS.containerRegistryResourceId"]
      EGR["NAT gateway / route table<br/>AKS.natGatewayResourceId · routeTableResourceId"]
      LAW["Log Analytics<br/>LOG_ANALYTICS_WORKSPACE_ID"]
    end
    PLAN --> AKS
    ID -->|Network Contributor| SN
    ID -.->|Network Contributor| ESN
    ID --> AKS
    AKS --> MC
    AKS --> UP
    AKS --> NODES
    NODES -.->|AcrPull| ACR
    EGR -.->|attached to| SN
    AKS -.->|logs · metrics · Defender| LAW
    class PLAN gh
    class SN,VNET pre
    class ID,AKS main
    class MC,UP,NODES made
    class ESN,ACR,EGR,LAW opt
    classDef gh fill:#ede9fe,stroke:#7c3aed,color:#2e1065
    classDef pre fill:#fef3c7,stroke:#d97706,color:#78350f
    classDef main fill:#dbeafe,stroke:#2563eb,color:#172554,stroke-width:2px
    classDef made fill:#dcfce7,stroke:#16a34a,color:#14532d
    classDef opt fill:#f3f4f6,stroke:#6b7280,color:#374151,stroke-dasharray:4 3
```

**Key:** 🟪 workflow · 🟨 created only when the module creates the subnet · 🟦 this module · 🟩 created with the cluster · ⬜ dashed = optional existing resources, used only when their variable is set.

## 3. Resource types

| Resource | API version | Created when |
|---|---|---|
| `Microsoft.ContainerService/managedClusters` | 2026-06-01 | Always |
| `Microsoft.ContainerService/managedClusters/maintenanceConfigurations` | 2026-06-01 | `enableMaintenanceWindow` = true and the channel is on (`aksManagedAutoUpgradeSchedule` unless `upgradeChannel` = `none`; `aksManagedNodeOSUpgradeSchedule` for `NodeImage` / `SecurityPatch`) |
| `Microsoft.ContainerService/managedClusters/agentPools` | 2026-06-01 | One per `userNodePools` item |
| `Microsoft.ManagedIdentity/userAssignedIdentities` | 2024-11-30 | Always (control-plane identity) |
| `Microsoft.Network/virtualNetworks/subnets` | 2025-07-01 | `subnetId` empty and `subnetAddressPrefix` set |
| `Microsoft.Authorization/roleAssignments` | 2022-04-01 | Always: Network Contributor on the node subnet. With `containerRegistryResourceId`: AcrPull on the registry |
| `Microsoft.Insights/diagnosticSettings` | 2021-05-01-preview | `LOG_ANALYTICS_WORKSPACE_ID` set |
| `Microsoft.Network/virtualNetworks`, `Microsoft.ContainerRegistry/registries` | 2025-07-01, 2025-11-01 | **Read only** (`existing`) |

`managedClusters@2026-06-01` is the version Srinadh's module uses. It is a stable (non-preview) version, and Bicep 0.49.2 has its types, so the build checks every property. Joel's module inherits whatever version AVM `managed-cluster:0.9.0` pins.

## 4. Supported features

| Feature | Detail |
|---|---|
| Identity and access | User-assigned control-plane identity; Entra ID integration with Azure RBAC; local accounts off (configurable); optional admin groups |
| Networking | Azure CNI overlay; Cilium data plane and policy (or `azure` data plane with `azure` / `calico` / `none` policy); pod and service CIDRs outside the VNet; no node public IPs |
| Egress | Standard load balancer, user-assigned NAT gateway or user-defined routing (firewall) |
| API server | Authorized IP ranges (a bare IP becomes /32) or private cluster |
| Node pools | System pool with autoscaler (min/max, VM size, OS SKU, max pods, zones); optional Linux user pools with labels and taints |
| Upgrades | `upgradeChannel` (`none` / `patch` / `stable` / `rapid` / `node-image`), `nodeOsUpgradeChannel` (`None` / `Unmanaged` / `SecurityPatch` / `NodeImage`), weekly maintenance window (day, start, duration, UTC offset) |
| Workloads | OIDC issuer + workload identity; Key Vault Secrets Store CSI driver with rotation (2 min) |
| Governance and security | Azure Policy add-on; image cleaner (interval configurable); Microsoft Defender for Containers (optional) |
| Registry | AcrPull for the kubelet identity on a registry in any resource group or subscription |
| Diagnostics | Control-plane log categories (default `kube-audit-admin`, `guard`, `cluster-autoscaler`) and all metrics, resource-specific tables |

## 5. Parameters

### `input.json`

| Key | Value |
|---|---|
| `resourceTargets.aks` | `"yes"` deploys the cluster; `"no"` (default) skips it |

### GitHub Environment variable `AKS` (one JSON object)

| Key | Required | Default (dev proposal) | Notes |
|---|---|---|---|
| `skuTier` | Yes | `"Free"` | `Free` / `Standard` / `Premium`. Standard (uptime SLA) for prod; the workflow warns on Free in prod |
| `systemNodeVmSize` | Yes | `"Standard_D2s_v5"` | At least 2 vCPU / 4 GiB |
| `kubernetesVersion` | Optional | `""` | Minor version, for example `1.33`. Empty: the AKS default at creation. A patch version is warned about (the patch channel moves forward and AKS refuses a downgrade) |
| `systemNodeMinCount` / `systemNodeMaxCount` | Optional | `1` / `3` | Autoscaler range; min ≤ max is checked |
| `systemNodeOsSku` | Optional | `""` | `AzureLinux`, `Ubuntu`; empty = AKS default |
| `maxPods` | Optional | `250` | 10-250 |
| `availabilityZones` | Optional | `[]` | `["1","2","3"]`; fixed at pool creation |
| `userNodePools` | Optional | `[]` | `[{"name":"apps","vmSize":"Standard_D4s_v5","minCount":1,"maxCount":3,"osSku":"","maxPods":250,"availabilityZones":[],"nodeLabels":{},"nodeTaints":[]}]`; name 1-12 lowercase letters/digits starting with a letter, unique, not `system` (checked) |
| `subnetId` | Optional | `""` | Existing node subnet resource ID |
| `subnetAddressPrefix` | Optional* | `"10.40.16.0/24"` | `snet-<purpose>-aks`; *required when `subnetId` is empty* |
| `networkDataplane` / `networkPolicy` | Optional | `"cilium"` / `"cilium"` | Cilium policy needs the Cilium data plane |
| `podCidr` / `serviceCidr` / `dnsServiceIp` | Optional | `"10.244.0.0/16"` / `"172.16.0.0/16"` / `"172.16.0.10"` | Must not overlap the VNet or connected networks; DNS IP inside the service CIDR (checked) |
| `outboundType` | Optional | `"loadBalancer"` | `userAssignedNATGateway` / `userDefinedRouting`; fixed at creation |
| `natGatewayResourceId` / `routeTableResourceId` | Optional | `""` | Attached to the subnet this module creates, for the matching outbound type |
| `privateCluster` | Optional | `false` | Fixed at creation |
| `authorizedIpRanges` | Optional | `[]` | Public API server only. Empty = any source (notice; warning in prod) |
| `disableLocalAccounts` | Optional | `true` | |
| `adminGroupObjectIds` | Optional | `[]` | Entra ID group object IDs (GUIDs) |
| `containerRegistryResourceId` | Optional | `""` | AcrPull for the kubelet identity |
| `upgradeChannel` / `nodeOsUpgradeChannel` | Optional | `"patch"` / `"NodeImage"` | |
| `enableMaintenanceWindow`, `maintenanceDay`, `maintenanceStartTime`, `maintenanceDurationHours`, `maintenanceUtcOffset` | Optional | `true`, `"Sunday"`, `"00:00"`, `4`, `"+00:00"` | Format of time and offset checked |
| `enableImageCleaner` / `imageCleanerIntervalHours` | Optional | `true` / `168` | 24-2160 hours |
| `enableKeyVaultSecretsProvider` / `enableAzurePolicy` | Optional | `true` / `true` | |
| `enableDefender` | Optional | `false` | Needs `LOG_ANALYTICS_WORKSPACE_ID` |
| `diagnosticLogCategories` | Optional | `["kube-audit-admin","guard","cluster-autoscaler"]` | Joel's wider list adds `kube-apiserver`, `kube-controller-manager`, `kube-scheduler` |

Shared: `RESOURCE_TAGS` (required) and `LOG_ANALYTICS_WORKSPACE_ID` (optional; diagnostics and Defender). The workflow passes `environmentName`, `workload`, `location` and `purpose` from `input.json`.

### To Add Now (GitHub Environment `dev`)

| S.No | GitHub Variable | Value |
|---|---|---|
| 1 | `AZURE_CONTEXT` | already in *To Add Now* (row 2) |
| 2 | `VIRTUAL_NETWORK` | already in *To Add Now* (row 3); needed while `AKS.subnetId` is empty |
| 3 | `AKS` | row 41 of [Dev_Environment_Variables.md](../../docs/Dev_Environment_Variables.md) |

No secrets: sign-in uses the existing `AZURE_CLIENT_ID`, `AZURE_TENANT_ID` and `AZURE_SUBSCRIPTION_ID`.

## 6. Outputs

| Output | Description |
|---|---|
| `deployedResourceId` / `deployedResourceName` | The cluster |
| `oidcIssuerUrl` | OIDC issuer, for the federated credentials of workload identities |
| `kubeletIdentityObjectId` | Kubelet identity (AcrPull; grant it Key Vault access for the CSI driver) |
| `controlPlaneIdentityId` / `controlPlaneIdentityPrincipalId` | Control-plane identity |
| `nodeResourceGroupName` | `rg-<workload>-<env>-aks-<purpose>` |
| `nodeSubnetId` | Node subnet |
| `apiServerFqdn` | API server FQDN (private FQDN for a private cluster) |

## 7. Dependencies

| Dependency | Type | Detail |
|---|---|---|
| Resource group | Required, added automatically | `rg-<workload>-<env>` |
| Virtual network | Required, conditional | Catalogue `requires: virtualNetwork` with `prerequisiteConditions: { virtualNetwork: { unlessSet: [AKS_SUBNET_ID] } }`. Empty ID: `vnet-pike-<env>` is deployed first, and a failed VNet blocks AKS. ID set: the VNet entry is skipped as not needed. A VNet failure (when `virtualNetwork` is `yes` for other reasons) does not block AKS |
| NAT gateway, route table, container registry | Ordering, blocking only when used | `after: natGateway, routeTable, containerRegistry` with `onlyIfSet` on `AKS_NAT_GATEWAY_RESOURCE_ID`, `AKS_ROUTE_TABLE_RESOURCE_ID`, `AKS_CONTAINER_REGISTRY_RESOURCE_ID`. When one of them is in the same plan and fails, AKS is blocked only if its ID variable is set |
| Log Analytics workspace | Optional | `LOG_ANALYTICS_WORKSPACE_ID` |

A failed AKS entry blocks nothing else in the plan.

## 8. Networking requirements

| Rule | Detail |
|---|---|
| Node subnet | Only the nodes take addresses (overlay). `/24` gives about 250 nodes; size for max nodes of all pools plus upgrade surge |
| Same region | The node subnet must be in the cluster's region |
| Pod / service CIDRs | `podCidr` and `serviceCidr` must not overlap the VNet, peered networks or on-premises ranges. Defaults `10.244.0.0/16` and `172.16.0.0/16` are outside `10.40.0.0/16` |
| `loadBalancer` egress | AKS creates a Standard load balancer and public IP in the node resource group |
| `userAssignedNATGateway` | The node subnet must have a NAT gateway: set `natGatewayResourceId` when the module creates the subnet, or attach it to the existing subnet beforehand |
| `userDefinedRouting` | The node subnet needs a route table with `0.0.0.0/0` to a firewall that allows the AKS required egress |
| Private cluster | API server reachable only from the VNet and connected networks; system-managed private DNS zone in the node resource group |
| Subnet permission | The control-plane identity gets Network Contributor on the subnet **before** the cluster is created (AKS checks this) |

## 9. Security considerations

- **Sign-in:** Entra ID only, with Azure RBAC for Kubernetes authorization. No local admin kubeconfig while `disableLocalAccounts` is true.
- **Workloads:** workload identity and the Key Vault CSI driver let pods use Azure and secrets without stored credentials.
- **Policy:** the Azure Policy add-on (Gatekeeper) applies the subscription's AKS policy assignments inside the cluster.
- **Images:** the image cleaner removes unused, vulnerable images from the nodes.
- **Defender:** Defender for Containers is optional and reports to the workspace.
- **Nodes:** no node public IPs. API server exposure is limited by authorized ranges or a private cluster.
- **Audit:** the audit logs `kube-audit-admin` and `guard` go to Log Analytics.
- **Configuration:** no secrets, subscription, tenant or client IDs are in the template; everything comes from the `AKS` variable.

## 10. Managed identity requirements

| Identity | Created by | Used for |
|---|---|---|
| `id-aks-pike-<purpose>-<env>` (user-assigned) | This module | Control plane: joins the node subnet, manages load balancers and public IPs. Granted **Network Contributor** on the node subnet |
| Kubelet identity | AKS, in the node resource group | Image pulls: **AcrPull** on `containerRegistryResourceId` (this module). Grant Key Vault Secrets User yourself when pods use the CSI driver |
| Workload identities | Application teams | Federated with `oidcIssuerUrl`; not created here |

## 11. Azure permissions

| Who | Scope | Permission |
|---|---|---|
| Workflow identity | `rg-<workload>-<env>` | Create the cluster, identity, subnet and diagnostic settings (the existing deployment role) |
| Workflow identity | Node subnet (its resource group, any subscription) | Role-assignment write, to grant Network Contributor (for example Role Based Access Control Administrator or User Access Administrator, limited to that scope) |
| Workflow identity | Container registry (when set) | Role-assignment write, to grant AcrPull |
| Workflow identity | VNet resource group | Subnet write when the module creates `snet-<purpose>-aks`; subnet join for an existing subnet |
| People | Cluster | **Azure Kubernetes Service Cluster User Role** to get a kubeconfig, plus an **Azure Kubernetes Service RBAC** role (Reader / Writer / Admin / Cluster Admin) through `accessRequests` / PIM. Or membership of a group in `adminGroupObjectIds` |

## 12. Deployment sequence

Plan order: `resourceGroup` *(auto)* → `routeTable` / `natGateway` *(when `yes`)* → `virtualNetwork` *(auto; skipped when not needed)* → … → `containerRegistry` *(when `yes`)* → **`aks`**.

Inside the module:
1. `snet-<purpose>-aks` (only when created here, with NAT gateway or route table)
2. `id-aks-pike-<purpose>-<env>`
3. Network Contributor on the node subnet
4. The cluster (the longest step)
5. Maintenance windows, one at a time
6. User node pools, one at a time (AKS accepts one operation per cluster)
7. AcrPull on the registry
8. Diagnostic settings

## 13. Example configuration

`input.json`:

```json
"resourceTargets": { "aks": "yes" }
```

`AKS` for dev (new subnet in `vnet-pike-dev`, public API server):

```json
{"skuTier":"Free","systemNodeVmSize":"Standard_D2s_v5","kubernetesVersion":"","systemNodeMinCount":1,"systemNodeMaxCount":3,"systemNodeOsSku":"","maxPods":250,"availabilityZones":[],"userNodePools":[],"subnetId":"","subnetAddressPrefix":"10.40.16.0/24","networkDataplane":"cilium","networkPolicy":"cilium","podCidr":"10.244.0.0/16","serviceCidr":"172.16.0.0/16","dnsServiceIp":"172.16.0.10","outboundType":"loadBalancer","natGatewayResourceId":"","routeTableResourceId":"","privateCluster":false,"authorizedIpRanges":[],"disableLocalAccounts":true,"adminGroupObjectIds":[],"containerRegistryResourceId":"","upgradeChannel":"patch","nodeOsUpgradeChannel":"NodeImage","enableMaintenanceWindow":true,"maintenanceDay":"Sunday","maintenanceStartTime":"00:00","maintenanceDurationHours":4,"maintenanceUtcOffset":"+00:00","enableImageCleaner":true,"imageCleanerIntervalHours":168,"enableKeyVaultSecretsProvider":true,"enableAzurePolicy":true,"enableDefender":false,"diagnosticLogCategories":["kube-audit-admin","guard","cluster-autoscaler"]}
```

A production-style cluster with these settings:
- an existing subnet with a NAT gateway (no VNet or subnet created);
- a private API server;
- three zones and a user pool;
- an admin group, an AcrPull registry and Defender.

Keys left out take the module defaults.

```json
{"skuTier":"Standard","systemNodeVmSize":"Standard_D4ds_v5","kubernetesVersion":"1.33","systemNodeMinCount":3,"systemNodeMaxCount":5,"availabilityZones":["1","2","3"],"userNodePools":[{"name":"apps","vmSize":"Standard_D4ds_v5","minCount":2,"maxCount":6}],"subnetId":"/subscriptions/<subscription-id>/resourceGroups/<network-rg>/providers/Microsoft.Network/virtualNetworks/<vnet>/subnets/<aks-subnet>","outboundType":"userAssignedNATGateway","privateCluster":true,"adminGroupObjectIds":["<entra-group-object-id>"],"containerRegistryResourceId":"/subscriptions/<subscription-id>/resourceGroups/<rg>/providers/Microsoft.ContainerRegistry/registries/<registry>","enableDefender":true}
```

## 14. Limitations

- **Container insights is not deployed.** Joel's reference turns it on through AVM. It needs the Azure Monitor agent add-on plus a data collection rule and association; this is a follow-up.
- **Linux node pools only.** No Windows pools, no spot pools, no GPU-specific settings.
- **Fixed at creation:** outbound type, private cluster, node resource group name, pool zones and the overlay CIDRs. Changing them means recreating the cluster.
- **Private cluster:** only the system-managed private DNS zone; no bring-your-own zone and no API server VNet integration.
- **One maintenance schedule** applies to both upgrade channels.
- **Node count:** each run sends `count` = the minimum node count, as Srinadh's module does. The autoscaler manages the actual count between min and max.
- **No add-ons beyond the cluster:** no ingress controller, GitOps (Flux) or KEDA. Applications and cluster bootstrap belong to their own pipelines (Joel's design).
- **Not deployed in Azure** in this task. Quotas (vCPU per VM family) and regional availability of the VM sizes are checked by Azure at deployment.

## 15. Troubleshooting

| Symptom | Cause and fix |
|---|---|
| Plan fails: "AKS needs AKS.subnetId … or AKS.subnetAddressPrefix" | Set one of them |
| Error that the cluster identity has no permission on the subnet (`LinkedAuthorizationFailed` or a subnet-join message) | The workflow identity could not create the Network Contributor assignment on the subnet's scope. Grant it role-assignment write there |
| `QuotaExceeded` for a VM family | Request quota in the region, or pick another `systemNodeVmSize` |
| Error about overlapping address ranges | `podCidr` / `serviceCidr` overlaps the VNet or a peered network. Choose other ranges (creation-time only) |
| AKS refuses the Kubernetes version | Use a version the region offers (`az aks get-versions`). Never a lower patch than the running one; use the minor version |
| `OperationNotAllowed` / another operation in progress | AKS runs one operation per cluster. Wait for the running upgrade or scale and re-run |
| Outbound type error with `userAssignedNATGateway` / `userDefinedRouting` | The node subnet has no NAT gateway / no default route. Attach it, or set `natGatewayResourceId` / `routeTableResourceId` for the subnet the module creates |
| `kubectl` cannot reach the API server | The caller's IP is not in `authorizedIpRanges`, or the cluster is private and the caller is outside the network |
| `kubectl` returns *Forbidden* | The user has no AKS RBAC role. Grant one through access requests or add the user's group to `adminGroupObjectIds` |
| Defender warning in the plan | `enableDefender` needs `LOG_ANALYTICS_WORKSPACE_ID` |

## Reference analysis

### Sources

| Field | Srinadh | Joel |
|---|---|---|
| **Repository** | `PikeElectric-KVN/eaas` (read-only clone, commit `ec22931`) | `PikeElectric-KVN/Pike-Platform` (read-only clone, commit `92a8508`) |
| **Original path** | `modules/aks.bicep` (+ `environments/<env>.bicep` for values, `modules/network.bicep` for `snet-aks`) | `modules/aks/main.bicep` (+ `main.tests.bicepparam`) |
| **Implementation** | Native resources, API 2026-06-01 | Wrapper around AVM `br/public:avm/res/container-service/managed-cluster:0.9.0` |

### Comparison and integration decisions

| Aspect | Srinadh | Joel | Final module |
|---|---|---|---|
| Control-plane identity | User-assigned, Network Contributor on the subnet before the cluster | System-assigned | **Srinadh**: user-assigned; the grant also works across resource groups and subscriptions |
| Sign-in | Entra ID + Azure RBAC, local accounts off | Local accounts off; Entra ID profile left open (admin groups undecided) | **Srinadh** + configurable admin groups |
| CNI | Overlay, Cilium data plane and policy | Azure CNI, `azure` network policy | **Srinadh** by default; data plane and policy configurable |
| Egress | NAT gateway (fixed) | AVM default (load balancer) | Configurable; default `loadBalancer` so dev needs no NAT gateway |
| API server | Authorized ranges (never empty) or private | Public; authorized ranges pending | **Srinadh**; the workflow flags an empty list |
| SKU tier | Parameter (Free in dev) | Standard in prod, Free elsewhere | Parameter; **Joel's** rule as a prod warning |
| Kubernetes version | Required minor version | AVM default | Optional minor version; patch versions warned |
| System pool | min/max, 250 pods, zones | min 3 / max 5, 50 pods | Configurable; Srinadh's 250 pods (overlay) |
| User pools | — | — | **New**: optional Linux user pools |
| Upgrades | `patch` + `NodeImage` in a Sunday 00:00-04:00 UTC window | `NodeImage` only; window undecided | **Srinadh** defaults, all configurable |
| Workload identity / OIDC | On | On | On |
| Key Vault CSI | On, rotation | On, rotation | On (configurable), rotation every 2 min |
| Azure Policy / image cleaner | On / on (168 h) | — | **Srinadh**, configurable |
| Defender | Optional | On | Optional; needs the workspace |
| Container insights | — | On | Not implemented (limitation) |
| Registry | AcrPull on the registry in the same resource group | — | AcrPull on any registry by resource ID |
| Diagnostics | `kube-audit-admin`, `guard`, `cluster-autoscaler` | + `kube-apiserver`, `kube-controller-manager`, `kube-scheduler` | **Srinadh's** list by default; **Joel's** wider list by configuration |
| Subnet | Takes `snet-aks` from the network module | Takes a subnet from the network module (never its own VNet) | Existing subnet, or `snet-<purpose>-aks` created here; never its own VNet |
| Naming / tags | `names()` helper / common tags | `aks-<workload>-<env>-<region>-<instance>` / CostCenter, Owner… | Pike naming and `RESOURCE_TAGS` + `env`, `workload` |
| **Final target path** | | | `modules/aks/aks.bicep`, `aksSubnetAccess.bicep`, `aksRegistryAccess.bicep` |
