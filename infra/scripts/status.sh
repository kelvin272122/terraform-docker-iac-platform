#!/usr/bin/env bash
# Consulta el workspace solicitado sin inicializarlo, seleccionarlo ni aplicar.
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
source "$SCRIPTS_DIR/lib/resources.sh"
source "$SCRIPTS_DIR/lib/health.sh"

usage='Uso: bash infra/scripts/status.sh [dev|prod]'
if [[ "${1:-}" == --help || "${1:-}" == -h ]]; then
  printf '%s\n' "$usage" 'Consulta Terraform, Docker y HTTP. Devuelve 0 solo si el entorno está operativo.'
  exit 0
fi
[[ $# -le 1 ]] || die "$usage"
ENVIRONMENT="${1-dev}"
require_env "$ENVIRONMENT"

finish() {
  printf '\nESTADO GENERAL: %s\n' "$1"
  [[ "$1" == OPERATIVO ]] || exit 1
  exit 0
}

count_resources() {
  local address containers=0 networks=0 volumes=0 credentials=0 other=0 data=0
  while IFS= read -r address; do
    case ".$address" in
      .) continue ;;
      *.data.*) (( ++data )) ;;
      *.docker_container.*) (( ++containers )) ;;
      *.docker_network.*) (( ++networks )) ;;
      *.docker_volume.*) (( ++volumes )) ;;
      *.random_password.*) (( ++credentials )) ;;
      *) (( ++other )) ;;
    esac
  done <<<"$1"
  printf 'Contenedores: %d · Redes: %d · Volúmenes: %d · Credenciales: %d · Auxiliares: %d\n' \
    "$containers" "$networks" "$volumes" "$credentials" "$other"
  printf 'Total administrado: %d · Fuentes de datos: %d\n' \
    "$((containers + networks + volumes + credentials + other))" "$data"
}

check_container() {
  local key="$1" id="${RESOURCE_IDS[$1]}" health ports
  if [[ -z "$id" ]]; then warn "$key: ausente"; incomplete=1; return; fi
  health="$(docker container inspect --format '{{if and .State.Running .State.Health}}{{.State.Health.Status}}{{else}}{{.State.Status}}{{end}}' "$id" 2>/dev/null)" || health="desconocido"
  printf '  %-12s %s\n' "$key" "$health"
  if [[ "$health" != healthy ]]; then degraded=1; fi
  if [[ "$key" != web ]] && { ! ports="$(docker port "$id")" || [[ -n "$ports" ]]; }; then
    warn "No se pudo confirmar que $key esté sin puertos publicados"
    degraded=1
  fi
}

check_network() {
  local key="$1" internal="$2" id="${RESOURCE_IDS[$1]}"
  if [[ -z "$id" ]]; then warn "Red $key ausente"; incomplete=1; return; fi
  if network_matches "$key"; then
    ok "Red $key: bridge internal=$internal, miembros verificados"
  else
    warn "Red $key: configuración o miembros inesperados"
    degraded=1
  fi
}

check_http() {
  local path
  if ! web_publishes "${URL##*:}"; then
    warn "El contenedor web no publica la URL registrada por Terraform"
    degraded=1
    return
  fi
  for path in / /api/info /api/health /api/records; do
    if probe_http "$URL" "$path" 5; then
      ok "$path: $PROBE_RESULT"
      if [[ "$path" == /api/health ]]; then ok "API y base de datos disponibles"; fi
    else
      warn "$path: $PROBE_RESULT"
      degraded=1
    fi
  done
  print_links "$URL"
}

check_terraform
PORT="$(host_port_for "$ENVIRONMENT")"
info "Workspace: $ENVIRONMENT · Terraform $TF_VERSION · Backend local"
[[ ! -d "$INFRA_DIR/.terraform/.iac-operation" ]] || die "Hay una operación en curso. Reintenta cuando termine."
tf_ready || finish NO_INICIALIZADO
require_tools curl
setup_docker
printf 'Docker Engine: %s\n' "$(docker version --format '{{.Server.Version}}')"
if ! workspace_exists "$ENVIRONMENT"; then
  read_inventory "$ENVIRONMENT" || finish INCOMPLETO
  finish NO_DESPLEGADO
fi
export TF_WORKSPACE="$ENVIRONMENT"
addresses="$("${TF[@]}" state list)" || finish INCOMPLETO
count_resources "$addresses"
read_inventory "$ENVIRONMENT" || finish INCOMPLETO
[[ -n "$addresses" ]] || finish NO_DESPLEGADO
incomplete=0
degraded=0
for address in terraform_data.workspace_guard module.database.random_password.{admin,app}; do
  if ! grep -Fxq "$address" <<<"$addresses"; then warn "Falta $address en el estado"; incomplete=1; fi
done
for key in web api postgres; do check_container "$key"; done
check_network frontend false
check_network backend true
if volume_mounted; then
  ok "PostgreSQL: volumen persistente ${RESOURCE_IDS[pgdata]} montado"
else
  warn "No se pudo verificar el montaje del volumen de PostgreSQL"
  incomplete=1
fi
VERSION="$("${TF[@]}" output -raw application_version 2>/dev/null)" || finish INCOMPLETO
URL="$("${TF[@]}" output -raw url 2>/dev/null)" || finish INCOMPLETO
[[ "$URL" =~ ^http://127\.0\.0\.1:[0-9]+$ ]] || finish INCOMPLETO
if [[ "$URL" != "http://127.0.0.1:$PORT" ]]; then
  warn "El puerto desplegado difiere de $ENVIRONMENT.tfvars ($PORT)."
  degraded=1
fi
printf 'Versión: %s\n' "$VERSION"
check_http
if (( incomplete )); then finish INCOMPLETO; fi
if (( degraded )); then finish DEGRADADO; fi
finish OPERATIVO
