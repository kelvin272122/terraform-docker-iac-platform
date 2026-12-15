#!/usr/bin/env bash
# Construye las imágenes de la aplicación con una etiqueta de versión.
# Uso: infra/scripts/build-images.sh VERSION
# Es una etapa previa y separada de Terraform: Terraform no construye imágenes.

source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
source "$SCRIPTS_DIR/lib/images.sh"

[[ $# == 1 ]] || die "Uso: bash infra/scripts/build-images.sh VERSION"
VERSION="${1:-}"
require_version "$VERSION"
require_tools find sort xargs sha256sum cut
EXPECTED_VERSION="$(project_version)"
[[ "$VERSION" == "$EXPECTED_VERSION" ]] || die "Los package.json declaran $EXPECTED_VERSION, no $VERSION."
setup_docker
unset BUILDX_BUILDER
lock_operation build

REVISION="$(git -C "$REPO_ROOT" rev-parse --verify HEAD 2>/dev/null || true)"

if ! image_exists "$POSTGRES_IMAGE"; then
  info "Descargando la imagen fijada de PostgreSQL"
  docker pull "$POSTGRES_IMAGE" || die "Falta PostgreSQL ($POSTGRES_IMAGE); revisa la conexión al registro."
fi

build() {
  local component="$1" dockerfile="$2" target="$3" tag="iac-panel-$1:$VERSION" hash
  hash="$(image_fingerprint "$component")" || die "No se pudo calcular la huella de $component."
  if image_exists "$tag"; then
    verified_image_id "$component" "$VERSION" "$hash" >/dev/null
    ok "$tag verificada y disponible localmente"
    return
  fi
  info "Falta $tag; construyendo el target $target (puede requerir internet)"
  docker build --platform linux/amd64 \
    -f "$REPO_ROOT/$dockerfile" --target "$target" \
    --label "org.opencontainers.image.version=$VERSION" \
    --label "org.opencontainers.image.revision=${REVISION:-unknown}" \
    --label "com.iac-panel.project=iac-panel" \
    --label "com.iac-panel.component=$component" \
    --label "com.iac-panel.source-sha256=$hash" \
    -t "$tag" "$REPO_ROOT" || die "Falló la construcción de $tag. Revisa las imágenes base y dependencias del build."
  verified_image_id "$component" "$VERSION" "$hash" >/dev/null
  ok "$tag"
}

build web         app/frontend/Dockerfile runtime
build api         app/backend/Dockerfile  runtime
build api-migrate app/backend/Dockerfile  migration

info "Imágenes disponibles:"
docker image ls --format '  {{.Repository}}:{{.Tag}}  {{.ID}}  {{.Size}}' \
  --filter "reference=iac-panel-*:$VERSION"
