# Cada prueba ejecuta los scripts reales sobre un proyecto temporal. Solo las
# fronteras externas (Terraform, Docker y HTTP) se sustituyen en el PATH.
set -euo pipefail
SUPPORT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$SUPPORT/../../.." && pwd)"
SANDBOX="$(mktemp -d)"
export SANDBOX
trap 'rm -rf -- "$SANDBOX"' EXIT
unset DOCKER_HOST DOCKER_CONTEXT TF_WORKSPACE TF_DATA_DIR "${!TF_CLI_ARGS@}"
mkdir -p "$SANDBOX"/{bin,infra/.terraform/providers,app/frontend/{src,public,scripts},app/backend/src,app/database/{migrations,scripts},app/nginx}
cp -R "$ROOT/infra/scripts" "$ROOT/infra/environments" "$SANDBOX/infra/"
cp -R "$ROOT/infra/main.tf" "$ROOT/infra/modules" "$SANDBOX/infra/"
for tool in curl docker terraform; do
  cp "$SUPPORT/$tool.sh" "$SANDBOX/bin/$tool"
  chmod +x "$SANDBOX/bin/$tool"
done
export PATH="$SANDBOX/bin:$PATH"
touch "$SANDBOX/.dockerignore" "$SANDBOX"/app/{frontend,backend}/{package-lock.json,Dockerfile,tsconfig.json} \
  "$SANDBOX"/app/frontend/{angular.json,tsconfig.app.json} "$SANDBOX"/app/nginx/{default,api-proxy}.conf \
  "$SANDBOX/app/database/scripts/grant-app-privileges.sql" "$SANDBOX/app/database/migrations/001.sql"
for component in frontend backend; do
  printf '{\n  "version": "1.2.3"\n}\n' > "$SANDBOX/app/$component/package.json"
done
printf 'dev\n' > "$SANDBOX/workspace"

fail() {
  printf 'Fallo: %s\n' "$*" >&2
  cat "$SANDBOX/output" >&2
  exit 1
}

run() {
  local expected="$1" script="$2" rc=0
  shift 2
  rm -f "$SANDBOX/applied"
  : > "$SANDBOX/events"
  bash "$SANDBOX/infra/scripts/$script.sh" "$@" <<<"${ANSWER:-no}" >"$SANDBOX/output" 2>&1 || rc=$?
  [[ "$rc" == "$expected" ]] || fail "$script $*: recibió $rc, se esperaba $expected"
  if grep -Fq 'TEST_PRIVATE_VALUE' "$SANDBOX/output"; then fail 'Se imprimió un valor privado de la prueba'; fi
}

shows() { grep -Fq -- "$1" "$SANDBOX/output" || fail "Falta en la salida: $1"; }
did() { grep -Fq -- "$1" "$SANDBOX/events" || fail "Falta la operación: $1"; }
never() { if grep -Eq -- "$1" "$SANDBOX/events"; then fail "Operación inesperada: $1"; fi; }
clean() {
  [[ ! -e "$SANDBOX/infra/.terraform/.iac-operation" && ! -e "$SANDBOX/infra/.terraform/.iac-build" ]] ||
    fail "Quedó el directorio temporal"
  [[ -z "$(find "$SANDBOX/infra" -name '*.tfplan' -print -quit)" ]] || fail "Quedó un plan"
}
