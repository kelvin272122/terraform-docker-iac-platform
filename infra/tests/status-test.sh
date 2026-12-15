#!/usr/bin/env bash
source "$(dirname "${BASH_SOURCE[0]}")/support/sandbox.sh"

read_only() {
  never 'workspace (new|select)|apply|init|docker (build|run|exec|pull)|http (POST|DELETE)|database_admin_password'
}

INVALID_CONFIG=1 run 1 status
shows 'NO_INICIALIZADO'
read_only
ONLY_DEV=1 run 1 status prod
shows 'NO_DESPLEGADO'
read_only
REPLACED=api run 1 status
shows 'INCOMPLETO'
read_only
MISSING=pgdata run 1 status
shows 'INCOMPLETO'
read_only
HEALTH=unhealthy run 1 status
shows 'DEGRADADO'
read_only
EXTRA_MEMBER=' extra' run 1 status
shows 'Red backend: configuración o miembros inesperados'
shows 'DEGRADADO'
read_only
HEALTH_CODE=503 run 1 status
shows '/api/health: HTTP 503'
shows 'DEGRADADO'
read_only
CURL_ERROR=56 run 1 status
shows 'curl 56'
read_only
run 0 status
shows 'Total administrado: 9 · Fuentes de datos: 3'
shows 'OPERATIVO'
shows 'http://127.0.0.1:8080/estado'
read_only
run 0 status prod
shows 'http://127.0.0.1:8081/registros'
read_only
printf 'Pruebas aisladas de status.sh aprobadas.\n'
