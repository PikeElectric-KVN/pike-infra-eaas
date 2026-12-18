# 🖥️ Virtual Machine module — `vm.bicep` (+ Azure Backup — `backup.bicep`)

One module that creates the three VM types offered by the EaaS flow: **Windows**, **Linux** and **Windows with SQL Server**. Each VM gets its own network interface (private IP only). Optionally, every VM of the deployment is protected by **Azure Backup** (Recovery Services vault + VM backup policy from [backup.bicep](backup.bicep)). See the **Azure Backup for VMs** section below.

| | |
|---|---|
| **Files** | [vm.bicep](vm.bicep), [backup.bicep](backup.bicep) |
| **Azure resources** | `Microsoft.Compute/virtualMachines@2024-03-01`, `Microsoft.Network/networkInterfaces@2023-09-01`; with backup: `Microsoft.RecoveryServices/vaults@2026-07-01`, `vaults/backupPolicies@2026-08-01`, `vaults/backupFabrics/protectionContainers/protectedItems@2026-08-01` |
| **Deployment scope** | Resource group |
| **`input.json` keys** | `resourceTargets.vmWindows`, `resourceTargets.vmLinux`, `resourceTargets.vmWindowsSql`; `resourceTargets.VM_Backup` (optional flag; backup settings are `BACKUP_*` GitHub Environment variables) |

| VM type (`vmType`) | `input.json` key | VM name | Computer (host) name |
|---|---|---|---|
| `windows` | `vmWindows` | `vm-pike-<system>-<purpose>-win-<env>` | first 15 chars of `<system><purpose>win<env>` |
| `linux` | `vmLinux` | `vm-pike-<system>-<purpose>-lnx-<env>` | same as the VM name |
| `windows-sql` | `vmWindowsSql` | `vm-pike-<system>-<purpose>-sql-<env>` | first 15 chars of `<system><purpose>sql<env>` |

Example (`system=sap`, `purpose=app`, `dev`): `vm-pike-sap-app-win-dev` / computer name `sapappwindev`. The NIC is `nic-<vm name>`.

> Windows computer names are limited to **15 characters** (NetBIOS), so the module builds a short host name separately from the Azure resource name.

---

## 🔗 Deployment dependencies

A VM needs the subnet, which needs the VNet, which needs the resource group: all are added automatically. With `VM_Backup` = `yes` the backup vault is deployed before the VMs.

```mermaid
flowchart LR
    RG["Resource group<br/>rg-&lt;workload&gt;-&lt;env&gt;"]
    RG --> VNET["Virtual network<br/>vnet-pike-&lt;env&gt;"]
    VNET --> SNET["Subnet<br/>snet-&lt;purpose&gt;"]
    SNET --> VM["vm.bicep<br/>vm-pike-&lt;system&gt;-&lt;purpose&gt;-&lt;os&gt;-&lt;env&gt;"]
    RG --> BK["backup.bicep<br/>rsv-pike-&lt;purpose&gt;-&lt;env&gt; (VM_Backup = yes)"]
    BK -.-> VM
    subgraph C["Created by vm.bicep"]
      NIC["NIC nic-&lt;vm name&gt;"]
      V["Virtual machine + OS disk"]
      PI["Backup protected item<br/>(VM_Backup = yes)"]
    end
    VM --> NIC
    VM --> V
    VM -.-> PI
    subgraph B["Created by backup.bicep"]
      RSV["Recovery Services vault + VM policy"]
    end
    BK --> RSV
    class RG,VNET,SNET pre
    class VM,BK main
    class NIC,V,RSV made
    class PI opt
    classDef pre fill:#fef3c7,stroke:#d97706,color:#78350f
    classDef main fill:#dbeafe,stroke:#2563eb,color:#172554,stroke-width:2px
    classDef made fill:#dcfce7,stroke:#16a34a,color:#14532d
    classDef opt fill:#f3f4f6,stroke:#6b7280,color:#374151,stroke-dasharray:4 3
    classDef ext fill:#ede9fe,stroke:#7c3aed,color:#3b0764
```

**Key:** 🟨 prerequisite the workflow adds to the plan automatically (created only if it does not exist yet) · 🟦 this module · 🟩 created by this module · ⬜ dashed = optional, only when its variable is set · 🟪 must already exist (not deployed here). Solid arrow = must exist first; dashed arrow = optional, or ordering only (runs after it when both are in the plan).

---

## What does the module create?

```mermaid
flowchart LR
    subgraph EXISTING["Must already exist"]
      VNET["vnet-pike-&lt;env&gt;"] --> SNET["snet-&lt;purpose&gt;"]
    end
    subgraph CREATED["Created by vm.bicep"]
      NIC["nic-&lt;vm name&gt;<br/>private IP · no public IP · no NSG"] --> VM["vm-pike-…<br/>size · image · OS disk"]
      VM --> DISK[("Managed OS disk<br/>VM_DISK_TYPE · VM_OS_DISK_SIZE_GB")]
    end
    SNET --> NIC
    NSG["NSG on the subnet (optional)"] -. filters .-> SNET

    classDef ex fill:#dcfce7,stroke:#16a34a,color:#14532d
    classDef cr fill:#dbeafe,stroke:#2563eb,color:#172554
    class VNET,SNET ex
    class NIC,VM,DISK cr
```

| Direction | Resource | Notes |
|---|---|---|
| **Needs** | VNet `vnet-pike-<env>` and subnet `snet-<purpose>` | Looked up as `existing`. The plan adds RG → VNet → Subnet automatically when a VM is `yes`. |
| **Optional** | NSG on the subnet | The NIC has **no NSG of its own**. Set `networkSecurityGroup: "yes"` to protect the VM. |
| **Creates** | NIC, VM, managed OS disk | No public IP, no data disks, no extensions |
| **Secret** | `VM_ADMIN_PASSWORD` | Same password secret for all three VM types |

The three VM types are separate plan entries (in the order Windows → Linux → Windows-SQL) and deploy **one after another**. They share the subnet but have independent names, so all three can be `yes` at once.

---

## Parameters

| Parameter | Source | Description |
|---|---|---|
| `vmType` | computed by the workflow | `windows`, `linux`, `windows-sql` |
| `environmentName`, `systemName`, `purpose`, `workload`, `location` | `input.json` → `environment`, `target.*` | Naming, tags, region |
| `imageReference` | `VM_WINDOWS_IMAGE` / `VM_LINUX_IMAGE` / `VM_WINDOWS_SQL_IMAGE` | `publisher:offer:sku:version` |
| `vmSize` | `VM_WINDOWS_SIZE` / `VM_LINUX_SIZE` / `VM_WINDOWS_SQL_SIZE` | e.g. `Standard_D2as_v5` |
| `adminUsername` | `VM_ADMIN_USERNAME` | Shared by all VM types (`azureadmin` in `dev`) |
| `vmAdminPassword` | **secret** `VM_ADMIN_PASSWORD` | `@secure()`; Linux VMs also use password login (`disablePasswordAuthentication: false`) |
| `privateIpAllocationMethod` | `VM_PRIVATE_IP_ALLOCATION_METHOD` | `Dynamic` / `Static` |
| `osDiskStorageAccountType` | `VM_DISK_TYPE` | e.g. `StandardSSD_LRS` |
| `osDiskSizeGB` | `VM_OS_DISK_SIZE_GB` | `0` = image default |
| `enableBootDiagnostics` | `VM_BOOT_DIAGNOSTICS_ENABLED` | Uses managed boot-diagnostics storage |
| `backupVaultName` | workflow, when `resourceTargets.VM_Backup` = `yes` | Existing Recovery Services vault in the same resource group (`rsv-pike-<purpose>-<env>`); empty (default) disables VM backup |
| `backupPolicyName` | workflow, when `resourceTargets.VM_Backup` = `yes` | Name of the VM backup policy in that vault (`bkpol-vm-daily`); used when `backupPolicyId` is empty |
| `backupPolicyId` | Optional (not set by the workflow) | Full resource ID of a VM backup policy; takes precedence over `backupPolicyName` |
| `tags` | `RESOURCE_TAGS` | |

The VM is protected only when `backupVaultName` **and** a policy (`backupPolicyName` or `backupPolicyId`) are set. With the defaults (all empty) the VM deploys exactly as before, without backup. The vault and policy must already exist in the same resource group: `deploy.yml` deploys [backup.bicep](backup.bicep) first. `vm.bicep` itself never creates a vault or a policy.

## Resource targets and what they trigger

Setting a key to `yes` in `input.json` → `resourceTargets` adds these entries to the deployment plan, in this order (computed from the plan job in [deploy.yml](../../.github/workflows/deploy.yml)). *(auto)* = prerequisite added automatically: it is created only if it does not exist yet (the resource group is always applied). **The variables of an auto-added prerequisite are still required**, because the pipeline validates its parameters and runs What-If before deciding to skip it. `RESOURCE_TAGS` is needed by every run.

| `resourceTargets` key = `yes` | Plan entries triggered (deployment order) | Variables and secrets needed |
|---|---|---|
| `vmWindows` | `resourceGroup` *(auto)* → `virtualNetwork` *(auto)* → `subnet` *(auto)* → **`vmWindows`** | `RESOURCE_TAGS`; `VNET_ADDRESS_PREFIXES`, `VNET_DNS_SERVERS`; `SUBNET_ADDRESS_PREFIX`, `SUBNET_SERVICE_ENDPOINTS`, `SUBNET_PRIVATE_ENDPOINT_NETWORK_POLICIES`, `SUBNET_PRIVATE_LINK_SERVICE_NETWORK_POLICIES`; `VM_*` shared (5), `VM_WINDOWS_IMAGE` (`VM_WINDOWS_SIZE` optional); secret `VM_ADMIN_PASSWORD` |
| `vmLinux` | `resourceGroup` *(auto)* → `virtualNetwork` *(auto)* → `subnet` *(auto)* → **`vmLinux`** | `RESOURCE_TAGS`; `VNET_ADDRESS_PREFIXES`, `VNET_DNS_SERVERS`; `SUBNET_ADDRESS_PREFIX`, `SUBNET_SERVICE_ENDPOINTS`, `SUBNET_PRIVATE_ENDPOINT_NETWORK_POLICIES`, `SUBNET_PRIVATE_LINK_SERVICE_NETWORK_POLICIES`; `VM_*` shared (5), `VM_LINUX_IMAGE` (`VM_LINUX_SIZE` optional); secret `VM_ADMIN_PASSWORD` |
| `vmWindowsSql` | `resourceGroup` *(auto)* → `virtualNetwork` *(auto)* → `subnet` *(auto)* → **`vmWindowsSql`** | `RESOURCE_TAGS`; `VNET_ADDRESS_PREFIXES`, `VNET_DNS_SERVERS`; `SUBNET_ADDRESS_PREFIX`, `SUBNET_SERVICE_ENDPOINTS`, `SUBNET_PRIVATE_ENDPOINT_NETWORK_POLICIES`, `SUBNET_PRIVATE_LINK_SERVICE_NETWORK_POLICIES`; `VM_*` shared (5), `VM_WINDOWS_SQL_IMAGE` (`VM_WINDOWS_SQL_SIZE` optional); secret `VM_ADMIN_PASSWORD` |
| `VM_Backup` | `resourceGroup` *(auto)* → `virtualNetwork` *(auto)* → `subnet` *(auto)* → **`vmBackup`** → every VM that is `yes` | `RESOURCE_TAGS`; `VNET_ADDRESS_PREFIXES`, `VNET_DNS_SERVERS`; `SUBNET_ADDRESS_PREFIX`, `SUBNET_SERVICE_ENDPOINTS`, `SUBNET_PRIVATE_ENDPOINT_NETWORK_POLICIES`, `SUBNET_PRIVATE_LINK_SERVICE_NETWORK_POLICIES`; `BACKUP_*` required (6); the VM variables above |

- `VM_Backup` = `yes` **on its own triggers nothing**: the vault and policy are planned only when at least one VM is also `yes` (the plan shows a notice). With a VM, the vault comes before the VMs and every VM in the run is protected.
- The three VM types share the subnet; each one that is `yes` is a separate plan entry (Windows → Linux → Windows-SQL).

---

## GitHub Environment variables and secrets (VMs)

Set these in **GitHub → Settings → Environments → `<env>` → Environment variables**. Each environment (`dev`, `qa`, `uat`, `prod`) has its own values; JSON values go on a **single line**. Read only when the matching VM key (`vmWindows`, `vmLinux`, `vmWindowsSql`) is `yes`. A required variable that is missing fails the entry with the variable's name.

Shared by all three VM types:

| Variable | Required | `dev` value | Notes |
|---|---|---|---|
| `VM_ADMIN_USERNAME` | Yes | `azureadmin` | |
| `VM_PRIVATE_IP_ALLOCATION_METHOD` | Yes | `Dynamic` | `Dynamic` / `Static` |
| `VM_DISK_TYPE` | Yes | `StandardSSD_LRS` | Empty or `auto` = cheapest disk type in the region |
| `VM_OS_DISK_SIZE_GB` | Yes | `128` | `0` = image default |
| `VM_BOOT_DIAGNOSTICS_ENABLED` | Yes | `true` | |
| `RESOURCE_TAGS` | Yes | `{"owner":"<owner>","cost-center":"<cost-center>","data-class":"<data-class>","ManagedBy":"Bicep"}` | Must contain `owner`, `cost-center`, `data-class`; the module adds `env` and `workload` |

Per VM type:

| Variable | Required when | `dev` value | Notes |
|---|---|---|---|
| `VM_WINDOWS_IMAGE` / `VM_WINDOWS_SIZE` | `vmWindows` = yes | owner to provide / not set (`auto`) | Image `publisher:offer:sku:version` |
| `VM_LINUX_IMAGE` / `VM_LINUX_SIZE` | `vmLinux` = yes | owner to provide / not set (`auto`) | |
| `VM_WINDOWS_SQL_IMAGE` / `VM_WINDOWS_SQL_SIZE` | `vmWindowsSql` = yes | `MicrosoftSQLServer:SQL2022-WS2022:sqldev-gen2:latest` / `Standard_D2as_v5` | |

Optional minimums for `auto` sizes: `VM_LINUX_MIN_MEMORY_GB` / `VM_LINUX_MIN_VCPUS` (default `0.5` / `1`), `VM_WINDOWS_MIN_MEMORY_GB` / `VM_WINDOWS_MIN_VCPUS` (`2` / `1`), `VM_WINDOWS_SQL_MIN_MEMORY_GB` / `VM_WINDOWS_SQL_MIN_VCPUS` (`4` / `2`).

| Secret (Environment secrets) | Required | Module parameter |
|---|---|---|
| `VM_ADMIN_PASSWORD` | Yes | `vmAdminPassword` (`@secure()`), shared by all VM types |

VM backup (`resourceTargets.VM_Backup`) uses the `BACKUP_*` variables listed in [Azure Backup → Environment variables](#environment-variables-github-environment--variables).

## Outputs

| Output | Description |
|---|---|
| `deployedResourceId` / `deployedResourceName` | VM ID and name |
| `computerName` | The OS host name |
| `networkInterfaceId` | NIC resource ID |
| `backupProtected` | `true` when the VM was registered with Azure Backup in this deployment |
| `backupProtectedItemId` | Resource ID of the protected item; empty without backup |

---

## 📋 SKU, image and disk details

### Currently configured (`dev` GitHub Environment)

| Setting | Windows (`vmWindows`) | Linux (`vmLinux`) | Windows + SQL (`vmWindowsSql`) |
|---|---|---|---|
| Image variable | `VM_WINDOWS_IMAGE` | `VM_LINUX_IMAGE` | `VM_WINDOWS_SQL_IMAGE` |
| Image value | *owner to provide* | *owner to provide* | `MicrosoftSQLServer:SQL2022-WS2022:sqldev-gen2:latest` |
| Size variable | `VM_WINDOWS_SIZE` | `VM_LINUX_SIZE` | `VM_WINDOWS_SQL_SIZE` |
| Size value | *owner to provide* | *owner to provide* | `Standard_D2as_v5` |
| OS disk type (shared) | `StandardSSD_LRS` | `StandardSSD_LRS` | `StandardSSD_LRS` |
| OS disk size (shared) | `128` GB | `128` GB | `128` GB |

Source: [docs/github-environment-variables.md](../../docs/github-environment-variables.md).

### OS disk types the module accepts (`VM_DISK_TYPE`)

| Value | Disk | Notes |
|---|---|---|
| `Standard_LRS` | Standard HDD | Cheapest; dev/test only |
| `StandardSSD_LRS` | Standard SSD | **Current value**; works with every VM size |
| `StandardSSD_ZRS` | Standard SSD, zone-redundant | Only in regions with availability zones |
| `Premium_LRS` | Premium SSD | **Only with premium-storage-capable sizes**: sizes with an `s` in the name, e.g. `D2s_v5`, `D2as_v5`, `B2ms` (not `D2a_v4`, `D2_v5`) |
| `Premium_ZRS` | Premium SSD, zone-redundant | Same size rule as `Premium_LRS`; zone regions only |
| `PremiumV2_LRS` / `UltraSSD_LRS` | Premium SSD v2 / Ultra | ❌ **Not supported as an OS disk** |

### OS disk size rules (`VM_OS_DISK_SIZE_GB`)

- The size must be **≥ the image's own disk size**. Typical defaults are about **127 GB for Windows / Windows-SQL images** and **30 GB for most Linux images**. `0` uses the image default.
- An OS disk **cannot be shrunk** after creation. It can only grow while the VM is deallocated.
- Billing is by disk tier, e.g. `128` GB = E10 (Standard SSD) / P10 (Premium SSD).
- The maximum OS disk size is 4,095 GB.

### Example sizes (verify each one in the region first)

| Family | Example sizes | vCPU / RAM | Typical use | Premium disk |
|---|---|---|---|---|
| B-series (burstable) | `Standard_B2s`, `Standard_B2ms` | 2 / 4–8 GB | Low-traffic dev/test | ✅ |
| Bsv2 / Basv2 | `Standard_B2s_v2`, `Standard_B2als_v2` | 2 / 4–8 GB | Newer burstable | ✅ |
| Dsv5 (Intel) | `Standard_D2s_v5`, `Standard_D4s_v5` | 2–4 / 8–16 GB | General purpose | ✅ |
| Dasv5 (AMD) | `Standard_D2as_v5`, `Standard_D4as_v5` | 2–4 / 8–16 GB | General purpose (**current SQL VM size**) | ✅ |
| Ddsv5 | `Standard_D2ds_v5` | 2 / 8 GB | General purpose + local temp SSD | ✅ |
| Esv5 / Easv5 | `Standard_E2s_v5`, `Standard_E2as_v5` | 2 / 16 GB | Memory-heavy (SQL Server) | ✅ |

> ⚠️ **Gen2 images need Gen2-capable sizes.** `sqldev-gen2` (and most current Windows Server / Ubuntu images) are Hyper-V **Generation 2** images. All the sizes above support Gen2. Some older sizes, such as A-series and Basic, do not.

---

## ⚠️ Known issue: VM sizes and disk sizes not available in `eastus`

The team hit **deployment failures for Windows and Linux VMs in `eastus`**: most of the chosen VM sizes and disk sizes were not available to the subscription in that region. Availability is decided **per subscription, per region and per availability zone**, and it changes over time. A size that works in one subscription can be restricted in another.

| Error you may see | Meaning | What to do |
|---|---|---|
| `SkuNotAvailable` — *"The requested VM size … is currently not available in location 'eastus'"* | The size is restricted for this subscription in the region (capacity or policy) | Pick another size or family from `az vm list-skus` output with no restrictions, or ask Microsoft support to lift the restriction |
| `OperationNotAllowed` … *quota* / `QuotaExceeded` | The vCPU quota for that VM family in the region is used up | Request a quota increase for the family (e.g. *Standard DASv5 Family vCPUs*) |
| `ZonalAllocationFailed` / `AllocationFailed` | No capacity at deployment time | Retry later, or use another size or region |
| `BadRequest` … *premium storage* | `VM_DISK_TYPE = Premium_*` with a size that has no `s` | Use an `s` size or `StandardSSD_LRS` |
| `ResourceDiskSizeSmallerThanImage` / disk size errors | `VM_OS_DISK_SIZE_GB` is smaller than the image | Use `0` or a value ≥ the image size |
| `InvalidParameter` … *Hypervisor Generation* | Gen2 image on a Gen1-only size | Choose a Gen2-capable size |

### ✅ Automatic SKU selection at deploy time

The pipeline handles this **while it runs**, in the *SKU selection* step of the `deploy` job ([.github/scripts/select-skus.js](../../.github/scripts/select-skus.js)). The step runs against the subscription of the selected GitHub Environment, in `target.location`, before any VM is deployed:

| Variable | empty or `auto` | explicit value |
|---|---|---|
| `VM_WINDOWS_SIZE`, `VM_LINUX_SIZE`, `VM_WINDOWS_SQL_SIZE` | **Lowest-cost size** (pay-as-you-go, Windows or Linux price) that is not restricted, matches the image's generation and CPU architecture, meets the minimum vCPU/memory (defaults: Linux 1 vCPU / 0.5 GB, Windows 1 / 2 GB, Windows + SQL 2 / 4 GB) and fits the remaining vCPU quota | Checked; if unavailable, the VM fails before deployment with the 3 cheapest alternatives |
| `VM_DISK_TYPE` | Cheapest disk type offered: `Standard_LRS` → `StandardSSD_LRS` → `Premium_LRS` | used as given (Premium requires a Premium-capable size) |
| `VM_OS_DISK_SIZE_GB` | `0` (image default, smallest billing tier) | used as given |

The image (`VM_*_IMAGE`) must still be set, and the step checks that it exists in the region. The chosen size, its zones and the reason are shown in the run summary under *SKU selection*, and the size is written to the inventory CSV. The minimums can be changed with `VM_LINUX_MIN_MEMORY_GB`, `VM_WINDOWS_MIN_MEMORY_GB`, `VM_WINDOWS_SQL_MIN_MEMORY_GB` and the matching `*_MIN_VCPUS` variables. The runner needs outbound HTTPS to `prices.azure.com` for `auto`.

### How to check availability by hand

Run these against the target subscription (read-only):

```bash
# Is a given size available? An empty "Restrictions" column means usable.
az vm list-skus --location eastus --size Standard_D2as_v5 --all --output table

# All usable sizes in the region (no restrictions), name only
az vm list-skus --location eastus --resource-type virtualMachines \
  --query "[?length(restrictions)==\`0\`].name" -o tsv

# Disk SKUs offered in the region
az vm list-skus --location eastus --resource-type disks --all -o table

# vCPU quota per family in the region
az vm list-usage --location eastus -o table

# Does the image exist in the region?
az vm image show --location eastus --urn MicrosoftSQLServer:SQL2022-WS2022:sqldev-gen2:latest
```

Choose `VM_*_SIZE` and `VM_DISK_TYPE` values **from that output** for each GitHub Environment (`dev`, `qa`, `uat`, `prod`), because each environment is a different subscription. The region for every resource is `input.json` → `target.location`.

---

## 🛡️ Azure Backup for VMs

Backup is **part of the VM flow**, not a separate resource request: it is switched on with `resourceTargets.VM_Backup` in `input.json`, applies to **every VM in the same run**, and takes all its settings from `BACKUP_*` GitHub Environment variables. [backup.bicep](backup.bicep) creates one Recovery Services vault and one VM backup policy; [vm.bicep](vm.bicep) then registers each VM as a protected item once the VM exists.

| `resourceTargets.VM_Backup` | VMs that are `yes` | Result |
|---|---|---|
| `yes` | one or more | Vault + policy deployed **once**, before the VMs; every VM in the plan is protected |
| `yes` | none | Nothing is created; the plan shows a notice (no empty vault) |
| `no`, or key missing | any | No vault; VMs deploy without backup (the behaviour before this feature) |

A VM that is `no` is never touched: no protection is added to or removed from VMs outside the run.

### Architecture

```mermaid
flowchart LR
    IJ[/"input.json<br/>resourceTargets.vm* = yes<br/>VM_Backup = yes"/] --> PLAN["plan job<br/>validates the flag<br/>adds vmBackup entry"]
    GV[/"GitHub Environment variables<br/>BACKUP_* (redundancy, schedule, retention, security)<br/>LOG_ANALYTICS_WORKSPACE_ID (optional)"/] --> DEP
    PLAN --> DEP["deploy job<br/>(one entry at a time)"]
    subgraph RG["Resource group rg-&lt;workload&gt;-&lt;env&gt;"]
      RSV[("rsv-pike-&lt;purpose&gt;-&lt;env&gt;<br/>Recovery Services vault<br/>redundancy · soft delete · immutability")]
      POL["bkpol-vm-daily<br/>daily schedule · retention tiers<br/>instant restore"]
      VMW["vm-pike-…-win-&lt;env&gt;"]
      VML["vm-pike-…-lnx-&lt;env&gt;"]
      VMS["vm-pike-…-sql-&lt;env&gt;"]
      RSV --- POL
    end
    DEP -->|"1 backup.bicep"| RSV
    DEP -->|"2 vm.bicep (per VM)<br/>backupVaultName + backupPolicyName"| VMW & VML & VMS
    VMW & VML & VMS -.->|"protected item"| POL
    RSV -.->|"diag-&lt;vault&gt; (optional)"| LAW[("Log Analytics")]
    RSV -.->|"apr-&lt;vault&gt; (optional)<br/>job-failure alerts"| AG["Action group"]
    POL -.->|"instant-restore snapshots"| RP["rg-&lt;workload&gt;-&lt;env&gt;-rp-N<br/>(created by Azure Backup)"]

    classDef cr fill:#dbeafe,stroke:#2563eb,color:#172554
    classDef opt fill:#fef9c3,stroke:#ca8a04,color:#713f12
    class RSV,POL,VMW,VML,VMS cr
    class LAW,AG,RP opt
```

### Deployment sequence

```mermaid
sequenceDiagram
    autonumber
    participant P as plan job
    participant D as deploy job (deploy-bicep)
    participant B as backup.bicep
    participant V as vm.bicep
    participant A as Azure (ARM)
    P->>P: VM_Backup = yes AND a VM = yes → add vmBackup before the VMs
    P->>P: VM entries get backupVaultName = rsv-pike-{purpose}-{env}, backupPolicyName = bkpol-vm-daily
    D->>D: read BACKUP_* variables, check types, ranges and combinations
    D->>B: What-If + deploy (once per run)
    B->>A: PUT vault (redundancy, soft delete, immutability, alerts)
    B->>A: PUT backup policy (schedule, retention, instant restore)
    B->>A: diagnostic setting / alert processing rule (only if the variables are set)
    loop each VM in the plan (Windows → Linux → Windows-SQL)
      D->>V: What-If + deploy
      V->>A: PUT NIC, PUT VM
      V->>A: PUT protected item (after the VM: dependsOn vm)
    end
    Note over D: If the vault fails, every VM entry is blocked:<br/>no VM is created without the backup that was requested.
```

The VM entries receive the vault and policy **names** (fixed: `rsv-pike-<purpose>-<env>` and `bkpol-vm-daily`, because the `plan` job cannot read GitHub Environment variables) rather than outputs of the vault deployment, so the workflow needs no subscription ID: `vm.bicep` resolves the policy ID with `resourceId()` in its own subscription and resource group.

### Switching backup on: `input.json`

`input.json` holds **only the flag**. Every backup setting is a GitHub Environment variable (next section), so `dev`, `qa`, `uat` and `prod` can use different redundancy and retention without touching the request.

```json
"resourceTargets": { "vmWindows": "yes", "vmLinux": "yes", "...": "...", "VM_Backup": "yes" }
```

| Key | Allowed | Notes |
|---|---|---|
| `resourceTargets.VM_Backup` | `yes` / `no` | Optional: an `input.json` without it is valid and behaves as `no`. Any other value (for example an object with settings) fails the `plan` job with a pointer to the `BACKUP_*` variables. The old top-level `backup` section is rejected with a message pointing here |

To disable backup, set `"VM_Backup": "no"` or remove the key.

### Environment variables (GitHub Environment → Variables)

Set these in **each GitHub Environment** where VM backup is used (`Settings → Environments → <env> → Environment variables`). They are read only when `resourceTargets.VM_Backup` = `yes` and a VM is in the plan; without backup no `BACKUP_*` variable is needed.

**Required.** If one is missing, the vault entry fails with the variable's name and every VM of the run is blocked.

| Variable | `backup.bicep` parameter | Allowed values | Suggested `dev` | Suggested `prod` | Notes |
|---|---|---|---|---|---|
| `BACKUP_STORAGE_REDUNDANCY` | `storageRedundancy` | `LocallyRedundant`, `GeoRedundant`, `ZoneRedundant` | `LocallyRedundant` | `GeoRedundant` | **Fixed once a VM is protected.** ZRS needs a region with availability zones |
| `BACKUP_POLICY_TYPE` | `policyType` | `Enhanced`, `Standard` | `Enhanced` | `Enhanced` | Enhanced (V2) is required for Trusted Launch VMs. Fixed once the policy exists |
| `BACKUP_SCHEDULE_TIME` | `scheduleTime` | `HH:00` or `HH:30` | `01:00` | `01:00` | Daily backup time in `BACKUP_TIME_ZONE` |
| `BACKUP_TIME_ZONE` | `timeZone` | Windows time zone ID | `UTC` | `Eastern Standard Time` | e.g. `UTC`, `Eastern Standard Time`, `Central Standard Time` |
| `BACKUP_DAILY_RETENTION_DAYS` | `dailyRetentionDays` | 7–9999 | `14` | `30` | Days each daily recovery point is kept |
| `BACKUP_INSTANT_RESTORE_DAYS` | `instantRestoreDays` | 1–30 (Enhanced), 1–5 (Standard) | `2` | `5` | Snapshot tier for fast restores |

**Optional.** If a variable is not set, the default in `backup.bicep` applies.

| Variable | `backup.bicep` parameter | Allowed values | Default | Suggested `prod` | Notes |
|---|---|---|---|---|---|
| `BACKUP_WEEKLY_RETENTION_WEEKS` | `weeklyRetentionWeeks` | 0–5163 | `0` (none) | `12` | Weekly point taken on `BACKUP_WEEKLY_RETENTION_DAY` |
| `BACKUP_WEEKLY_RETENTION_DAY` | `weeklyRetentionDay` | `Sunday` … `Saturday` | `Sunday` | `Sunday` | Also selects the monthly point (first such day of the month) and the yearly point (first such day of January) |
| `BACKUP_MONTHLY_RETENTION_MONTHS` | `monthlyRetentionMonths` | 0–1188 | `0` (none) | `12` | |
| `BACKUP_YEARLY_RETENTION_YEARS` | `yearlyRetentionYears` | 0–99 | `0` (none) | `7` | Only if compliance requires it |
| `BACKUP_CROSS_REGION_RESTORE` | `crossRegionRestore` | `Enabled`, `Disabled` | `Disabled` | `Enabled` | Needs `GeoRedundant`; cannot be turned off again |
| `BACKUP_SOFT_DELETE_STATE` | `softDeleteState` | `AlwaysON` | `AlwaysON` | `AlwaysON` | Vault API `2026-07-01` accepts only `AlwaysON` (error `BMSUserErrorSoftDeleteStateNotSetToAlwaysON` otherwise). Irreversible: see *Cleanup* below |
| `BACKUP_SOFT_DELETE_RETENTION_DAYS` | `softDeleteRetentionDays` | 14–180 | `14` | `30` | Days beyond 14 are billed |
| `BACKUP_IMMUTABILITY_STATE` | `immutabilityState` | `Disabled`, `Unlocked`, `Locked` | `Disabled` | `Unlocked` | `Locked` is irreversible |
| `BACKUP_PUBLIC_NETWORK_ACCESS` | `publicNetworkAccess` | `Enabled`, `Disabled` | `Enabled` | `Enabled` | Azure VM backup does not use this path (see *Security*) |
| `BACKUP_CROSS_SUBSCRIPTION_RESTORE` | `crossSubscriptionRestore` | `Enabled`, `Disabled`, `PermanentlyDisabled` | `Disabled` | `Disabled` | |
| `BACKUP_ALERT_ACTION_GROUP_ID` | `alertActionGroupId` | Resource ID of an existing action group | *(none)* | set | Alert processing rule `apr-<vault>` routes job-failure alerts to it |
| `LOG_ANALYTICS_WORKSPACE_ID` | `diagnosticWorkspaceId` | Resource ID of a workspace | *(none)* | set | **Existing variable, reused.** Diagnostic setting `diag-<vault>` with the Azure Backup log categories |

Also used: `RESOURCE_TAGS` (existing, required) for the vault tags. **No secret** is needed for backup. The two optional resource IDs are configuration, not credentials; no subscription, tenant or client ID is written in Bicep or `input.json`.

The `deploy-bicep` action checks types, allowed values and ranges against `backup.bicep` before What-If. It also checks three rules Bicep cannot express: the schedule time format, at most 5 instant-restore days with `Standard`, and Cross Region Restore only with `GeoRedundant`.

**Example: `dev`** (low cost, short retention):

| Variable | Value |
|---|---|
| `BACKUP_STORAGE_REDUNDANCY` | `LocallyRedundant` |
| `BACKUP_POLICY_TYPE` | `Enhanced` |
| `BACKUP_SCHEDULE_TIME` | `01:00` |
| `BACKUP_TIME_ZONE` | `UTC` |
| `BACKUP_DAILY_RETENTION_DAYS` | `14` |
| `BACKUP_INSTANT_RESTORE_DAYS` | `2` |
| `BACKUP_WEEKLY_RETENTION_WEEKS` | `4` |

**Example: `prod`** (GRS with Cross Region Restore, long-term retention, immutable vault, alerts):

| Variable | Value |
|---|---|
| `BACKUP_STORAGE_REDUNDANCY` | `GeoRedundant` |
| `BACKUP_CROSS_REGION_RESTORE` | `Enabled` |
| `BACKUP_POLICY_TYPE` | `Enhanced` |
| `BACKUP_SCHEDULE_TIME` | `22:30` |
| `BACKUP_TIME_ZONE` | `Eastern Standard Time` |
| `BACKUP_DAILY_RETENTION_DAYS` | `30` |
| `BACKUP_WEEKLY_RETENTION_WEEKS` | `12` |
| `BACKUP_MONTHLY_RETENTION_MONTHS` | `12` |
| `BACKUP_YEARLY_RETENTION_YEARS` | `7` |
| `BACKUP_INSTANT_RESTORE_DAYS` | `5` |
| `BACKUP_SOFT_DELETE_RETENTION_DAYS` | `30` |
| `BACKUP_IMMUTABILITY_STATE` | `Unlocked` |
| `BACKUP_ALERT_ACTION_GROUP_ID` | `/subscriptions/<sub>/resourceGroups/<rg>/providers/microsoft.insights/actionGroups/<name>` |
| `LOG_ANALYTICS_WORKSPACE_ID` | `/subscriptions/<sub>/resourceGroups/<rg>/providers/Microsoft.OperationalInsights/workspaces/<name>` |

Same with the GitHub CLI (variables only, no secrets):

```bash
gh variable set BACKUP_STORAGE_REDUNDANCY   --env dev --body "LocallyRedundant"
gh variable set BACKUP_POLICY_TYPE          --env dev --body "Enhanced"
gh variable set BACKUP_SCHEDULE_TIME        --env dev --body "01:00"
gh variable set BACKUP_TIME_ZONE            --env dev --body "UTC"
gh variable set BACKUP_DAILY_RETENTION_DAYS --env dev --body "14"
gh variable set BACKUP_INSTANT_RESTORE_DAYS --env dev --body "2"
```

### `backup.bicep` parameters

| Parameter | Source | Default | Description |
|---|---|---|---|
| `environmentName`, `purpose`, `workload`, `location` | `input.json` → `environment`, `target.*` | — | Vault name `rsv-pike-<purpose>-<env>`, tags, region (same region as the VMs) |
| `tags` | `RESOURCE_TAGS` | — | `env` and `workload` are added |
| `storageRedundancy`, `policyType`, `scheduleTime`, `timeZone`, `dailyRetentionDays`, `instantRestoreDays` | required `BACKUP_*` variables (table above) | — (required) | Vault redundancy and core policy settings |
| `weeklyRetentionWeeks` … `crossSubscriptionRestore`, `alertActionGroupId`, `diagnosticWorkspaceId` | optional variables (table above) | see table | Retention tiers, vault security, monitoring |
| `restorePointResourceGroupPrefix` | not mapped | `rg-<workload>-<env>-rp-` | Resource group Azure Backup creates for snapshots (Azure appends `1`, `2`, …) |

| Output | Description |
|---|---|
| `deployedResourceId` / `deployedResourceName` | Vault ID and name (inventory CSV) |
| `vmPolicyName` / `vmPolicyId` | VM backup policy name (`bkpol-vm-daily`) and ID |

### Security and permissions

Permissions the deployment identity (OIDC service principal) needs in the target resource group. **Contributor on the resource group covers every row**; the narrower roles are listed for a least-privilege setup.

| Operation | Azure action(s) | Built-in role(s) |
|---|---|---|
| Create / update the vault | `Microsoft.RecoveryServices/vaults/write` | Contributor (*Backup Contributor cannot create vaults*) |
| Create / update backup policies | `Microsoft.RecoveryServices/vaults/backupPolicies/write` | Backup Contributor or Contributor |
| Enable protection for a VM | `…/vaults/backupFabrics/protectionContainers/protectedItems/write` on the vault, plus write access to the VM | Backup Contributor (vault) + Virtual Machine Contributor (VM), or Contributor |
| Configure vault settings (redundancy, soft delete, immutability, alerts) | `Microsoft.RecoveryServices/vaults/write` | Contributor. With multi-user authorization, also the operation's permission on the Resource Guard |
| Diagnostic setting / alert processing rule | `Microsoft.Insights/diagnosticSettings/write`, `Microsoft.AlertsManagement/actionRules/write` | Monitoring Contributor or Contributor, plus access to the workspace / action group |
| Read backup status (operators) | `…/vaults/backupJobs/read`, `…/protectedItems/read` | Backup Reader |
| Restore / stop protection (operators) | `…/protectedItems/recoveryPoints/restore/action`, `…/protectedItems/delete` | Backup Operator (restore) / Backup Contributor (stop + delete) |

Design choices:

- **No credentials anywhere:** Azure VM backup uses the VM agent and the Backup service; no password, key or connection string is involved. The VM admin password stays a GitHub secret and is never part of the backup path.
- **Soft delete and enhanced security `AlwaysON`** (required by vault API `2026-07-01`): deleted backup data is kept for `softDeleteRetentionDays` and cannot be purged early, and soft delete can never be turned off.
- **Cleanup:** to delete the vault (or its resource group), stop protection of every VM with *delete backup data*, then wait until the soft-deleted data expires (`softDeleteRetentionDays`, at least 14 days; the first 14 days are free). Until then the vault, and so the resource group, cannot be deleted.
- **Immutability off by default:** this lets environments be torn down. For production, use `Unlocked` (blocks deleting or shortening recovery points, can still be turned off) or `Locked` (irreversible).
- **Public network access stays `Enabled` by default:** Azure VM backup and restore are platform operations that do not reach the vault over its network endpoint. `Disabled` is needed only together with private endpoints for agent-based workloads (MARS, SQL Server in VM), which this module does not configure.
- **Cross Subscription Restore off:** restores stay in the vault's subscription unless the setting is changed.

### Feature evaluation

| Feature | Options | Implemented | Recommendation |
|---|---|---|---|
| Storage redundancy | LRS (3 copies, one datacenter), ZRS (3 zones), GRS (+ paired region) | ✅ `storageRedundancy` | dev/qa: LRS; uat: LRS or ZRS; prod: GRS (+ Cross Region Restore when regional DR is required). Choose before the first VM is protected |
| Retention | daily, weekly, monthly, yearly | ✅ all four tiers | Keep daily ≥ 7 days; add monthly/yearly only when compliance requires it (cost grows with every tier) |
| Schedule | Daily (implemented); Enhanced also offers hourly (every 4, 6, 8 or 12 hours) | ✅ daily time + time zone | Run outside business hours in the workload's time zone |
| Instant restore | Enhanced 1–30 days, Standard 1–5 days | ✅ `instantRestoreDays` | 2–5 days covers most restores; snapshots are billed as storage |
| Policy type | Enhanced (V2), Standard (V1) | ✅ default Enhanced | Enhanced: required for Trusted Launch VMs, longer instant restore, multiple backups a day. Moving a VM from Standard to Enhanced is possible; back is not |
| Soft delete | AlwaysON (only value accepted by API `2026-07-01`); 14–180 days | ✅ | AlwaysON, 14 days (dev) to 30+ days (prod) |
| Immutability | Disabled, Unlocked, Locked | ✅ parameter, default Disabled | prod: Unlocked first, Locked after validation |
| Resource Guard / multi-user authorization | Resource Guard in a separate subscription, linked to the vault | ❌ not automated | Recommended for prod. Needs a Resource Guard owned by a different team (security), so it is a manual or separate step; linking it is a vault operation that this pipeline identity should *not* be able to perform alone |
| RBAC | Backup Contributor / Operator / Reader | ✅ documented above | Grant operators Backup Operator / Reader on the vault, not Contributor |
| Monitoring | Built-in Azure Monitor alerts, alert processing rules, diagnostic settings, Backup center | ✅ job-failure alerts on; optional action group and Log Analytics | Set `LOG_ANALYTICS_WORKSPACE_ID` and `BACKUP_ALERT_ACTION_GROUP_ID` in uat/prod |
| Vault encryption with customer-managed keys | CMK via Key Vault | ❌ (platform-managed keys) | Add only if required by data classification |

### Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `plan` fails: `"resourceTargets.VM_Backup" must be "yes" or "no"` | A backup setting was put in `input.json` | Move it to the matching `BACKUP_*` variable; keep only `"VM_Backup": "yes"` in `input.json` |
| `plan` fails: `"backup" has moved` | `input.json` still has the old top-level `backup` section | Replace it with `"VM_Backup": "yes"` (or `"no"`) inside `resourceTargets` |
| Vault entry fails: `GitHub Environment variable 'BACKUP_…' … is not defined` | A required variable is missing in this environment | Add it (see the required table) |
| Vault entry fails: `must be one of` / `whole number` / `on the hour or half hour` / `at most 5 with policy type Standard` / `requires storage redundancy GeoRedundant` | Invalid `BACKUP_*` value or combination | Correct the variable; nothing reached Azure |
| Notice: *resourceTargets.VM_Backup is "yes" but no VM is "yes"* | Backup applies only to VMs in the same run | Set a VM to `yes`, or ignore |
| Vault deployment fails after a change of `storageRedundancy` | Redundancy cannot change once an item is protected | Keep the original value, or stop protection and delete the backup data first (or use a new vault) |
| All VM entries are *blocked* | The vault entry failed | Fix the vault error; the VMs deploy on the next run |
| Protected item fails: VM agent not ready / extension errors | The VM agent must be running; the Backup extension is installed on the first backup | Check the VM agent status, outbound connectivity of the VM to Azure, and retry |
| First backup job fails or the snapshot resource group cannot be created | An Azure Policy (for example required tags or allowed names) blocks the resource group `rg-<workload>-<env>-rp-N` that Azure Backup creates | Exempt that resource group pattern from the policy, or adjust the prefix in `backup.bicep` |
| Time zone rejected by Azure | `timeZone` is not a valid Windows time zone ID | Use an ID such as `UTC`, `Eastern Standard Time`, `Central Standard Time` |
| Vault or resource group cannot be deleted | The vault still has protected items or soft-deleted data | Stop protection and delete data, wait for (or undo and purge) soft delete, then delete the vault |
| Vault entry fails after changing `BACKUP_POLICY_TYPE` | The type of the existing `bkpol-vm-daily` policy cannot be converted | Keep the original type, or move the VMs to a new Enhanced policy in the portal (Standard → Enhanced is supported) |
| Immutable vault refuses lower retention | `immutabilityState` = `Unlocked`/`Locked` blocks shortening retention | Expected; with `Unlocked` turn immutability off first |

Useful read-only checks:

```bash
az backup vault show -g <rg> -n rsv-pike-<purpose>-<env> -o table
az backup policy list -g <rg> -v rsv-pike-<purpose>-<env> -o table
az backup item list -g <rg> -v rsv-pike-<purpose>-<env> --backup-management-type AzureIaasVM -o table
az backup job list -g <rg> -v rsv-pike-<purpose>-<env> -o table
```

### Validation

Run locally with Bicep CLI 0.49.2 and the real workflow scripts extracted from `deploy.yml` / the `deploy-bicep` action (Azure calls stubbed; nothing was deployed):

| Area | Result |
|---|---|
| `bicep build` + `bicep lint` of `backup.bicep` and `vm.bicep` | 0 errors, 0 warnings |
| API versions | Newest GA versions with Bicep types: vaults `2026-07-01`, backupPolicies / protectedItems `2026-08-01` (`2026-09-01` has no types); schema probed for every property used |
| Backward compatibility | `input.json` without `VM_Backup`, and with `VM_Backup: no`: plan identical to the workflow before this change |
| Scenarios 1–7 | VM yes + backup yes → protected · VM yes + backup no → no backup · VM no + backup yes → no vault, no association · multiple VMs + yes → one vault, all protected · Windows → protected · Linux → protected · multiple VMs + no → no backup |
| `input.json` | Only `resourceTargets.VM_Backup` = `yes`/`no` accepted; a setting in `input.json` is rejected with a pointer to the `BACKUP_*` variables |
| `BACKUP_*` variables | Every `backup.bicep` parameter mapped; 6 required (missing → vault fails, VMs blocked), 12 optional (unset → module default); invalid values and combinations rejected before Azure |
| Parameter mapping | Every entry accepted by its module contract; ints typed; optional variables omitted when unset; no secret or GUID in parameters |
| Dependencies | Vault before every VM; failed vault blocks the VMs; protected item depends on the VM |
| Naming | `rsv-pike-<purpose>-<env>` checked against the vault rules (2–50) in the plan job |

### Comparison with the reference implementation (Srinadh EaaS)

| Capability | Srinadh EaaS (`eaas` repo) | PIKE implementation |
|---|---|---|
| Recovery Services Vault | `modules/backup.bicep`, vault `2026-07-01`, name `rsv-<app>-<env>-<id>` | `modules/compute/backup.bicep`, vault `2026-07-01`, deterministic `rsv-pike-<purpose>-<env>` |
| Backup Policy | One Enhanced policy `vm-enhanced`, 01:00 UTC fixed | `bkpol-vm-daily`, Enhanced or Standard (`BACKUP_POLICY_TYPE`); time and time zone configurable |
| Daily Retention | ✅ parameter | ✅ `dailyRetentionDays` |
| Weekly Retention | ✅ Sundays, optional | ✅ any weekday, optional |
| Monthly Retention | ❌ | ✅ first weekday of the month |
| Yearly Retention | ❌ | ✅ first weekday of January |
| Instant Restore | ✅ 1–30 days, snapshot RG prefix | ✅ 1–30 (Enhanced) / 1–5 (Standard), snapshot RG prefix `rg-<workload>-<env>-rp-` |
| Storage Redundancy | LRS / GRS; CRR off | LRS / GRS / ZRS; CRR optional with GRS |
| Soft delete / immutability | Default soft delete; immutability Disabled (fixed) | Soft delete state + days; immutability Disabled / Unlocked / Locked |
| Monitoring | Job-failure alerts; diagnostic setting (`allLogs`) | Job-failure alerts; optional diagnostic setting (Azure Backup categories) and alert routing to an action group |
| VM Protection Association | In `vm.bicep` (vault name + policy ID from module outputs) | In `vm.bicep` (vault name + policy name, policy ID resolved in Bicep; `backupPolicyId` still supported) |
| Windows VM Support | ✅ | ✅ (`windows`, `windows-sql`) |
| Linux VM Support | ✅ | ✅ |
| input.json Integration | — (per-environment Bicep files `uat.bicep` / `prod.bicep`) | ✅ `resourceTargets.VM_Backup` flag only (optional, validated) |
| Configuration source | Values hard-coded per environment in `uat.bicep` / `prod.bicep` | `BACKUP_*` GitHub Environment variables per environment |
| Deployment Flag | Per environment (uat/prod on; dev/qa off) | ✅ `resourceTargets.VM_Backup` = `yes` / `no` per request |
| Workflow Integration | Environment template deployment | ✅ existing `deploy.yml` plan entry `vmBackup` before the VMs; no new workflow |
