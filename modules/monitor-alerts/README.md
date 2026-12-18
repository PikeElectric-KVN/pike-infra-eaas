# 🔔 Azure Monitor Alerts module — `monitorAlerts.bicep`

Creates an **action group** `ag-pike-<purpose>-<env>` and the **alert rules** listed in the `MONITOR_ALERTS` variable:
- metric alerts (static thresholds);
- log search alerts (KQL on Log Analytics or Application Insights);
- activity log alerts (administrative operations, service health, resource health).

It is one generic module: every rule is data in the variable, so adding a rule needs no code change. It is adapted from Joel's Pike-Platform alerting modules; see [Reference analysis](#reference-analysis).

| | |
|---|---|
| **File** | [monitorAlerts.bicep](monitorAlerts.bicep) |
| **Azure resources** | `Microsoft.Insights/actionGroups@2023-01-01`; `Microsoft.Insights/metricAlerts@2026-01-01`; `Microsoft.Insights/scheduledQueryRules@2026-03-01`; `Microsoft.Insights/activityLogAlerts@2026-01-01` |
| **Deployment scope** | Resource group `rg-<workload>-<env>` (the rules can watch resources anywhere the workflow identity can read) |
| **`input.json` key** | `resourceTargets.monitorAlerts` |
| **Names** | Action group `ag-pike-<purpose>-<env>` (location `global`, short name ≤ 12 characters, default `pike<purpose><env>` cut to 12); every rule `alert-pike-<purpose>-<name>-<env>` |
| **References** | Joel's Pike-Platform `modules/action-group`, `modules/alerts-*`, `modules/iac-onboard-nonprod-grant/alert.bicep` |
| **Status** | Builds and lints clean; workflow checks simulated offline; not deployed to Azure in this task |

## 1. Overview

| Decision | Behaviour |
|---|---|
| Who is notified | `deployActionGroup` = `true` (default): the new action group (email receivers + optional webhooks). `existingActionGroupIds`: notified as well. Every rule notifies all of them |
| What is watched | Each rule lists its own `scopes` (resource IDs, a resource group or a subscription) |
| Where it runs | Last in the plan, after every other module, so the watched resources of the same run exist first |
| Failures | Blocked only by the resource group. A rule whose target is missing fails this entry only; nothing depends on it |
| Secrets | Webhook URLs (which usually embed a token) come only from the optional secret `MONITOR_ALERTS_WEBHOOKS` |

## 2. Architecture diagram

```mermaid
flowchart LR
    subgraph GH["GitHub Actions · deploy.yml"]
      PLANW["Plan<br/>monitorAlerts = yes (last entry)"]
      SEC[["Secret MONITOR_ALERTS_WEBHOOKS<br/>(optional)"]]
    end
    subgraph RG["rg-&lt;workload&gt;-&lt;env&gt;"]
      AG["ag-pike-&lt;purpose&gt;-&lt;env&gt;<br/>action group (global)"]
      MA["alert-pike-&lt;purpose&gt;-&lt;name&gt;-&lt;env&gt;<br/>metric alerts"]
      LA["alert-pike-&lt;purpose&gt;-&lt;name&gt;-&lt;env&gt;<br/>log search alerts"]
      AA["alert-pike-&lt;purpose&gt;-&lt;name&gt;-&lt;env&gt;<br/>activity log alerts"]
    end
    subgraph TGT["Watched scopes (any resource group / subscription)"]
      RES["Resources<br/>AKS, Function App, SQL, …"]
      LAW["Log Analytics / Application Insights"]
      ACT["Activity log<br/>resource group / subscription"]
    end
    subgraph NOTIFY["Notified"]
      MAIL["Email receivers<br/>(team distribution list)"]
      HOOK["Webhooks<br/>Teams, ITSM, …"]
      EAG["Existing action groups<br/>existingActionGroupIds"]
    end
    PLANW --> AG
    SEC -.-> AG
    MA -->|metrics| RES
    LA -->|KQL| LAW
    AA -->|events| ACT
    MA --> AG
    LA --> AG
    AA --> AG
    MA -.-> EAG
    LA -.-> EAG
    AA -.-> EAG
    AG --> MAIL
    AG -.-> HOOK
    class PLANW,SEC gh
    class AG main
    class MA,LA,AA made
    class RES,LAW,ACT,MAIL,HOOK,EAG opt
    classDef gh fill:#ede9fe,stroke:#7c3aed,color:#2e1065
    classDef main fill:#dbeafe,stroke:#2563eb,color:#172554,stroke-width:2px
    classDef made fill:#dcfce7,stroke:#16a34a,color:#14532d
    classDef opt fill:#f3f4f6,stroke:#6b7280,color:#374151,stroke-dasharray:4 3
```

**Key:** 🟪 workflow and secret · 🟦 action group (this module) · 🟩 rules created from `MONITOR_ALERTS` · ⬜ dashed = existing resources or optional receivers.

## 3. Resource types

| Resource | API version | Created when |
|---|---|---|
| `Microsoft.Insights/actionGroups` | 2023-01-01 | `deployActionGroup` = `true` |
| `Microsoft.Insights/metricAlerts` | 2026-01-01 | One per `metricAlerts` item |
| `Microsoft.Insights/scheduledQueryRules` (`LogAlert`) | 2026-03-01 | One per `logAlerts` item, in the plan's region |
| `Microsoft.Insights/activityLogAlerts` | 2026-01-01 | One per `activityLogAlerts` item |

These are stable (non-preview) versions. Bicep 0.49.2 has their types, so ARM checks the shape of every rule before anything is created (typed `metricAlertType`, `logAlertType`, `activityLogAlertType`).

## 4. Supported features

| Feature | Detail |
|---|---|
| Action group | Email receivers with the common alert schema; webhook receivers from the secret; configurable short name; can be skipped to use existing groups only |
| Metric alerts | Static thresholds; one resource, or several resources / a resource group / a subscription (with `targetResourceType` + `targetResourceRegion`); dimensions; severity, frequency, window, auto-resolve |
| Log search alerts | KQL query; `Count` of rows or `Average` / `Maximum` / `Minimum` / `Total` of a column; dimensions; evaluation periods; auto-resolve or mute duration |
| Activity log alerts | Any combination of `field` + `equals` / `containsAny` conditions (administrative operations, service health, resource health); default scope = the resource group |
| Defaults | Severity 2, evaluation every 5 minutes over 15 minutes, enabled, auto-resolve (Joel's values) |

## 5. Parameters

### `input.json`

| Key | Value |
|---|---|
| `resourceTargets.monitorAlerts` | `"yes"` deploys the action group and rules; `"no"` (default) skips them |

### GitHub Environment variable `MONITOR_ALERTS` (one JSON object)

| Key | Required | Default (dev proposal) | Notes |
|---|---|---|---|
| `deployActionGroup` | Optional | `true` | `false`: no action group; the rules notify `existingActionGroupIds` only |
| `actionGroupShortName` | Optional | `""` | ≤ 12 characters (checked); empty = `pike<purpose><env>` cut to 12 |
| `emailReceivers` | Optional | `[]` | Email addresses (format checked); use a team distribution list |
| `existingActionGroupIds` | Optional | `[]` | Action group resource IDs (format checked) |
| `metricAlerts` | Optional | `[]` | See [rule formats](#rule-formats) |
| `logAlerts` | Optional | `[]` | See [rule formats](#rule-formats) |
| `activityLogAlerts` | Optional | `[]` | See [rule formats](#rule-formats) |

Shared: `RESOURCE_TAGS` (required). The workflow passes `environmentName`, `workload`, `location` and `purpose` from `input.json`.

### GitHub Environment secret `MONITOR_ALERTS_WEBHOOKS` (optional)

`{"<receiver name>":"https://<webhook URL>"}`: for example a Teams workflow or ITSM endpoint. It is passed to the template as a `@secure()` parameter, so it never appears in logs, outputs or the deployment history.

### Rule formats

Every rule has a `name` of 1-60 lowercase letters, digits and hyphens. It is unique per list and becomes `alert-pike-<purpose>-<name>-<env>`. Optional fields take the defaults in brackets.

| List | Fields |
|---|---|
| `metricAlerts` | `name`, `scopes` (resource IDs), `metricName`, `operator` (`Equals` / `GreaterThan` / `GreaterThanOrEqual` / `LessThan` / `LessThanOrEqual`), `threshold` (integer), `timeAggregation` (`Average` / `Count` / `Maximum` / `Minimum` / `Total`); optional `description`, `severity` [2], `enabled` [true], `metricNamespace`, `windowSize` [PT15M], `evaluationFrequency` [PT5M], `dimensions`, `autoMitigate` [true], `targetResourceType` + `targetResourceRegion` (required for several resources, a resource group or a subscription) |
| `logAlerts` | `name`, `scopes` (workspace / Application Insights / resource IDs), `query` (KQL), `operator`, `threshold`; optional `description`, `severity` [2], `enabled` [true], `timeAggregation` [Count], `metricMeasureColumn` (required for Average / Maximum / Minimum / Total), `dimensions`, `windowSize` [PT15M], `evaluationFrequency` [PT5M], `numberOfEvaluationPeriods` [1], `minFailingPeriodsToAlert` [1], `autoMitigate` [true], `muteActionsDuration` (only with `autoMitigate` false) |
| `activityLogAlerts` | `name`, `conditions` (`[{"field":"…","equals":"…"}]` or `containsAny`; all must match; include a `category` condition); optional `description`, `enabled` [true], `scopes` [this resource group] |

`dimensions`: `[{"name":"<dimension>","operator":"Include|Exclude","values":["*"]}]`.

### To Add Now (GitHub Environment `dev`)

| S.No | GitHub Variable | Value |
|---|---|---|
| 1 | `AZURE_CONTEXT` | already in *To Add Now* (row 2) |
| 2 | `MONITOR_ALERTS` | row 43 of [Dev_Environment_Variables.md](../../docs/Dev_Environment_Variables.md) |

| S.No | GitHub Secret | Value |
|---|---|---|
| 1 | `MONITOR_ALERTS_WEBHOOKS` | Optional (secrets row 10): add it only when a webhook receiver is wanted |

## 6. Outputs

| Output | Description |
|---|---|
| `deployedResourceId` / `deployedResourceName` | The action group; empty when `deployActionGroup` = `false` |
| `actionGroupIds` | Every action group the rules notify |
| `alertRuleNames` | Names of all rules created |

Other modules can use the action group, for example `BACKUP.alertActionGroupId`. The workflow does not compare the name with an expected name, because the action group is optional.

## 7. Dependencies

| Dependency | Type | Detail |
|---|---|---|
| Resource group | Required, added automatically | `rg-<workload>-<env>` |
| Watched resources | Data, not plan dependencies | Each rule's `scopes` must exist when it is created. The entry is the last catalogue entry, so resources deployed in the same run come first. If one of them failed, this entry fails on its own and blocks nothing |
| Log Analytics / Application Insights | Data | Targets of log search alerts; their tables must exist for the query to validate (send diagnostics first) |

## 8. Networking requirements

None. Alerts run in Azure Monitor. Webhook URLs must be reachable over HTTPS from Azure Monitor (public endpoints, or an endpoint that allows the `ActionGroup` service tag).

## 9. Security considerations

- **Webhook secrets:** webhook URLs only in the secret `MONITOR_ALERTS_WEBHOOKS` (`@secure()` parameter); never in a variable.
- **Email:** email addresses are configuration, not secrets. Prefer a team distribution list to individuals, as Joel's reference does.
- **No data in payloads:** the common alert schema sends rule and resource metadata, not query results beyond what the rule exposes. Avoid KQL that returns personal data in dimensions.
- **Rules are code:** rules are reviewed as configuration in the GitHub Environment. The workflow validates names, scopes, required fields, emails and action group IDs before deployment.

## 10. Managed identity requirements

None. The action group and rules use no managed identity. Log search rules are created without one, in Azure's default mode.

## 11. Azure permissions

| Who | Scope | Permission |
|---|---|---|
| Workflow identity | `rg-<workload>-<env>` | Create action groups and alert rules: the existing deployment role (or **Monitoring Contributor**) |
| Workflow identity | Every rule scope outside the resource group (another resource group, a subscription, a workspace) | **Reader** there. Azure checks that the creator can read the watched scope and, for log search alerts, query the workspace |
| People who receive alerts | — | None. Viewing fired alerts in the portal needs Reader / Monitoring Reader on the scope |

## 12. Deployment sequence

Plan order: `resourceGroup` *(auto)* → every other module of the run → **`monitorAlerts`** → `driftDetection` *(when `yes`)*.

Inside the module:
1. The action group (when `deployActionGroup` = `true`)
2. Metric, log search and activity log rules, in parallel; each references the action groups

## 13. Example configuration

`input.json`:

```json
"resourceTargets": { "monitorAlerts": "yes" }
```

`MONITOR_ALERTS` for dev (action group only, no receivers yet):

```json
{"deployActionGroup":true,"actionGroupShortName":"","emailReceivers":[],"existingActionGroupIds":[],"metricAlerts":[],"logAlerts":[],"activityLogAlerts":[]}
```

With rules (replace the placeholders):

```json
{
  "deployActionGroup": true,
  "emailReceivers": ["platform-alerts@<your-domain>"],
  "metricAlerts": [
    { "name": "aks-node-cpu", "description": "AKS node CPU above 80 %", "scopes": ["/subscriptions/<subscription-id>/resourceGroups/<rg>/providers/Microsoft.ContainerService/managedClusters/aks-pike-app-dev"],
      "metricName": "node_cpu_usage_percentage", "operator": "GreaterThan", "threshold": 80, "timeAggregation": "Average" },
    { "name": "func-http5xx", "severity": 1, "scopes": ["/subscriptions/<subscription-id>/resourceGroups/<rg>/providers/Microsoft.Web/sites/<function-app-name>"],
      "metricName": "Http5xx", "operator": "GreaterThan", "threshold": 5, "timeAggregation": "Total" }
  ],
  "logAlerts": [
    { "name": "func-exceptions", "scopes": ["/subscriptions/<subscription-id>/resourceGroups/<rg>/providers/Microsoft.Insights/components/<appi-name>"],
      "query": "exceptions | where severityLevel >= 3", "operator": "GreaterThan", "threshold": 10 }
  ],
  "activityLogAlerts": [
    { "name": "rg-delete", "description": "Someone deleted a resource group",
      "scopes": ["/subscriptions/<subscription-id>"],
      "conditions": [ { "field": "category", "equals": "Administrative" },
                      { "field": "operationName", "equals": "Microsoft.Resources/subscriptions/resourceGroups/delete" } ] },
    { "name": "service-health", "scopes": ["/subscriptions/<subscription-id>"],
      "conditions": [ { "field": "category", "equals": "ServiceHealth" } ] }
  ]
}
```

In the GitHub Environment, store it on one line (JSON whitespace is allowed).

## 14. Limitations

- **Static thresholds only.** No dynamic thresholds, and one criterion per metric rule.
- **No alert processing rules** (suppression windows, routing). These are not in Joel's reference either.
- **Action group receivers:** email and webhook only. No SMS, voice, Azure app push, Logic App, Function, Automation runbook or ITSM receivers, and no Event Hub.
- **Log search rules:** no managed identity. Rules that need one to query other resources are not supported.
- **Scopes are resource IDs.** They contain subscription IDs, which belong in the GitHub Environment variable (not in source control). Rules are not generated automatically from the deployed modules.
- **Removed rules stay in Azure.** Every run updates the rules that are in the list. A rule removed from the list is not deleted, because the deployment is incremental, so delete it by hand.
- **Not deployed in Azure** in this task.

## 15. Troubleshooting

| Symptom | Cause and fix |
|---|---|
| Plan error on a rule name | 1-60 lowercase letters, digits and hyphens, unique per list |
| Plan error: "needs targetResourceType and targetResourceRegion" | A metric rule watching several resources, a resource group or a subscription needs both |
| Plan error: "needs metricMeasureColumn" | Log alert with `Average` / `Maximum` / `Minimum` / `Total`: name the column to aggregate |
| Plan error: "nothing to deploy" | No rules and `deployActionGroup` = `false`: add rules, or set `monitorAlerts` to `no` |
| Warning: "the rules notify nobody" | `deployActionGroup` = `false` and no `existingActionGroupIds` |
| `ResourceNotFound` / scope error | A scope does not exist yet or is misspelled. Deploy the resource first (same run is fine) |
| `BadRequest` on a metric name | Check the exact metric name and namespace (`az monitor metrics list-definitions --resource <id>`) |
| Log alert: query validation fails | The table does not exist yet (no data sent) or the KQL is wrong; test it in the workspace first |
| `AuthorizationFailed` on a scope outside the resource group | Give the workflow identity Reader on that scope |
| No email received | Check the receivers, spam filters and the action group's rate limits. Use *Test action group* in the portal |

## Reference analysis

| Field | Value |
|---|---|
| **Repository** | `PikeElectric-KVN/Pike-Platform` (Joel; read-only clone, commit `92a8508`) |
| **Original paths** | `modules/action-group`, `modules/alerts-container-apps`, `modules/alerts-container-apps-job`, `modules/alerts-database`, `modules/alerts-integration`, `modules/alerts-job-runs`, `modules/alerts-service-bus`, `modules/iac-onboard-nonprod-grant/alert.bicep` |
| **Final path** | `modules/monitor-alerts/monitorAlerts.bicep` |

| Aspect | Joel | Final module |
|---|---|---|
| Structure | One module per resource type with fixed rules | One generic module; rules are data in `MONITOR_ALERTS` |
| Action group | One per workload; email (common schema, distribution list); optional webhook; short name = first 12 characters | Same; webhooks from a secret; existing groups can be added; the group can be skipped |
| Metric alerts | Static thresholds, severity 2, PT5M-PT15M | Same defaults, every field configurable |
| Log search alerts | Scheduled query rules on Log Analytics | Same, on any workspace / Application Insights / resource |
| Activity log alerts | Administrative operations (onboarding grant) | Any conditions (administrative, service health, resource health) |
| Alert processing rules | — | — (limitation) |
| Naming / tags | Workload naming / mandatory tags | `ag-pike-…`, `alert-pike-…` / `RESOURCE_TAGS` + `env`, `workload` |
