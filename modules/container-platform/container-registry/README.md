# Container Registry module

[containerRegistry.bicep](containerRegistry.bicep) deploys one Azure Container Registry per environment and resource group, `crpike<purpose><env><suffix>`, with optional private endpoint and DNS, role assignments (including ABAC repository permissions), customer-managed keys, IP rules, policies and diagnostics.

It combines Joel's module (`Pike-Platform/modules/container-registry`: AcrPush/AcrPull model, diagnostics, anonymous pull off, the Standard-SKU network lesson) with Srinadh's (`eaas/modules/container-registry.bicep`: private endpoint + DNS, zone redundancy, `AzureServices` bypass, export lock for private registries), without their fixed values. Architecture, `input.json` usage and the variable inventory are in the [container platform README](../README.md).

```mermaid
flowchart LR
    V["CONTAINER_REGISTRY_* variables<br/>LOG_ANALYTICS_WORKSPACE_ID · RESOURCE_TAGS"] --> M["containerRegistry.bicep"]
    M --> R["Registry crpike&lt;purpose&gt;&lt;env&gt;&lt;suffix&gt;"]
    M --> RA["Role assignments<br/>AcrPull · AcrPush · AcrDelete · ABAC roles"]
    M --> PE["Private endpoint pe-crpike…<br/>in snet-&lt;purpose&gt;"]
    PE --> Z["privatelink.azurecr.io<br/>(created or existing)"]
    M --> D["Diagnostic setting → Log Analytics"]
    APP["containerApp.bicep<br/>registry.useDeployedRegistry"] -. "AcrPull for its identity" .-> R
```

---

## 🔗 Deployment dependencies

The registry needs only the resource group (it runs after the subnet when that is in the plan). Right after it, the workflow imports the images listed in `CONTAINER_REGISTRY.imports`.

```mermaid
flowchart LR
    RG["Resource group<br/>rg-&lt;workload&gt;-&lt;env&gt;"]
    RG --> CRM["containerRegistry.bicep<br/>crpike&lt;purpose&gt;&lt;env&gt;&lt;suffix&gt;"]
    SN["Subnet snet-&lt;purpose&gt;"] -.-> CRM
    subgraph C["Created"]
      R["Container registry"]
      RA["Role assignments<br/>(options.roleAssignments)"]
    end
    CRM --> R
    CRM -.-> RA
    CRM -.-> PE["Private endpoint + privatelink.azurecr.io zone<br/>(Premium, options.privateEndpoint)"]
    R --> IMP["Image imports<br/>(workflow, CONTAINER_REGISTRY.imports)"]
    IMP --> APPS["Container Apps"]
    class RG pre
    class SN opt
    class CRM main
    class R made
    class RA,PE,IMP opt
    class APPS opt
    classDef pre fill:#fef3c7,stroke:#d97706,color:#78350f
    classDef main fill:#dbeafe,stroke:#2563eb,color:#172554,stroke-width:2px
    classDef made fill:#dcfce7,stroke:#16a34a,color:#14532d
    classDef opt fill:#f3f4f6,stroke:#6b7280,color:#374151,stroke-dasharray:4 3
    classDef ext fill:#ede9fe,stroke:#7c3aed,color:#3b0764
```

**Key:** 🟨 prerequisite the workflow adds to the plan automatically (created only if it does not exist yet) · 🟦 this module · 🟩 created by this module · ⬜ dashed = optional, only when its variable is set · 🟪 must already exist (not deployed here). Solid arrow = must exist first; dashed arrow = optional, or ordering only (runs after it when both are in the plan).

---

## 1. Parameters

| Parameter | Type | Required | Default | Source | Description |
|---|---|---|---|---|---|
| `environmentName` | string | Yes | — | `input.json` → `environment` | `dev`, `qa`, `uat`, `prod` |
| `workload` | string | Yes | — | `input.json` → `target.workload` | Workload tag |
| `purpose` | string | Yes | — | `input.json` → `target.purpose` | Part of the name |
| `location` | string | Yes | — | `input.json` → `target.location` | Region |
| `skuName` | string | Yes | — | `CONTAINER_REGISTRY_SKU` | `Basic`, `Standard`, `Premium` |
| `publicNetworkAccess` | string | Yes | — | `CONTAINER_REGISTRY_PUBLIC_NETWORK_ACCESS` | `Enabled` / `Disabled` (Disabled needs the private endpoint) |
| `zoneRedundancy` | bool | Yes | — | `CONTAINER_REGISTRY_ZONE_REDUNDANCY` | Fixed at creation |
| `adminUserEnabled` | bool | No | `false` | `CONTAINER_REGISTRY_ADMIN_USER_ENABLED` | Shared admin credential; keep off |
| `anonymousPullEnabled` | bool | No | `false` | `CONTAINER_REGISTRY_ANONYMOUS_PULL_ENABLED` | Unauthenticated pulls (Standard/Premium) |
| `allowedIpRanges` | array | No | `[]` | `CONTAINER_REGISTRY_ALLOWED_IP_RANGES` | Public IPs/CIDRs allowed; non-empty = deny all others (Premium) |
| `networkRuleBypassOptions` | string | No | `AzureServices` | `CONTAINER_REGISTRY_NETWORK_RULE_BYPASS` | Trusted Azure services bypass network rules |
| `dataEndpointEnabled` | bool | No | `false` | `CONTAINER_REGISTRY_DATA_ENDPOINT_ENABLED` | Dedicated data endpoints (Premium) |
| `roleAssignmentMode` | string | No | `LegacyRegistryPermissions` | `CONTAINER_REGISTRY_ROLE_ASSIGNMENT_MODE` | `AbacRepositoryPermissions` enables repository-scoped ABAC |
| `roleAssignments` | array | No | `[]` | `CONTAINER_REGISTRY_ROLE_ASSIGNMENTS` | See [section 3](#3-role-assignments-and-abac) |
| `policies` | object | No | `{}` | `CONTAINER_REGISTRY_POLICIES` | `exportEnabled` (true), `retentionDays` (0 = off, Premium), `quarantineEnabled` (false), `armAudienceTokenAuthEnabled` (true) |
| `identity` | object | No | `{"type":"None"}` | `CONTAINER_REGISTRY_IDENTITY` | `type` + `userAssignedIdentityIds`; the CMK identity is added automatically |
| `customerManagedKey` | object | No | `{"enabled":false}` | `CONTAINER_REGISTRY_CUSTOMER_MANAGED_KEY` | `{"enabled":true,"keyIdentifier":"…","userAssignedIdentityId":"…"}` (Premium, creation only) |
| `privateEndpoint` | object | No | `{"enabled":false}` | `CONTAINER_REGISTRY_PRIVATE_ENDPOINT` | `{"enabled":true,"subnetName":"snet-app","privateDnsZoneId":""}` (Premium) |
| `diagnosticWorkspaceId` | string | No | `''` | `LOG_ANALYTICS_WORKSPACE_ID` | `allLogs` + `AllMetrics` |
| `tags` | object | Yes | — | `RESOURCE_TAGS` | `env` and `workload` are added |

**Outputs:** `deployedResourceId`, `deployedResourceName`, `resourceGuid`, `loginServer`, `principalId`, `privateEndpointId`.

**Name:** `crpike<purpose><env>` + 6-character `uniqueString(guid(<resource group ID>, 'Microsoft.ContainerRegistry/registries'))`, 16–27 characters, lowercase letters and digits. Deterministic, so re-runs update the same registry; `containerApp.bicep` computes the same name to pull from it.

---

## Resource targets and what they trigger

Setting a key to `yes` in `input.json` → `resourceTargets` adds these entries to the deployment plan, in this order (computed from the plan job in [deploy.yml](../../../.github/workflows/deploy.yml)). *(auto)* = prerequisite added automatically: it is created only if it does not exist yet (the resource group is always applied). **The variables of an auto-added prerequisite are still required**, because the pipeline validates its parameters and runs What-If before deciding to skip it. `RESOURCE_TAGS` is needed by every run.

| `resourceTargets` key = `yes` | Plan entries triggered (deployment order) | Variables and secrets needed |
|---|---|---|
| `containerRegistry` | `resourceGroup` *(auto)* → **`containerRegistry`** | `RESOURCE_TAGS`; `CONTAINER_REGISTRY_SKU`, `_PUBLIC_NETWORK_ACCESS`, `_ZONE_REDUNDANCY` |

When Container Apps are in the same run, they are deployed after the registry (ordering link): a failed registry blocks the apps.

---

## GitHub Environment variables

Set these in **GitHub → Settings → Environments → `<env>` → Environment variables**. Each environment (`dev`, `qa`, `uat`, `prod`) has its own values; JSON values go on a **single line**. Read only when `resourceTargets.containerRegistry` = `yes`. Optional variables can be left undefined: the module default applies. A required variable that is missing fails the entry with the variable's name.

| Variable | Required | Default | Module parameter |
|---|---|---|---|
| `CONTAINER_REGISTRY_SKU` | **Yes** | — | `skuName` (`Basic`, `Standard`, `Premium`) |
| `CONTAINER_REGISTRY_PUBLIC_NETWORK_ACCESS` | **Yes** | — | `publicNetworkAccess` |
| `CONTAINER_REGISTRY_ZONE_REDUNDANCY` | **Yes** | — | `zoneRedundancy` |
| `RESOURCE_TAGS` | **Yes** | — | `tags` |
| `CONTAINER_REGISTRY_ADMIN_USER_ENABLED` | Optional | `false` | `adminUserEnabled` |
| `CONTAINER_REGISTRY_ANONYMOUS_PULL_ENABLED` | Optional | `false` | `anonymousPullEnabled` |
| `CONTAINER_REGISTRY_ALLOWED_IP_RANGES` | Optional | `[]` | `allowedIpRanges` (Premium) |
| `CONTAINER_REGISTRY_NETWORK_RULE_BYPASS` | Optional | `AzureServices` | `networkRuleBypassOptions` |
| `CONTAINER_REGISTRY_DATA_ENDPOINT_ENABLED` | Optional | `false` | `dataEndpointEnabled` (Premium) |
| `CONTAINER_REGISTRY_ROLE_ASSIGNMENT_MODE` | Optional | `LegacyRegistryPermissions` | `roleAssignmentMode` |
| `CONTAINER_REGISTRY_ROLE_ASSIGNMENTS` | Optional | `[]` | `roleAssignments` |
| `CONTAINER_REGISTRY_POLICIES` | Optional | `{}` | `policies` |
| `CONTAINER_REGISTRY_IDENTITY` | Optional | `{"type":"None"}` | `identity` |
| `CONTAINER_REGISTRY_CUSTOMER_MANAGED_KEY` | Optional | `{"enabled":false}` | `customerManagedKey` (Premium, creation only) |
| `CONTAINER_REGISTRY_PRIVATE_ENDPOINT` | Optional | `{"enabled":false}` | `privateEndpoint` (Premium) |
| `CONTAINER_REGISTRY_IMPORTS` | Optional | nothing imported | Not a module parameter: the workflow copies these images into the registry (`az acr import --force`) right after it is deployed or found existing, before any Container App. `[{"source":"docker.io/library/postgres:16-alpine","image":"postgres:16-alpine"}]` |
| `LOG_ANALYTICS_WORKSPACE_ID` | Optional | no diagnostics | `diagnosticWorkspaceId` |

Examples for each value: [container platform README, section 5.3](../README.md#53-container-registry-containerregistry).

---

## 2. Example configurations

| Variable | Dev (Standard, public, Entra-only) | Prod (Premium, private) |
|---|---|---|
| `CONTAINER_REGISTRY_SKU` | `Standard` | `Premium` |
| `CONTAINER_REGISTRY_PUBLIC_NETWORK_ACCESS` | `Enabled` | `Disabled` |
| `CONTAINER_REGISTRY_ZONE_REDUNDANCY` | `false` | `true` |
| `CONTAINER_REGISTRY_PRIVATE_ENDPOINT` | *(not set)* | `{"enabled":true,"subnetName":"snet-app","privateDnsZoneId":""}` |
| `CONTAINER_REGISTRY_DATA_ENDPOINT_ENABLED` | *(not set)* | `true` |
| `CONTAINER_REGISTRY_POLICIES` | *(not set)* | `{"exportEnabled":false,"retentionDays":30,"armAudienceTokenAuthEnabled":false}` |
| `CONTAINER_REGISTRY_ROLE_ASSIGNMENTS` | `[{"principalId":"<CI identity object id>","role":"AcrPush"}]` | `[{"principalId":"<promotion identity object id>","role":"AcrPush"}]` |

> On **Basic/Standard** leave `CONTAINER_REGISTRY_ALLOWED_IP_RANGES`, the private endpoint, data endpoints, CMK and retention unset: they are Premium features and Azure rejects them (Joel's module documents the same failure for network rules on Standard). Access control is then Entra ID only.

---

## 3. Role assignments and ABAC

Each entry: `principalId` (object ID) and either `role` (`AcrPull`, `AcrPush`, `AcrDelete`) or `roleDefinitionId` (any role GUID). Optional: `principalType` (default `ServicePrincipal`; use `Group` or `User` as needed), `description`, `condition`, `conditionVersion` (default `2.0`).

**Legacy mode** (`LegacyRegistryPermissions`): AcrPull / AcrPush / AcrDelete apply to the whole registry.

**ABAC mode** (`AbacRepositoryPermissions`): AcrPull/AcrPush are **ignored**. Use the *Container Registry Repository Reader / Writer / Contributor / Catalog Lister* roles, optionally limited to repositories with a condition. Look up their GUIDs in your tenant once:

```bash
az role definition list --name "Container Registry Repository Reader" --query "[].name" -o tsv
```

Example shape (a reader limited to some repositories):

```json
[{"principalId":"<object id>","roleDefinitionId":"<Repository Reader GUID>","condition":"<ABAC condition>","conditionVersion":"2.0"}]
```

Take the condition expression (repository-name attribute and operators) from Microsoft Learn, *Azure Container Registry — Microsoft Entra attribute-based access control (ABAC) for repository permissions*, or build it in the portal (registry → Access control → Add role assignment → Conditions) and copy the generated text. The module passes `condition` through unchanged; Azure validates it.

When the registry is in ABAC mode, set `"registry": {"useDeployedRegistry": true, "pullRoleDefinitionId": "<Repository Reader GUID>"}` in each app config, otherwise the app's AcrPull grant has no effect.

---

## 4. Azure portal feature evaluation

Checked against the Bicep type definitions for `Microsoft.ContainerRegistry/registries` (Bicep 0.49.2): newest GA API **2025-11-01** (used) and **2026-03-01-preview**.

| Feature | ARM / Bicep support | Implemented | SKU | Notes |
|---|---|---|---|---|
| Customer-managed keys | GA (`encryption.keyVaultProperties`) | ✅ | **Premium** | Only at creation; cannot be disabled later. Needs a user-assigned identity (ACR receives its **client ID**, resolved by the module) with *Key Vault Crypto Service Encryption User* on the key, and a Key Vault with soft delete + purge protection. |
| Dedicated data endpoints | GA (`dataEndpointEnabled`) | ✅ | **Premium** | Data served from `<name>.<region>.data.azurecr.io`; the private endpoint's DNS zone group registers those records too. |
| Regional endpoints | **Preview only** (`regionalEndpoints`) | ❌ | Premium | Not in the GA API. Add when GA by switching the API version. |
| IPv6 support | **Preview only** (`endpointProtocol: IPv4AndIPv6`) | ❌ | — | Not in the GA API. |
| Domain name label scope | **Preview only** (`autoGeneratedDomainNameLabelScope`) | ❌ | — | Not in the GA API; also creation-only, so worth adopting only once GA. |
| ABAC repository permissions | GA (`roleAssignmentMode`) | ✅ | All | Plus conditions on role assignments. |
| Private endpoints | GA | ✅ | **Premium** | `pe-<name>` in `snet-<purpose>` (or `subnetName`). |
| Private DNS integration | GA | ✅ | Premium | Existing zone ID (central hub) or `privatelink.azurecr.io` created + linked to `vnet-pike-<env>`. |
| Zone redundancy | GA (`zoneRedundancy`) | ✅ | All, in regions with zones | Fixed at creation. |
| IP network rules | GA (`networkRuleSet`) | ✅ | **Premium** | Declared explicitly on Premium so removing ranges really removes them. |
| Trusted services bypass | GA | ✅ | All | Default `AzureServices` (Defender scanning, Tasks). |
| Export policy | GA | ✅ | All | `exportEnabled: false` requires public access `Disabled`. |
| Retention policy | GA | ✅ | **Premium** | Deletes untagged manifests after `retentionDays` (Azure allows up to 365). |
| Quarantine policy | GA | ✅ | All | |
| ARM-audience token policy | GA (`azureADAuthenticationAsArmPolicy`) | ✅ | All | Disable to accept only ACR-audience tokens. |
| Soft delete | **Preview only** (`softDeletePolicy`) | ❌ | — | |
| Geo-replication | GA (child `replications`) | ❌ | Premium | Needs an additional module. |
| Connected registry, cache rules, credential sets, tokens/scope maps, webhooks, tasks | GA (child resources) | ❌ | Mostly Premium | Each needs an additional module. |
| Defender for Containers scanning | Subscription-level Defender plan | — | — | Not a registry property. |

**Needs additional permissions:** role assignments (`Microsoft.Authorization/roleAssignments/write`), CMK (Key Vault key + identity role), a central private DNS zone (`privateDnsZones/join/action`).
**Needs additional modules:** geo-replication, cache rules, tokens/scope maps, webhooks, tasks, connected registry; and a Log Analytics workspace module for diagnostics.

---

## 5. Security baseline

- Admin user **off** and anonymous pull **off** by default; pushes and pulls use Entra ID (managed identities, CI service principal with AcrPush).
- `prod`: Premium + private endpoint + `publicNetworkAccess: Disabled` + `exportEnabled: false` + ARM-audience tokens off.
- Non-Premium registries cannot be network-restricted; the module does not pretend otherwise (Azure rejects Premium-only settings).
- Diagnostics: `allLogs` (login and repository events) and `AllMetrics` to Log Analytics.

## 6. Limitations

- Zone redundancy and CMK are fixed at creation.
- `publicNetworkAccess: Disabled` without a private endpoint makes the registry unreachable (including for the workflow runner pushing images, unless it has network line of sight).
- When the private DNS zone is a central one in another subscription, the deploying identity needs join permission on it.
- Preview-only features (IPv6, domain name label scope, regional endpoints, soft delete) are not implemented.
