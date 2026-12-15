# Lista cerrada: no pasan mensajes de proveedores, atributos, variables ni outputs.
def public_address:
  test("^(terraform_data\\.workspace_guard|module\\.(app\\.docker_container\\.(api|web)|network\\.docker_network\\.(frontend|backend)|database\\.(docker_volume\\.data|docker_container\\.postgres|random_password\\.(admin|app))))\\z");

def actions($type):
  [ .[] | select(.type == $type) | .change
    | select(.resource.resource_mode != "data" and .action != "read")
    | if (.resource.addr | public_address) and (.action | IN("create","update","delete","replace"))
      then {address: .resource.addr, action: .action}
      else error("Recurso o acción no compatible") end ];

(map(select(.type == "change_summary" and .changes.operation == "plan")) | last.changes) as $summary |
actions("planned_change") as $resources |
def count_action($action): [$resources[] | select(.action == $action)] | length;
if ($summary.add != count_action("create") + count_action("replace")) or
   ($summary.change != count_action("update")) or
   ($summary.remove != count_action("delete") + count_action("replace")) or
   (($summary.import // 0) != 0) or ($rc == 0 and ($resources | length) != 0)
then error("Totales no compatibles")
else {
  schema: "iac-plan/1", environment: $environment, version: $version,
  generatedAt: (now | todateiso8601), port: $port, proposedPort: $proposed,
  changed: ($rc == 2), resources: $resources, drift: actions("resource_drift"),
  totals: {create: $summary.add, update: $summary.change, delete: $summary.remove}
} end
