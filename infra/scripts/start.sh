#!/usr/bin/env bash
# Construye las imágenes y despliega con Terraform. Uso: start.sh [dev|prod]

source "$(dirname "${BASH_SOURCE[0]}")/deploy.sh"

if [[ "${1:-}" == "--help" || "${1:-}" == "-h" ]]; then
  printf 'Uso: bash infra/scripts/start.sh [dev|prod]\n'
  printf 'Por defecto usa dev. El plan de Terraform requiere confirmación.\n'
  exit 0
fi

[[ $# -le 1 ]] || die "Uso: bash infra/scripts/start.sh [dev|prod]"
ENVIRONMENT="${1-dev}"
VERSION="$(project_version)"

prepare_deployment
bash "$SCRIPTS_DIR/build-images.sh" "$VERSION"
apply_deployment
print_links "$URL"
