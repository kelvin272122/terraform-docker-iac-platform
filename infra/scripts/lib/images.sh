# Funciones compartidas por la construcción y el despliegue. Las rutas son
# relativas al contexto Docker, para que la huella no dependa del clon.
image_fingerprint() (
  cd "$REPO_ROOT" || exit 1
  export LC_ALL=C
  local inputs=(.dockerignore)
  case "$1" in
    web)
      inputs+=(app/frontend/{Dockerfile,package.json,package-lock.json,angular.json,tsconfig.json,tsconfig.app.json,src,public,scripts}
               app/nginx/{default.conf,api-proxy.conf} infra/main.tf
               infra/modules/{network,app,database}/main.tf infra/environments/{dev,prod}.tfvars) ;;
    api|api-migrate)
      inputs+=(app/backend/{Dockerfile,package.json,package-lock.json})
      if [[ "$1" == api ]]; then
        inputs+=(app/backend/{tsconfig.json,src})
      else
        inputs+=(app/database/migrations)
      fi ;;
    *) exit 1 ;;
  esac
  find "${inputs[@]}" -type f ! -path 'app/frontend/src/app/core/frontend-version.generated.ts' \
    ! -path 'app/frontend/src/app/core/catalog.generated.ts' -print0 |
    sort -z | xargs -0 sha256sum | sha256sum | cut -d' ' -f1
)

# Excepción limitada a los artefactos documentados en IMP-010: tanto el ID
# completo como las entradas del build deben coincidir con la entrega original.
legacy_image() {
  case "$1:$2:$3:$4" in
    web:0.1.0:sha256:45994eab833cd14f26f910a78bb35e72a204127e0537d780f02c1e64467e851c:3a49348641c7e395694886fb338ce46f79ce27e18a461c22bf2e6f5db7077302) ;;
    api:0.1.0:sha256:33d2f1d57344599d2303393b440598257085b667e3b8bdc78e6b0550a12ae7a3:4c52ca4e391b392eccbff3728ee65526478f582413e8ac5cc8c8c170ffbb5534) ;;
    api-migrate:0.1.0:sha256:2dcea5fc7c988d9f9f7a816016b6ec70469f8ea8d5347e382dfe3d8f25d1f589:95eaddf8edef45fedfe36f23bc85fbf7a82a1b4b433a55e5386e0e8ede342744) ;;
    *) return 1 ;;
  esac
}

verified_image_id() {
  local component="$1" version="$2" hash="$3" tag="iac-panel-$1:$2" metadata id labels
  metadata="$(docker image inspect "$tag" --format \
    '{{.Id}}|{{with index .Config "Labels"}}{{index . "com.iac-panel.project"}}|{{index . "com.iac-panel.component"}}|{{index . "org.opencontainers.image.version"}}|{{index . "com.iac-panel.source-sha256"}}{{end}}')" \
      || die "No se pudo verificar $tag."
  id="${metadata%%|*}"
  labels="${metadata#*|}"
  [[ -n "$id" && "$labels" == "iac-panel|$component|$version|$hash" ]] ||
    legacy_image "$component" "$version" "$id" "$hash" ||
    die "$tag tiene otra procedencia o código desactualizado. Usa una versión nueva en ambos package.json; la etiqueta no se sobrescribirá."
  printf '%s\n' "$id"
}

verify_images() {
  local component hash id
  require_tools find sort xargs sha256sum cut
  image_exists "$POSTGRES_IMAGE" || die "Falta la imagen fijada de PostgreSQL. Ejecuta start.sh con conexión."
  for component in web api api-migrate; do
    hash="$(image_fingerprint "$component")" || die "Faltan entradas de compilación para $component."
    id="$(verified_image_id "$component" "$1" "$hash")" || return 1
    if [[ "$component" == api-migrate ]]; then MIGRATION_IMAGE_ID="$id"; fi
  done
}
