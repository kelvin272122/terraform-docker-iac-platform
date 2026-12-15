#!/usr/bin/env bash
# No se usan recursos reales.
source "$(dirname "${BASH_SOURCE[0]}")/support/sandbox.sh"

run 0 down --help
shows 'TODOS sus datos'
never 'tf |docker '
run 1 down default
run 1 down prod extra
never 'tf |docker '
run 1 down
shows 'TODOS LOS DATOS'
shows 'Operación cancelada'
did 'tf dev plan -destroy'
did 'plan-mode 600'
never 'apply'
clean
ANSWER=dev run 1 down prod
never 'apply'
REPLACED=postgres ANSWER=dev run 1 down
shows 'Conflicto: iac-panel-dev-postgres'
never 'plan|apply'
PLAN_RESULT=1 ANSWER=dev run 1 down
shows 'Error de plan simulado'
never 'apply'
clean
ANSWER=dev run 0 down
did 'tf dev apply'
ANSWER=prod run 0 down prod
did 'tf prod plan -destroy'
did 'tf prod apply'
never 'tf dev apply'
clean
printf 'Pruebas aisladas de down.sh aprobadas.\n'
