# Private DNS zone (shared module)

`privateDnsZone.bicep` creates one private DNS zone (global) and one virtual network link to it, with registration
disabled. It is **not** a pipeline entry: no `input.json` flag and no `deploy.yml` entry. A parent module calls it
either unconditionally (PostgreSQL, which always needs its zone for a delegated subnet) or only when the parent creates
the zone itself (private endpoints with an empty zone ID).

| Parameter | Required | Notes |
|---|---|---|
| `zoneName` | ✅ | For example `privatelink.azurecr.io` |
| `virtualNetworkId` | ✅ | VNet to link to |
| `linkName` | ✅ | For example `link-vnet-pike-<env>` |
| `tags` | | Default `{}` |

**Outputs:** `zoneId`, `zoneName`.

**Called by:** `containerRegistry.bicep` (`privatelink.azurecr.io`, only with a private endpoint and no zone ID),
`containerAppsEnvironment.bicep` (`privatelink.<region>.azurecontainerapps.io`, same condition), `postgresql.bicep`
(always, zone name from `POSTGRESQL_PRIVATE_DNS_ZONE_NAME`).

## 🔗 Deployment dependencies

Not a plan entry: a parent module calls it. It needs the VNet to link to.

```mermaid
flowchart LR
    VNET["Virtual network<br/>vnet-pike-&lt;env&gt;"]
    CR["containerRegistry.bicep"] --> PDZ
    CAE["containerAppsEnvironment.bicep"] --> PDZ
    PSQL["postgresql.bicep"] --> PDZ
    VNET --> PDZ["privateDnsZone.bicep"]
    subgraph C["Created"]
      Z["Private DNS zone<br/>privatelink.…"]
      L["VNet link<br/>link-vnet-pike-&lt;env&gt;"]
    end
    PDZ --> Z
    PDZ --> L
    class VNET ext
    class CR,CAE,PSQL pre
    class PDZ main
    class Z,L made
    classDef pre fill:#fef3c7,stroke:#d97706,color:#78350f
    classDef main fill:#dbeafe,stroke:#2563eb,color:#172554,stroke-width:2px
    classDef made fill:#dcfce7,stroke:#16a34a,color:#14532d
    classDef opt fill:#f3f4f6,stroke:#6b7280,color:#374151,stroke-dasharray:4 3
    classDef ext fill:#ede9fe,stroke:#7c3aed,color:#3b0764
```

**Key:** 🟨 prerequisite the workflow adds to the plan automatically (created only if it does not exist yet) · 🟦 this module · 🟩 created by this module · ⬜ dashed = optional, only when its variable is set · 🟪 must already exist (not deployed here). Solid arrow = must exist first; dashed arrow = optional, or ordering only (runs after it when both are in the plan).
