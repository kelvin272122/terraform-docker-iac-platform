#!/usr/bin/env bash
source "$(dirname "${BASH_SOURCE[0]}")/support/sandbox.sh"

# El anfitrión no responde pero NGINX sí llega a la API dentro de Docker.
# Avanza el reloj de Bash sin esperar los 120 segundos reales.
rc=0
CURL_ERROR=28 bash -c '
  source "$SANDBOX/infra/scripts/deploy.sh"
  ENVIRONMENT=dev
  export TF_WORKSPACE=dev
  URL=http://127.0.0.1:8080
  sleep() { SECONDS=$((SECONDS + 120)); }
  wait_for_stage NGINX
' > "$SANDBOX/output" 2>&1 || rc=$?
[[ "$rc" == 1 ]] || fail 'No se detectó el fallo de salud'
shows 'Último resultado: tiempo de espera agotado (curl 28)'
shows 'Comunicación interna'
shows 'Acceso desde el anfitrión'
never 'docker run|apply'

HTTP_ENV=prod run 1 smoke-test dev
shows 'se cancelan las escrituras'
never 'POST|DELETE'
run 0 smoke-test dev
did 'http POST http://127.0.0.1:8080/api/records'
did 'http DELETE http://127.0.0.1:8080/api/records/'
shows 'Smoke test de dev aprobado'
printf 'Pruebas aisladas de diagnóstico y HTTP aprobadas.\n'
