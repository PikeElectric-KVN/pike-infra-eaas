# Private endpoint (shared module)

`privateEndpoint.bicep` creates one private endpoint to a resource and, optionally, its DNS zone group. It is **not** a
pipeline entry: no `input.json` flag and no `deploy.yml` entry. A parent module calls it only when that module's
`privateEndpoint` setting is enabled, so the endpoint is never created unless asked for.

| Parameter | Required | Notes |
|---|---|---|
| `name` | ✅ | Endpoint name, for example `pe-<resource name>`. The NIC is named `nic-<name>` |
| `location` | ✅ | Same region as the target |
| `tags` | | Pass the parent tags |
| `subnetId` | ✅ | Subnet resource ID |
| `targetResourceId` | ✅ | Resource ID of the registry, namespace, environment, ... |
| `groupId` | ✅ | Sub-resource group: `registry`, `namespace`, `managedEnvironments`, ... |
| `dnsZoneConfigName` | | Zone config name, default `default` |
| `privateDnsZoneId` | | Zone ID for the A records. Empty: no zone group |

**Outputs:** `id`.

**Called by:** `containerRegistry.bicep` (`CONTAINER_REGISTRY_PRIVATE_ENDPOINT`), `containerAppsEnvironment.bicep`
(`CONTAINER_APPS_ENVIRONMENT_PRIVATE_ENDPOINT`), `serviceBus.bicep` (`SERVICE_BUS_PRIVATE_ENDPOINT_SUBNET_ID`,
`SERVICE_BUS_PRIVATE_DNS_ZONE_ID`), `dataFactory.bicep` (`DATA_FACTORY_PRIVATE_ENDPOINT_SUBNET_ID`, two endpoints),
`eventGrid.bicep` (`EVENT_GRID_PRIVATE_ENDPOINT_SUBNET_ID`), `redis.bicep` (`REDIS_PRIVATE_ENDPOINT_SUBNET_ID`).

## 🔗 Deployment dependencies

Not a plan entry: a parent module calls it when that module's private endpoint setting is set. The subnet and the private DNS zone must already exist (or be created by the parent).

```mermaid
flowchart LR
    P["Parent module<br/>Container Registry · Container Apps environment ·<br/>Service Bus · Data Factory · Event Grid · Redis"] --> PE
    T["Target resource<br/>(created by the parent)"] --> PE
    S["Subnet<br/>privateEndpointSubnetId"] --> PE
    Z["Private DNS zone<br/>privateDnsZoneId"] -.-> PE
    PE["privateEndpoint.bicep"]
    subgraph C["Created"]
      E["Private endpoint pe-&lt;resource&gt;<br/>+ NIC nic-pe-&lt;resource&gt;"]
      G["DNS zone group<br/>(only with a zone ID)"]
    end
    PE --> E
    PE --> G
    class P,T pre
    class S,Z ext
    class PE main
    class E made
    class G opt
    classDef pre fill:#fef3c7,stroke:#d97706,color:#78350f
    classDef main fill:#dbeafe,stroke:#2563eb,color:#172554,stroke-width:2px
    classDef made fill:#dcfce7,stroke:#16a34a,color:#14532d
    classDef opt fill:#f3f4f6,stroke:#6b7280,color:#374151,stroke-dasharray:4 3
    classDef ext fill:#ede9fe,stroke:#7c3aed,color:#3b0764
```

**Key:** 🟨 prerequisite the workflow adds to the plan automatically (created only if it does not exist yet) · 🟦 this module · 🟩 created by this module · ⬜ dashed = optional, only when its variable is set · 🟪 must already exist (not deployed here). Solid arrow = must exist first; dashed arrow = optional, or ordering only (runs after it when both are in the plan).
