# ⚖️ Load Balancer module — `lb.bicep`

Creates an **internal Standard Load Balancer** (Layer 4, TCP/UDP) whose private frontend IPs sit in the main workload subnet.

| | |
|---|---|
| **File** | [lb.bicep](lb.bicep) |
| **Azure resource** | `Microsoft.Network/loadBalancers@2023-09-01` |
| **Deployment scope** | Resource group |
| **`input.json` key** | `resourceTargets.loadBalancer` |
| **Name** | `lb-pike-<purpose>-<env>` → e.g. `lb-pike-app-dev` |

---

## 🔗 Deployment dependencies

The private frontend sits in the main subnet, so the subnet chain is added automatically.

```mermaid
flowchart LR
    RG["Resource group<br/>rg-&lt;workload&gt;-&lt;env&gt;"]
    RG --> VNET["Virtual network<br/>vnet-pike-&lt;env&gt;"]
    VNET --> SNET["Subnet<br/>snet-&lt;purpose&gt;"]
    SNET --> LB["lb.bicep<br/>lb-pike-&lt;purpose&gt;-&lt;env&gt;"]
    subgraph C["Created"]
      L["Standard load balancer<br/>private frontend, pools, probes, rules"]
    end
    LB --> L
    class RG,VNET,SNET pre
    class LB main
    class L made
    classDef pre fill:#fef3c7,stroke:#d97706,color:#78350f
    classDef main fill:#dbeafe,stroke:#2563eb,color:#172554,stroke-width:2px
    classDef made fill:#dcfce7,stroke:#16a34a,color:#14532d
    classDef opt fill:#f3f4f6,stroke:#6b7280,color:#374151,stroke-dasharray:4 3
    classDef ext fill:#ede9fe,stroke:#7c3aed,color:#3b0764
```

**Key:** 🟨 prerequisite the workflow adds to the plan automatically (created only if it does not exist yet) · 🟦 this module · 🟩 created by this module · ⬜ dashed = optional, only when its variable is set · 🟪 must already exist (not deployed here). Solid arrow = must exist first; dashed arrow = optional, or ordering only (runs after it when both are in the plan).

---

## What is a Standard Load Balancer?

It spreads TCP/UDP traffic across a backend pool (VMs or IPs) using a hash of source and destination. Health probes take unhealthy members out of rotation. Use it for non-HTTP traffic, or for HTTP that needs no Layer-7 features. For HTTP routing, TLS termination or WAF, use the Application Gateway (`agw`) instead.

---

## Dependencies

```mermaid
flowchart LR
    RG["Resource group"] --> VNET["vnet-pike-&lt;env&gt;"] --> SNET["snet-&lt;purpose&gt;"] --> LB["lb-pike-&lt;purpose&gt;-&lt;env&gt;"]
    NSG["NSG (optional)"] -. "on the subnet" .-> SNET
    VM["VMs (separate)"] -. "add NICs to the backend pool manually" .-> LB

    classDef lb fill:#dbeafe,stroke:#2563eb,color:#172554
    class LB lb
```

| Direction | Resource | Notes |
|---|---|---|
| **Needs** | Subnet `snet-<purpose>` in `vnet-pike-<env>` | Added to the plan automatically: RG → VNet → Subnet → LB |
| **Does not create** | Public IP | The frontend is private only (static IP in the subnet) |
| **Does not link** | VMs | Backend pools are created empty (`addresses` is not used by the module). VM NICs must be added to the pool separately. |

---

## Parameters

| Parameter | Source | Description |
|---|---|---|
| `environmentName`, `workload`, `purpose`, `location` | `input.json` | Name, tags, subnet lookup, region |
| `skuName` | `LOAD_BALANCER_SKU` | Only `Standard` is allowed |
| `skuTier` | `LOAD_BALANCER_TIER` | Only `Regional` is allowed |
| `frontends` | `LOAD_BALANCER_FRONTENDS` | `[{ name, privateIp }]`; `privateIp` must be a free address inside `SUBNET_ADDRESS_PREFIX` (e.g. `10.40.1.10`) |
| `backendPools` | `LOAD_BALANCER_BACKEND_POOLS` | `[{ name }]` |
| `probes` | `LOAD_BALANCER_PROBES` | `[{ name, protocol, port, intervalInSeconds, numberOfProbes }]` |
| `loadBalancingRules` | `LOAD_BALANCER_RULES` | `[{ name, frontendName, backendPoolName, probeName, protocol, frontendPort, backendPort, idleTimeoutInMinutes, enableFloatingIp, enableTcpReset }]`; the names must match the frontends, pools and probes above |
| `tags` | `RESOURCE_TAGS` | |

Current `dev` values are in [docs/github-environment-variables.md](../../docs/github-environment-variables.md).

## Resource targets and what they trigger

Setting a key to `yes` in `input.json` → `resourceTargets` adds these entries to the deployment plan, in this order (computed from the plan job in [deploy.yml](../../.github/workflows/deploy.yml)). *(auto)* = prerequisite added automatically: it is created only if it does not exist yet (the resource group is always applied). **The variables of an auto-added prerequisite are still required**, because the pipeline validates its parameters and runs What-If before deciding to skip it. `RESOURCE_TAGS` is needed by every run.

| `resourceTargets` key = `yes` | Plan entries triggered (deployment order) | Variables and secrets needed |
|---|---|---|
| `loadBalancer` | `resourceGroup` *(auto)* → `virtualNetwork` *(auto)* → `subnet` *(auto)* → **`loadBalancer`** | `RESOURCE_TAGS`; `VNET_ADDRESS_PREFIXES`, `VNET_DNS_SERVERS`; `SUBNET_ADDRESS_PREFIX`, `SUBNET_SERVICE_ENDPOINTS`, `SUBNET_PRIVATE_ENDPOINT_NETWORK_POLICIES`, `SUBNET_PRIVATE_LINK_SERVICE_NETWORK_POLICIES`; `LOAD_BALANCER_*` (6) |

---

## GitHub Environment variables

Set these in **GitHub → Settings → Environments → `<env>` → Environment variables**. Each environment (`dev`, `qa`, `uat`, `prod`) has its own values; JSON values go on a **single line**. Read only when `resourceTargets.loadBalancer` = `yes`. A required variable that is missing fails the entry with the variable's name.

| Variable | Required | `dev` value |
|---|---|---|
| `LOAD_BALANCER_SKU` | Yes | `Standard` |
| `LOAD_BALANCER_TIER` | Yes | `Regional` |
| `LOAD_BALANCER_FRONTENDS` | Yes | `[{"name":"frontend-private-001","privateIp":"10.40.1.10"}]` |
| `LOAD_BALANCER_BACKEND_POOLS` | Yes | `[{"name":"backend-pool-001","addresses":[]}]` |
| `LOAD_BALANCER_PROBES` | Yes | `[{"name":"probe-tcp-80","protocol":"Tcp","port":80,"intervalInSeconds":15,"numberOfProbes":2}]` |
| `LOAD_BALANCER_RULES` | Yes | `[{"name":"rule-tcp-80","frontendName":"frontend-private-001","backendPoolName":"backend-pool-001","probeName":"probe-tcp-80","protocol":"Tcp","frontendPort":80,"backendPort":80,"idleTimeoutInMinutes":4,"enableFloatingIp":false,"enableTcpReset":true}]` |
| `RESOURCE_TAGS` | Yes | `{"owner":"<owner>","cost-center":"<cost-center>","data-class":"<data-class>","ManagedBy":"Bicep"}` |

## Outputs

| Output | Description |
|---|---|
| `deployedResourceId` | Load balancer resource ID |
| `deployedResourceName` | `lb-pike-<purpose>-<env>` |

---

## SKU notes

| Setting | Value | Notes |
|---|---|---|
| SKU | `Standard` | The Basic SKU is retired by Azure and is not allowed by the module |
| Tier | `Regional` | Global (cross-region) tier is not supported by this module |
