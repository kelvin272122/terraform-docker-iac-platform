#!/usr/bin/env bash
# Pruebas aisladas del comando de entrada; no construyen ni despliegan.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
mkdir -p "$TMP/infra/scripts" "$TMP/app/frontend" "$TMP/app/backend" "$TMP/bin"
cp "$ROOT/infra/scripts/start.sh" "$ROOT/infra/scripts/lib.sh" "$TMP/infra/scripts/"
printf '{\n  "version": "1.2.3"\n}\n' > "$TMP/app/frontend/package.json"
cp "$TMP/app/frontend/package.json" "$TMP/app/backend/package.json"
export TEST_LOG="$TMP/log"
export PATH="$TMP/bin:$PATH"
for tool in docker terraform curl; do
  printf '#!/usr/bin/env bash\nexit 0\n' > "$TMP/bin/$tool"
  chmod +x "$TMP/bin/$tool"
done
cat > "$TMP/bin/docker" <<'EOF'
#!/usr/bin/env bash
[[ "${1:-}" != "context" ]] || printf 'unix:///test/docker.sock\n'
EOF
cat > "$TMP/infra/scripts/build-images.sh" <<'EOF'
#!/usr/bin/env bash
printf 'build %s\n' "$*" >> "$TEST_LOG"
exit "${BUILD_RESULT:-0}"
EOF
cat > "$TMP/infra/scripts/deploy.sh" <<'EOF'
#!/usr/bin/env bash
printf 'deploy %s\n' "$*" >> "$TEST_LOG"
exit "${DEPLOY_RESULT:-0}"
EOF

run() { bash "$TMP/infra/scripts/start.sh" "$@" >/dev/null 2>&1; }
expect_log() { [[ "$(cat "$TEST_LOG")" == "$1" ]] || { printf 'Secuencia inesperada\n' >&2; exit 1; }; }

: > "$TEST_LOG"
run
expect_log $'build 1.2.3\ndeploy dev 1.2.3'
: > "$TEST_LOG"
run prod
expect_log $'build 1.2.3\ndeploy prod 1.2.3'
: > "$TEST_LOG"
if run default || run dev extra; then exit 1; fi
expect_log ""
if BUILD_RESULT=1 run; then exit 1; fi
expect_log 'build 1.2.3'
: > "$TEST_LOG"
if DEPLOY_RESULT=1 run; then exit 1; fi
expect_log $'build 1.2.3\ndeploy dev 1.2.3'
: > "$TEST_LOG"
run --help
expect_log ""
printf '{\n  "version": "2.0.0"\n}\n' > "$TMP/app/backend/package.json"
if run; then exit 1; fi
expect_log ""
printf 'Pruebas aisladas de start.sh aprobadas.\n'
