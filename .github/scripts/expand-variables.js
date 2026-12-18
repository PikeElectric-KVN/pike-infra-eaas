// Expands the grouped GitHub Environment variables into the flat variable names the workflow and the modules use.
//
// GitHub holds one JSON object per module group, for example APP_GATEWAY = {"sku":"Standard_v2","minCapacity":2,...}.
// Each key becomes a flat variable: group prefix + the key in UPPER_SNAKE_CASE, so APP_GATEWAY.sku -> APP_GATEWAY_SKU
// and APP_GATEWAY.enableHttp2 -> APP_GATEWAY_ENABLE_HTTP2. Values are strings: objects and arrays are written as JSON,
// booleans and numbers as text. Keys in OVERRIDES are the exceptions that do not follow the rule.
// Variables that are not groups (RESOURCE_TAGS, LOG_ANALYTICS_WORKSPACE_ID, CONTAINER_APP_<ROLE>_CONFIG, ...) pass through.
//
// Used by the deploy jobs (.github/workflows/deploy.yml), the access workflow (.github/workflows/access.yml) and the
// subscription workflow (.github/workflows/subscription.yml).

const PREFIX = {
  AZURE_CONTEXT: '',                      // only "tags" (override below)
  RBAC_CONFIG: 'RBAC_',
  VIRTUAL_NETWORK: 'VNET_',
  SUBNET: 'SUBNET_',
  ROUTE_TABLE: 'ROUTE_TABLE_',
  NSG: 'NSG_',
  APP_GATEWAY: 'APP_GATEWAY_',
  LOAD_BALANCER: 'LOAD_BALANCER_',
  KEY_VAULT: 'KEY_VAULT_',
  STORAGE_ACCOUNT: 'STORAGE_ACCOUNT_',
  AZURE_SQL: 'AZURE_SQL_',
  AZURE_OPENAI: 'AZURE_OPENAI_',
  VM_COMMON: 'VM_',
  VM_LINUX: 'VM_LINUX_',
  VM_WINDOWS: 'VM_WINDOWS_',
  VM_WINDOWS_SQL: 'VM_WINDOWS_SQL_',
  BACKUP: 'BACKUP_',
  POSTGRESQL: 'POSTGRESQL_',
  APP_SERVICE: 'APP_SERVICE_',
  LOG_ANALYTICS: 'LOG_ANALYTICS_',
  APP_INSIGHTS: 'APP_INSIGHTS_',
  CONTAINER_REGISTRY: 'CONTAINER_REGISTRY_',
  CONTAINER_APPS_ENVIRONMENT: 'CONTAINER_APPS_ENVIRONMENT_',
  FRONT_DOOR: 'FRONT_DOOR_',
  SERVICE_BUS: 'SERVICE_BUS_',
  DATA_FACTORY: 'DATA_FACTORY_',
  DATABRICKS: 'DATABRICKS_',
  EVENT_GRID: 'EVENT_GRID_',
  REDIS: 'REDIS_',
  NAT_GATEWAY: 'NAT_GATEWAY_',
  BASTION: 'BASTION_',
  LOGIC_APP: 'LOGIC_APP_',
  DATA_LAKE: 'DATA_LAKE_',
  COMMUNICATION_SERVICES: 'COMMUNICATION_SERVICES_',
  POWER_BI_EMBEDDED: 'POWER_BI_EMBEDDED_',
  FABRIC_CAPACITY: 'FABRIC_CAPACITY_',
  AKS: 'AKS_',
  FUNCTION_APP: 'FUNCTION_APP_',
  MONITOR_ALERTS: 'MONITOR_ALERTS_',
  DRIFT_DETECTION: 'DRIFT_DETECTION_',
  SUBSCRIPTION: 'SUBSCRIPTION_',
};

const OVERRIDES = {
  'AZURE_CONTEXT.tags': 'RESOURCE_TAGS',
  'RBAC_CONFIG.pimReaderRoleDefinitionId': 'PIM_READER_ROLE_DEFINITION_ID',
  'RBAC_CONFIG.pimRequestType': 'PIM_REQUEST_TYPE',
  'RBAC_CONFIG.pimMaxDuration': 'PIM_MAX_DURATION',
  'RBAC_CONFIG.pimJustification': 'PIM_JUSTIFICATION',
  'RBAC_CONFIG.pimClientId': 'PIM_CLIENT_ID',
  'RBAC_CONFIG.pimRolePolicies': 'PIM_ROLE_POLICIES',
};

const snake = key => key.replace(/([a-z0-9])([A-Z])/g, '$1_$2').toUpperCase();

function toText(value) {
  if (value === null || value === undefined) return null;
  if (typeof value === 'string') return value;
  if (typeof value === 'object') return JSON.stringify(value);
  return String(value);
}

// vars: { NAME: "raw value" } as read from the GitHub Environment (toJSON(vars)).
// Returns a new object with the groups replaced by their flat variables.
function expandVariables(vars) {
  const out = {};
  for (const [name, raw] of Object.entries(vars || {})) {
    if (!Object.prototype.hasOwnProperty.call(PREFIX, name)) { out[name] = raw; continue; }
    let group;
    try { group = JSON.parse(String(raw)); } catch (e) { throw new Error(`GitHub variable '${name}' must be a JSON object (${e.message}).`); }
    if (group === null || typeof group !== 'object' || Array.isArray(group)) throw new Error(`GitHub variable '${name}' must be a JSON object.`);
    for (const [key, value] of Object.entries(group)) {
      const flat = OVERRIDES[`${name}.${key}`] || PREFIX[name] + snake(key);
      const text = toText(value);
      if (text !== null) out[flat] = text;
    }
  }
  return out;
}

module.exports = expandVariables;
