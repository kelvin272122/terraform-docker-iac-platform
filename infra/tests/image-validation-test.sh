#!/usr/bin/env bash
source "$(dirname "${BASH_SOURCE[0]}")/support/sandbox.sh"

run 0 build-images 1.2.3
did 'docker build'
did 'org.opencontainers.image.revision='
did 'com.iac-panel.source-sha256='
run 0 build-images 1.2.3
never 'docker build|docker pull'

mkdir -p "$SANDBOX/app/frontend/src/app/core"
printf 'generado\n' > "$SANDBOX/app/frontend/src/app/core/catalog.generated.ts"
run 0 build-images 1.2.3
never 'docker build|docker pull'
printf 'modificado\n' >> "$SANDBOX/infra/modules/network/main.tf"
run 1 build-images 1.2.3
shows 'iac-panel-web:1.2.3 tiene otra procedencia'
never 'docker build|docker pull'
cp "$ROOT/infra/modules/network/main.tf" "$SANDBOX/infra/modules/network/main.tf"

printf 'modificada\n' > "$SANDBOX/app/database/migrations/001.sql"
run 1 build-images 1.2.3
shows 'iac-panel-api-migrate:1.2.3 tiene otra procedencia'
never 'docker build|docker pull'
printf 'modificado\n' > "$SANDBOX/app/backend/src/main.ts"
run 1 deploy dev 1.2.3
shows 'iac-panel-api:1.2.3 tiene otra procedencia'
never 'plan|apply|docker run'
printf 'modificado\n' > "$SANDBOX/app/nginx/default.conf"
run 1 build-images 1.2.3
shows 'iac-panel-web:1.2.3 tiene otra procedencia'
never 'docker build|docker pull'
clean
printf 'Pruebas aisladas de verificación de imágenes aprobadas.\n'
