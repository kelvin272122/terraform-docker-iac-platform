#!/usr/bin/env bash
# Prueba rápida de un entorno desplegado: info, salud y ciclo
# crear -> listar -> eliminar con un registro temporal identificable.
# Uso: infra/scripts/smoke-test.sh ENTORNO   (ENTORNO: dev | prod)
# Sale con código distinto de cero si alguna comprobación falla.

source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
source "$SCRIPTS_DIR/lib/resources.sh"

ENVIRONMENT="${1:-}"
require_env "$ENVIRONMENT"
require_tools curl
check_terraform
PORT="$(host_port_for "$ENVIRONMENT")"
setup_docker
lock_operation
workspace_exists "$ENVIRONMENT" || die "No existe el workspace $ENVIRONMENT."
export TF_WORKSPACE="$ENVIRONMENT"
require_inventory "$ENVIRONMENT" || die "No se pudo confirmar la propiedad del entorno."
web_publishes "$PORT" || die "El puerto $PORT no pertenece al contenedor web del entorno."
URL="http://127.0.0.1:$PORT"
BODY_FILE="$(mktemp)"
# curl de Git Bash es un ejecutable nativo de Windows: necesita la ruta C:/...
command -v cygpath >/dev/null 2>&1 && BODY_FILE="$(cygpath -m "$BODY_FILE")"
RECORD_ID=""
FAILURES=0

cleanup() {
  # Si la prueba se interrumpe después de crear el registro, se elimina.
  if [[ -n "$RECORD_ID" ]]; then
    curl -q --noproxy '*' --max-time 10 -s -o /dev/null -X DELETE "$URL/api/records/$RECORD_ID" || true
  fi
  rm -f "$BODY_FILE"
  unlock_operation
}
trap cleanup EXIT

# request MÉTODO RUTA [JSON] -> imprime el código HTTP y deja el cuerpo en BODY_FILE
request() {
  local method="$1" path="$2" data="${3:-}" result
  local args=(-q --noproxy '*' -s -o "$BODY_FILE" -w '%{http_code}' --max-time 10 -X "$method")
  [[ -n "$data" ]] && args+=(-H 'Content-Type: application/json' --data "$data")
  if result="$(curl "${args[@]}" "$URL$path")"; then printf '%s' "$result"; else printf '000'; fi
}

check() {
  local name="$1" expected="$2" pattern="${3:-}"
  if [[ "$code" == "$expected" ]] && { [[ -z "$pattern" ]] || grep -Fq "$pattern" "$BODY_FILE"; }; then
    ok "$name"
  else
    warn "FALLÓ: $name (HTTP ${code:-000})"
    FAILURES=$((FAILURES + 1))
  fi
}

info "Smoke test de $ENVIRONMENT en $URL"

code="$(request GET /)"
check "GET / responde 200 con la interfaz" 200 "<app-root"

code="$(request GET /api/info)"
check "GET /api/info responde 200 con environment=$ENVIRONMENT" 200 "\"environment\":\"$ENVIRONMENT\""
(( FAILURES == 0 )) || die "No se pudo verificar el entorno; se cancelan las escrituras."

code="$(request GET /api/health)"
check "GET /api/health responde 200 con database=up" 200 '"database":"up"'
(( FAILURES == 0 )) || die "El entorno no está disponible; se cancelan las escrituras."

TITLE="smoke-test-$(date +%Y%m%d%H%M%S)-$RANDOM"
code="$(request POST /api/records "{\"title\":\"$TITLE\",\"description\":\"Registro temporal del smoke test\"}")"
[[ "$code" == 201 ]] || die "FALLÓ: POST /api/records (HTTP ${code:-000})"
RECORD_ID="$(sed -n 's/.*"id":"\([0-9a-f-]\{36\}\)".*/\1/p' "$BODY_FILE")"
[[ -n "$RECORD_ID" ]] || die "Falta el identificador del registro temporal."
ok "POST /api/records crea el registro (201)"

code="$(request GET /api/records)"
check "GET /api/records lista el registro creado" 200 "$TITLE"

code="$(request DELETE "/api/records/$RECORD_ID")"
check "DELETE /api/records/:id responde 204" 204
[[ "$code" != 204 ]] || RECORD_ID=""

code="$(request GET /api/records)"
if grep -Fq "$TITLE" "$BODY_FILE"; then die "El registro temporal sigue en el listado."; fi
check "El registro ya no aparece en el listado" 200

if (( FAILURES > 0 )); then
  die "Smoke test de $ENVIRONMENT: $FAILURES comprobación(es) fallida(s)."
fi
info "Smoke test de $ENVIRONMENT aprobado"
