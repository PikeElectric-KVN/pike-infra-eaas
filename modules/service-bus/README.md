# 📨 Service Bus module — `serviceBus.bicep`

Creates a **Service Bus namespace** with optional **queues, topics, subscriptions (with filter rules)**, **Data Sender / Data Receiver grants** to managed identities, an optional **private endpoint** (Premium) and **diagnostics**.

| | |
|---|---|
| **File** | [serviceBus.bicep](serviceBus.bicep) |
| **Azure resources** | `Microsoft.ServiceBus/namespaces` (+ `queues`, `topics`, `topics/subscriptions`, `…/rules`) (`@2024-01-01`); `Microsoft.Authorization/roleAssignments`; `Microsoft.Network/privateEndpoints` (optional); `Microsoft.Insights/diagnosticSettings` (optional) |
| **Deployment scope** | Resource group `rg-<workload>-<env>` |
| **`input.json` key** | `resourceTargets.serviceBus` (variables in the GitHub Environment `dev`) |
| **Name** | `sbns-pike-<env>-<suffix>` (globally unique, 6-character suffix) |
| **Reference** | Joel's Pike-Platform repository, `modules/service-bus` (`main.bicep`, `entities.bicep`, `types.bicep`) |

---

## 🔗 Deployment dependencies

Service Bus needs only the resource group. The private endpoint (Premium) uses an existing subnet and DNS zone.

```mermaid
flowchart LR
    RG["Resource group<br/>rg-&lt;workload&gt;-&lt;env&gt;"]
    RG --> SB["serviceBus.bicep<br/>sbns-pike-&lt;env&gt;-&lt;suffix&gt;"]
    subgraph C["Created"]
      N["Namespace"]
      E["Queues, topics, subscriptions, rules<br/>(SERVICE_BUS.queues / topics)"]
      G["Data Sender / Receiver grants<br/>(SERVICE_BUS.grants)"]
    end
    SB --> N --> E
    SB -.-> G
    SUB["Subnet + private DNS zone"] -.-> PE["Private endpoint<br/>(Premium)"]
    SB -.-> PE
    SB -.-> DIAG["Diagnostic setting<br/>diag-&lt;name&gt;"]
    LAW["Log Analytics workspace<br/>LOG_ANALYTICS_WORKSPACE_ID"] -.-> DIAG
    class RG pre
    class SB main
    class N,E made
    class G,PE,DIAG opt
    class SUB,LAW ext
    classDef pre fill:#fef3c7,stroke:#d97706,color:#78350f
    classDef main fill:#dbeafe,stroke:#2563eb,color:#172554,stroke-width:2px
    classDef made fill:#dcfce7,stroke:#16a34a,color:#14532d
    classDef opt fill:#f3f4f6,stroke:#6b7280,color:#374151,stroke-dasharray:4 3
    classDef ext fill:#ede9fe,stroke:#7c3aed,color:#3b0764
```

**Key:** 🟨 prerequisite the workflow adds to the plan automatically (created only if it does not exist yet) · 🟦 this module · 🟩 created by this module · ⬜ dashed = optional, only when its variable is set · 🟪 must already exist (not deployed here). Solid arrow = must exist first; dashed arrow = optional, or ordering only (runs after it when both are in the plan).

---

## Taken from Joel's module

| Item | Detail |
|---|---|
| Entity shapes | Same queue / topic / subscription / rule types as `types.bicep`, so a JSON entity is written the same way in both repositories |
| Entity defaults | Same AVM 0.17.1 defaults for any setting left out (lock `PT1M`, TTL `P14D`, 10 deliveries, 1024 MB, …), overridable per entity |
| Grants | `send` = Azure Service Bus Data Sender, `receive` = Data Receiver; managed identities only; scope namespace / queue / topic / subscription; name `guid(scope, principal, role)` |
| Fixed security baseline | Entra ID only (`disableLocalAuth`), TLS 1.2, no Owner/Contributor grants — not configurable, as in Joel's module |

Differences: native Bicep resources instead of the AVM registry module, Pike naming and tags, and every namespace setting comes from `SERVICE_BUS_*` variables instead of code.

---

## GitHub Environment

Service Bus reads its variables from the main GitHub Environment `dev` (`environment` in `input.json`), like every other module. It deploys in the main job, into the same resource group `rg-<workload>-dev`.

---

## Resource targets and what they trigger

| `resourceTargets` key = `yes` | Plan entries triggered (deployment order) | Variables needed |
|---|---|---|
| `serviceBus` | `resourceGroup` *(auto)* → **`serviceBus`** | `RESOURCE_TAGS`, `SERVICE_BUS_*` |

---

## GitHub Environment `dev`: setup

No extra setup. The `dev` environment already has the Azure secrets and the federated credential used by the other modules. Add the variables below.

## GitHub Environment variables (`dev`)

| Variable | Required | Example `dev` | Example `prod` | Parameter / notes |
|---|---|---|---|---|
| `SERVICE_BUS_SKU` | Yes | `Standard` | `Premium` | `skuName`: `Standard` / `Premium` |
| `SERVICE_BUS_PUBLIC_NETWORK_ACCESS` | Yes | `Enabled` | `Disabled` | `Enabled` / `Disabled` |
| `RESOURCE_TAGS` | Yes | (already set) | | Shared with the other modules |
| `SERVICE_BUS_CAPACITY` | Optional (Premium) | *(not set)* | `1` | 1, 2, 4, 8, 16 messaging units; default 1 |
| `SERVICE_BUS_ZONE_REDUNDANT` | Optional (Premium) | *(not set)* | `true` | Fixed at creation; default false |
| `SERVICE_BUS_QUEUES` | Optional | `[{"name":"q-sap-orders"}]` | | JSON array, see below; default none |
| `SERVICE_BUS_TOPICS` | Optional | `[{"name":"sbt-sales-created","subscriptions":[{"name":"sbs-erp"}]}]` | | JSON array, see below; default none |
| `SERVICE_BUS_GRANTS` | Optional | `[{"scope":"queue","queue":"q-sap-orders","principalId":"<object-id>","access":"send"}]` | | JSON array; default none |
| `SERVICE_BUS_PRIVATE_ENDPOINT_SUBNET_ID` | Optional (Premium) | *(not set)* | subnet resource ID | Creates `pe-<namespace>` |
| `SERVICE_BUS_PRIVATE_DNS_ZONE_ID` | With a private endpoint | *(not set)* | `privatelink.servicebus.windows.net` zone resource ID | |
| `LOG_ANALYTICS_WORKSPACE_ID` | Optional | workspace resource ID | | Diagnostics (all logs + metrics); not set = none |

JSON values go on a **single line**. The pipeline checks before deploying: a private endpoint needs `Premium` and a DNS zone; capacity and zone redundancy are ignored on `Standard` (warning).

### JSON shapes

**Queue**: only `name` is required.

```json
{"name":"q-sap-orders","lockDuration":"PT5M","maxDeliveryCount":5,"requiresSession":false,"requiresDuplicateDetection":false,"defaultMessageTimeToLive":"P14D","maxSizeInMegabytes":1024,"enablePartitioning":false,"deadLetteringOnMessageExpiration":true}
```

**Topic with subscriptions and a filter rule**:

```json
{"name":"sbt-hr-employee-changed","subscriptions":[{"name":"sbs-payroll","maxDeliveryCount":10,"rules":[{"name":"$Default","filterType":"SqlFilter","sqlFilter":{"sqlExpression":"eventType = 'employee.updated'"}}]}]}
```

**Grant**: `scope` is `namespace`, `queue` (+`queue`), `topic` (+`topic`) or `subscription` (+`topic`, `subscription`, `access` = `receive` only). `access` is `send` or `receive`. `principalId` is the object ID of a managed identity, e.g. the App Service output `principalId`.

Creation-only settings (`requiresSession`, `requiresDuplicateDetection`, `enablePartitioning`, zone redundancy) cannot change after the entity exists.

The deployment identity needs `Microsoft.Authorization/roleAssignments/write` on the resource group when `SERVICE_BUS_GRANTS` is set.

## Outputs

| Output | Description |
|---|---|
| `deployedResourceId` / `deployedResourceName` | The namespace |
| `fullyQualifiedNamespace` | `<name>.servicebus.windows.net`, what apps connect to with their managed identity |
| `queueNames` / `topicNames` | Entities created |
