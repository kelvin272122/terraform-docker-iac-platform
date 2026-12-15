#!/usr/bin/env bash
# Arranque de extremo a extremo con Terraform, Docker y HTTP aislados.
source "$(dirname "${BASH_SOURCE[0]}")/support/sandbox.sh"

run 0 start --help
never 'tf |docker '
run 1 start default
run 1 start dev extra
TEST_TF_VERSION=1.8.5 run 1 start
shows 'Terraform >= 1.9'
never 'docker |plan'
DOCKER_HOST=tcp://remote:2375 run 1 start
shows 'contexto Docker local'
never 'docker |plan'
DOCKER_ERROR=1 run 1 start
shows 'Docker no responde'
ACTIVE_ENV=prod run 1 start dev
shows 'Workspace activo'
never 'build|plan'
MISSING=web OCCUPIED='0.0.0.0:8080->80/tcp' run 1 start
shows '8080 está ocupado'
never 'build|plan'
BUILD_ERROR=1 run 1 start
shows 'Falló la construcción'
never 'plan|apply'
clean

run 1 start
shows 'Operación cancelada'
did 'tf dev plan'
did 'plan-mode 600'
never 'apply|docker exec|docker run'
clean

ANSWER=si run 0 start
never 'init|docker build|docker pull|TEST_PRIVATE_VALUE'
did 'tf dev apply'
did 'docker run --rm --pull=never --network backend'
did 'http GET http://127.0.0.1:8080/api/health'
shows 'http://127.0.0.1:8080/estado'
shows 'http://127.0.0.1:8080/registros'
clean

ANSWER=si run 0 start prod
did 'tf prod plan'
shows 'http://127.0.0.1:8081/estado'
shows 'http://127.0.0.1:8081/registros'
ANSWER=si MIGRATION_ERROR=1 run 1 start dev
shows 'La migración falló'
never 'http GET'
ANSWER=si EXTRA_MEMBER=' extra' run 1 start
shows 'Migración cancelada'
never 'docker run'

# Si falla apply y el contenedor encontrado ya no pertenece al entorno,
# no ejecutar ni la reparación del rol ni consultas en ese contenedor.
ANSWER=si APPLY_ERROR=1 FOREIGN_AFTER_APPLY=1 run 1 start
did 'tf dev apply'
shows 'Conflicto: iac-panel-dev-postgres'
never 'docker exec|docker run'
clean

printf '{\n  "version": "2.0.0"\n}\n' > "$SANDBOX/app/backend/package.json"
run 1 start
shows 'no coinciden'
never 'docker |tf '
printf 'Pruebas aisladas de start.sh aprobadas.\n'
