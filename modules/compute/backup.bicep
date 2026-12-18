// Azure Backup for the VMs of one deployment: a Recovery Services vault and one VM backup policy.
// vm.bicep protects each VM (protected item) after the VM exists; this module does not touch any VM.
//
//   Vault:   rsv-pike-<purpose>-<env>     one per resource group and purpose, shared by every VM of the deployment
//   Policy:  bkpol-vm-daily               VM backup policy (Enhanced/V2 or Standard/V1, BACKUP_POLICY_TYPE)
//   Diagnostic setting: diag-<vault name> (only when diagnosticWorkspaceId is set)
//   Alert processing rule: apr-<vault name> (only when alertActionGroupId is set)
//
// Every setting comes from BACKUP_* GitHub Environment variables (deploy.yml); input.json only switches backup on.
// Names are fixed, because the plan job (which passes them to vm.bicep) cannot read GitHub Environment variables.
// The vault name is deterministic, so a re-run updates the same vault instead of creating a second one.
// The policy type is chosen when the policy is first created; Azure does not convert an existing policy.
//
// API versions: newest GA versions that have Bicep types (checked with Bicep CLI 0.49.2):
//   Microsoft.RecoveryServices/vaults                  2026-07-01
//   Microsoft.RecoveryServices/vaults/backupPolicies   2026-08-01 (the backup API ships separately from the vault API)
//   Microsoft.AlertsManagement/actionRules             2021-08-08
//   Microsoft.Insights/diagnosticSettings              2021-05-01-preview (same version as the other modules of this repo)

@description('Environment token.')
@allowed(['dev', 'qa', 'uat', 'prod'])
param environmentName string

@description('Deployment purpose token (input.json target.purpose).')
@minLength(2)
@maxLength(11)
param purpose string

@description('Workload token (used for the workload tag and the restore-point resource group prefix).')
@minLength(3)
@maxLength(60)
param workload string

@description('Azure region. The vault must be in the same region as the VMs it protects.')
param location string

@description('Tags. Must contain owner, cost-center and data-class; env and workload are added here.')
param tags object

// ---------------------------------------------------------------------------------------------
// Vault settings
// ---------------------------------------------------------------------------------------------

@description('Backup storage redundancy (BACKUP_STORAGE_REDUNDANCY). Azure refuses a change once any item is protected in the vault, so choose it before the first VM is protected. ZoneRedundant needs a region with availability zones.')
@allowed(['LocallyRedundant', 'GeoRedundant', 'ZoneRedundant'])
param storageRedundancy string

@description('Cross Region Restore (restore in the paired region). Only valid with GeoRedundant storage; once enabled it cannot be disabled Optional: BACKUP_CROSS_REGION_RESTORE.')
@allowed(['Enabled', 'Disabled'])
param crossRegionRestore string = 'Disabled'

@description('Public network access to the vault. Azure VM backup and restore are platform operations and do not use this path; Disabled requires private endpoints for agent-based workloads (MARS, SQL in VM) Optional: BACKUP_PUBLIC_NETWORK_ACCESS.')
@allowed(['Enabled', 'Disabled'])
param publicNetworkAccess string = 'Enabled'

@description('Soft delete: deleted backup data is kept for softDeleteRetentionDays and cannot be purged early. Vault API 2026-07-01 accepts only AlwaysON (with enhanced security AlwaysON); it can never be turned off. Optional: BACKUP_SOFT_DELETE_STATE.')
@allowed(['AlwaysON'])
param softDeleteState string = 'AlwaysON'

@description('Days soft-deleted backup data is kept (14 is free; 15-180 is billed) Optional: BACKUP_SOFT_DELETE_RETENTION_DAYS.')
@minValue(14)
@maxValue(180)
param softDeleteRetentionDays int = 14

@description('Immutability. Unlocked blocks operations that delete or shorten recovery points but can be turned off; Locked is irreversible Optional: BACKUP_IMMUTABILITY_STATE.')
@allowed(['Disabled', 'Unlocked', 'Locked'])
param immutabilityState string = 'Disabled'

@description('Cross Subscription Restore. Disabled limits restores to this subscription. PermanentlyDisabled cannot be undone Optional: BACKUP_CROSS_SUBSCRIPTION_RESTORE.')
@allowed(['Enabled', 'Disabled', 'PermanentlyDisabled'])
param crossSubscriptionRestore string = 'Disabled'

// ---------------------------------------------------------------------------------------------
// VM backup policy
// ---------------------------------------------------------------------------------------------

@description('Policy type (BACKUP_POLICY_TYPE). Enhanced (V2): snapshot tier up to 30 days, required for Trusted Launch VMs. Standard (V1): snapshot tier up to 5 days. Fixed once the policy exists.')
@allowed(['Enhanced', 'Standard'])
param policyType string

@description('Daily backup time HH:mm in the policy time zone, on the hour or half hour, for example 01:00 (BACKUP_SCHEDULE_TIME).')
@minLength(5)
@maxLength(5)
param scheduleTime string

@description('Windows time zone ID of the schedule, for example UTC or Eastern Standard Time (BACKUP_TIME_ZONE).')
param timeZone string

@description('Days each daily recovery point is kept (BACKUP_DAILY_RETENTION_DAYS).')
@minValue(7)
@maxValue(9999)
param dailyRetentionDays int

@description('Weeks the weekly recovery point (taken on weeklyRetentionDay) is kept; 0 keeps no weekly points Optional: BACKUP_WEEKLY_RETENTION_WEEKS.')
@minValue(0)
@maxValue(5163)
param weeklyRetentionWeeks int = 0

@description('Day of the week whose recovery point is kept as the weekly, monthly (first one of the month) and yearly (first one of January) point Optional: BACKUP_WEEKLY_RETENTION_DAY.')
@allowed(['Sunday', 'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday'])
param weeklyRetentionDay string = 'Sunday'

@description('Months the monthly recovery point (first weeklyRetentionDay of the month) is kept; 0 keeps no monthly points Optional: BACKUP_MONTHLY_RETENTION_MONTHS.')
@minValue(0)
@maxValue(1188)
param monthlyRetentionMonths int = 0

@description('Years the yearly recovery point (first weeklyRetentionDay of January) is kept; 0 keeps no yearly points Optional: BACKUP_YEARLY_RETENTION_YEARS.')
@minValue(0)
@maxValue(99)
param yearlyRetentionYears int = 0

@description('Days the instant-restore snapshots are kept: 1-30 for Enhanced, 1-5 for Standard (BACKUP_INSTANT_RESTORE_DAYS).')
@minValue(1)
@maxValue(30)
param instantRestoreDays int

@description('Prefix of the resource group Azure Backup creates for instant-restore snapshots; Azure appends a number (rg-<workload>-<env>-rp-1). Empty: the module builds it from the PIKE resource group pattern.')
param restorePointResourceGroupPrefix string = ''

// ---------------------------------------------------------------------------------------------
// Monitoring
// ---------------------------------------------------------------------------------------------

@description('Resource ID of a Log Analytics workspace for the Azure Backup logs. Empty: no diagnostic setting Optional: LOG_ANALYTICS_WORKSPACE_ID.')
param diagnosticWorkspaceId string = ''

@description('Resource ID of an existing action group that receives the backup alerts (job failures). Empty: alerts stay visible in Azure Monitor / Backup center only Optional: BACKUP_ALERT_ACTION_GROUP_ID.')
param alertActionGroupId string = ''

var vaultName = 'rsv-pike-${purpose}-${environmentName}'
var policyName = 'bkpol-vm-daily'
var resourceTags = union(tags, { env: environmentName, workload: workload })
var rpPrefix = empty(restorePointResourceGroupPrefix) ? 'rg-${workload}-${environmentName}-rp-' : restorePointResourceGroupPrefix

// Azure reads only the time of day from these timestamps; the date is a fixed placeholder.
var backupTime = '2026-01-01T${scheduleTime}:00Z'

// Weekly-based formats: "first <day> of the month" and "first <day> of January".
var firstWeekdayOfMonth = {
  daysOfTheWeek: [weeklyRetentionDay]
  weeksOfTheMonth: ['First']
}

resource vault 'Microsoft.RecoveryServices/vaults@2026-07-01' = {
  name: vaultName
  location: location
  tags: resourceTags
  // RS0 / Standard is the only SKU of a Recovery Services vault.
  sku: {
    name: 'RS0'
    tier: 'Standard'
  }
  properties: {
    // Required by this API version: a PUT without it is rejected.
    publicNetworkAccess: publicNetworkAccess
    // Sent on every PUT, so the vault never falls back to the GeoRedundant default before the first protected item.
    redundancySettings: {
      standardTierStorageRedundancy: storageRedundancy
      // Cross Region Restore exists only for GeoRedundant storage.
      crossRegionRestore: storageRedundancy == 'GeoRedundant' ? crossRegionRestore : 'Disabled'
    }
    securitySettings: {
      // Soft delete keeps deleted backup data for the retention period; enhanced security keeps soft delete from
      // being turned off. API 2026-07-01 rejects anything but AlwaysON for both (BMSUserErrorSoftDeleteStateNotSetToAlwaysON).
      softDeleteSettings: {
        softDeleteState: softDeleteState
        softDeleteRetentionPeriodInDays: softDeleteRetentionDays
        enhancedSecurityState: 'AlwaysON'
      }
      immutabilitySettings: {
        state: immutabilityState
      }
    }
    restoreSettings: {
      crossSubscriptionRestoreSettings: {
        crossSubscriptionRestoreState: crossSubscriptionRestore
      }
    }
    // The complete object: a partial monitoringSettings is rejected. Job failures raise built-in Azure Monitor
    // alerts; classic alerts are retired. Site Recovery is not used by this module.
    monitoringSettings: {
      azureMonitorAlertSettings: {
        alertsForAllJobFailures: 'Enabled'
        alertsForAllReplicationIssues: 'Enabled'
        alertsForAllFailoverIssues: 'Enabled'
      }
      classicAlertSettings: {
        alertsForCriticalOperations: 'Disabled'
        emailNotificationsForSiteRecovery: 'Disabled'
      }
    }
  }
}

resource vmPolicy 'Microsoft.RecoveryServices/vaults/backupPolicies@2026-08-01' = {
  parent: vault
  name: policyName
  properties: {
    backupManagementType: 'AzureIaasVM'
    policyType: policyType == 'Enhanced' ? 'V2' : 'V1'
    timeZone: timeZone
    instantRpRetentionRangeInDays: instantRestoreDays
    // Snapshots live in a resource group that Azure Backup creates and names <prefix><n>.
    instantRPDetails: {
      azureBackupRGNamePrefix: rpPrefix
    }
    // Enhanced policies use the V2 schedule type; Standard policies the original one.
    schedulePolicy: policyType == 'Enhanced'
      ? {
          schedulePolicyType: 'SimpleSchedulePolicyV2'
          scheduleRunFrequency: 'Daily'
          dailySchedule: {
            scheduleRunTimes: [backupTime]
          }
        }
      : {
          schedulePolicyType: 'SimpleSchedulePolicy'
          scheduleRunFrequency: 'Daily'
          scheduleRunTimes: [backupTime]
        }
    // Every tier is optional except daily; a zero count leaves the tier out.
    retentionPolicy: {
      retentionPolicyType: 'LongTermRetentionPolicy'
      dailySchedule: {
        retentionTimes: [backupTime]
        retentionDuration: {
          count: dailyRetentionDays
          durationType: 'Days'
        }
      }
      weeklySchedule: weeklyRetentionWeeks > 0
        ? {
            daysOfTheWeek: [weeklyRetentionDay]
            retentionTimes: [backupTime]
            retentionDuration: {
              count: weeklyRetentionWeeks
              durationType: 'Weeks'
            }
          }
        : null
      monthlySchedule: monthlyRetentionMonths > 0
        ? {
            retentionScheduleFormatType: 'Weekly'
            retentionScheduleWeekly: firstWeekdayOfMonth
            retentionTimes: [backupTime]
            retentionDuration: {
              count: monthlyRetentionMonths
              durationType: 'Months'
            }
          }
        : null
      yearlySchedule: yearlyRetentionYears > 0
        ? {
            retentionScheduleFormatType: 'Weekly'
            monthsOfYear: ['January']
            retentionScheduleWeekly: firstWeekdayOfMonth
            retentionTimes: [backupTime]
            retentionDuration: {
              count: yearlyRetentionYears
              durationType: 'Years'
            }
          }
        : null
    }
  }
}

// Azure Backup logs in resource-specific tables (Dedicated), the format Backup reports read. Vault metrics are
// not exported through diagnostic settings; Site Recovery categories are left out (not used).
resource diagnostics 'Microsoft.Insights/diagnosticSettings@2021-05-01-preview' = if (!empty(diagnosticWorkspaceId)) {
  name: 'diag-${vaultName}'
  scope: vault
  properties: {
    workspaceId: diagnosticWorkspaceId
    logAnalyticsDestinationType: 'Dedicated'
    logs: [
      for category in [
        'CoreAzureBackup'
        'AddonAzureBackupJobs'
        'AddonAzureBackupAlerts'
        'AddonAzureBackupPolicy'
        'AddonAzureBackupStorage'
        'AddonAzureBackupProtectedInstance'
      ]: {
        category: category
        enabled: true
      }
    ]
  }
}

// Sends the vault's built-in Azure Monitor alerts (for example backup job failures) to an existing action group.
resource alertRouting 'Microsoft.AlertsManagement/actionRules@2021-08-08' = if (!empty(alertActionGroupId)) {
  name: 'apr-${vaultName}'
  location: 'Global'
  tags: resourceTags
  properties: {
    description: 'Routes Azure Backup alerts of ${vaultName} to the action group.'
    enabled: true
    scopes: [vault.id]
    actions: [
      {
        actionType: 'AddActionGroups'
        actionGroupIds: [alertActionGroupId]
      }
    ]
  }
}

@description('Resource ID of the vault.')
output deployedResourceId string = vault.id

@description('Name of the vault (vm.bicep backupVaultName).')
output deployedResourceName string = vault.name

@description('Name of the VM backup policy (vm.bicep backupPolicyName).')
output vmPolicyName string = vmPolicy.name

@description('Resource ID of the VM backup policy (vm.bicep backupPolicyId).')
output vmPolicyId string = vmPolicy.id
