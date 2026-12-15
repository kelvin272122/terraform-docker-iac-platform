#!/usr/bin/env bash
# Construye las imágenes y despliega con Terraform. Uso: start.sh [dev|prod]

source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

if [[ "${1:-}" == "--help" || "${1:-}" == "-h" ]]; then
  printf 'Uso: bash infra/scripts/start.sh [dev|prod]\n'
  printf 'Por defecto usa dev. El plan de Terraform requiere confirmación.\n'
  exit 0
fi

[[ $# -le 1 ]] || die "Uso: bash infra/scripts/start.sh [dev|prod]"
ENVIRONMENT="${1:-dev}"
require_env "$ENVIRONMENT"
require_tools docker terraform curl
setup_docker

VERSION="$(sed -n 's/^[[:space:]]*"version":[[:space:]]*"\([^"]*\)".*/\1/p' "$REPO_ROOT/app/frontend/package.json" | head -1)"
BACKEND_VERSION="$(sed -n 's/^[[:space:]]*"version":[[:space:]]*"\([^"]*\)".*/\1/p' "$REPO_ROOT/app/backend/package.json" | head -1)"
require_version "$VERSION"
[[ "$VERSION" == "$BACKEND_VERSION" ]] || die "Las versiones de frontend y backend no coinciden."

info "Preparando $ENVIRONMENT con la versión $VERSION"
bash "$SCRIPTS_DIR/build-images.sh" "$VERSION"
bash "$SCRIPTS_DIR/deploy.sh" "$ENVIRONMENT" "$VERSION"
