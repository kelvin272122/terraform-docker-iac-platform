#!/usr/bin/env bash
# Pruebas aisladas de inicialización, sin ejecutar Terraform real.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
mkdir -p "$TMP/infra/scripts" "$TMP/infra/.terraform/providers" "$TMP/bin"
cp "$ROOT/infra/scripts/lib.sh" "$TMP/infra/scripts/"
export TEST_LOG="$TMP/log"
export PATH="$TMP/bin:$PATH"
cat > "$TMP/bin/terraform" <<'EOF'
#!/usr/bin/env bash
case "$2" in
  validate) [[ -s "$TEST_LOG" ]] || exit "${VALIDATE_RESULT:-0}" ;;
  workspace) [[ -s "$TEST_LOG" ]] || exit "${BACKEND_RESULT:-0}" ;;
  init) printf 'init\n' >> "$TEST_LOG"; exit "${INIT_RESULT:-0}" ;;
  *) exit 1 ;;
esac
EOF
chmod +x "$TMP/bin/terraform"
run() { bash -c 'source "$1"; tf_init' _ "$TMP/infra/scripts/lib.sh" >/dev/null 2>&1; }

: > "$TEST_LOG"
run
[[ ! -s "$TEST_LOG" ]]
BACKEND_RESULT=1 run
[[ "$(cat "$TEST_LOG")" == "init" ]]
: > "$TEST_LOG"
VALIDATE_RESULT=1 run
[[ "$(cat "$TEST_LOG")" == "init" ]]
: > "$TEST_LOG"
if BACKEND_RESULT=1 INIT_RESULT=1 run; then exit 1; fi
[[ "$(cat "$TEST_LOG")" == "init" ]]
printf 'Pruebas aisladas de inicialización aprobadas.\n'
