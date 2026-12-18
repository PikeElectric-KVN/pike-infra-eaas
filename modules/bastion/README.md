# 🛡️ Azure Bastion module — `bastion.bicep`

Creates an **Azure Bastion host** for browser and native-client RDP/SSH to private VMs. Bastion needs a **virtual network**. By default that is `vnet-pike-<env>`, which the workflow adds to the plan as a **prerequisite** and deploys first (created when missing). When `BASTION.virtualNetworkResourceId` points to an existing VNet, the workflow **skips** `vnet-pike-<env>` instead, so no unnecessary VNet is created. When asked, the module also creates the **AzureBastionSubnet** with the full Bastion **NSG** rule set, a **Standard static public IP** and **diagnostics**.

> **Test_6 fix:** the Test_6 run failed with `InvalidRequestFormat` because the host template sent `null` for Boolean properties. Every property is now sent with an explicit value or left out. See [section 16](#16-test_6-deployment-failure--root-cause-and-fix).

| | |
|---|---|
| **Files** | [bastion.bicep](bastion.bicep) (deployed by the workflow) → [bastionHost.bicep](bastionHost.bicep) (deployed into the VNet's resource group) |
| **Azure resources** | `Microsoft.Network/bastionHosts@2025-07-01`; `Microsoft.Network/publicIPAddresses@2025-07-01` (not for Developer / private-only); `Microsoft.Network/virtualNetworks/subnets@2025-07-01` (optional); `Microsoft.Network/networkSecurityGroups@2025-07-01` (optional); `Microsoft.Insights/diagnosticSettings` (optional) |
| **Deployment scope** | Resource group `rg-<workload>-<env>`; the host goes into the **VNet's** resource group, because Azure requires the host and AzureBastionSubnet to share it |
| **`input.json` key** | `resourceTargets.bastion` |
| **Names** | `bas-pike-<env>`, `pip-bas-pike-<env>`, `nsg-pike-bas-<env>`, subnet `AzureBastionSubnet` (fixed by Azure) |
| **Reference** | Srinadh's eaas repository, `modules/bastion.bicep` and the Bastion part of `modules/network.bicep` |
| **Status** | Fixed and validated offline (build, lint, snapshots of every SKU). Not yet deployed after the fix: the next pipeline run confirms it in Azure |

## 1. Overview

There is one Bastion host per virtual network. Which VNet it uses is decided by `BASTION.virtualNetworkResourceId`:

| `virtualNetworkResourceId` | VNet used | `vnet-pike-<env>` in this run | Where the host is deployed |
|---|---|---|---|
| empty (default) | `vnet-pike-<env>` in `rg-<workload>-<env>` | Deployed before Bastion (created when missing, never re-applied). A failed VNet blocks Bastion | `rg-<workload>-<env>` |
| `/subscriptions/<id>/resourceGroups/<rg>/providers/Microsoft.Network/virtualNetworks/<name>` | that existing VNet (for example a hub VNet) | **Skipped**: *Not needed in this run: Azure Bastion uses the existing resource in BASTION_VIRTUAL_NETWORK_RESOURCE_ID* | the VNet's resource group `<rg>` |

`resourceTargets.virtualNetwork` = `"yes"` always deploys `vnet-pike-<env>`, whatever Bastion uses.

`BASTION.subnetAddressPrefix` decides whether the module creates AzureBastionSubnet:
- **Set:** the module creates the subnet and, by default, an NSG with every rule Bastion needs.
- **Empty:** the subnet must already exist. It is used as it is and never created or rewritten.

## 2. Architecture diagram

```mermaid
flowchart LR
    subgraph GH["GitHub Actions · deploy.yml"]
      PLAN["Plan<br/>bastion = yes"]
      DEP["Deploy job<br/>one entry at a time"]
    end
    subgraph RG["rg-&lt;workload&gt;-&lt;env&gt;"]
      VNET["vnet-pike-&lt;env&gt;<br/>skipped when BASTION.virtualNetworkResourceId is set"]
      B["bastion.bicep"]
    end
    subgraph VRG["VNet's resource group (this one, or the one in virtualNetworkResourceId)"]
      H["bastionHost.bicep"]
      BH["Bastion host<br/>bas-pike-&lt;env&gt;"]
      SN["AzureBastionSubnet<br/>(BASTION.subnetAddressPrefix)"]
      NSG["nsg-pike-bas-&lt;env&gt;"]
      PIP["pip-bas-pike-&lt;env&gt;"]
    end
    LAW["Log Analytics<br/>LOG_ANALYTICS_WORKSPACE_ID"]
    PLAN --> DEP
    DEP -->|"1"| VNET
    DEP -->|"2"| B
    VNET --> B
    B --> H
    H --> BH
    H -.-> SN
    H -.-> NSG
    H -.-> PIP
    BH -.->|diagnostics| LAW
    class PLAN,DEP gh
    class VNET pre
    class B,H main
    class BH made
    class SN,NSG,PIP,LAW opt
    classDef gh fill:#ede9fe,stroke:#7c3aed,color:#2e1065
    classDef pre fill:#fef3c7,stroke:#d97706,color:#78350f
    classDef main fill:#dbeafe,stroke:#2563eb,color:#172554,stroke-width:2px
    classDef made fill:#dcfce7,stroke:#16a34a,color:#14532d
    classDef opt fill:#f3f4f6,stroke:#6b7280,color:#374151,stroke-dasharray:4 3
```

**Key:** 🟪 workflow · 🟨 prerequisite the workflow adds to the plan automatically (created only if it does not exist yet; skipped when not needed) · 🟦 this module · 🟩 created by this module · ⬜ dashed = optional, only when its variable is set.

## 3. Resource types

| Resource | API version | Created when |
|---|---|---|
| `Microsoft.Network/bastionHosts` | 2025-07-01 | Always |
| `Microsoft.Network/publicIPAddresses` (Standard, Regional, Static, IPv4) | 2025-07-01 | SKU is not `Developer`, and not `Premium` with `enablePrivateOnly` |
| `Microsoft.Network/virtualNetworks/subnets` (`AzureBastionSubnet`) | 2025-07-01 | `subnetAddressPrefix` set, SKU not `Developer` |
| `Microsoft.Network/networkSecurityGroups` | 2025-07-01 | The module creates the subnet and `deployNetworkSecurityGroup` = `true` |
| `Microsoft.Insights/diagnosticSettings` | 2021-05-01-preview | `LOG_ANALYTICS_WORKSPACE_ID` set |
| `Microsoft.Network/virtualNetworks` | 2025-07-01 | **Read only** (`existing`); never created or changed by this module |

API version 2025-07-01 was checked against the Microsoft Learn template reference for `Microsoft.Network/bastionHosts`. It is a listed, non-preview version, and in it `enablePrivateOnlyBastion`, `enableSessionRecording`, `enableKerberos` and `enableTunneling` are `bool`, while `scaleUnits` is `int` (2-50). Newer versions exist (2025-09-01 to 2026-05-01); see [Limitations](#14-limitations).

## 4. Supported features

| Feature | Detail |
|---|---|
| VNet handling | `vnet-pike-<env>` is deployed first when Bastion uses it, and skipped when `virtualNetworkResourceId` names an existing VNet (in any resource group or subscription the workflow identity can write to). The module itself never creates a VNet |
| SKUs | `Developer` (free, shared, no subnet or public IP), `Basic`, `Standard`, `Premium` |
| Subnet + NSG | Optional AzureBastionSubnet (/26 or larger) with `nsg-pike-bas-<env>` holding the complete inbound and outbound rule set Bastion requires. An existing subnet is reused, never re-created |
| Restricted HTTPS sources | `allowedSourceAddressPrefixes` limits who can open sessions (default `Internet`; `VirtualNetwork` for private-only) |
| Native client | `enableTunneling` (default on): `az network bastion ssh/rdp`, Entra ID sign-in |
| Standard / Premium features | Scale units 2-50, IP-based connection, shareable links, file copy, copy/paste blocking |
| Premium features | Private-only Bastion (no public IP), graphical session recording |
| SKU-safe request | Per-SKU property sets. A property the SKU does not support is **left out** of the request; a supported feature that is off is sent as **`false`**. No property is ever `null` (the Test_6 fix). The workflow warns when a feature is ignored |
| Diagnostics | All logs and metrics of the host and public IP; NSG logs |

## 5. Parameters

### `input.json`

| Key | Value |
|---|---|
| `resourceTargets.bastion` | `"yes"` deploys the host; `"no"` (default) skips it |
| `resourceTargets.virtualNetwork` | Not needed for Bastion: with `bastion` = `"yes"` the plan adds `vnet-pike-<env>` automatically and deploys it unless `BASTION.virtualNetworkResourceId` is set |

### GitHub Environment variable `BASTION` (one JSON object)

| Key | Required | Example `dev` | Notes |
|---|---|---|---|
| `sku` | Yes | `"Standard"` | `Developer` / `Basic` / `Standard` / `Premium`. Azure upgrades a SKU but does not downgrade it |
| `virtualNetworkResourceId` | Optional | `""` | Existing VNet resource ID. Empty: `vnet-pike-<env>` in this resource group |
| `subnetAddressPrefix` | Optional | `"10.40.7.0/26"` | AzureBastionSubnet, **/26 or larger**, inside the VNet and not overlapping. Empty: the subnet must already exist. Ignored with `Developer` |
| `deployNetworkSecurityGroup` | Optional | `true` | Create `nsg-pike-bas-<env>` on the subnet this module creates |
| `allowedSourceAddressPrefixes` | Optional | `[]` | IPs, CIDRs or service tags allowed to open HTTPS sessions. Empty: `Internet` (`VirtualNetwork` when private-only) |
| `scaleUnits` | Optional | `2` | 2-50 instances, Standard and Premium |
| `enableTunneling` | Optional | `true` | Native client, Standard and Premium |
| `enableIpConnect` | Optional | `false` | Connect by private IP, Standard and Premium |
| `enableShareableLink` | Optional | `false` | Shareable links, Standard and Premium |
| `enableFileCopy` | Optional | `false` | File transfer over native client, Standard and Premium |
| `disableCopyPaste` | Optional | `false` | Block clipboard in browser sessions, Standard and Premium |
| `enableKerberos` | Optional | `false` | Kerberos to domain-joined VMs, Basic and above |
| `enablePrivateOnly` | Optional | `false` | **Premium only**; no public IP; reachable only from connected networks. Set it at creation. Sent as `enablePrivateOnlyBastion` |
| `enableSessionRecording` | Optional | `false` | **Premium only**; the recording storage container is configured afterwards in the portal |
| `publicIpZones` | Optional | `[]` | Public IP zones, for example `["1","2","3"]`. Fixed at creation |

`LOG_ANALYTICS_WORKSPACE_ID` (optional, shared) turns on diagnostics. `RESOURCE_TAGS` (required, shared) supplies the tags.

### To Add Now (GitHub Environment `dev`)

Every GitHub variable this module needs, with the `dev` value to enter (single-line JSON):

| S.No | GitHub Variable | Value |
|---|---|---|
| 1 | `AZURE_CONTEXT` | `{"tags":{"owner":"<owner>","cost-center":"<cost-center>","data-class":"<data-class>","ManagedBy":"Bicep"}}` |
| 2 | `LOG_ANALYTICS` | `{"dailyQuotaGb":1,"retentionDays":30,"sku":"PerGB2018","disableLocalAuth":true,"publicNetworkAccessIngestion":"Enabled","publicNetworkAccessQuery":"Enabled","capacityReservationGb":0,"workspaceId":""}` |
| 3 | `VIRTUAL_NETWORK` | `{"addressPrefixes":["10.40.0.0/16"],"dnsServers":[]}` |
| 4 | `BASTION` | `{"sku":"Standard","virtualNetworkResourceId":"","subnetAddressPrefix":"10.40.7.0/26","deployNetworkSecurityGroup":true,"allowedSourceAddressPrefixes":[],"scaleUnits":2,"enableTunneling":true,"enableIpConnect":false,"enableShareableLink":false,"enableFileCopy":false,"disableCopyPaste":false,"enableKerberos":false,"enablePrivateOnly":false,"enableSessionRecording":false,"publicIpZones":[]}` |

- `AZURE_CONTEXT` → `tags` gives `RESOURCE_TAGS` (required). `LOG_ANALYTICS` → `workspaceId` gives `LOG_ANALYTICS_WORKSPACE_ID` (`""` = no diagnostics). Both are shared and already in [Dev_Environment_Variables.md](../../docs/Dev_Environment_Variables.md) → *To Add Now* (rows 2 and 20).
- `VIRTUAL_NETWORK` (row 3) is needed while `BASTION.virtualNetworkResourceId` is empty: the plan then deploys `vnet-pike-<env>` with these values (skipped when it already exists).
- `BASTION` is row 35. The fix needs no change to it: the same values now produce a valid request.
- No secrets: the existing `AZURE_CLIENT_ID`, `AZURE_TENANT_ID` and `AZURE_SUBSCRIPTION_ID` are used for sign-in.

### Module parameters

| Parameter | Type | Default | Source |
|---|---|---|---|
| `environmentName`, `workload`, `location` | string | — | `input.json` (workflow values) |
| `skuName` | string | — | `BASTION.sku` |
| `virtualNetworkResourceId`, `subnetAddressPrefix` | string | `''` | `BASTION.*` |
| `deployNetworkSecurityGroup`, `enableTunneling` | bool | `true` | `BASTION.*` |
| `enableIpConnect`, `enableShareableLink`, `enableFileCopy`, `disableCopyPaste`, `enableKerberos`, `enablePrivateOnly`, `enableSessionRecording` | bool | `false` | `BASTION.*` |
| `allowedSourceAddressPrefixes`, `publicIpZones` | string[] | `[]` | `BASTION.*` |
| `scaleUnits` | int (2-50) | `2` | `BASTION.scaleUnits` |
| `diagnosticWorkspaceId` | string | `''` | `LOG_ANALYTICS_WORKSPACE_ID` |
| `tags` | object | — | `RESOURCE_TAGS` |

## 6. Outputs

| Output | Description |
|---|---|
| `deployedResourceId` / `deployedResourceName` | The Bastion host |
| `bastionResourceGroupName` | Resource group that holds the host (the VNet's resource group) |
| `bastionSubnetId` | AzureBastionSubnet resource ID (empty for Developer) |
| `publicIpAddress` | Public IP address (empty for Developer and private-only Premium) |
| `dnsName` | Host DNS name used by the portal and native client |
| `networkSecurityGroupId` | NSG this module attached (empty when none was created) |

## 7. Dependencies

| Dependency | Type | Detail |
|---|---|---|
| Resource group | Required, added automatically | `rg-<workload>-<env>` |
| Virtual network | Required, conditional | Catalogue `requires: virtualNetwork` with `prerequisiteConditions: { virtualNetwork: { unlessSet: [BASTION_VIRTUAL_NETWORK_RESOURCE_ID] } }`. Empty ID: `vnet-pike-<env>` is deployed first and a failed VNet blocks Bastion. ID set: the VNet entry is skipped as not needed, and a VNet failure (when `virtualNetwork` is `yes` for other reasons) does not block Bastion |
| AzureBastionSubnet | Created when `subnetAddressPrefix` is set, otherwise must exist | Not for Developer |
| Log Analytics workspace | Optional | `LOG_ANALYTICS_WORKSPACE_ID` |

No other entry is blocked by Bastion: when it fails, the rest of the plan continues and the run reports Bastion as failed.

## 8. Networking requirements

| Rule | Detail |
|---|---|
| Subnet name | Must be exactly `AzureBastionSubnet` and hold nothing else |
| Size | /26 or larger (Basic, Standard and Premium). The workflow rejects smaller prefixes before deployment. Proposed dev range: `10.40.7.0/26` (free in `10.40.0.0/16`) |
| Resource group | The subnet must be in the same resource group as the host, which is why the host follows the VNet |
| Route tables | Not supported on AzureBastionSubnet; the module attaches none |
| Public IP | Standard SKU, static, IPv4 |
| Peered VNets | Basic, Standard and Premium reach VMs in peered VNets; Developer reaches only its own VNet |
| Private-only | Premium only; users reach the host over ExpressRoute, VPN or a peered network |
| Re-runs | The subnet is written again on every run with the same prefix and NSG, so a re-run changes nothing. Changes made to it outside this module are reset |

## 9. Security considerations

- No VM needs a public IP. Sessions run over TLS 443 to Bastion, and Bastion reaches the VMs privately on 22 or 3389.
- The NSG on AzureBastionSubnet carries every rule Azure requires:
  - inbound: 443 from the allowed sources, `GatewayManager` and `AzureLoadBalancer`, plus 8080/5701 inside the VNet;
  - outbound: 22/3389 to the VNet, 443 to `AzureCloud`, 8080/5701 inside the VNet, and 80 to the Internet for certificate checks.
- `allowedSourceAddressPrefixes` narrows who can reach the host.
- Shareable links, IP connect and file copy are **off** by default. Turn them on only when needed.
- Premium `enablePrivateOnly` removes the public endpoint completely. `enableSessionRecording` records graphical sessions.
- All logs (`BastionAuditLogs`) go to Log Analytics when `LOG_ANALYTICS_WORKSPACE_ID` is set.
- No secrets, keys or IDs are stored in the templates; every value comes from the GitHub Environment.

## 10. Managed identity requirements

- Bastion has no managed identity in API 2025-07-01, and the module creates none.
- The deployment runs as the workflow identity (`AZURE_CLIENT_ID`, GitHub OIDC). No new identity or credential is introduced.

## 11. Azure permissions

| Who | Scope | Permission |
|---|---|---|
| Workflow identity | `rg-<workload>-<env>` | Create bastion hosts, public IPs, NSGs and diagnostic settings (the existing deployment role, for example Contributor on the resource group) |
| Workflow identity | The VNet's resource group, when `virtualNetworkResourceId` points outside `rg-<workload>-<env>` | Network write there: subnet write and join, NSG, public IP and the host (for example Network Contributor on that resource group) |
| People who connect | VM, its NIC, the Bastion host (and the VNet when Bastion sits in a peered VNet) | **Reader**. Grant through `accessRequests` / PIM, not in this module |

## 12. Deployment sequence

Plan order: `resourceGroup` *(auto)* → `virtualNetwork` *(auto; skipped when not needed)* → … → `applicationGateway` *(when `yes`)* → **`bastion`**.

Inside the module:
1. `nsg-pike-bas-<env>`
2. `AzureBastionSubnet` with that NSG
3. `pip-bas-pike-<env>`
4. `bas-pike-<env>`
5. Diagnostic settings

Creating a host takes about 10 minutes.

Plan messages:
- *Virtual Network added to the plan: Prerequisite of bastion (added automatically)* when `bastion` = `yes` and `virtualNetwork` is not.
- *Virtual Network: Not needed in this run: Azure Bastion uses the existing resource in BASTION_VIRTUAL_NETWORK_RESOURCE_ID* when the ID is set.

## 13. Example configuration

`input.json`:

```json
"resourceTargets": { "bastion": "yes" }
```

`BASTION` for dev: Standard SKU, new subnet in `vnet-pike-dev`, which is deployed first.

```json
{"sku":"Standard","virtualNetworkResourceId":"","subnetAddressPrefix":"10.40.7.0/26","deployNetworkSecurityGroup":true,"allowedSourceAddressPrefixes":[],"scaleUnits":2,"enableTunneling":true,"enableIpConnect":false,"enableShareableLink":false,"enableFileCopy":false,"disableCopyPaste":false,"enableKerberos":false,"enablePrivateOnly":false,"enableSessionRecording":false,"publicIpZones":[]}
```

An existing hub VNet whose AzureBastionSubnet already exists. `vnet-pike-<env>` is skipped, and no subnet is created:

```json
{"sku":"Standard","virtualNetworkResourceId":"/subscriptions/<subscription-id>/resourceGroups/<hub-rg>/providers/Microsoft.Network/virtualNetworks/<hub-vnet>","subnetAddressPrefix":""}
```

## 14. Limitations

- One Bastion host per VNet. The names are per environment (`bas-pike-<env>`), so one host per environment and resource group.
- The module itself creates no VNet. With an empty `virtualNetworkResourceId`, Bastion uses `vnet-pike-<env>`, so that VNet must exist or be deployable from `VIRTUAL_NETWORK`.
- Bastion zone redundancy (a preview feature) is not exposed; only the public IP zones are.
- The Developer SKU exists only in some regions, connects only to VMs in its own VNet, and has no native client or scaling.
- An existing NSG on an existing AzureBastionSubnet is not changed. It must already allow Bastion traffic.
- The session-recording storage container (a SAS URL) is configured in the portal after deployment. API 2026-01-01 adds `sessionRecordingConfiguration` (blob container and identity) to do this in the template. It is not used here: the Network resources in this repository use 2025-07-01, and Bicep 0.49.2 has no types for the newest version, 2026-05-01.
- Azure does not downgrade a Bastion SKU (for example Standard to Basic). Delete and recreate the host instead.
- The fix was validated offline only (build, lint, snapshots); this task did not deploy to Azure.

## 15. Troubleshooting

| Symptom | Cause and fix |
|---|---|
| `InvalidRequestFormat` / `InvalidJson`: *Error converting value {null} to type 'System.Boolean'. Path 'properties.enablePrivateOnlyBastion'* | The template before the Test_6 fix sent `null` for Premium-only properties on Standard. Use the current `bastionHost.bicep` (section 16) |
| `ResourceNotFound` / `ParentResourceNotFound` for the VNet | `virtualNetworkResourceId` is wrong. Correct the ID, or leave it empty to use `vnet-pike-<env>` |
| Bastion is *blocked* | `vnet-pike-<env>` failed and Bastion uses it. Fix the VNet error; Bastion runs on the next run |
| `vnet-pike-<env>` was created although a hub VNet is used | `virtualNetworkResourceId` was empty in that environment, or `resourceTargets.virtualNetwork` is `yes`. Set the ID, or set `virtualNetwork` to `no` |
| `InvalidResourceReference` / subnet `AzureBastionSubnet` not found | `subnetAddressPrefix` is empty and the subnet does not exist. Set a /26 prefix or create the subnet |
| `NetcfgSubnetRangesOverlap` or a prefix outside the address space | Pick a free range inside the VNet address space, for example `10.40.7.0/26` in dev |
| `NetworkSecurityGroupNotCompliantForAzureBastionSubnet` | An NSG on an existing subnet is missing Bastion rules. Add the rules listed in section 9, or let this module create the subnet and NSG |
| `AuthorizationFailed` on another resource group or subscription | The workflow identity needs Network Contributor (or equivalent) on the VNet's resource group |
| Plan fails: "BASTION.enablePrivateOnly needs BASTION.sku = Premium" | Use Premium, or turn the feature off |
| Warning that a feature is ignored with Basic or Developer | Those SKUs do not support it; the module leaves it out of the request |
| Deployment error after lowering `BASTION.sku` | Azure does not downgrade a Bastion SKU. Keep the SKU or delete and recreate the host |
| Developer SKU rejected in the region | Developer is not offered there. Use Basic or Standard |

## 16. Test_6 deployment failure — root cause and fix

### Problem

The Test_6 run (8 entries, environment `dev`) finished with *6 succeeded, 1 already existed, 1 failed, 0 blocked*:
- Resource Group, Virtual Network, Data Lake, Communication Services, Power BI Embedded and Fabric succeeded.
- Logic App already existed.
- Only Azure Bastion failed.

The error from the Network resource provider:

```text
InvalidRequestFormat: Cannot parse the request.
  InvalidJson: Error converting value {null} to type 'System.Boolean'. Path 'properties.enablePrivateOnlyBastion', line 1, position 827.
  InvalidJson: Error converting value {null} to type 'System.Boolean'. Path 'properties.enableSessionRecording', line 1, position 857.
```

### Root cause

- **The input was correct.** The workflow passed `enablePrivateOnly = false` and `enableSessionRecording = false` from the `BASTION` variable, as shown in the log's parameter list.
- **`bastionHost.bicep` wrote the SKU-dependent properties as ternaries with `null`.** For example `enablePrivateOnlyBastion: isPremium ? enablePrivateOnly : null`.
  - With the Standard SKU the condition is false, so the request carried `"enablePrivateOnlyBastion": null` and `"enableSessionRecording": null`.
  - The resource provider reads these properties as non-nullable `System.Boolean`, so it rejected the whole request before any validation.
- **The same pattern affected the other SKUs.** It sent `null` for:
  - `scaleUnits`, `enableTunneling`, `enableIpConnect`, `enableShareableLink`, `enableFileCopy` and `disableCopyPaste` on Basic and Developer;
  - `enableKerberos` on Developer;
  - `virtualNetwork` on Basic, Standard and Premium;
  - `publicIPAddress` on private-only Premium.

### Correction (`bastionHost.bicep` only)

The host properties are built from per-SKU property sets and merged with `union()`, following Azure Verified Modules (`avm/res/network/bastion-host`):

| SKU | Properties sent |
|---|---|
| Developer | `scaleUnits` 2, `ipConfigurations` `[]`, `virtualNetwork` |
| Basic | `ipConfigurations`, `scaleUnits` 2 (Azure runs Basic on two fixed instances), `enableKerberos` |
| Standard | Basic + `scaleUnits` (`BASTION.scaleUnits`), `enableTunneling`, `enableIpConnect`, `enableShareableLink`, `enableFileCopy`, `disableCopyPaste` |
| Premium | Standard + `enablePrivateOnlyBastion`, `enableSessionRecording` |

- **Never null.** A property the SKU does not support is left out of the request, so Azure keeps its default (off). A supported feature that is turned off is sent as `false`.
- **Private-only Premium:** the `publicIPAddress` key is left out instead of being set to `null`.
- **No new hard-coded values.** Every value still comes from the `BASTION` GitHub variable through `bastion.bicep`. The only fixed value is the two instances Azure itself uses for Developer and Basic.
- **Nothing else changed.** `bastion.bicep`, the `BASTION` variable and the workflow inputs are unchanged.

### Validation (offline; nothing was deployed)

| Check | Result |
|---|---|
| `bicep build` + `bicep lint` (Bicep CLI 0.49.2) of `bastion.bicep` and `bastionHost.bicep` | No errors, no warnings |
| `bicep snapshot` of the host for Developer, Basic, Standard, Premium and private-only Premium, **before** the fix | `null` in every SKU. **Standard:** `virtualNetwork`, `enablePrivateOnlyBastion` and `enableSessionRecording`, which matches Test_6 exactly |
| The same snapshots **after** the fix | No `null` in any SKU |
| Standard request after the fix | `scaleUnits` 2, `enableKerberos` false, `enableTunneling` true, `enableIpConnect` / `enableShareableLink` / `enableFileCopy` / `disableCopyPaste` false; no Premium-only properties |
| Premium with both features off | `enablePrivateOnlyBastion` **false**, `enableSessionRecording` **false** (explicit values) |
| API version | 2025-07-01 is listed on Microsoft Learn; both properties are `bool` there |

The next pipeline run with `bastion` = `yes` confirms the fix in Azure.

## Reference analysis

| Field | Detail |
|---|---|
| **Source Repository** | Srinadh — `PikeElectric-KVN/eaas` (read-only clone, commit `ec22931`) |
| **Original Module Path** | `modules/bastion.bicep`; NSG rules and subnet in `modules/network.bicep` (`bastionRules`, `AzureBastionSubnet` = `cidrSubnet(..., 24, 6)`, NSG `nsg-bas-<app>-<env>`) |
| **Source Architecture** | Standard SKU, 2 scale units, tunnelling on, shareable link / IP connect / file copy off; Standard static public IP in zones 1-3; host and public IP diagnostics; subnet created by the network module that owns the VNet |
| **Dependencies** | Srinadh's network module (VNet, subnet, NSG), Log Analytics |
| **Parameters** | name, location, subnetId, tags, diagnostics workspace |
| **Outputs** | Host ID / name |
| **Improvements** | The VNet is a prerequisite that the workflow deploys first, or skips when an existing VNet is given. Optional subnet + full NSG rule set inside the module. All four SKUs with per-SKU property sets (never null). Restricted HTTPS sources. Premium private-only and session recording. Workflow checks for prefix size, Premium-only features and the VNet ID format. Pike naming, tags and outputs |
| **Final Target Path** | `modules/bastion/bastion.bicep` + `modules/bastion/bastionHost.bicep` |
