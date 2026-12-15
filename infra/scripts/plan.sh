#!/usr/bin/env bash
# Muestra el plan de Terraform sin guardarlo ni aplicarlo.
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

usage='Uso: bash infra/scripts/plan.sh [dev|prod] [--port PUERTO] [--panel]'
if [[ "${1:-}" == --help || "${1:-}" == -h ]]; then
  printf '%s\n' "$usage" 'Solo consulta. Salida: 0 sin cambios, 1 error, 2 cambios propuestos.' \
    '--panel: solo JSON público para pegar en el panel (requiere jq).'
  exit 0
fi

ENVIRONMENT=dev
if (( $# )) && [[ "$1" != --* ]]; then
  ENVIRONMENT="$1"
  shift
fi
require_env "$ENVIRONMENT"
PORT_OVERRIDE=""
PANEL=false
while (( $# )); do
  case "$1" in
    --port)
      [[ $# -ge 2 && -z "$PORT_OVERRIDE" ]] || die "$usage"
      require_port "$2"
      PORT_OVERRIDE="$2"
      shift 2 ;;
    --panel)
      [[ "$PANEL" == false ]] || die "$usage"
      require_tools jq
      PANEL=true
      shift ;;
    *) die "$usage" ;;
  esac
done

check_terraform
PORT="$(host_port_for "$ENVIRONMENT")"
VERSION="$(project_version)"
[[ -d "$INFRA_DIR/.terraform" ]] || die "Desde la raíz ejecuta: terraform -chdir=infra init"
lock_operation
tf_ready || die "Terraform no está listo. Desde la raíz ejecuta: terraform -chdir=infra init"
workspace_exists "$ENVIRONMENT" || die "No existe el workspace $ENVIRONMENT. plan.sh no crea entornos."
export TF_WORKSPACE="$ENVIRONMENT"
setup_docker
for image in "iac-panel-web:$VERSION" "iac-panel-api:$VERSION" "$POSTGRES_IMAGE"; do
  image_exists "$image" || die "Falta $image. Ejecuta: bash infra/scripts/build-images.sh $VERSION"
done

plan_inputs "$ENVIRONMENT" "$VERSION"
if [[ -n "$PORT_OVERRIDE" ]]; then
  VARS+=(-var "host_port=$PORT_OVERRIDE")
fi

if [[ "$PANEL" == true ]]; then
  # El flujo JSON de eventos de la CLI no es un volcado de `terraform show`.
  # Solo se proyectan campos públicos. Nunca reenviar eventos ni diagnósticos.
  rc=0
  events="$("${TF[@]}" plan -json -input=false -detailed-exitcode "${VARS[@]}" 2>/dev/null)" || rc=$?
  [[ "$rc" == 0 || "$rc" == 2 ]] || die "Falló el plan. Revísalo en la terminal sin --panel."
  printf '%s\n' "$events" | jq -ces --arg environment "$ENVIRONMENT" --arg version "$VERSION" \
    --argjson port "$PORT" --argjson proposed "${PORT_OVERRIDE:-null}" --argjson rc "$rc" \
    -f "$SCRIPTS_DIR/lib/panel.jq" 2>/dev/null || die "El plan no tiene un resumen compatible con el panel."
  exit "$rc"
fi

info "Plan de $ENVIRONMENT · versión $VERSION · puerto configurado $PORT"
if [[ -n "$PORT_OVERRIDE" ]]; then info "Simulación de puerto: $PORT → $PORT_OVERRIDE"; fi

# Usar la salida humana (con valores sensibles ocultos) y el código de
# Terraform. No se genera un plan binario ni se exporta el estado a JSON.
rc=0
result="$("${TF[@]}" plan -no-color -input=false -detailed-exitcode "${VARS[@]}")" || rc=$?
printf '%s\n' "$result"
case "$rc" in
  0) ok "SIN CAMBIOS · Crear: 0 · Modificar: 0 · Destruir: 0" ;;
  2)
    affected="$(sed -nE 's/^  # ([^ ]+) (will be|must be|has been) .*/  \1/p' <<<"$result")"
    if [[ -n "$affected" ]]; then printf '\nRecursos afectados:\n%s\n' "$affected"; fi
    summary='Plan: ([0-9]+) to add, ([0-9]+) to change, ([0-9]+) to destroy'
    if [[ "$result" =~ $summary ]]; then
      info "Crear: ${BASH_REMATCH[1]} · Modificar: ${BASH_REMATCH[2]} · Destruir: ${BASH_REMATCH[3]}"
    fi
    info "CAMBIOS DETECTADOS · No se aplicó el plan." ;;
  *) die "Falló la planificación de $ENVIRONMENT." ;;
esac
exit "$rc"
