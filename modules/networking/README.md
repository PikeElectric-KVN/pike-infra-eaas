# 🌐 Networking modules

This directory contains the seven networking modules. Together they build the private network that VMs, the load balancer, the application gateway and PostgreSQL are placed into.

| Module | Azure resource | `input.json` key | Name |
|---|---|---|---|
| [vnet.bicep](vnet.bicep) | Virtual network | `virtualNetwork` | `vnet-pike-<env>` |
| [subnet.bicep](subnet.bicep) | Subnet (main workload subnet) | `subnet` | `snet-<purpose>` |
| [nsg.bicep](nsg.bicep) | Network security group | `networkSecurityGroup` | `nsg-pike-<purpose>-<env>` |
| [routetable.bicep](routetable.bicep) | Route table | `routeTable` | `rt-pike-<purpose>-<env>` |
| [applicationGatewaySubnet.bicep](applicationGatewaySubnet.bicep) | Dedicated Application Gateway subnet | `applicationGatewaySubnet` | `snet-<purpose>-agw` |
| [applicationGateway.bicep](applicationGateway.bicep) | Application Gateway (Layer 7) + public IP | `applicationGateway` | `agw-pike-<env>`, `pip-agw-pike-<env>` |
| [natGateway.bicep](natGateway.bicep) | NAT gateway (outbound internet) + public IP | `natGateway` | `ng-pike-<env>`, `pip-ng-pike-<env>` |

All seven deploy at **resource-group** scope into `rg-<workload>-<env>`.

---

## 🔗 Deployment dependencies

How the seven networking modules depend on each other. Each one is also added automatically when another module needs it.

```mermaid
flowchart LR
    RG["Resource group<br/>rg-&lt;workload&gt;-&lt;env&gt;"]
    RG --> NSG["nsg.bicep<br/>nsg-pike-&lt;purpose&gt;-&lt;env&gt;"]
    RG --> RT["routetable.bicep<br/>rt-pike-&lt;purpose&gt;-&lt;env&gt;"]
    RG --> NG["natGateway.bicep<br/>ng-pike-&lt;env&gt;"]
    NG --> NGIP["Public IP<br/>pip-ng-pike-&lt;env&gt;"]
    RG --> VN["vnet.bicep<br/>vnet-pike-&lt;env&gt;"]
    VN --> SN["subnet.bicep<br/>snet-&lt;purpose&gt;"]
    NSG -. "attached when networkSecurityGroup = yes" .-> SN
    RT -. "attached when routeTable = yes" .-> SN
    VN --> AGWS["applicationGatewaySubnet.bicep<br/>snet-&lt;purpose&gt;-agw"]
    AGWS --> AGW["applicationGateway.bicep<br/>agw-pike-&lt;env&gt;"]
    AGW --> AGWIP["Public IP<br/>pip-agw-pike-&lt;env&gt;"]
    class RG pre
    class NSG,RT,NG,VN,SN,AGWS,AGW main
    class NGIP,AGWIP made
    classDef pre fill:#fef3c7,stroke:#d97706,color:#78350f
    classDef main fill:#dbeafe,stroke:#2563eb,color:#172554,stroke-width:2px
    classDef made fill:#dcfce7,stroke:#16a34a,color:#14532d
    classDef opt fill:#f3f4f6,stroke:#6b7280,color:#374151,stroke-dasharray:4 3
    classDef ext fill:#ede9fe,stroke:#7c3aed,color:#3b0764
```

**Key:** 🟨 prerequisite the workflow adds to the plan automatically (created only if it does not exist yet) · 🟦 this module · 🟩 created by this module · ⬜ dashed = optional, only when its variable is set · 🟪 must already exist (not deployed here). Solid arrow = must exist first; dashed arrow = optional, or ordering only (runs after it when both are in the plan).

The NAT gateway is attached by the module that owns a subnet: today the Databricks module (host and container subnets).

---

## How the pieces fit together

```mermaid
flowchart TB
    RG["Resource group<br/>rg-&lt;workload&gt;-&lt;env&gt;"]

    subgraph VNET["vnet-pike-&lt;env&gt;  (VNET_ADDRESS_PREFIXES, e.g. 10.40.0.0/16)"]
      direction LR
      SNET["snet-&lt;purpose&gt;<br/>10.40.1.0/24<br/>VMs · Load balancer"]
      AGWS["snet-&lt;purpose&gt;-agw<br/>10.40.2.0/24<br/>Application Gateway only"]
      PSQLS["snet-&lt;purpose&gt;-psql<br/>10.40.3.0/28<br/>created by the PostgreSQL module"]
    end

    NSG["nsg-pike-&lt;purpose&gt;-&lt;env&gt;"]
    RT["rt-pike-&lt;purpose&gt;-&lt;env&gt;"]
    AGW["agw-pike-&lt;env&gt;<br/>+ pip-agw-pike-&lt;env&gt;"]

    RG --> VNET
    RG --> NSG & RT
    NSG -. "associated when networkSecurityGroup = yes" .-> SNET
    RT -. "associated when routeTable = yes" .-> SNET
    AGWS --> AGW

    classDef base fill:#fef3c7,stroke:#d97706,color:#78350f
    classDef net fill:#dcfce7,stroke:#16a34a,color:#14532d
    class RG base
    class SNET,AGWS,PSQLS,NSG,RT,AGW net
```

Deployment order inside a plan: **RG → NSG → Route table → VNet → Subnet → App Gateway subnet → … → Application Gateway**.

---

## 1. Virtual network — `vnet.bicep`

**What it is:** the private address space (for example `10.40.0.0/16`) that the subnets are carved out of. Resources in the same VNet can reach each other privately.

| Dependency | |
|---|---|
| Needs | Resource group |
| Needed by | Subnet, App Gateway subnet, PostgreSQL (all look the VNet up by the name `vnet-pike-<env>`) |

| Parameter | Source | Description |
|---|---|---|
| `environmentName`, `workload`, `location` | `input.json` | Name, tags, region |
| `addressPrefixes` | `VNET_ADDRESS_PREFIXES` | JSON array, e.g. `["10.40.0.0/16"]` |
| `dnsServers` | `VNET_DNS_SERVERS` | JSON array; `[]` = Azure-provided DNS |
| `tags` | `RESOURCE_TAGS` | |

> ⚠️ **Never re-applied when it exists.** The template declares `subnets: []`. Re-deploying it would **delete** every subnet created later by the subnet, App Gateway subnet and PostgreSQL modules. The workflow therefore skips this module (status `Skipped`) whenever What-If shows that the VNet already exists, even when `virtualNetwork` is `yes`. To change the address space of an existing VNet, do it outside this workflow.

There is one VNet per environment (`vnet-pike-<env>`), shared by all workloads that deploy into the same subscription and resource group.

---

## 2. Subnet — `subnet.bicep`

**What it is:** the main workload subnet `snet-<purpose>` inside `vnet-pike-<env>`. VM network interfaces and the load-balancer frontend are placed here.

| Dependency | |
|---|---|
| Needs | VNet `vnet-pike-<env>` (must exist) |
| Optional | NSG `nsg-pike-<purpose>-<env>` and route table `rt-pike-<purpose>-<env>`: associated **only** when they are `yes` in `input.json`, and then deployed **before** the subnet |
| Needed by | VMs (Windows / Linux / Windows-SQL), Load balancer |

| Parameter | Source | Description |
|---|---|---|
| `environmentName`, `purpose` | `input.json` | Locate the VNet and build the subnet name |
| `addressPrefix` | `SUBNET_ADDRESS_PREFIX` | e.g. `10.40.1.0/24` (must be inside the VNet range) |
| `attachNetworkSecurityGroup` | computed: `networkSecurityGroup == yes` | Associates the NSG |
| `attachRouteTable` | computed: `routeTable == yes` | Associates the route table |
| `serviceEndpoints` | `SUBNET_SERVICE_ENDPOINTS` | JSON array |
| `privateEndpointNetworkPolicies` | `SUBNET_PRIVATE_ENDPOINT_NETWORK_POLICIES` | `Enabled`, `Disabled`, `NetworkSecurityGroupEnabled`, `RouteTableEnabled` |
| `privateLinkServiceNetworkPolicies` | `SUBNET_PRIVATE_LINK_SERVICE_NETWORK_POLICIES` | `Enabled`, `Disabled` |

> ℹ️ VMs have **no NSG on their NIC**. Network filtering for VMs comes from the NSG on this subnet, so set `networkSecurityGroup: "yes"` if the VMs need one.

---

## 3. Network security group — `nsg.bicep`

**What it is:** a stateful firewall rule set (allow/deny by source, destination, port and protocol) applied to the subnet.

| Dependency | |
|---|---|
| Needs | Resource group |
| Used by | Subnet (association, when both are `yes`) |

| Parameter | Source | Description |
|---|---|---|
| `environmentName`, `workload`, `purpose`, `location` | `input.json` | Name, tags, region |
| `securityRules` | `NSG_SECURITY_RULES` | JSON array of `{ name, protocol, sourcePortRange, destinationPortRange, sourceAddressPrefix, destinationAddressPrefix, access, priority, direction, description? }` |
| `tags` | `RESOURCE_TAGS` | |

With `NSG_SECURITY_RULES = []`, only the Azure default rules apply: VNet-to-VNet and the Azure load balancer are allowed, and all other inbound traffic is denied.

---

## 4. Route table — `routetable.bicep`

**What it is:** user-defined routes (UDRs) that override Azure's default routing for the subnet, for example to send traffic through a firewall.

| Dependency | |
|---|---|
| Needs | Resource group |
| Used by | Subnet (association, when both are `yes`) |

| Parameter | Source | Description |
|---|---|---|
| `environmentName`, `workload`, `purpose`, `location` | `input.json` | Name, tags, region |
| `routes` | `ROUTE_TABLE_ROUTES` | JSON array of `{ name, addressPrefix, nextHopType, nextHopIpAddress? }` |
| `disableBgpRoutePropagation` | `ROUTE_TABLE_DISABLE_BGP_PROPAGATION` | `true` / `false` |
| `tags` | `RESOURCE_TAGS` | |

---

## 5. Application Gateway subnet — `applicationGatewaySubnet.bicep`

**What it is:** a subnet reserved for the Application Gateway. Azure requires the gateway to have a subnet of its own, which may contain only Application Gateways. The `-agw` suffix keeps it separate from the main subnet.

| Dependency | |
|---|---|
| Needs | VNet `vnet-pike-<env>` |
| Needed by | Application Gateway |

| Parameter | Source | Description |
|---|---|---|
| `environmentName`, `purpose` | `input.json` | Locate the VNet and build the name |
| `subnetAddressPrefix` | `APP_GATEWAY_SUBNET_ADDRESS_PREFIX` | e.g. `10.40.2.0/24` (Microsoft recommends `/24` for v2) |

---

## 6. Application Gateway — `applicationGateway.bicep`

**What it is:** a Layer-7 (HTTP/HTTPS) load balancer with listeners, routing rules, health probes and an optional WAF. The module creates both a **public** frontend (on a new Standard static public IP) and a **private** frontend (a static IP in the gateway subnet).

| Dependency | |
|---|---|
| Needs | App Gateway subnet `snet-<purpose>-agw` → VNet → RG |
| Creates | Public IP `pip-agw-pike-<env>` (Standard, static, IPv4) |

| Parameter | Source | Description |
|---|---|---|
| `skuName` | `APP_GATEWAY_SKU` | `Standard_v2` or `WAF_v2` (also used as the tier) |
| `privateFrontendIp` | `APP_GATEWAY_PRIVATE_FRONTEND_IP` | Static IP inside the gateway subnet, e.g. `10.40.2.10` |
| `minCapacity` / `maxCapacity` | `APP_GATEWAY_MIN_CAPACITY` / `APP_GATEWAY_MAX_CAPACITY` | Autoscale range (0–125 / 2–125) |
| `enableHttp2` | `APP_GATEWAY_ENABLE_HTTP2` | |
| `frontendPorts` | `APP_GATEWAY_FRONTEND_PORTS` | `[{ name, port }]` |
| `backendPools` | `APP_GATEWAY_BACKEND_POOLS` | `[{ name, backendAddresses }]` |
| `healthProbes` | `APP_GATEWAY_HEALTH_PROBES` | `[{ name, protocol, host, path, interval, timeout, unhealthyThreshold, statusCodes }]` |
| `backendHttpSettings` | `APP_GATEWAY_BACKEND_HTTP_SETTINGS` | `[{ name, port, protocol, requestTimeout, cookieBasedAffinity, probeName }]` |
| `listeners` | `APP_GATEWAY_LISTENERS` | `frontendIPConfigurationName` must be `frontend-public` or `frontend-private` |
| `routingRules` | `APP_GATEWAY_ROUTING_RULES` | `[{ name, priority, listenerName, backendPoolName, httpSettingName }]` (Basic rules) |

Outputs include `publicIpAddress`.

> ⚠️ The gateway always gets a **public** IP, even when only private listeners are used. Check this against the `PUBLIC_ACCESS` policy before enabling it in `qa`/`uat`/`prod`.

---

## 7. NAT gateway — `natGateway.bicep`

**What it is:** a managed outbound internet path for subnets. Every VM in a subnet that uses it leaves Azure from one fixed public IP (`pip-ng-pike-<env>`). It is **outbound only**: nothing on the internet can open a connection to the subnets through it. Azure is retiring the implicit *default outbound access* for subnets, so subnets whose machines have no public IP need an explicit path like this one.

Based on Srinadh's eaas `modules/network.bicep` (Standard NAT gateway without a zone, one static Standard public IP).

| Dependency | |
|---|---|
| Needs | Resource group |
| Used by | Databricks: `databricks.bicep` attaches it to `snet-<purpose>-dbw-host` and `snet-<purpose>-dbw-container`, and the workflow adds it automatically when `databricks` is `yes` |
| Creates | Public IP `pip-ng-pike-<env>` (Standard, static, IPv4) |

| Parameter | Source | Description |
|---|---|---|
| `environmentName`, `workload`, `location` | `input.json` | Name, tags, region (same as the VNet) |
| `idleTimeoutInMinutes` | `NAT_GATEWAY_IDLE_TIMEOUT_IN_MINUTES` | 4–120; idle outbound TCP connections are closed after it |
| `publicIpZones` | `NAT_GATEWAY_PUBLIC_IP_ZONES` (optional) | e.g. `["1","2","3"]` for a zone-redundant IP; default none; fixed at creation |
| `diagnosticWorkspaceId` | `LOG_ANALYTICS_WORKSPACE_ID` (optional) | Metrics to Log Analytics |
| `tags` | `RESOURCE_TAGS` | |

Outputs include `publicIpAddress`: the outbound IP to give partners who allow-list callers.

> ℹ️ This module creates the gateway only. The module that owns a subnet attaches it. The main subnet `snet-<purpose>` does not use it today.

---

## Resource targets and what they trigger

Setting a key to `yes` in `input.json` → `resourceTargets` adds these entries to the deployment plan, in this order (computed from the plan job in [deploy.yml](../../.github/workflows/deploy.yml)). *(auto)* = prerequisite added automatically: it is created only if it does not exist yet (the resource group is always applied). **The variables of an auto-added prerequisite are still required**, because the pipeline validates its parameters and runs What-If before deciding to skip it. `RESOURCE_TAGS` is needed by every run.

| `resourceTargets` key = `yes` | Plan entries triggered (deployment order) | Variables and secrets needed |
|---|---|---|
| `virtualNetwork` | `resourceGroup` *(auto)* → **`virtualNetwork`** | `RESOURCE_TAGS`; `VNET_ADDRESS_PREFIXES`, `VNET_DNS_SERVERS` |
| `subnet` | `resourceGroup` *(auto)* → `virtualNetwork` *(auto)* → **`subnet`** | `RESOURCE_TAGS`; `VNET_ADDRESS_PREFIXES`, `VNET_DNS_SERVERS`; `SUBNET_ADDRESS_PREFIX`, `SUBNET_SERVICE_ENDPOINTS`, `SUBNET_PRIVATE_ENDPOINT_NETWORK_POLICIES`, `SUBNET_PRIVATE_LINK_SERVICE_NETWORK_POLICIES` |
| `networkSecurityGroup` | `resourceGroup` *(auto)* → **`networkSecurityGroup`** | `RESOURCE_TAGS`; `NSG_SECURITY_RULES` |
| `routeTable` | `resourceGroup` *(auto)* → **`routeTable`** | `RESOURCE_TAGS`; `ROUTE_TABLE_ROUTES`, `ROUTE_TABLE_DISABLE_BGP_PROPAGATION` |
| `applicationGatewaySubnet` | `resourceGroup` *(auto)* → `virtualNetwork` *(auto)* → **`applicationGatewaySubnet`** | `RESOURCE_TAGS`; `VNET_ADDRESS_PREFIXES`, `VNET_DNS_SERVERS`; `APP_GATEWAY_SUBNET_ADDRESS_PREFIX` |
| `natGateway` | `resourceGroup` *(auto)* → **`natGateway`** | `RESOURCE_TAGS`; `NAT_GATEWAY` (`idleTimeoutInMinutes`) |
| `applicationGateway` | `resourceGroup` *(auto)* → `virtualNetwork` *(auto)* → `applicationGatewaySubnet` *(auto)* → **`applicationGateway`** | `RESOURCE_TAGS`; `VNET_ADDRESS_PREFIXES`, `VNET_DNS_SERVERS`; `APP_GATEWAY_SUBNET_ADDRESS_PREFIX`; `APP_GATEWAY_*` (11) |

- The subnet is associated with the NSG and the route table only when `networkSecurityGroup` / `routeTable` are also `yes` (ordering link, not a prerequisite).
- An existing VNet is never re-applied, even when `virtualNetwork` is `yes`, so subnets created later are not removed.
- Azure Front Door (`resourceTargets.azureFrontDoor`) is described in [azure-front-door/README.md](azure-front-door/README.md#resource-targets-and-what-they-trigger).

---

## GitHub Environment variables

Set these in **GitHub → Settings → Environments → `<env>` → Environment variables**. Each environment (`dev`, `qa`, `uat`, `prod`) has its own values; JSON values go on a **single line**. Each module's variables are read only when its `resourceTargets` key is `yes`, or when it is added automatically as a prerequisite. A required variable that is missing fails the entry with the variable's name.

### Virtual network — `resourceTargets.virtualNetwork`

| Variable | Required | `dev` value | Notes |
|---|---|---|---|
| `VNET_ADDRESS_PREFIXES` | Yes | `["10.40.0.0/16"]` | JSON array of CIDRs |
| `VNET_DNS_SERVERS` | Yes | `[]` | JSON array; `[]` = Azure-provided DNS |
| `RESOURCE_TAGS` | Yes | `{"owner":"<owner>","cost-center":"<cost-center>","data-class":"<data-class>","ManagedBy":"Bicep"}` | Must contain `owner`, `cost-center`, `data-class`; the module adds `env` and `workload` |

### Subnet — `resourceTargets.subnet`

| Variable | Required | `dev` value | Notes |
|---|---|---|---|
| `SUBNET_ADDRESS_PREFIX` | Yes | `10.40.1.0/24` | Must fall inside `VNET_ADDRESS_PREFIXES` |
| `SUBNET_SERVICE_ENDPOINTS` | Yes | `[]` | JSON array, e.g. `["Microsoft.Storage"]` |
| `SUBNET_PRIVATE_ENDPOINT_NETWORK_POLICIES` | Yes | `Enabled` | `Enabled` / `Disabled` |
| `SUBNET_PRIVATE_LINK_SERVICE_NETWORK_POLICIES` | Yes | `Enabled` | `Enabled` / `Disabled` |

### Network security group — `resourceTargets.networkSecurityGroup`

| Variable | Required | `dev` value | Notes |
|---|---|---|---|
| `NSG_SECURITY_RULES` | Yes | `[]` | JSON array of security rules |
| `RESOURCE_TAGS` | Yes | `{"owner":"<owner>","cost-center":"<cost-center>","data-class":"<data-class>","ManagedBy":"Bicep"}` | Must contain `owner`, `cost-center`, `data-class`; the module adds `env` and `workload` |

### Route table — `resourceTargets.routeTable`

| Variable | Required | `dev` value | Notes |
|---|---|---|---|
| `ROUTE_TABLE_ROUTES` | Yes | `[]` | JSON array of routes |
| `ROUTE_TABLE_DISABLE_BGP_PROPAGATION` | Yes | `false` | `true` / `false` |
| `RESOURCE_TAGS` | Yes | `{"owner":"<owner>","cost-center":"<cost-center>","data-class":"<data-class>","ManagedBy":"Bicep"}` | Must contain `owner`, `cost-center`, `data-class`; the module adds `env` and `workload` |

### Application Gateway subnet — `resourceTargets.applicationGatewaySubnet`

| Variable | Required | `dev` value | Notes |
|---|---|---|---|
| `APP_GATEWAY_SUBNET_ADDRESS_PREFIX` | Yes | `10.40.2.0/24` | Dedicated subnet `snet-<purpose>-agw` |

### Application Gateway — `resourceTargets.applicationGateway`

| Variable | Required | `dev` value |
|---|---|---|
| `APP_GATEWAY_SKU` | Yes | `Standard_v2` |
| `APP_GATEWAY_PRIVATE_FRONTEND_IP` | Yes | `10.40.2.10` |
| `APP_GATEWAY_MIN_CAPACITY` | Yes | `2` |
| `APP_GATEWAY_MAX_CAPACITY` | Yes | `5` |
| `APP_GATEWAY_ENABLE_HTTP2` | Yes | `true` |
| `APP_GATEWAY_FRONTEND_PORTS` | Yes | `[{"name":"port-http-80","port":80}]` |
| `APP_GATEWAY_BACKEND_POOLS` | Yes | `[{"name":"backend-pool-001","backendAddresses":[]}]` |
| `APP_GATEWAY_HEALTH_PROBES` | Yes | `[{"name":"probe-http","protocol":"Http","host":"127.0.0.1","path":"/health","interval":30,"timeout":30,"unhealthyThreshold":3,"statusCodes":["200-399"]}]` |
| `APP_GATEWAY_BACKEND_HTTP_SETTINGS` | Yes | `[{"name":"http-settings-80","port":80,"protocol":"Http","requestTimeout":30,"cookieBasedAffinity":"Disabled","probeName":"probe-http"}]` |
| `APP_GATEWAY_LISTENERS` | Yes | `[{"name":"listener-public-http","frontendIPConfigurationName":"frontend-public","frontendPortName":"port-http-80","protocol":"Http"},{"name":"listener-private-http","frontendIPConfigurationName":"frontend-private","frontendPortName":"port-http-80","protocol":"Http"}]` |
| `APP_GATEWAY_ROUTING_RULES` | Yes | `[{"name":"rule-public-http","priority":100,"listenerName":"listener-public-http","backendPoolName":"backend-pool-001","httpSettingName":"http-settings-80"},{"name":"rule-private-http","priority":101,"listenerName":"listener-private-http","backendPoolName":"backend-pool-001","httpSettingName":"http-settings-80"}]` |
| `RESOURCE_TAGS` | Yes | see above |

### NAT gateway — `resourceTargets.natGateway` (also added automatically for `databricks`)

| Variable | Required | `dev` value | Notes |
|---|---|---|---|
| `NAT_GATEWAY_IDLE_TIMEOUT_IN_MINUTES` | Yes | `4` | 4–120 |
| `NAT_GATEWAY_PUBLIC_IP_ZONES` | Optional | *(not set)* | `["1","2","3"]` = zone-redundant IP; fixed at creation |

Grouped form: `NAT_GATEWAY` = `{"idleTimeoutInMinutes":4}`.

Azure Front Door (`FRONT_DOOR_*`) is documented in [azure-front-door/README.md](azure-front-door/README.md#10-environment-variables-actually-consumed).

---

## Common outputs

Every module returns `deployedResourceId` and `deployedResourceName`. The workflow writes both to the inventory CSV, with the subscription ID redacted.
