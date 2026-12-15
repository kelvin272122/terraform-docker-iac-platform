#!/usr/bin/env bash
source "$(dirname "${BASH_SOURCE[0]}")/support/sandbox.sh"

run 1 plan default
run 1 plan dev --port
for port in 80 65536 1.2 8080x ''; do
  run 1 plan --port "$port"
  shows '1024 y 65535'
  never 'tf |docker '
done
ONLY_DEV=1 run 1 plan prod
shows 'No existe el workspace prod'
never 'workspace (new|select)|apply|init'
run 1 plan
shows 'Falta iac-panel-web:1.2.3'
never 'docker build|docker pull|apply'
run 0 build-images 1.2.3
run 0 plan
did 'tf dev plan'
shows 'No changes.'
shows 'SIN CAMBIOS'
never 'workspace (new|select)|apply|init|-out='
PLAN_RESULT=2 run 2 plan prod --port 8090
did 'tf prod plan'
did '-var-file=environments/prod.tfvars'
did '-var host_port=8090'
shows '8081 → 8090'
shows 'module.app.docker_container.web'
shows 'Crear: 1 · Modificar: 0 · Destruir: 1'
never 'workspace (new|select)|apply|init|-out='
cmp "$ROOT/infra/environments/prod.tfvars" "$SANDBOX/infra/environments/prod.tfvars"
run 0 plan --panel
jq -e '.schema == "iac-plan/1" and .environment == "dev" and .changed == false and .resources == []
  and .drift == [{"address":"module.app.docker_container.api","action":"update"}]' "$SANDBOX/output" >/dev/null
PLAN_UNSUPPORTED=1 run 1 plan --panel
shows 'no tiene un resumen compatible'
run 1 plan --panel --panel
never 'tf |docker '
PLAN_RESULT=2 run 2 plan prod --port 8090 --panel
jq -e '.port == 8081 and .proposedPort == 8090 and .changed and
  .totals == {"create":1,"update":0,"delete":1} and
  .resources == [{"address":"module.app.docker_container.web","action":"replace"}]' "$SANDBOX/output" >/dev/null
never 'apply|-out='
PLAN_RESULT=1 run 1 plan --panel
shows 'Falló el plan'
PLAN_RESULT=1 run 1 plan
shows 'Error de plan simulado'
never 'apply'
clean
mkdir "$SANDBOX/infra/.terraform/.iac-operation"
run 1 plan
shows 'Operación ocupada'
never 'plan|apply'
[[ -d "$SANDBOX/infra/.terraform/.iac-operation" ]] || fail 'Se quitó un bloqueo ajeno'
printf 'Pruebas aisladas de plan.sh aprobadas.\n'
