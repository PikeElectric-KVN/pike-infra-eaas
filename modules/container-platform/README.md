# Container Platform modules — Azure Container Apps and Azure Container Registry

Reusable Bicep modules for **Azure Container Apps** (environment + any number of apps) and **Azure Container Registry**, deployed by the existing [deploy.yml](../../.github/workflows/deploy.yml) workflow on the PIKE pattern: `input.json` says **what** (`"yes"`/`"no"`), the GitHub Environment says **how** (variables and secrets), and the modules build the names.

| Module | Deploys | Details |
|---|---|---|
| [container-apps/containerAppsEnvironment.bicep](container-apps/containerAppsEnvironment.bicep) | Container Apps environment `cae-pike-<env>` + its delegated subnet, optional private endpoint, internal DNS zone, NFS storages, diagnostics | [container-apps/README.md](container-apps/README.md) |
| [container-apps/containerApp.bicep](container-apps/containerApp.bicep) | **One generic** Container App `ca-<workload>-<role>-<env>` (backend, frontend, runtime, PostgreSQL or any future purpose), optional pull identity and role grants | [container-apps/README.md](container-apps/README.md) |
| [container-apps/environmentDefaultDomainZone.bicep](container-apps/environmentDefaultDomainZone.bicep) | Helper used by the environment module (private DNS zone of an internal environment). Not a plan entry. | — |
| [container-registry/containerRegistry.bicep](container-registry/containerRegistry.bicep) | Container registry `crpike<purpose><env><suffix>`, role assignments (incl. ABAC), CMK, private endpoint + DNS, diagnostics | [container-registry/README.md](container-registry/README.md) |

```text
modules/container-platform/
├── README.md                                  # this file: architecture, configuration, variables, security, evaluation
├── container-apps/
│   ├── containerAppsEnvironment.bicep         # shared environment (deployed once, used by every app)
│   ├── containerApp.bicep                     # ONE generic app module for every purpose
│   ├── environmentDefaultDomainZone.bicep     # helper: private DNS for an internal environment
│   └── README.md                              # parameters, app configuration schema, per-purpose examples, PostgreSQL evaluation
└── container-registry/
    ├── containerRegistry.bicep
    └── README.md                              # parameters, SKU matrix, Azure portal feature evaluation
```

---

## 🔗 Deployment dependencies

Every Container App needs the environment and the Key Vault (both added automatically). The registry runs first when it is in the plan, so imported images exist. The Backend app also runs after PostgreSQL and the PostgreSQL Container App.

```mermaid
flowchart LR
    RG["Resource group<br/>rg-&lt;workload&gt;-&lt;env&gt;"]
    RG --> VNET["Virtual network<br/>vnet-pike-&lt;env&gt;"]
    RG --> CR["Container registry<br/>crpike&lt;purpose&gt;&lt;env&gt;&lt;suffix&gt;"]
    RG --> KV["Key Vault"]
    VNET --> CAE["Container Apps environment<br/>cae-pike-&lt;env&gt; + snet-&lt;purpose&gt;-cae"]
    CR -. "images imported first" .-> APPS
    CAE --> APPS["Container App<br/>ca-&lt;workload&gt;-&lt;role&gt;-&lt;env&gt;"]
    KV --> APPS
    subgraph C["Created per app"]
      ID["User-assigned identity"]
      RA["AcrPull + Key Vault Secrets User"]
      A["Container App"]
    end
    APPS --> ID --> RA --> A
    PSQL["PostgreSQL / PostgreSQL Container App"] -. "Backend only" .-> APPS
    class RG,VNET,KV,CAE pre
    class CR opt
    class APPS main
    class ID,RA,A made
    class PSQL opt
    classDef pre fill:#fef3c7,stroke:#d97706,color:#78350f
    classDef main fill:#dbeafe,stroke:#2563eb,color:#172554,stroke-width:2px
    classDef made fill:#dcfce7,stroke:#16a34a,color:#14532d
    classDef opt fill:#f3f4f6,stroke:#6b7280,color:#374151,stroke-dasharray:4 3
    classDef ext fill:#ede9fe,stroke:#7c3aed,color:#3b0764
```

**Key:** 🟨 prerequisite the workflow adds to the plan automatically (created only if it does not exist yet) · 🟦 this module · 🟩 created by this module · ⬜ dashed = optional, only when its variable is set · 🟪 must already exist (not deployed here). Solid arrow = must exist first; dashed arrow = optional, or ordering only (runs after it when both are in the plan).

---

## Contents

1. [Quick start](#1-quick-start)
2. [Architecture](#2-architecture)
3. [Design decisions](#3-design-decisions)
4. [input.json configuration](#4-inputjson-configuration)
5. [Environment variables and secrets](#5-environment-variables-and-secrets)
6. [Deployment instructions](#6-deployment-instructions)
7. [Security](#7-security)
8. [Azure features: supported and not supported](#8-azure-features-supported-and-not-supported)
9. [Permissions and additional Azure services](#9-permissions-and-additional-azure-services)
10. [Limitations](#10-limitations)
11. [Validation results](#11-validation-results)
12. [Comparison with the reference implementations](#12-comparison-with-the-reference-implementations)

---

## 1. Quick start

1. In the GitHub Environment (for example `dev`), add the **required** variables from [section 5](#5-environment-variables-and-secrets): the registry settings, the environment settings and one `CONTAINER_APP_<ROLE>_CONFIG` per app you enable. Copy the examples from [container-apps/README.md](container-apps/README.md#5-examples-per-purpose).
2. In [input.json](../../input.json), set the targets you want to `"yes"`:

   ```json
   "resourceTargets": {
     "...": "existing targets unchanged",
     "containerRegistry": "yes",
     "containerAppsEnvironment": "yes",
     "containerAppPostgresql": "no",
     "containerAppBackend": "yes",
     "containerAppFrontend": "yes",
     "containerAppRuntime": "no"
   }
   ```

3. Run **Actions → PIKE Modular Azure Infrastructure Deployment → Run workflow**. The plan summary shows the order and the name check. Each entry is validated and previewed with What-If before it is deployed.

---

## 2. Architecture

### 2.1 How a request becomes resources

```mermaid
flowchart LR
    IJ[/"input.json<br/>resourceTargets: yes / no"/]
    GV["GitHub Environment variables<br/>CONTAINER_REGISTRY_*<br/>CONTAINER_APPS_ENVIRONMENT_*<br/>CONTAINER_APP_&lt;ROLE&gt;_CONFIG<br/>LOG_ANALYTICS_WORKSPACE_ID · RESOURCE_TAGS"]
    GS["GitHub Environment secrets<br/>AZURE_* (OIDC)<br/>CONTAINER_APP_&lt;ROLE&gt;_SECRETS (optional)"]
    PLAN["plan job<br/>validate flags + names<br/>add prerequisites<br/>order entries"]
    ACT["deploy-bicep action<br/>map vars → parameters<br/>type + allowed-value checks<br/>What-If → deploy"]
    CR["containerRegistry.bicep"]
    CAE["containerAppsEnvironment.bicep"]
    CA["containerApp.bicep<br/>(once per enabled app)"]
    INV["inventory CSV"]

    IJ --> PLAN --> ACT
    GV --> ACT
    GS --> ACT
    ACT --> CR & CAE & CA
    ACT --> INV
```

### 2.2 What is deployed in Azure

```mermaid
flowchart TB
    subgraph RG["Resource group rg-&lt;workload&gt;-&lt;env&gt;"]
        subgraph VNET["vnet-pike-&lt;env&gt; (existing or auto-added)"]
            SCAE["snet-&lt;purpose&gt;-cae<br/>delegated to Microsoft.App/environments"]
            SPE["snet-&lt;purpose&gt;<br/>private endpoints"]
        end
        CAE["Container Apps environment<br/>cae-pike-&lt;env&gt;<br/>internal or external · workload profiles · zone redundancy"]
        BE["ca-&lt;workload&gt;-backend-&lt;env&gt;"]
        FE["ca-&lt;workload&gt;-frontend-&lt;env&gt;"]
        RT["ca-&lt;workload&gt;-runtime-&lt;env&gt;<br/>(no ingress)"]
        PG["ca-&lt;workload&gt;-psql-&lt;env&gt;<br/>(internal TCP 5432)"]
        ID["id-&lt;workload&gt;-&lt;role&gt;-&lt;env&gt;<br/>pull / Key Vault identity"]
        ACR["Container registry<br/>crpike&lt;purpose&gt;&lt;env&gt;&lt;suffix&gt;"]
        KV["Key Vault kvpike…<br/>(existing keyVault module)"]
        PEACR["pe-crpike…"]
        DNS["Private DNS zones<br/>privatelink.azurecr.io<br/>&lt;env default domain&gt; (internal)"]
    end
    LAW[("Log Analytics workspace<br/>LOG_ANALYTICS_WORKSPACE_ID")]

    SCAE --- CAE
    CAE --> BE & FE & RT & PG
    ID -. "AcrPull" .-> ACR
    ID -. "Key Vault Secrets User" .-> KV
    BE & FE & RT & PG -. "use" .-> ID
    PEACR --- SPE
    PEACR --> ACR
    PEACR -.- DNS
    CAE & ACR -. "diagnostics" .-> LAW

    classDef net fill:#dcfce7,stroke:#16a34a,color:#14532d
    classDef app fill:#dbeafe,stroke:#2563eb,color:#172554
    classDef sec fill:#fef3c7,stroke:#d97706,color:#78350f
    class VNET,SCAE,SPE,PEACR,DNS net
    class CAE,BE,FE,RT,PG app
    class ID,ACR,KV sec
```

### 2.3 Module responsibilities and dependencies

| `resourceTargets` key | Module | Hard prerequisite (added automatically) | Ordering only (when also in the plan) | Looks up |
|---|---|---|---|---|
| `containerRegistry` | `containerRegistry.bicep` | Resource group | `subnet` (private endpoint subnet) | `vnet-pike-<env>` / `snet-<purpose>` only when the private endpoint is enabled |
| `containerAppsEnvironment` | `containerAppsEnvironment.bicep` | Resource group → VNet | `subnet` | `vnet-pike-<env>`; creates `snet-<purpose>-cae` |
| `containerAppPostgresql` | `containerApp.bicep` (`appRole=psql`) | … → Container Apps environment; Resource group → **Key Vault** | `containerRegistry` | `cae-pike-<env>`, registry and Key Vault when the app config asks for them |
| `containerAppBackend` | `containerApp.bicep` (`appRole=backend`) | … → Container Apps environment; Resource group → **Key Vault** | `containerRegistry`, `postgresql`, `containerAppPostgresql` | same |
| `containerAppFrontend` | `containerApp.bicep` (`appRole=frontend`) | … → Container Apps environment; Resource group → **Key Vault** | `containerRegistry` | same |
| `containerAppRuntime` | `containerApp.bicep` (`appRole=runtime`) | … → Container Apps environment; Resource group → **Key Vault** | `containerRegistry` | same |

- An **auto-added** environment (an app is `yes`, `containerAppsEnvironment` is `no`) is created only if it does not exist yet. An existing one is not re-applied. This is the standard behaviour of the plan for every prerequisite.
- The **Key Vault is a hard prerequisite of every Container App**, like the resource group: when any app is `yes` and `keyVault` is `no`, the plan adds the `keyVault` entry automatically (settings from the `KEY_VAULT_*` variables, so they must be set) and creates the vault only if it does not exist yet. Its name is checked in the plan job like any requested resource. A failed Key Vault blocks every app.
- If an entry fails, only the entries that depend on it are skipped. A failed backend does **not** block the frontend or runtime; a failed environment blocks every app; a failed registry blocks the apps that are ordered after it.

---

## 3. Design decisions

### 3.1 One generic Container App module — confirmed

**One `containerApp.bicep` supports Backend, Frontend, Runtime and PostgreSQL.** Evidence: the four purpose-specific files in `pike-control-plane/infra/modules` (`backendContainerApp`, `frontendContainerApp`, `runtimeContainerApp`, `postgresContainerApp`) use the same resource type and differ only in values:

| Difference | Backend | Frontend | Runtime | PostgreSQL | In the generic module |
|---|---|---|---|---|---|
| Image | `pike-backend` | `pike-frontend` | `pike-runtime` | `postgres:16-alpine` | `containers[].image` |
| Ingress | external, 8000, CORS | external, 80 | none | internal TCP 5432 | `ingress` (absent = none) |
| CPU / memory | 0.5 / 1Gi | 0.25 / 0.5Gi | 0.5 / 1Gi | 0.5 / 1Gi | `containers[].resources` |
| Scale | 1–3, HTTP + CPU | 1–3, HTTP + CPU | 1–3, CPU | 1–1 | `scale` |
| Probes | startup, liveness, readiness | liveness | none | none | `containers[].probes` |
| Secrets | DB URL, key, registry password | registry password | runtime key | DB password | Key Vault references or `CONTAINER_APP_<ROLE>_SECRETS` |
| Identity | system | none | none | none | `identity` (+ module-created pull identity) |
| Volumes | — | — | — | EmptyDir | `volumes` + `volumeMounts` |

The module has **no** purpose-specific code: `appRole` only builds the name. The whole app definition is one JSON object that follows the `Microsoft.App/containerApps` schema, so any feature of the API (sidecars, init containers, Dapr, scale rules, volumes …) is available without editing Bicep. A new purpose (for example `worker2`) is one catalogue line in `deploy.yml` plus one variable; no new module.

### 3.2 Configuration lives in the GitHub Environment (repo-pure)

Agreed design: `input.json` keeps only `"yes"`/`"no"` per resource, exactly like every other module in this repository. All settings are GitHub Environment variables, so the same `input.json` deploys `dev` with 1 replica and `prod` with 3 without editing anything but the environment name. Clients change behaviour by changing variables, never Bicep.

### 3.3 Required vs optional variables

Core settings (SKU, network mode, subnet, workload profiles, app definition) are **required** variables without defaults, as in the other modules. Optional **features** (private endpoint, CMK, IP rules, diagnostics, role assignments, …) are mapped as `optionalVariables`: when the variable is not set, the module keeps its **secure default** (feature off, admin user off, anonymous pull off). This needed a small, backward-compatible addition to [deploy-bicep/action.yml](../../.github/actions/deploy-bicep/action.yml) (`optionalVariables` / `optionalSecrets`); existing entries do not use it and behave exactly as before.

### 3.4 Other decisions

| Decision | Reason |
|---|---|
| The environment creates its **own delegated subnet** `snet-<purpose>-cae` | Same pattern as PostgreSQL (`-psql`) and App Service (`-app`); no hand-made subnet IDs in variables. |
| Environment is **always VNet-integrated** | Production-oriented; internal mode, zone redundancy and private networking all require it. |
| Registry uses API **2025-11-01** (newest GA) | Preview-only features (IPv6, domain name label scope, regional endpoints) are not worth a preview API in production — see [section 8](#8-azure-features-supported-and-not-supported). |
| App pulls with a **module-created user-assigned identity** granted AcrPull **before** the app | A system-assigned identity exists only after the app is created, which is too late for the first image pull. |
| `{registry}` / `{keyVault}` placeholders | Registry and Key Vault names have a deterministic suffix nobody knows in advance; the module resolves them. |
| PostgreSQL can be a Container App **or** the existing Flexible Server | Both are `resourceTargets` (`containerAppPostgresql`, `postgresql`); see the [evaluation](container-apps/README.md#6-postgresql-container-app-or-flexible-server). |

---

## 4. input.json configuration

`input.json` is unchanged apart from six new `resourceTargets` keys. They are **optional**: an older `input.json` without them is still valid (a missing key means `"no"`). Values must be `"yes"` or `"no"`; anything else, or an unknown key, fails the `plan` job before deployment.

| Key | `"yes"` | `"no"` |
|---|---|---|
| `containerRegistry` | Deploy/update the registry | Not deployed (apps may still use an external registry) |
| `containerAppsEnvironment` | Deploy/update the environment | Not deployed by itself; **auto-added** (create-if-missing) when any app is `"yes"` |
| `containerAppPostgresql` | Deploy the PostgreSQL Container App | Skipped (use `postgresql` for Flexible Server instead) |
| `containerAppBackend` | Deploy the backend app | Skipped |
| `containerAppFrontend` | Deploy the frontend app | Skipped |
| `containerAppRuntime` | Deploy the runtime worker | Skipped |

**Example: backend + frontend with a new registry, no runtime, no PostgreSQL container**

```json
{
  "environment": "dev",
  "target": { "workload": "platform-svc", "system": "sap", "purpose": "app", "location": "eastus" },
  "resourceTargets": {
    "resourceGroup": "yes",
    "networkSecurityGroup": "no",
    "routeTable": "no",
    "virtualNetwork": "yes",
    "subnet": "yes",
    "applicationGatewaySubnet": "no",
    "loadBalancer": "no",
    "applicationGateway": "no",
    "keyVault": "yes",
    "storageAccount": "no",
    "sqlDatabase": "no",
    "openAi": "no",
    "vmWindows": "no",
    "vmLinux": "no",
    "vmWindowsSql": "no",
    "postgresql": "yes",
    "appService": "no",
    "containerRegistry": "yes",
    "containerAppsEnvironment": "yes",
    "containerAppPostgresql": "no",
    "containerAppBackend": "yes",
    "containerAppFrontend": "yes",
    "containerAppRuntime": "no"
  },
  "accessRequests": {
    "rbac": { "request": "no", "requestorEmail": "<requestor email>" },
    "pim":  { "request": "no", "requestorEmail": "<requestor email>" }
  }
}
```

Plan built from this file: `resourceGroup → virtualNetwork → subnet → keyVault → postgresql → containerRegistry → containerAppsEnvironment → containerAppBackend → containerAppFrontend`.

**How client-specific values are supplied:** per client and environment, in that client's GitHub Environment (`dev`, `qa`, `uat`, `prod`): SKUs, CPU/memory, images, ports, ingress, replicas, scale rules, workload profiles, network mode, private endpoints, zone redundancy, identity, diagnostics. Naming comes from `input.json` → `target` (`workload`, `purpose`) and `environment`.

---

## 4a. Resource targets and what they trigger

*(auto)* = prerequisite added automatically, created only if missing; its variables are still required (validation and What-If). Per-module details: [container-registry](container-registry/README.md#resource-targets-and-what-they-trigger), [container-apps](container-apps/README.md#resource-targets-and-what-they-trigger).

| `resourceTargets` key = `yes` | Plan entries triggered (deployment order) | Variables and secrets needed |
|---|---|---|
| `containerRegistry` | `resourceGroup` *(auto)* → **`containerRegistry`** | `RESOURCE_TAGS`; `CONTAINER_REGISTRY_SKU`, `_PUBLIC_NETWORK_ACCESS`, `_ZONE_REDUNDANCY` |
| `containerAppsEnvironment` | `resourceGroup` *(auto)* → `virtualNetwork` *(auto)* → **`containerAppsEnvironment`** | `RESOURCE_TAGS`; `VNET_ADDRESS_PREFIXES`, `VNET_DNS_SERVERS`; `CONTAINER_APPS_ENVIRONMENT_*` required (5) |
| `containerAppPostgresql` / `Backend` / `Frontend` / `Runtime` | `resourceGroup` *(auto)* → `virtualNetwork` *(auto)* → `keyVault` *(auto)* → `containerAppsEnvironment` *(auto)* → **the app** | the above + `KEY_VAULT_*` (6); `CONTAINER_APP_<ROLE>_CONFIG`; optional secret `CONTAINER_APP_<ROLE>_SECRETS` |

Apps are ordered after `containerRegistry` when it is `yes` (a failed registry blocks them); the backend also after `postgresql` / `containerAppPostgresql`.

---

## 5. Environment variables and secrets

All values are set in **GitHub → Settings → Environments → `<env>`**. JSON values go on a **single line**. "Optional" variables can be left undefined: the module default shown applies.

### 5.1 Where each kind of value belongs

| Location | What goes there | Examples |
|---|---|---|
| `input.json` | What to deploy and the naming tokens. Never settings, never secrets. | `containerAppBackend: "yes"`, `target.purpose` |
| GitHub Environment **variables** | Every non-secret, environment-specific setting | `CONTAINER_REGISTRY_SKU`, `CONTAINER_APP_BACKEND_CONFIG` |
| GitHub Environment **secrets** | Credentials the workflow itself needs, and app secret values that cannot live in Key Vault | `AZURE_CLIENT_ID`, `CONTAINER_APP_POSTGRESQL_SECRETS` |
| **Azure Key Vault** | Application secrets at run time (preferred): the app reads them through Key Vault references with its managed identity | database connection string, runtime API key |

### 5.2 Shared (already used by the workflow — not duplicated)

| Name | Kind | Required | Example | Used for |
|---|---|---|---|---|
| `AZURE_CLIENT_ID` | Secret | Yes | `00000000-…` | OIDC login (existing) |
| `AZURE_TENANT_ID` | Secret | Yes | `00000000-…` | OIDC login (existing) |
| `AZURE_SUBSCRIPTION_ID` | Secret | Yes | `00000000-…` | Subscription selection and check (existing) |
| `RESOURCE_TAGS` | Variable | Yes | `{"owner":"platform-team","cost-center":"CC-1000","data-class":"internal"}` | Tags on every resource (existing) |
| `LOG_ANALYTICS_WORKSPACE_ID` | Variable | Optional (default: no diagnostics) | `/subscriptions/…/resourceGroups/rg-shared-infra-dev/providers/Microsoft.OperationalInsights/workspaces/log-pike-dev` | **New.** Diagnostic settings of the registry, environment and apps |

### 5.3 Container Registry (`containerRegistry`)

| Variable | Required | Default | Example | Module parameter |
|---|---|---|---|---|
| `CONTAINER_REGISTRY_SKU` | **Yes** | — | `Premium` | `skuName` (`Basic`, `Standard`, `Premium`) |
| `CONTAINER_REGISTRY_PUBLIC_NETWORK_ACCESS` | **Yes** | — | `Disabled` | `publicNetworkAccess` |
| `CONTAINER_REGISTRY_ZONE_REDUNDANCY` | **Yes** | — | `true` | `zoneRedundancy` |
| `CONTAINER_REGISTRY_ADMIN_USER_ENABLED` | Optional | `false` | `false` | `adminUserEnabled` |
| `CONTAINER_REGISTRY_ANONYMOUS_PULL_ENABLED` | Optional | `false` | `false` | `anonymousPullEnabled` |
| `CONTAINER_REGISTRY_ALLOWED_IP_RANGES` | Optional | `[]` | `["203.0.113.10","198.51.100.0/24"]` | `allowedIpRanges` (Premium) |
| `CONTAINER_REGISTRY_NETWORK_RULE_BYPASS` | Optional | `AzureServices` | `AzureServices` | `networkRuleBypassOptions` |
| `CONTAINER_REGISTRY_DATA_ENDPOINT_ENABLED` | Optional | `false` | `true` | `dataEndpointEnabled` (Premium) |
| `CONTAINER_REGISTRY_ROLE_ASSIGNMENT_MODE` | Optional | `LegacyRegistryPermissions` | `AbacRepositoryPermissions` | `roleAssignmentMode` |
| `CONTAINER_REGISTRY_ROLE_ASSIGNMENTS` | Optional | `[]` | `[{"principalId":"<object id>","role":"AcrPush"}]` | `roleAssignments` |
| `CONTAINER_REGISTRY_POLICIES` | Optional | `{}` (export on, retention off, quarantine off, ARM-audience tokens on) | `{"exportEnabled":false,"retentionDays":30,"armAudienceTokenAuthEnabled":false}` | `policies` |
| `CONTAINER_REGISTRY_IDENTITY` | Optional | `{"type":"None"}` | `{"type":"SystemAssigned"}` | `identity` |
| `CONTAINER_REGISTRY_CUSTOMER_MANAGED_KEY` | Optional | `{"enabled":false}` | `{"enabled":true,"keyIdentifier":"https://<vault>.vault.azure.net/keys/acr-cmk","userAssignedIdentityId":"/subscriptions/…/userAssignedIdentities/id-acr-cmk"}` | `customerManagedKey` (Premium, creation only) |
| `CONTAINER_REGISTRY_PRIVATE_ENDPOINT` | Optional | `{"enabled":false}` | `{"enabled":true,"subnetName":"snet-app","privateDnsZoneId":""}` | `privateEndpoint` (Premium) |

### 5.4 Container Apps environment (`containerAppsEnvironment`)

| Variable | Required | Default | Example | Module parameter |
|---|---|---|---|---|
| `CONTAINER_APPS_ENVIRONMENT_SUBNET_ADDRESS_PREFIX` | **Yes** | — | `10.40.8.0/27` | `subnetAddressPrefix` (/27 or larger) |
| `CONTAINER_APPS_ENVIRONMENT_INTERNAL` | **Yes** | — | `true` | `internal` |
| `CONTAINER_APPS_ENVIRONMENT_ZONE_REDUNDANT` | **Yes** | — | `false` | `zoneRedundant` |
| `CONTAINER_APPS_ENVIRONMENT_WORKLOAD_PROFILES` | **Yes** | — | `[{"name":"Consumption","workloadProfileType":"Consumption"}]` | `workloadProfiles` |
| `CONTAINER_APPS_ENVIRONMENT_PUBLIC_NETWORK_ACCESS` | **Yes** | — | `Enabled` | `publicNetworkAccess` (forced `Disabled` when internal) |
| `CONTAINER_APPS_ENVIRONMENT_PEER_ENCRYPTION` | Optional | `true` | `true` | `peerTrafficEncryptionEnabled` |
| `CONTAINER_APPS_ENVIRONMENT_MTLS` | Optional | `false` | `false` | `mtlsEnabled` |
| `CONTAINER_APPS_ENVIRONMENT_IDENTITY_TYPE` | Optional | `None` | `SystemAssigned` | `identityType` |
| `CONTAINER_APPS_ENVIRONMENT_PRIVATE_ENDPOINT` | Optional | `{"enabled":false}` | `{"enabled":true,"subnetName":"snet-app","privateDnsZoneId":""}` | `privateEndpoint` |
| `CONTAINER_APPS_ENVIRONMENT_NFS_STORAGES` | Optional | `[]` | `[{"name":"pgdata","server":"<account>.file.core.windows.net","shareName":"/<account>/pgdata"}]` | `nfsStorages` |

### 5.5 Container Apps (one set per app)

`<ROLE>` is `BACKEND`, `FRONTEND`, `RUNTIME` or `POSTGRESQL`.

| Name | Kind | Required | Example | Module parameter |
|---|---|---|---|---|
| `CONTAINER_APP_<ROLE>_CONFIG` | Variable | **Yes** when that app is `"yes"` | see [container-apps/README.md](container-apps/README.md#5-examples-per-purpose) | `app` (whole app definition, no secret values) |
| `CONTAINER_APP_<ROLE>_SECRETS` | **Secret** | Optional | `{"postgres-password":"<value>"}` | `secretValues` (`@secure()` object) |

### 5.6 Candidate variables that are deliberately **not** added

| Candidate | Why it is not needed |
|---|---|
| `AZURE_ENVIRONMENT` | Already `input.json` → `environment`; it also selects the GitHub Environment. |
| `AZURE_LOCATION` | Already `input.json` → `target.location`. |
| `RESOURCE_GROUP_NAME` | Built by the workflow and the RG module as `rg-<workload>-<env>`. |
| `CONTAINER_REGISTRY_NAME`, `CONTAINER_APPS_ENVIRONMENT_NAME` | Names are built inside the modules from the naming tokens (Pike standard), like every other resource. |
| `KEY_VAULT_NAME` | The app module derives the deployed vault name; a vault elsewhere is referenced by its full secret URL in the app config. |
| `LOG_ANALYTICS_WORKSPACE_ID` | **Added** (no existing equivalent in the repository). |

---

## 6. Deployment instructions

1. **How the modules are called.** `deploy.yml` lists them in its module catalogue (`CATALOG`). The four app targets call the same `containerApp.bicep`, each with its own `appRole` and `CONTAINER_APP_<ROLE>_CONFIG` — the same pattern `vm.bicep` already uses for Windows, Linux and Windows-SQL.
2. **How input.json is processed.** The `plan` job validates every flag (`yes`/`no`, no unknown keys), builds every name and checks it against the Microsoft limits (for example Container App names 2–32 characters), adds hard prerequisites (resource group, VNet, environment) and orders the entries.
3. **How Bicep parameters are passed.** The `deploy-bicep` action resolves each module parameter from a workflow value (naming tokens, `appRole`), a GitHub variable or a GitHub secret, converts the text to the parameter's type (`bool`, `int`, JSON `array`/`object`), checks `@allowed` values and required parameters, writes a temporary parameters file and deletes it afterwards.
4. **How environment variables are consumed.** `vars` and the listed secrets of the selected GitHub Environment are passed to the action. Required variables that are missing fail that entry with the variable name in the message; optional variables that are missing are left out so the module default applies.
5. **How resources are deployed.** One entry at a time: What-If, then `az deployment group create`. Each module returns `deployedResourceName`/`deployedResourceId`, which feed the inventory CSV (SKU, CPU/memory, image, ingress, public access per row).
6. **How skipped resources are handled.** `"no"` targets are not in the plan at all. An auto-added prerequisite that already exists is reported `Skipped` and not changed. An entry whose prerequisite failed is reported `Skipped` (blocked) with the reason; independent entries continue and the run is marked failed.

---

## 7. Security

| Area | Implementation |
|---|---|
| **Managed identity** | Apps can use system-assigned, existing user-assigned, and/or a **module-created** identity `id-<workload>-<role>-<env>`. The registry supports system/user-assigned (required for CMK). The environment can have a system-assigned identity. |
| **RBAC** | The app's created identity gets **AcrPull** on the deployed registry and **Key Vault Secrets User** on the deployed Key Vault **before** the app exists (no admin credentials). Registry role assignments (`CONTAINER_REGISTRY_ROLE_ASSIGNMENTS`) accept built-in names (`AcrPull`, `AcrPush`, `AcrDelete`) or any role GUID, with optional **ABAC** conditions. |
| **No shared credentials** | Registry admin user and anonymous pull are **off** by default; images are pulled with Entra ID tokens. |
| **Private endpoints** | Optional for the registry (Premium) and the environment; private DNS zones are created in the resource group or an existing central zone is used. An internal environment gets its own private DNS zone so its apps resolve from the VNet. |
| **Network** | Internal environment = no public IP and public access forced `Disabled`. Registry IP rules (Premium), trusted-services bypass, and `exportPolicy` off for a private registry. Peer traffic encryption on by default; optional mTLS. |
| **Key Vault** | Preferred for app secrets: `{"name":"db-url","keyVaultUrl":"{keyVault}/secrets/db-url","identity":"created"}`. The app reads the secret at run time with its identity; the value never passes through GitHub. |
| **Secret management** | Secret values are never in `input.json`, Bicep or variables. When a value must come from GitHub, `CONTAINER_APP_<ROLE>_SECRETS` (a GitHub secret) is passed as an `@secure()` object: masked in logs, excluded from the parameter report and the inventory CSV, deleted with the temporary parameters file. |
| **Secure parameter handling** | `secretValues` is `@secure()`; no module output contains a secret. The registry's CMK identity is referenced by ID; no keys are handled. |
| **Diagnostics** | Registry and environment send `allLogs` + `AllMetrics`; apps send metrics (their logs flow through the environment). App logs use the `azure-monitor` destination, so no Log Analytics shared key is used. |

---

## 8. Azure features: supported and not supported

Verified against the Bicep 0.49.2 type definitions: `Microsoft.App/*@2026-07-01` and `Microsoft.ContainerRegistry/registries@2025-11-01` (newest GA) / `@2026-03-01-preview`.

### 8.1 Container Apps

| Feature | Status | How |
|---|---|---|
| Image, tag, name, CPU, memory, command, args, env vars | ✅ Supported | `containers[]` |
| Multiple containers / sidecars, init containers | ✅ | `containers[]`, `initContainers[]` |
| Registry auth: managed identity, external registry, deployed registry | ✅ | `registry`, `registries[]` |
| Ingress external / internal / disabled, target port, exposed port, transport (auto, http, http2, tcp) | ✅ | `ingress` |
| Traffic split, sticky sessions, CORS, IP restrictions, client certificates, extra port mappings | ✅ | `ingress.traffic`, `stickySessions`, `corsPolicy`, `ipSecurityRestrictions`, `clientCertificateMode`, `additionalPortMappings` |
| Custom domains | ⚠️ Supported in the schema, needs certificates | `ingress.customDomains` needs a certificate resource on the environment (not created by these modules) |
| Min/max replicas, HTTP, TCP, Azure Queue, custom (KEDA) rules, cooldown, polling | ✅ | `scale` |
| Startup, liveness, readiness probes (HTTP / TCP), intervals, timeouts, thresholds | ✅ | `containers[].probes` |
| System-assigned, user-assigned, module-created identity | ✅ | `identity` |
| Key Vault secret references, secure env vars (`secretRef`) | ✅ | `secrets`, `CONTAINER_APP_<ROLE>_SECRETS` |
| Revision mode, max inactive revisions, revision suffix | ✅ | `activeRevisionsMode`, … |
| Workload profiles, Dapr | ✅ | `workloadProfileName`, `dapr` |
| Volumes: EmptyDir, NFS Azure Files, secret volumes | ✅ | `volumes` (+ `CONTAINER_APPS_ENVIRONMENT_NFS_STORAGES`) |
| SMB Azure Files volumes | ❌ Not implemented | Needs the storage account key on the environment (a secret); NFS is used instead |
| Environment: VNet, internal/external, workload profiles, zone redundancy, private endpoint, peer encryption, mTLS, diagnostics | ✅ | `containerAppsEnvironment.bicep` |
| Container Apps **jobs**, Dapr components, managed certificates, session pools | ❌ Not implemented | Separate resource types; each needs an additional module |

### 8.2 Container Registry (portal feature evaluation)

| Feature | Status | SKU | Notes |
|---|---|---|---|
| Customer-managed keys | ✅ Implemented | **Premium** | Creation only; user-assigned identity with *Key Vault Crypto Service Encryption User*; Key Vault with purge protection |
| Dedicated data endpoints | ✅ Implemented | **Premium** | `CONTAINER_REGISTRY_DATA_ENDPOINT_ENABLED` |
| Regional endpoints | ❌ Preview only | Premium | `regionalEndpoints` exists only in `2026-03-01-preview` |
| IPv6 support | ❌ Preview only | — | `endpointProtocol: IPv4AndIPv6` exists only in `2026-03-01-preview` |
| Domain name label scope | ❌ Preview only | — | `autoGeneratedDomainNameLabelScope` exists only in `2026-03-01-preview` |
| ABAC repository permissions | ✅ Implemented | All | `roleAssignmentMode` + role assignments with conditions (GA API) |
| Private endpoints | ✅ Implemented | **Premium** | `CONTAINER_REGISTRY_PRIVATE_ENDPOINT` |
| Private DNS integration | ✅ Implemented | Premium | Existing zone ID or `privatelink.azurecr.io` created and linked |
| Zone redundancy | ✅ Implemented | All (region with zones) | Fixed at creation |
| IP network rules | ✅ Implemented | **Premium** | `CONTAINER_REGISTRY_ALLOWED_IP_RANGES` |
| Retention policy (untagged manifests) | ✅ Implemented | **Premium** | `policies.retentionDays` |
| Export policy, quarantine, ARM-audience token policy | ✅ Implemented | All (export off needs public access off) | `policies` |
| Geo-replication, connected registry, cache rules, tokens/scope maps, webhooks, tasks | ❌ Not implemented | Mostly Premium | Child resources; each needs an additional module |

Details and the reasoning are in [container-registry/README.md](container-registry/README.md#4-azure-portal-feature-evaluation).

---

## 9. Permissions and additional Azure services

**Deploying identity** (the OIDC service principal of the GitHub Environment):

| Permission | Why |
|---|---|
| Contributor on the target resource group (already needed by the other modules) | Create the registry, environment, apps, identities, private endpoints, DNS zones, subnet |
| `Microsoft.Authorization/roleAssignments/write` on the resource group — for example *Role Based Access Control Administrator* (constrained to AcrPull, AcrPush, AcrDelete, Key Vault Secrets User and the ABAC repository roles) or *User Access Administrator* | AcrPull / Key Vault Secrets User for app identities; `CONTAINER_REGISTRY_ROLE_ASSIGNMENTS` |
| `Microsoft.Network/privateDnsZones/join/action` on a central zone (for example *Private DNS Zone Contributor*) | Only when `privateDnsZoneId` points to a zone outside the resource group |
| Permission to use the workspace as a diagnostic destination (for example *Log Analytics Contributor* on it) | Only when `LOG_ANALYTICS_WORKSPACE_ID` is in another resource group |

**Resource providers** registered in the subscription: `Microsoft.App`, `Microsoft.ContainerRegistry`, `Microsoft.ManagedIdentity`, `Microsoft.Network`, `Microsoft.Insights`, `Microsoft.OperationalInsights`.

**Additional services** (not created by these modules):

| Service | Needed for |
|---|---|
| Log Analytics workspace | Diagnostics (`LOG_ANALYTICS_WORKSPACE_ID`). The repository has no workspace module yet. |
| Key Vault (`keyVault` target, RBAC authorization) | Key Vault secret references with `"useDeployedKeyVault": true` |
| Premium FileStorage account with an NFS share, reachable from the environment subnet | Persistent storage for a PostgreSQL Container App (NFS volume) |
| Key Vault key + user-assigned identity | Registry CMK |
| CI identity with `AcrPush` | Pushing images (grant through `CONTAINER_REGISTRY_ROLE_ASSIGNMENTS`) |

---

## 10. Limitations

- **Fixed at creation:** environment VNet, subnet, internal mode, zone redundancy and infrastructure resource group; registry zone redundancy and CMK. Changing them means recreating the resource.
- **Premium-only registry features** (private endpoint, IP rules, data endpoints, CMK, retention) fail on Basic/Standard with Azure's own error; they are not silently ignored.
- **`publicNetworkAccess: Disabled`** on the registry without a private endpoint (or on an external environment without one) makes it unreachable.
- **Internal environment:** apps are reachable only from the VNet (and peered/connected networks with DNS forwarding to the created zone).
- **TCP ingress** (PostgreSQL) requires a VNet-integrated environment (always true here) and is not exposed publicly by these examples.
- **One instance per role per run:** one backend, one frontend, one runtime, one PostgreSQL app per environment and resource group. More purposes = one more catalogue line in `deploy.yml`.
- **First deployment with a brand-new image registry:** the image must be pushed **after** the registry exists and **before** the app is deployed (or deploy the app first with a public placeholder image).
- **RBAC propagation:** a new role assignment can take a few minutes; in rare cases the first revision of a new app fails to pull and succeeds on re-run.
- **Key Vault in access-policy mode:** the automatic *Key Vault Secrets User* grant needs RBAC authorization (`KEY_VAULT_RBAC_AUTHORIZATION=true`).
- **Preview features** (IPv6, domain name label scope, regional endpoints, soft delete) are not used.
- **Not validated against Azure:** the modules compile, lint clean and pass the workflow's own parameter validation (section 11); the first real What-If / deployment is the remaining check.

---

## 11. Validation results

Run locally on 2026-12-12 with Bicep CLI 0.49.2. The workflow and action JavaScript was executed unchanged with mocked GitHub/Azure objects; `az bicep build` ran for real; What-If and deployment calls were stubbed (nothing was sent to Azure).

| # | Check | Result |
|---|---|---|
| 1 | Bicep compilation (`bicep build`) — 4 files | ✅ Pass, no errors |
| 2 | Bicep linting (`bicep lint`, default rules) — 4 files | ✅ Pass, 0 findings |
| 3 | Bicep parameter validation — every container entry mapped from sample variables through the real `deploy-bicep` logic (types, `@allowed`, required parameters) | ✅ 6/6 entries accepted; invalid SKU and invalid JSON rejected before Azure |
| 4 | input.json schema validation — original file, updated file, unknown key, invalid value | ✅ Original `input.json` still valid; existing plan **unchanged**; errors reported |
| 5 | Deployment flag validation — backend yes / frontend yes / runtime no / PostgreSQL no | ✅ Only enabled apps planned; environment auto-added as create-if-missing |
| 6 | Required parameter validation — missing `CONTAINER_APPS_ENVIRONMENT_INTERNAL` | ✅ Entry fails with the variable name; dependent apps blocked; registry continues |
| 7 | Environment variable validation — optional variable/secret not set | ✅ Parameter omitted, module default applies |
| 8 | Module dependency validation — order with Key Vault, Flexible Server, PostgreSQL app, backend, frontend, runtime | ✅ Correct order; failed backend does not block frontend/runtime |
| 9 | Resource naming validation — name check table; `workload=int-sap-customer-masterdata` | ✅ Too-long Container App name rejected before deployment |
| 10 | Secure parameter handling — secret value in `CONTAINER_APP_POSTGRESQL_SECRETS` | ✅ Passed as secure object; absent from the parameter report and results |
| 11 | Inventory CSV with the new entries | ✅ One row per entry with SKU, CPU/memory, image, ingress |
| 12 | Documentation — every JSON example parses; the four app examples are the tested values; the `input.json` example gives the documented plan | ✅ Pass |
| 13 | Whole-repository `bicep lint` (as `validate-workflows.yml` does) | ✅ 23 files; 0 findings in the new files (3 pre-existing findings in `pim.bicep`, `nsg.bicep`, `routetable.bicep` unchanged) |

**Total: 39 automated checks passed, 0 failed.** Not run locally: Azure What-If/deployment (needs an Azure login — not done, by design), zizmor (runs in `validate-workflows.yml`).

---

## 12. Comparison with the reference implementations

Joel = `PikeElectric-KVN/Pike-Platform` (`modules/container-apps`, `modules/container-registry`). Srinadh = `PikeElectric-KVN/eaas` (`modules/container-apps.bicep`, `modules/container-registry.bicep`). The purpose-specific app files referenced in the module comparison sheet are in Kiran's `pike-control-plane/infra/modules`.

| Requirement | Joel's implementation | Srinadh's implementation | PIKE implementation |
|---|---|---|---|
| Reusable Container Apps | ❌ Environment only; apps deployed by a separate golden path | ❌ Environment only ("teams deploy their own") | ✅ One generic `containerApp.bicep` for every purpose |
| Container Apps Environment | ✅ AVM 0.16.0: optional subnet, internal, zone redundancy, workload profiles, mTLS | ✅ Internal, zone redundancy, Consumption profile, peer encryption | ✅ All of those + own delegated subnet, NFS storages, identity, configurable profiles |
| Private Endpoints | ⚠️ Environment only (registry is Standard) | ⚠️ Registry only (prod) | ✅ Registry and environment, optional |
| Private DNS | ⚠️ Existing hub zone for the environment PE | ✅ Registry PE zones + internal default-domain zone | ✅ Registry PE, environment PE and internal default-domain zone; existing zone or created |
| Managed Identity | ⚠️ Environment system-assigned | ⚠️ Separate identity module; none on registry | ✅ App system/user/module-created; registry system/user; environment system |
| RBAC | ✅ AcrPush/AcrPull lists + cross-RG pull assignment module | ✅ Grants by role name | ✅ Any role (name or GUID) + automatic AcrPull / Key Vault Secrets User before the app exists |
| Diagnostics | ✅ Required workspace | ✅ Required workspace | ✅ Registry, environment and apps; optional |
| Zone Redundancy | ⚠️ Environment only (default prod) | ✅ Environment and registry | ✅ Environment and registry |
| CMK | ❌ | ❌ | ✅ Premium, user-assigned identity |
| ABAC | ❌ | ❌ (Legacy mode fixed) | ✅ `roleAssignmentMode` + conditions |
| input.json Integration | ❌ `.bicepparam` per unit | ❌ `.bicepparam` per environment | ✅ `resourceTargets` yes/no, plan, auto-prerequisites, name check |
| Environment Variables | ❌ Defaults in code (`regionCode 'eastus2'`, SKU `Standard`) | ❌ Values in `environments/*.bicep` | ✅ GitHub Environment variables/secrets, required + optional |

**Taken from the references:** Srinadh — internal environment with a private DNS zone for its default domain, `publicNetworkAccess` forced `Disabled` when internal, `azure-monitor` log destination, `AzureServices` bypass, export disabled for private registries, NIC naming of private endpoints. Joel — explicit `peerAuthentication.mtls`, environment private endpoint, AcrPush/AcrPull model, "Standard has no network rules" (now Azure's own error instead of a silent setting), anonymous pull default off. Kiran — the four purposes and their real configurations (used as the examples).
