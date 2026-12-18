# Container Apps modules

Two reusable modules and one helper:

| File | Purpose |
|---|---|
| [containerAppsEnvironment.bicep](containerAppsEnvironment.bicep) | The shared Container Apps environment `cae-pike-<env>`, deployed **once** and used by every app. Creates its delegated subnet, optional private endpoint, the private DNS zone of an internal environment, NFS storages and diagnostics. |
| [containerApp.bicep](containerApp.bicep) | **One generic Container App** for every purpose (backend, frontend, runtime worker, PostgreSQL, …). All differences come from one configuration object; `appRole` only builds the name. |
| [environmentDefaultDomainZone.bicep](environmentDefaultDomainZone.bicep) | Helper called by the environment module for an internal environment (`*` and `@` records to the internal load balancer). Not a plan entry. |

Architecture, `input.json` usage, the complete variable inventory, security and the comparison with the reference repositories are in the [container platform README](../README.md).

```mermaid
flowchart LR
    V1["CONTAINER_APPS_ENVIRONMENT_*"] --> E["containerAppsEnvironment.bicep<br/>cae-pike-&lt;env&gt;"]
    V2["CONTAINER_APP_BACKEND_CONFIG"] --> A1["containerApp.bicep<br/>appRole=backend"]
    V3["CONTAINER_APP_FRONTEND_CONFIG"] --> A2["containerApp.bicep<br/>appRole=frontend"]
    V4["CONTAINER_APP_RUNTIME_CONFIG"] --> A3["containerApp.bicep<br/>appRole=runtime"]
    V5["CONTAINER_APP_POSTGRESQL_CONFIG"] --> A4["containerApp.bicep<br/>appRole=psql"]
    E --> A1 & A2 & A3 & A4
```

---

## 🔗 Deployment dependencies

The environment needs the VNet; each app needs the environment and the Key Vault. All are added automatically and created only if missing.

```mermaid
flowchart LR
    RG["Resource group<br/>rg-&lt;workload&gt;-&lt;env&gt;"]
    RG --> VNET["Virtual network<br/>vnet-pike-&lt;env&gt;"]
    VNET --> CAEM["containerAppsEnvironment.bicep<br/>cae-pike-&lt;env&gt;"]
    subgraph E["Created by the environment module"]
      S["Delegated subnet snet-&lt;purpose&gt;-cae"]
      EN["Managed environment<br/>+ workload profiles, storages"]
      DZ["Default-domain private DNS zone<br/>(internal environment)"]
    end
    CAEM --> S --> EN
    CAEM -.-> DZ
    CAEM -.-> PE["Private endpoint + zone<br/>(privateEndpoint)"]
    RG --> KV["Key Vault"]
    CR["Container registry"] -.-> APP
    EN --> APP["containerApp.bicep<br/>ca-&lt;workload&gt;-&lt;role&gt;-&lt;env&gt;"]
    KV --> APP
    subgraph A["Created by the app module"]
      ID["User-assigned identity"]
      RA["AcrPull + Key Vault Secrets User"]
      CA["Container App"]
    end
    APP --> ID --> RA --> CA
    class RG,VNET,KV pre
    class CAEM,APP main
    class S,EN made
    class DZ,PE,CR opt
    classDef pre fill:#fef3c7,stroke:#d97706,color:#78350f
    classDef main fill:#dbeafe,stroke:#2563eb,color:#172554,stroke-width:2px
    classDef made fill:#dcfce7,stroke:#16a34a,color:#14532d
    classDef opt fill:#f3f4f6,stroke:#6b7280,color:#374151,stroke-dasharray:4 3
    classDef ext fill:#ede9fe,stroke:#7c3aed,color:#3b0764
```

**Key:** 🟨 prerequisite the workflow adds to the plan automatically (created only if it does not exist yet) · 🟦 this module · 🟩 created by this module · ⬜ dashed = optional, only when its variable is set · 🟪 must already exist (not deployed here). Solid arrow = must exist first; dashed arrow = optional, or ordering only (runs after it when both are in the plan).

---

## Resource targets and what they trigger

Setting a key to `yes` in `input.json` → `resourceTargets` adds these entries to the deployment plan, in this order (computed from the plan job in [deploy.yml](../../../.github/workflows/deploy.yml)). *(auto)* = prerequisite added automatically: it is created only if it does not exist yet (the resource group is always applied). **The variables of an auto-added prerequisite are still required**, because the pipeline validates its parameters and runs What-If before deciding to skip it. `RESOURCE_TAGS` is needed by every run.

| `resourceTargets` key = `yes` | Plan entries triggered (deployment order) | Variables and secrets needed |
|---|---|---|
| `containerAppsEnvironment` | `resourceGroup` *(auto)* → `virtualNetwork` *(auto)* → **`containerAppsEnvironment`** | `RESOURCE_TAGS`; `VNET_ADDRESS_PREFIXES`, `VNET_DNS_SERVERS`; `CONTAINER_APPS_ENVIRONMENT_*` required (5) |
| `containerAppPostgresql` | `resourceGroup` *(auto)* → `virtualNetwork` *(auto)* → `keyVault` *(auto)* → `containerAppsEnvironment` *(auto)* → **`containerAppPostgresql`** | `RESOURCE_TAGS`; `VNET_ADDRESS_PREFIXES`, `VNET_DNS_SERVERS`; `KEY_VAULT_*` (6); `CONTAINER_APPS_ENVIRONMENT_*` required (5); `CONTAINER_APP_POSTGRESQL_CONFIG`; optional secret `CONTAINER_APP_POSTGRESQL_SECRETS` |
| `containerAppBackend` | `resourceGroup` *(auto)* → `virtualNetwork` *(auto)* → `keyVault` *(auto)* → `containerAppsEnvironment` *(auto)* → **`containerAppBackend`** | `RESOURCE_TAGS`; `VNET_ADDRESS_PREFIXES`, `VNET_DNS_SERVERS`; `KEY_VAULT_*` (6); `CONTAINER_APPS_ENVIRONMENT_*` required (5); `CONTAINER_APP_BACKEND_CONFIG`; optional secret `CONTAINER_APP_BACKEND_SECRETS` |
| `containerAppFrontend` | `resourceGroup` *(auto)* → `virtualNetwork` *(auto)* → `keyVault` *(auto)* → `containerAppsEnvironment` *(auto)* → **`containerAppFrontend`** | `RESOURCE_TAGS`; `VNET_ADDRESS_PREFIXES`, `VNET_DNS_SERVERS`; `KEY_VAULT_*` (6); `CONTAINER_APPS_ENVIRONMENT_*` required (5); `CONTAINER_APP_FRONTEND_CONFIG`; optional secret `CONTAINER_APP_FRONTEND_SECRETS` |
| `containerAppRuntime` | `resourceGroup` *(auto)* → `virtualNetwork` *(auto)* → `keyVault` *(auto)* → `containerAppsEnvironment` *(auto)* → **`containerAppRuntime`** | `RESOURCE_TAGS`; `VNET_ADDRESS_PREFIXES`, `VNET_DNS_SERVERS`; `KEY_VAULT_*` (6); `CONTAINER_APPS_ENVIRONMENT_*` required (5); `CONTAINER_APP_RUNTIME_CONFIG`; optional secret `CONTAINER_APP_RUNTIME_SECRETS` |

- Every app adds the **Container Apps environment** and the **Key Vault** automatically (see [Dependencies added automatically](#dependencies-added-automatically)).
- Ordering links (not prerequisites): every app comes after `containerRegistry`; the backend also comes after `postgresql` and `containerAppPostgresql`. A failed registry blocks the apps; a failed PostgreSQL app blocks the backend only.
- Several apps `yes` = one environment and one Key Vault, shared.

---

## GitHub Environment variables and secrets

Set these in **GitHub → Settings → Environments → `<env>` → Environment variables**. Each environment (`dev`, `qa`, `uat`, `prod`) has its own values; JSON values go on a **single line**. Read only when the matching `resourceTargets` key is `yes`. Optional variables can be left undefined: the module default applies. A required variable that is missing fails the entry with the variable's name.

**Container Apps environment** (`resourceTargets.containerAppsEnvironment`, also added automatically when an app is `yes`):

| Variable | Required | Default | Module parameter |
|---|---|---|---|
| `CONTAINER_APPS_ENVIRONMENT_SUBNET_ADDRESS_PREFIX` | **Yes** | — | `subnetAddressPrefix` (/27 or larger) |
| `CONTAINER_APPS_ENVIRONMENT_INTERNAL` | **Yes** | — | `internal` |
| `CONTAINER_APPS_ENVIRONMENT_ZONE_REDUNDANT` | **Yes** | — | `zoneRedundant` |
| `CONTAINER_APPS_ENVIRONMENT_WORKLOAD_PROFILES` | **Yes** | — | `workloadProfiles` |
| `CONTAINER_APPS_ENVIRONMENT_PUBLIC_NETWORK_ACCESS` | **Yes** | — | `publicNetworkAccess` |
| `RESOURCE_TAGS` | **Yes** | — | `tags` |
| `CONTAINER_APPS_ENVIRONMENT_PEER_ENCRYPTION` | Optional | `true` | `peerTrafficEncryptionEnabled` |
| `CONTAINER_APPS_ENVIRONMENT_MTLS` | Optional | `false` | `mtlsEnabled` |
| `CONTAINER_APPS_ENVIRONMENT_IDENTITY_TYPE` | Optional | `None` | `identityType` |
| `CONTAINER_APPS_ENVIRONMENT_PRIVATE_ENDPOINT` | Optional | `{"enabled":false}` | `privateEndpoint` |
| `CONTAINER_APPS_ENVIRONMENT_NFS_STORAGES` | Optional | `[]` | `nfsStorages` |
| `LOG_ANALYTICS_WORKSPACE_ID` | Optional | no diagnostics | `diagnosticWorkspaceId` |

**Container Apps** (`containerAppBackend`, `containerAppFrontend`, `containerAppRuntime`, `containerAppPostgresql`); `<ROLE>` is `BACKEND`, `FRONTEND`, `RUNTIME` or `POSTGRESQL`:

| Name | Kind | Required | Module parameter |
|---|---|---|---|
| `CONTAINER_APP_<ROLE>_CONFIG` | Variable | **Yes** when that app is `yes` | `app` (whole app definition, see [section 3](#3-app-configuration-container_app_role_config) and [examples](#5-examples-per-purpose)) |
| `CONTAINER_APP_<ROLE>_SECRETS` | **Secret** | Optional | `secretValues` (`@secure()` object, see [section 4](#4-secrets-for-apps)) |
| `RESOURCE_TAGS` | Variable | **Yes** | `tags` |
| `LOG_ANALYTICS_WORKSPACE_ID` | Variable | Optional | `diagnosticWorkspaceId` |

---

## Dependencies added automatically

Every Container App has two hard prerequisites, added to the plan automatically (like the resource group) when they are `no` in `input.json`, and created only if they do not exist yet:

| Prerequisite | Chain | Why |
|---|---|---|
| Container Apps environment `cae-pike-<env>` | Resource group → VNet → environment | Every app runs in it |
| Key Vault `kvpike<purpose><env><suffix>` | Resource group → Key Vault | App secrets are read from it (`{keyVault}` references with `"useDeployedKeyVault": true`) |

The Key Vault uses the `KEY_VAULT_*` variables (see [modules/security/README.md](../../security/README.md#github-environment-variables)), so they must be set whenever a Container App is `yes`. With `KEY_VAULT_RBAC_AUTHORIZATION=true`, the app identity gets *Key Vault Secrets User* automatically. **The secrets come from the GitHub secret `KEY_VAULT_SECRETS`** (for example `{"runtime-key":"<value>","database-url":"<connection string>"}`): the workflow writes them into the vault when it deploys the Key Vault, before any app. Every name an app references must be in it, or the app's revision fails to start. Details: [Key Vault README](../../security/README.md#secrets-key_vault_secrets).

---

## Prerequisite: allow the deployment identity to assign roles

Each Container App gets a managed identity, and [containerApp.bicep](containerApp.bicep) grants it **AcrPull** on the deployed registry (and **Key Vault Secrets User** on the deployed Key Vault when the app reads Key Vault secrets). Creating these role assignments needs `Microsoft.Authorization/roleAssignments/write`, which **Contributor does not include**. Without it, every Container App entry fails at What-If with:

```text
Authorization failed for template resource '<guid>' of type 'Microsoft.Authorization/roleAssignments'.
The client '***' with object id '<object id>' does not have permission to perform action
'Microsoft.Authorization/roleAssignments/write' at scope '.../registries/<registry>/...'
```

**Fix in the Azure portal** (once per subscription), for the app registration used by the workflow's OIDC login (`AZURE_CLIENT_ID`; here **BIFROST-Github-Actions**):

1. Open **Subscriptions** → your subscription → **Access control (IAM)** → **+ Add** → **Add role assignment**.
2. **Role** tab → **Privileged administrator roles** → **Role Based Access Control Administrator** → **Next**.
3. **Members** tab → **User, group, or service principal** → **+ Select members** → search **BIFROST-Github-Actions** → **Select** → **Next**.
4. **Conditions** tab → **Allow user to only assign selected roles to selected principals (fewer privileges)** → **Select roles and principals** → **Constrain roles and principal types**:
   - **Roles:** `AcrPull`, `Key Vault Secrets User`
   - **Principal types:** `Service principals`

   Don't choose **Constrain roles and principals**: the app identities don't exist until the deployment creates them, so they cannot be picked in advance.
5. **Review + assign**. Wait about 5–10 minutes for it to apply, then start a new run.

---

## 1. containerAppsEnvironment.bicep — parameters

"Source" says where the workflow takes the value from. `input.json` sources are the naming tokens; every other value is a GitHub Environment variable.

| Parameter | Type | Required | Default | Source | Description |
|---|---|---|---|---|---|
| `environmentName` | string | Yes | — | `input.json` → `environment` | `dev`, `qa`, `uat`, `prod` |
| `workload` | string | Yes | — | `input.json` → `target.workload` | Workload tag |
| `purpose` | string | Yes | — | `input.json` → `target.purpose` | Used in the subnet name `snet-<purpose>-cae` |
| `location` | string | Yes | — | `input.json` → `target.location` | Must match the VNet region |
| `subnetAddressPrefix` | string | Yes | — | `CONTAINER_APPS_ENVIRONMENT_SUBNET_ADDRESS_PREFIX` | CIDR of the delegated subnet, /27 or larger. Fixed at creation. |
| `internal` | bool | Yes | — | `CONTAINER_APPS_ENVIRONMENT_INTERNAL` | `true` = internal load balancer, no public IP. Fixed at creation. |
| `zoneRedundant` | bool | Yes | — | `CONTAINER_APPS_ENVIRONMENT_ZONE_REDUNDANT` | Spread across availability zones. Fixed at creation. |
| `workloadProfiles` | array | Yes | — | `CONTAINER_APPS_ENVIRONMENT_WORKLOAD_PROFILES` | At least one profile, for example Consumption and/or dedicated `D4` with `minimumCount`/`maximumCount` |
| `publicNetworkAccess` | string | Yes | — | `CONTAINER_APPS_ENVIRONMENT_PUBLIC_NETWORK_ACCESS` | `Enabled`/`Disabled`; an internal environment is always `Disabled` |
| `peerTrafficEncryptionEnabled` | bool | No | `true` | `CONTAINER_APPS_ENVIRONMENT_PEER_ENCRYPTION` | Encrypts app-to-app traffic |
| `mtlsEnabled` | bool | No | `false` | `CONTAINER_APPS_ENVIRONMENT_MTLS` | Mutual TLS between apps |
| `identityType` | string | No | `None` | `CONTAINER_APPS_ENVIRONMENT_IDENTITY_TYPE` | `None` or `SystemAssigned` |
| `privateEndpoint` | object | No | `{"enabled":false}` | `CONTAINER_APPS_ENVIRONMENT_PRIVATE_ENDPOINT` | `{"enabled":true,"subnetName":"snet-app","privateDnsZoneId":""}` — subnet defaults to `snet-<purpose>`; empty zone ID creates `privatelink.<region>.azurecontainerapps.io` |
| `nfsStorages` | array | No | `[]` | `CONTAINER_APPS_ENVIRONMENT_NFS_STORAGES` | NFS Azure Files shares: `[{"name","server","shareName","accessMode"}]` |
| `diagnosticWorkspaceId` | string | No | `''` | `LOG_ANALYTICS_WORKSPACE_ID` | Empty = no diagnostic setting and no app log destination |
| `tags` | object | Yes | — | `RESOURCE_TAGS` | `env` and `workload` are added |

**Outputs:** `deployedResourceId`, `deployedResourceName`, `defaultDomain`, `staticIp`, `infrastructureSubnetId`, `principalId`.

**Fixed baseline:** VNet-integrated with a subnet delegated to `Microsoft.App/environments`; internal ⇒ public network access `Disabled`; app logs use the `azure-monitor` destination (through the diagnostic setting, no shared key).

**Example values (`dev`, internal environment):**

| Variable | Value |
|---|---|
| `CONTAINER_APPS_ENVIRONMENT_SUBNET_ADDRESS_PREFIX` | `10.40.8.0/27` |
| `CONTAINER_APPS_ENVIRONMENT_INTERNAL` | `true` |
| `CONTAINER_APPS_ENVIRONMENT_ZONE_REDUNDANT` | `false` (`true` in `prod`) |
| `CONTAINER_APPS_ENVIRONMENT_WORKLOAD_PROFILES` | `[{"name":"Consumption","workloadProfileType":"Consumption"}]` |
| `CONTAINER_APPS_ENVIRONMENT_PUBLIC_NETWORK_ACCESS` | `Disabled` |

---

## 2. containerApp.bicep — parameters

| Parameter | Type | Required | Default | Source | Description |
|---|---|---|---|---|---|
| `environmentName` | string | Yes | — | `input.json` → `environment` | `dev`, `qa`, `uat`, `prod` |
| `workload` | string | Yes | — | `input.json` → `target.workload` | Used in the name and the tag |
| `purpose` | string | Yes | — | `input.json` → `target.purpose` | Used to find the deployed registry and Key Vault |
| `location` | string | Yes | — | `input.json` → `target.location` | Same region as the environment |
| `appRole` | string | Yes | — | Workflow (`backend`, `frontend`, `runtime`, `psql`) | Only builds the name `ca-<workload>-<appRole>-<env>` |
| `app` | object | Yes | — | `CONTAINER_APP_<ROLE>_CONFIG` | The whole app definition ([section 3](#3-app-configuration-container_app_role_config)); no secret values |
| `secretValues` | secureObject | No | `{}` | GitHub **secret** `CONTAINER_APP_<ROLE>_SECRETS` | `{"secret-name":"value"}` for values that cannot live in Key Vault |
| `diagnosticWorkspaceId` | string | No | `''` | `LOG_ANALYTICS_WORKSPACE_ID` | App metrics |
| `tags` | object | Yes | — | `RESOURCE_TAGS` | `env` and `workload` are added |

**Outputs:** `deployedResourceId`, `deployedResourceName`, `fqdn`, `latestRevisionName`, `principalId` (system-assigned), `userAssignedIdentityId`, `userAssignedIdentityPrincipalId`, `userAssignedIdentityClientId`, `registryLoginServer`.

---

## 3. App configuration (`CONTAINER_APP_<ROLE>_CONFIG`)

One JSON object per app, entered on a single line in the GitHub variable. Keys follow the [Microsoft.App/containerApps](https://learn.microsoft.com/azure/templates/microsoft.app/containerapps) schema, so any property of that API can be used; the module adds three conveniences (`identity`, `registry`, `keyVault`).

| Key | Required | Default | Maps to | Notes |
|---|---|---|---|---|
| `containers` | **Yes** | — | `template.containers` | Name, image, `resources.cpu`/`memory`, `command`, `args`, `env` (`value` or `secretRef`), `probes`, `volumeMounts`. More than one = sidecars. `{registry}` in `image` = login server of the deployed registry. |
| `initContainers` | No | none | `template.initContainers` | Same schema; `{registry}` is replaced too |
| `ingress` | No | **no ingress** | `configuration.ingress` | Absent, `{}` or `{"enabled":false}` = no ingress. Otherwise `external`, `targetPort`, `exposedPort`, `transport` (`auto`, `http`, `http2`, `tcp`), `allowInsecure`, `traffic`, `corsPolicy`, `ipSecurityRestrictions`, `stickySessions`, `clientCertificateMode`, `customDomains`, `additionalPortMappings` |
| `scale` | No | Azure default (0–10) | `template.scale` | `minReplicas`, `maxReplicas`, `cooldownPeriod`, `pollingInterval`, `rules` (`http`, `tcp`, `azureQueue`, `custom`) |
| `volumes` | No | none | `template.volumes` | `EmptyDir`, `NfsAzureFile` (`storageName` from the environment's `nfsStorages`), `Secret` |
| `activeRevisionsMode` | No | `Single` | `configuration.activeRevisionsMode` | `Single` or `Multiple` (traffic splitting) |
| `maxInactiveRevisions`, `revisionSuffix`, `terminationGracePeriodSeconds` | No | Azure default | same names | |
| `workloadProfileName` | No | Azure default (Consumption) | `workloadProfileName` | Must exist in `CONTAINER_APPS_ENVIRONMENT_WORKLOAD_PROFILES` |
| `dapr` | No | off | `configuration.dapr` | `{"enabled":true,"appId":"…","appPort":8000,"appProtocol":"http"}` |
| `identitySettings` | No | none | `configuration.identitySettings` | Per-identity lifecycle (`Init`, `Main`, `All`) |
| `registries` | No | none | `configuration.registries` | External registries; `"identity":"created"` = module-created identity, `"system"` = system-assigned |
| `secrets` | No | none | `configuration.secrets` | **Key Vault references only**: `{"name","keyVaultUrl","identity"}`. `{keyVault}` in the URL = deployed vault; `identity` `created` / `system` / resource ID |
| `identity` | No | `{"type":"None"}` | `identity` | `type` (`None`, `SystemAssigned`, `UserAssigned`, `SystemAssigned,UserAssigned`), `userAssignedIdentityIds`, `createUserAssignedIdentity` |
| `registry` | No | off | — | `{"useDeployedRegistry":true}` pulls from `crpike<purpose><env><suffix>` in the same resource group; optional `pullRoleDefinitionId` (default AcrPull; use an ABAC repository role when the registry is in ABAC mode) |
| `keyVault` | No | off | — | `{"useDeployedKeyVault":true}` grants *Key Vault Secrets User* on `kvpike<purpose><env><suffix>` before the app is created |

**Identity rule:** when `registry.useDeployedRegistry` or `keyVault.useDeployedKeyVault` is `true`, the module creates `id-<workload>-<role>-<env>` (unless `createUserAssignedIdentity` is `false`), grants it the roles, and only then creates the app. A system-assigned identity cannot be used for the first pull because it does not exist until the app does.

**Single-line conversion:** keep the readable JSON in your own notes, then minify it before pasting into GitHub:

```powershell
Get-Content backend.json -Raw | ConvertFrom-Json | ConvertTo-Json -Depth 30 -Compress
```

```bash
jq -c . backend.json
```

---

## 4. Secrets for apps

| Option | When | How |
|---|---|---|
| **Key Vault reference** (preferred) | Any secret the app reads at run time | Put the secret in Key Vault; in `secrets` add `{"name":"database-url","keyVaultUrl":"{keyVault}/secrets/database-url","identity":"created"}`; reference it in `env` with `"secretRef":"database-url"` |
| **GitHub secret** `CONTAINER_APP_<ROLE>_SECRETS` | A value that must come from GitHub (for example the first PostgreSQL password before Key Vault exists) | Secret value `{"postgres-password":"<value>"}`; reference it with `"secretRef":"postgres-password"` |

Never put a secret value in `CONTAINER_APP_<ROLE>_CONFIG` (it is a plain variable, visible to anyone with repository read access to settings and written to the run log).

---

## 5. Examples per purpose

All four examples below were run through the workflow's own parameter validation (see the [validation results](../README.md#11-validation-results)). They are the generic module's answer to Kiran's `backendContainerApp`, `frontendContainerApp`, `runtimeContainerApp` and `postgresContainerApp`, without their hardcoded values and without registry admin passwords.

### 5.1 Backend (`CONTAINER_APP_BACKEND_CONFIG`) — external API with CORS, three probes, HTTP + CPU scaling, Key Vault secret

```json
{
  "workloadProfileName": "Consumption",
  "registry": { "useDeployedRegistry": true },
  "keyVault": { "useDeployedKeyVault": true },
  "containers": [
    {
      "name": "backend",
      "image": "{registry}/pike-backend:1.0.0",
      "resources": { "cpu": 0.5, "memory": "1Gi" },
      "env": [
        { "name": "DATABASE_URL", "secretRef": "database-url" },
        { "name": "FRONTEND_URL", "value": "https://app.example.com" }
      ],
      "probes": [
        { "type": "Startup", "httpGet": { "path": "/health", "port": 8000 }, "initialDelaySeconds": 10, "periodSeconds": 10, "failureThreshold": 30 },
        { "type": "Liveness", "httpGet": { "path": "/health", "port": 8000 }, "periodSeconds": 30, "failureThreshold": 3 },
        { "type": "Readiness", "httpGet": { "path": "/health", "port": 8000 }, "periodSeconds": 10, "failureThreshold": 3 }
      ]
    }
  ],
  "ingress": {
    "external": true,
    "targetPort": 8000,
    "transport": "auto",
    "allowInsecure": false,
    "corsPolicy": {
      "allowedOrigins": ["https://app.example.com"],
      "allowedMethods": ["GET", "POST", "PUT", "PATCH", "DELETE", "OPTIONS"],
      "allowedHeaders": ["*"],
      "allowCredentials": true
    }
  },
  "scale": {
    "minReplicas": 1,
    "maxReplicas": 3,
    "rules": [
      { "name": "http-scaling", "http": { "metadata": { "concurrentRequests": "50" } } },
      { "name": "cpu-scaling", "custom": { "type": "cpu", "metadata": { "type": "Utilization", "value": "70" } } }
    ]
  },
  "secrets": [
    { "name": "database-url", "keyVaultUrl": "{keyVault}/secrets/database-url", "identity": "created" }
  ]
}
```

### 5.2 Frontend (`CONTAINER_APP_FRONTEND_CONFIG`) — external web UI on port 80

```json
{
  "registry": { "useDeployedRegistry": true },
  "containers": [
    {
      "name": "frontend",
      "image": "{registry}/pike-frontend:1.0.0",
      "resources": { "cpu": 0.25, "memory": "0.5Gi" },
      "probes": [
        { "type": "Liveness", "httpGet": { "path": "/health", "port": 80 }, "initialDelaySeconds": 10, "periodSeconds": 30 }
      ]
    }
  ],
  "ingress": { "external": true, "targetPort": 80, "transport": "auto" },
  "scale": {
    "minReplicas": 1,
    "maxReplicas": 3,
    "rules": [ { "name": "http-scaling", "http": { "metadata": { "concurrentRequests": "100" } } } ]
  }
}
```

### 5.3 Runtime worker (`CONTAINER_APP_RUNTIME_CONFIG`) — no ingress, background queue poller

```json
{
  "registry": { "useDeployedRegistry": true },
  "keyVault": { "useDeployedKeyVault": true },
  "containers": [
    {
      "name": "runtime",
      "image": "{registry}/pike-runtime:1.0.0",
      "resources": { "cpu": 0.5, "memory": "1Gi" },
      "env": [
        { "name": "PIKE_RUNTIME_KEY", "secretRef": "runtime-key" },
        { "name": "POLL_INTERVAL", "value": "2" },
        { "name": "PYTHONUNBUFFERED", "value": "1" }
      ]
    }
  ],
  "scale": {
    "minReplicas": 1,
    "maxReplicas": 3,
    "rules": [ { "name": "cpu-scale", "custom": { "type": "cpu", "metadata": { "type": "Utilization", "value": "70" } } } ]
  },
  "secrets": [
    { "name": "runtime-key", "keyVaultUrl": "{keyVault}/secrets/runtime-key", "identity": "created" }
  ]
}
```

To scale on real queue depth instead of CPU, replace the rule with an Azure Queue rule that authenticates with the created identity: `{"name":"queue","azureQueue":{"accountName":"<account>","queueName":"jobs","queueLength":20,"identity":"<identity resource ID>"}}`.

### 5.4 PostgreSQL (`CONTAINER_APP_POSTGRESQL_CONFIG`) — internal TCP 5432, one replica (dev/test)

```json
{
  "registry": { "useDeployedRegistry": true },
  "containers": [
    {
      "name": "postgres",
      "image": "{registry}/postgres:16-alpine",
      "resources": { "cpu": 1, "memory": "2Gi" },
      "env": [
        { "name": "POSTGRES_USER", "value": "pikeadmin" },
        { "name": "POSTGRES_DB", "value": "pikedb" },
        { "name": "POSTGRES_PASSWORD", "secretRef": "postgres-password" },
        { "name": "PGDATA", "value": "/var/lib/postgresql/data/pgdata" }
      ],
      "probes": [ { "type": "Liveness", "tcpSocket": { "port": 5432 }, "periodSeconds": 30, "failureThreshold": 3 } ],
      "volumeMounts": [ { "volumeName": "pgdata", "mountPath": "/var/lib/postgresql/data" } ]
    }
  ],
  "volumes": [ { "name": "pgdata", "storageType": "EmptyDir" } ],
  "ingress": { "external": false, "transport": "tcp", "targetPort": 5432, "exposedPort": 5432 },
  "scale": { "minReplicas": 1, "maxReplicas": 1 }
}
```

GitHub secret `CONTAINER_APP_POSTGRESQL_SECRETS`: `{"postgres-password":"<strong password>"}`. The workflow imports the image into the registry when `CONTAINER_REGISTRY` → `imports` lists it (`[{"source":"docker.io/library/postgres:16-alpine","image":"postgres:16-alpine"}]`), which avoids Docker Hub rate limits and keeps pulls private.

**Persistent variant (NFS):** set `CONTAINER_APPS_ENVIRONMENT_NFS_STORAGES` to `[{"name":"pgdata","server":"<account>.file.core.windows.net","shareName":"/<account>/pgdata"}]` and replace the volume with `{"name":"pgdata","storageType":"NfsAzureFile","storageName":"pgdata"}`. The storage account must be **Premium FileStorage** with an NFS share and network access from `snet-<purpose>-cae`.

The backend reaches it at `ca-<workload>-psql-<env>:5432` inside the environment (for example `DATABASE_URL=postgresql://pikeadmin:<password>@ca-platform-svc-psql-dev:5432/pikedb`, stored in Key Vault).

---

## 6. PostgreSQL: Container App or Flexible Server?

PostgreSQL is supported as a Container App **and** through the existing managed module. Both are plain `resourceTargets`, so the choice is per environment and can change later without touching Bicep:

| `input.json` | Deploys | Module |
|---|---|---|
| `"containerAppPostgresql": "yes"` | PostgreSQL in a container | `containerApp.bicep` (`appRole=psql`) |
| `"postgresql": "yes"` | Azure Database for PostgreSQL Flexible Server | [modules/database/postgresql.bicep](../../database/postgresql.bicep) |

The backend does not care which one it uses: its `DATABASE_URL` Key Vault secret points to either host.

### 6.1 Evaluation of PostgreSQL as a Container App

| Topic | Finding |
|---|---|
| **Deployment** | Works with the generic module: official `postgres` image (mirrored into ACR), internal TCP ingress on 5432, exactly one replica (`minReplicas = maxReplicas = 1`), single revision mode. More than one replica would mean several independent databases, or corruption if they shared one volume. |
| **Persistent storage** | `EmptyDir` is ephemeral: data is lost on every restart, new revision, or replica move. **Azure Files SMB does not work**: it does not support `chmod`/`chown`, so `initdb` fails with *Operation not permitted* (confirmed in Kiran's `postgresContainerApp.bicep`). **Azure Files NFS** (Premium FileStorage) supports POSIX permissions and is the only workable persistent option; it is network storage, so latency is higher than a managed disk, and `PGDATA` must be a sub-directory of the mount. |
| **Azure Files integration** | NFS shares are registered on the environment (`CONTAINER_APPS_ENVIRONMENT_NFS_STORAGES`, no account key needed) and mounted with `storageType: NfsAzureFile`. The storage account and share are not created by these modules. |
| **Data persistence and backup** | No built-in backup or point-in-time restore. Options: scheduled `pg_dump` (needs a Container Apps job — not implemented) to Blob storage; Azure Files share snapshots, which are only crash-consistent. Restores are manual. |
| **High availability** | None: no replication, no automatic failover. A restart (platform maintenance, revision, node move) is downtime. A zone-redundant environment does not make a single replica highly available. No SLA covers the data. |
| **Networking and security** | Internal ingress only, reachable inside the environment/VNet. TCP ingress does not terminate TLS, so enable SSL inside PostgreSQL if required. Password authentication only (no Entra ID), password from Key Vault or the GitHub secret. No Defender for open-source databases, no audit logging beyond container logs. |

### 6.2 Comparison

| Capability | PostgreSQL Container App | Flexible Server (`postgresql` target) |
|---|---|---|
| Backups / PITR | Manual (`pg_dump`, snapshots) | Automatic, 7–35 days PITR (`POSTGRESQL_BACKUP_RETENTION_DAYS`), optional geo-redundant |
| High availability | None | Same-zone or zone-redundant standby, automatic failover (`POSTGRESQL_HA_MODE`) |
| SLA | None for the data | Up to 99.99 % with zone-redundant HA |
| Storage | EmptyDir (lost) or NFS Azure Files | Managed premium storage, auto-grow |
| Authentication | Password | Password and/or Microsoft Entra ID |
| Networking | Internal TCP ingress in the environment | Delegated subnet + private DNS (module creates both) |
| Patching / upgrades | You rebuild the image | Managed minor-version patching, maintenance windows |
| Cost | Lowest (shares environment capacity) | Higher (dedicated compute, from Burstable B1ms) |
| Best for | Dev, test, demos, disposable environments | QA, UAT and **production** |

**Recommendation:** use the PostgreSQL Container App only for `dev`/test environments where losing data is acceptable (EmptyDir) or tolerable (NFS). Use the Flexible Server (`"postgresql": "yes"`) for anything that holds real data — in particular `prod`. The deployment flags let each environment choose independently.

---

## 7. Limitations specific to these modules

- Container App names are limited to **32 characters**: `ca-<workload>-<role>-<env>`. The `plan` job rejects longer names; shorten `target.workload` if needed.
- One app per role and environment per resource group. Adding a purpose = one `containerApp(...)` line in the `deploy.yml` catalogue and a `CONTAINER_APP_<ROLE>_CONFIG` variable.
- The environment is always VNet-integrated (needs the VNet; it is auto-added). Changing internal mode, zone redundancy or the subnet needs a new environment.
- `ingress.customDomains` needs a certificate on the environment, which these modules do not create.
- SMB Azure Files, Container Apps jobs, Dapr components and managed certificates are not implemented.
- `{registry}` resolves only to the registry of **this** resource group; for a shared registry elsewhere use `registries` with its server and an identity that has AcrPull on it.
