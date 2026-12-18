# Deployment Guide — PIKE Modular Azure Infrastructure

How to deploy Azure resources with this repository: what to set up once, what to change for each deployment, how to run the workflow, and how to read the result.

## 1. How the deployment works

| Piece | What it holds |
|---|---|
| `input.json` | **What** to deploy: the GitHub Environment (`dev`), the naming target (`workload`, `system`, `purpose`, `location`), `yes` / `no` per resource type, and RBAC / PIM requests. No SKUs, sizes or address ranges. |
| GitHub Environment `dev` | **How** to deploy it: every setting, as one JSON variable per module (for example `SERVICE_BUS` = `{"sku":"Standard","publicNetworkAccess":"Enabled"}`), plus the Azure sign-in secrets and passwords. |
| `modules/` | One Bicep module per resource type. Each module builds the resource name from the naming tokens and takes every setting from the workflow, so no value is hard-coded. |
| `.github/workflows/deploy.yml` | Reads `input.json`, builds an ordered plan, and deploys the plan one module at a time. |

The workflow runs **only the resources set to `yes`, plus the prerequisites they need**. For example, `storageAccount` = `yes` gives the plan *resource group → storage account*. Resources set to `no` do not appear in the run at all.

## 2. One-time setup

1. **GitHub Environment `dev`** (Settings → Environments → `dev`). The environment name must match `input.json` → `environment`. To deploy to `qa`, `uat` or `prod`, create that environment with the same keys and its own values.
2. **Secrets** in `dev`:

   | Secret | Needed when |
   |---|---|
   | `AZURE_CLIENT_ID`, `AZURE_TENANT_ID`, `AZURE_SUBSCRIPTION_ID` | Always (OIDC sign-in, no client secret) |
   | `VM_ADMIN_PASSWORD` | Any VM = `yes` |
   | `SQL_ADMIN_PASSWORD` | `sqlDatabase` = `yes` |
   | `POSTGRESQL_ADMIN_PASSWORD` | `postgresql` = `yes` |
   | `CONTAINER_APP_<ROLE>_SECRETS` | Optional, Container Apps (for example `{"postgres-password":"<value>"}`) |
   | `KEY_VAULT_SECRETS` | A Container App config reads a Key Vault secret (`keyVaultUrl`). JSON object of name → value, for example `{"runtime-key":"<value>","database-url":"<connection string>"}`; the workflow writes them into the vault with the Key Vault |
   | `MONITOR_ALERTS_WEBHOOKS` | Optional, `monitorAlerts` = `yes` with webhook receivers: `{"<receiver name>":"https://<webhook URL>"}` |
   | `AZURE_BILLING_SCOPE` | Only to create a subscription with `subscription.yml` (see [modules/subscription/README.md](../modules/subscription/README.md)) |

3. **Federated credential.** The Azure app registration behind `AZURE_CLIENT_ID` needs a federated credential for this repository and the environment `dev`, plus rights on the subscription. It needs Contributor to create resources, and additionally User Access Administrator or Role Based Access Control Administrator when a module creates role assignments. The full list is in the [main README](../README.md#access-github-needs).
4. **Variables** in `dev`: one JSON variable per module group (44 in total). Rows 35-44 are needed only when their `resourceTargets` key is `yes`: `BASTION`, `LOGIC_APP`, `DATA_LAKE`, `COMMUNICATION_SERVICES`, `POWER_BI_EMBEDDED`, `FABRIC_CAPACITY`, `AKS`, `FUNCTION_APP`, `MONITOR_ALERTS` and `DRIFT_DETECTION`. `DRIFT_DETECTION` is also read by every drift check. The full list and the values to enter are in [Dev_Environment_Variables.md](Dev_Environment_Variables.md) → *To Add Now*. Each key is described in [github-environment-variables.md](github-environment-variables.md).
   - Enter each JSON value on a **single line**.
   - `AZURE_CONTEXT` holds the tags. `owner`, `cost-center` and `data-class` are required, and the run stops if one is missing.
   - `LOG_ANALYTICS_WORKSPACE_ID` (optional, flat) sends diagnostics from every module to an existing workspace.
   - You only need the variables of the modules you deploy. A missing required variable fails that module with the variable's name.
5. **Runner.** The jobs run on the self-hosted runner `[self-hosted, X64, Windows]`, which needs the Azure CLI.
6. **Drift detection (optional).** Repository variables (Settings → Secrets and variables → Actions → *Variables*, repository level): `DRIFT_DETECT_ENABLED` = `true` turns on the weekly check, and `DRIFT_DETECT_OPEN_ISSUE` = `true` maintains a drift issue. For the read-only identity, see [modules/drift-detection/README.md](../modules/drift-detection/README.md).

## 3. Prepare `input.json`

```json
{
  "environment": "dev",
  "target": { "workload": "shared-infra", "system": "sap", "purpose": "app", "location": "centralus" },
  "resourceTargets": {
    "resourceGroup": "no",
    "keyVault": "yes",
    "logAnalyticsWorkspace": "yes",
    "serviceBus": "no",
    "dataFactory": "no",
    "databricks": "no",
    "eventGrid": "no",
    "redis": "no",
    "VM_Backup": "no",
    "azureFrontDoor": "no"
  },
  "accessRequests": {
    "rbac": { "request": "no", "requestorEmail": "user@pike.com" },
    "pim":  { "request": "no", "requestorEmail": "user@pike.com" }
  },
  "subscriptionRequest": { "request": "no", "ownerEmail": "" }
}
```

(Shortened: the real file lists every resource type.)

| Key | Rule |
|---|---|
| `environment` | `dev`, `qa`, `uat` or `prod`; selects the GitHub Environment |
| `target.workload` | `int-<system>-<entity>`, `app-<name>`, `platform-svc` or `shared-infra`. Gives the resource group `rg-<workload>-<env>` |
| `target.system` | Source/target system, used in VM names |
| `target.purpose` | 2–11 lowercase letters or digits, used in most resource names |
| `target.location` | Azure region for every resource |
| `resourceTargets.*` | `yes` or `no` only. A missing key counts as `no` |

## 4. Resource types and their prerequisites

A prerequisite that is not `yes` is **added automatically** and **created only if it does not exist yet**. An existing prerequisite is left as it is.

| `resourceTargets` key | Module | Added automatically |
|---|---|---|
| `resourceGroup` | `RG/resourcegroup.bicep` | — (always applied) |
| `networkSecurityGroup`, `routeTable` | `networking/nsg.bicep`, `routetable.bicep` | resource group |
| `natGateway` | `networking/natGateway.bicep` | resource group |
| `virtualNetwork` | `networking/vnet.bicep` | resource group |
| `subnet` | `networking/subnet.bicep` | VNet |
| `applicationGatewaySubnet`, `applicationGateway` | `networking/applicationGateway*.bicep` | VNet, App Gateway subnet |
| `loadBalancer` | `loadbalancer/lb.bicep` | subnet |
| `keyVault`, `storageAccount`, `sqlDatabase`, `openAi` | `security/`, `storage/`, `database/sql.bicep`, `ai/` | resource group |
| `vmWindows`, `vmLinux`, `vmWindowsSql` (+ `VM_Backup`) | `compute/vm.bicep` (+ `backup.bicep`) | subnet |
| `postgresql`, `appService` | `database/postgresql.bicep`, `appservice/appService.bicep` | VNet (each creates its own delegated subnet) |
| `logAnalyticsWorkspace` | `log-analytics/logAnalytics.bicep` | resource group |
| `applicationInsights` | `app-insights/appInsights.bicep` | Log Analytics workspace. Runs after App Service and connects to it when `appService` is `yes` |
| `serviceBus` | `service-bus/serviceBus.bicep` | resource group |
| `dataFactory` | `data-factory/dataFactory.bicep` | resource group. Runs after the storage account and the Data Lake when those are also `yes` |
| `databricks` | `databricks/databricks.bicep` | VNet, NAT gateway. Creates its own NSG and two subnets (with the NAT gateway attached) when the subnet prefixes are set |
| `eventGrid` | `event-grid/eventGrid.bicep` | resource group |
| `redis` | `redis/redis.bicep` (Azure Managed Redis) | resource group |
| `bastion` | `bastion/bastion.bicep` | VNet (added automatically, created when missing). With `BASTION.virtualNetworkResourceId`, Bastion goes into that existing VNet and `vnet-pike-<env>` is *not needed*. Creates AzureBastionSubnet, its NSG and the public IP when asked |
| `logicApp` | `logic-app/logicApp.bicep` (Consumption) | resource group. Created only while it does not exist |
| `dataLake` | `data-lake/dataLake.bicep` (ADLS Gen2) | resource group. Runs after `subnet` when that is also `yes` |
| `communicationServices` | `communication-services/communicationServices.bicep` | resource group. Email only with `COMMUNICATION_SERVICES.deployEmailService` = `true` |
| `powerBiEmbedded`, `fabricCapacity` | `power-bi/powerBiEmbedded.bicep`, `fabric/fabricCapacity.bicep` | resource group. Azure capacity only (workspaces and items are created in Power BI / Fabric) |
| `containerRegistry` | `container-platform/.../containerRegistry.bicep` | resource group |
| `containerAppsEnvironment` | `container-platform/.../containerAppsEnvironment.bicep` | VNet (own subnet) |
| `containerAppPostgresql` / `Backend` / `Frontend` / `Runtime` | `container-platform/.../containerApp.bicep` | Container Apps environment, Key Vault |
| `aks` | `aks/aks.bicep` | resource group; VNet only when it creates `snet-<purpose>-aks` (not with `AKS.subnetId`). Runs after the NAT gateway, route table and registry when they are `yes` |
| `functionApp` | `function-app/functionApp.bicep` (Flex Consumption) | resource group; VNet only when it creates `snet-<purpose>-func`. Runs after Application Insights when that is `yes` |
| `azureFrontDoor` | `networking/azure-front-door/frontDoor.bicep` | resource group. Runs after the origins |
| `monitorAlerts` | `monitor-alerts/monitorAlerts.bicep` | resource group. Runs after every other module, so the resources its rules watch exist first |
| `driftDetection` | `drift-detection/driftDetection.bicep` | resource group. The read-only drift identity (Reader + What-If Operator); deploy once, then copy its `clientId` output into `DRIFT_DETECTION.clientId` |

A **conditional** prerequisite (the VNet for Bastion, AKS and Function App) is added only when the entry really needs it. Otherwise it is reported as *not needed* and nothing is deployed for it.

Three templates are **never re-applied once the resource exists**:
- the virtual network, so subnets added by other modules (including AzureBastionSubnet) are not removed;
- Databricks, whose network settings are fixed at creation and whose NSG rules Databricks maintains;
- the Logic App, so a workflow designed in the portal is not overwritten.

## 5. Run the workflow

1. Commit `input.json` (and any module changes) to the branch you deploy from, for example `GroupName`.
2. In GitHub, open **Actions** → **PIKE Modular Azure Infrastructure Deployment** → **Run workflow**, pick that branch and start it.
3. Follow the jobs:

| Job | What it does | Stops the run when |
|---|---|---|
| **Repository validation** | Builds and lints every Bicep file and checks the workflow files (zizmor). Writes the reports `pike-bicep-validation.csv` and `pike-yaml-validation.csv` | Never: findings are reported, not blocking. A module that does not compile fails later, in its own deploy entry |
| **Read input.json and build deployment plan** | Validates `input.json`, checks every resource name against the Microsoft length and character rules, and writes the ordered plan to the run summary | Invalid `input.json` or an invalid name |
| **Azure login and environment context** | Signs in with OIDC, checks the subscription matches `AZURE_SUBSCRIPTION_ID`, checks the tags, and resolves the resource group and its name seed | Sign-in, subscription or tag problems |
| **Deploy resources (sequential plan)** | Expands the grouped variables, picks available SKUs (VMs, PostgreSQL), checks variable combinations, then for each plan entry: validate → What-If → deploy. Imports container images into the registry when `CONTAINER_REGISTRY.imports` is set | Invalid variable combinations (before anything is deployed) |
| **Access management** | RBAC / PIM requests, when `accessRequests.*.request` = `yes`. PIM needs a one-time set-up by a subscription Owner: [PIM identity](../modules/access/pim/README.md) | — |
| **Deployment inventory CSV** | Builds the inventory of every plan entry, even after a failure | — |

## 6. Read the result

- **Run summary**: the name check, the plan (why each entry is in it) and the inventory table.
- **Artifact `PIKE-Deployment-Inventory-<run id>`**: CSV with module, resource name, status, reason and error summary for every entry.
- **Statuses**:

| Status | Meaning |
|---|---|
| `Succeeded` | Deployed (or updated) |
| `Skipped` | Already exists and is not re-applied, or blocked because a prerequisite failed (the detail says which) |
| `Failed` | Validation, What-If or deployment failed. The detail column has the Azure error |

When an entry fails, only the entries that depend on it are skipped and independent entries still deploy. The run is marked failed if anything failed or was blocked, so check the inventory, not only the green/red status.

### Drift check

**Actions → PIKE Drift Detection → Run workflow** (or the weekly schedule) runs the same plan with **What-If only**: nothing is created, changed or deleted.

The result is the artifact `PIKE-Drift-Report-<run id>`, with one of these statuses per entry:
- `InSync`
- `Drift` (with the changed properties)
- `Missing`
- `NotCompared`
- `Unverifiable`
- `Failed`
- `Skipped`

For each difference, decide whether Azure or the code is right:
- **Azure is right:** update the variables or the module.
- **The code is right:** run the deployment.

Details are in [modules/drift-detection/README.md](../modules/drift-detection/README.md).

## 7. Resource names

- Names follow [resource-naming-standard.md](resource-naming-standard.md): lowercase, hyphenated, environment last, for example `kvpikeappdev…`, `sbns-pike-dev-…`, `adf-pike-app-dev-…`.
- Globally unique resources get a 6-character suffix from `uniqueString(guid(<resource group ID>, <resource type>))`. Re-running in the same resource group gives the **same** name, so the resource is updated, not duplicated.
- **Name seed:** the workflow stores a random seed in the resource group tag `pikeNameSeed`. Key Vault and Azure OpenAI include it in their names, so a deleted and re-created resource group gets new names and never collides with a soft-deleted vault. Do not edit or remove this tag.

## 8. Common problems

| Symptom | Cause | Fix |
|---|---|---|
| `GitHub Environment variable '<NAME>' (module parameter '<p>') is not defined in this environment` | The module's group variable, or a required key in it, is not set in `dev` | Add the key to the group variable (see [Dev_Environment_Variables.md](Dev_Environment_Variables.md)) |
| `GitHub variable '<GROUP>' must be a JSON object` | JSON typo or a multi-line value | Re-enter the value as one line of valid JSON |
| `RESOURCE_TAGS is missing required tag(s)` | `AZURE_CONTEXT.tags` lacks `owner`, `cost-center` or `data-class` | Fill in the placeholders |
| Quota / SKU not available in the region | The subscription has no quota for that SKU in `target.location` | Use a smaller SKU, another region, or request quota |
| Image not found in the registry (Container Apps) | The image was never pushed or imported | List the image under `CONTAINER_REGISTRY.imports`, or push it from the application pipeline |
| Key Vault name exists in deleted state | A vault with that name is soft-deleted (resource group created before the name seed) | Wait for the retention period, or let the name seed give a new name on a new resource group |
| Data Factory cannot reach the Data Lake | Managed private endpoints are created *Pending* | Approve them on the storage account (Networking → Private endpoint connections) |
| Private endpoint error about a DNS zone | `privateEndpointSubnetId` set without `privateDnsZoneId` (Data Lake: without `blobPrivateDnsZoneId` and `dfsPrivateDnsZoneId`) | Add the zone resource IDs to the group (the pipeline checks this before deploying) |
| Bastion fails: virtual network not found | `BASTION.virtualNetworkResourceId` is wrong (`vnet-pike-<env>` itself is added and deployed before Bastion) | Correct the ID, or leave it empty to use `vnet-pike-<env>` |
| Bastion: AzureBastionSubnet not found / too small | `BASTION.subnetAddressPrefix` empty and no subnet exists, or the prefix is smaller than /26 | Set a free /26 (dev: `10.40.7.0/26`) |
| Logic App changes do not apply | The workflow already exists and is not re-applied (status `Skipped`) | Change it in the portal / application pipeline, or delete it so the next run recreates it |
| `POWER_BI_EMBEDDED.administrators` / `FABRIC_CAPACITY.administrators` rejected | Empty list or the placeholder value | Give UPNs or service principal object IDs from the subscription's tenant |
| Fabric capacity quota error | No Fabric CU quota in the region | Request quota or use a smaller F SKU |
| Communication Services custom domain cannot be linked | The domain is not verified yet | Keep `linkCustomDomain` = `false`, add the DNS records, verify, then set it to `true` |
| Bastion `InvalidRequestFormat` (Test_6) | Older host template sent `null` Booleans | Fixed in `bastionHost.bicep`: properties are now per SKU and never `null`. Re-run with the current module |
| AKS: no permission on the node subnet | The workflow identity cannot create the Network Contributor assignment in the subnet's resource group | Grant it role-assignment write there (see [modules/aks/README.md](../modules/aks/README.md)) |
| Function App: subnet delegation / `Microsoft.App` not registered | The subnet is not delegated to `Microsoft.App/environments`, or the provider is not registered | Delegate the subnet; register `Microsoft.App` once |
| Monitor alert rule fails: scope not found | A rule's `scopes` resource does not exist or is misspelled | Deploy the resource first (same run is fine) or correct the ID |
| Drift check sign-in fails (`AADSTS70021`) | Federated subject mismatch for the drift identity | Check its `federatedSubject` output; set `DRIFT_DETECTION.federatedSubject` if the organization customizes the OIDC subject |

## 9. Adding a new module

1. Create `modules/<name>/<name>.bicep`. Take the naming tokens (`environmentName`, `workload`, `location`, `purpose`) and `tags`, read every setting from parameters, and output `deployedResourceId` and `deployedResourceName`. Add a `README.md`.
2. In `deploy.yml`, add the key to `TARGETS` and `OPTIONAL_TARGETS`, then add a name check, a catalogue entry (`requires`, `after`, `prerequisiteConditions` when a prerequisite is needed only for some settings, `variables`, `optionalVariables`) and an inventory mapper.
3. Add the group prefix to `.github/scripts/expand-variables.js`.
4. Add the key to `input.json` as `"no"`.
5. Document the variables in `Dev_Environment_Variables.md`, `github-environment-variables.md` and `resource-naming-standard.md`.
