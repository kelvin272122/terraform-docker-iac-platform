#!/usr/bin/env bash
# Funciones comunes de los scripts de infraestructura. Se carga con `source`.

set +x
set -euo pipefail
umask 077

# Los scripts eligen el workspace y el directorio de datos, no la sesión
# anterior de la terminal. Evita también las consultas de actualización.
unset TF_WORKSPACE TF_LOG TF_LOG_PATH TF_LOG_CORE TF_LOG_PROVIDER
export CHECKPOINT_DISABLE=1

# Ruta absoluta que entienden también los ejecutables nativos: en Git Bash
# (Windows) `pwd -W` devuelve C:/...; en Linux y macOS se usa `pwd`.
abs_dir() { (cd "$1" && { pwd -W 2>/dev/null || pwd; }); }

SCRIPTS_DIR="$(abs_dir "$(dirname "${BASH_SOURCE[0]}")")"
INFRA_DIR="$(abs_dir "$SCRIPTS_DIR/..")"
REPO_ROOT="$(abs_dir "$INFRA_DIR/..")"

readonly POSTGRES_IMAGE="postgres:17.11-bookworm@sha256:665dc7b37ac52a17e298511414c21d23ffa4e6a6ef6225b3e5d59c7afb35e994"
readonly STAGE_TIMEOUT=120
TF=(terraform -chdir="$INFRA_DIR")

# En Git Bash (Windows) evita que las rutas de los argumentos de docker
# se conviertan a rutas de Windows.
export MSYS_NO_PATHCONV=1

info() { printf '\033[1;34m==>\033[0m %s\n' "$*"; }
ok()   { printf '\033[1;32m OK\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33m !!\033[0m %s\n' "$*" >&2; }
die()  { printf '\033[1;31mERROR\033[0m %s\n' "$*" >&2; exit 1; }

require_env() {
  local env="${1:-}"
  [[ "$env" == "dev" || "$env" == "prod" ]] || die "Entorno inválido: \"$env\". Usa dev o prod."
}

require_version() {
  local version="${1:-}"
  [[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+([-.][0-9A-Za-z.-]+)?$ ]] \
    || die "Versión inválida: \"$version\". Usa formato semántico, por ejemplo 0.1.0."
}

project_version() {
  local pkg value version=""
  for pkg in frontend backend; do
    value="$(sed -n 's/^[[:space:]]*"version":[[:space:]]*"\([^"]*\)".*/\1/p' "$REPO_ROOT/app/$pkg/package.json")" || return 1
    require_version "$value"
    [[ -z "$version" || "$version" == "$value" ]] || die "Las versiones de frontend y backend no coinciden."
    version="$value"
  done
  printf '%s\n' "$version"
}

require_tools() {
  local tool
  for tool in "$@"; do
    command -v "$tool" >/dev/null 2>&1 || die "No se encontró \"$tool\" en el PATH."
  done
}

check_terraform() {
  require_tools terraform
  # Argumentos externos podrían cambiar el plan, escribirlo o saltarse el flujo.
  [[ -z "${TF_DATA_DIR:-}" && -z "${!TF_CLI_ARGS*}" ]] \
    || die "Desactiva TF_DATA_DIR y TF_CLI_ARGS* antes de usar los scripts."
  local version
  version="$(terraform version -json)" || die "No se pudo consultar la versión de Terraform."
  [[ "$version" =~ \"terraform_version\"[[:space:]]*:[[:space:]]*\"(1\.([0-9]+)\.[0-9]+)\" && ${BASH_REMATCH[2]} -ge 9 ]] \
    || die "Se requiere Terraform >= 1.9.0 y < 2.0.0."
  TF_VERSION="${BASH_REMATCH[1]}"
}

# Resuelve el contexto antes de hablar con el daemon. Fija el mismo socket
# en la CLI y en el provider, incluso si el usuario cambia su contexto activo.
setup_docker() {
  require_tools docker
  if [[ -n "${DOCKER_CONTEXT:-}" || -z "${DOCKER_HOST:-}" ]]; then
    DOCKER_HOST="$(docker context inspect --format '{{.Endpoints.docker.Host}}')" \
      || die "No se pudo leer el contexto de Docker."
  fi
  case "$DOCKER_HOST" in
    unix:///*|npipe:////./pipe/*) ;;
    *) die "Se requiere un contexto Docker local (socket Unix o Docker Desktop)." ;;
  esac
  unset DOCKER_CONTEXT
  export DOCKER_HOST
  docker info >/dev/null 2>&1 || die "Docker no responde. Inicia Docker Desktop o el servicio de Docker."
}

image_exists() {
  local result
  if result="$(docker image inspect --format '{{.Id}}' "$1" 2>&1)"; then return 0; fi
  case "$result" in
    *"No such image:"*|*"image $1 not found"*) return 1 ;;
    *) die "Docker no pudo consultar $1; no se sobrescribirá la etiqueta." ;;
  esac
}

host_port_for() {
  local env="$1" file="$INFRA_DIR/environments/$1.tfvars" port
  require_env "$env"
  [[ -r "$file" ]] || die "Falta environments/$env.tfvars."
  grep -Eq "^[[:space:]]*environment[[:space:]]*=[[:space:]]*\"$env\"[[:space:]]*(#.*)?$" "$file" \
    || die "El entorno de $env.tfvars no coincide con $env."
  port="$(sed -n 's/^[[:space:]]*host_port[[:space:]]*=[[:space:]]*\([0-9]\+\)[[:space:]]*\(#.*\)\?$/\1/p' "$file")"
  require_port "$port"
  printf '%s\n' "$port"
}

require_port() {
  if [[ ! "$1" =~ ^[1-9][0-9]{3,4}$ ]] || (( $1 < 1024 || $1 > 65535 )); then
    die "El puerto debe ser un entero entre 1024 y 65535."
  fi
}

# Fija en cada plan el mismo daemon y la misma imagen que se comprobaron
# previamente, aun si la terminal define otras variables TF_VAR_*.
plan_inputs() {
  VARS=(-var-file="environments/$1.tfvars" -var "application_version=$2"
        -var "docker_host=$DOCKER_HOST" -var "postgres_image=$POSTGRES_IMAGE")
}

# Terraform bloquea cada operación individual. Este bloqueo cubre también la
# selección del workspace, la pausa de confirmación y la etapa de migraciones.
lock_operation() {
  OP_LOCK="$INFRA_DIR/.terraform/.iac-${1:-operation}"
  [[ ! -L "$INFRA_DIR/.terraform" ]] || die "El directorio de Terraform debe ser local."
  mkdir -p "$INFRA_DIR/.terraform"
  mkdir "$OP_LOCK" 2>/dev/null || die "Operación ocupada o bloqueo residual: $OP_LOCK. Comprueba que no haya otra ejecución."
  PLAN_FILE="$OP_LOCK/plan.tfplan"
  trap unlock_operation EXIT
  trap 'exit 130' INT
  trap 'exit 143' TERM
  trap 'exit 129' HUP
}

unlock_operation() {
  rm -f -- "$PLAN_FILE"
  rmdir -- "$OP_LOCK"
}

protect_state() {
  local dir="$INFRA_DIR/terraform.tfstate.d/$1" file
  for file in "$INFRA_DIR/.terraform" "$INFRA_DIR/terraform.tfstate.d" "$dir" \
              "$INFRA_DIR/.terraform/terraform.tfstate" "$dir"/terraform.tfstate{,.backup}; do
    [[ ! -L "$file" ]] || die "No se permiten enlaces simbólicos para archivos de estado."
    if [[ -e "$file" ]]; then chmod go-rwx "$file"; fi
  done
}

tf_ready() {
  [[ -d "$INFRA_DIR/.terraform/providers" ]] &&
    "${TF[@]}" validate -no-color >/dev/null 2>&1 &&
    "${TF[@]}" workspace list -no-color >/dev/null 2>&1
}

workspace_exists() {
  local workspaces
  workspaces="$("${TF[@]}" workspace list -no-color)" || die "No se pudieron consultar los workspaces."
  grep -Eq "^[*[:space:]]*$1[[:space:]]*$" <<<"$workspaces"
}

# Inicializa Terraform solo si hace falta. `terraform init` consulta el
# registro aunque los providers ya estén instalados, así que sin internet
# fallaría; solo se omite si providers y backend están listos y la
# configuración valida (necesario para la defensa sin conexión, PI-18).
tf_init() {
  if tf_ready; then
    ok "Providers y backend de Terraform disponibles localmente"
  else
    local provider
    for provider in kreuzwerker/docker hashicorp/random; do
      if [[ ! -d "$INFRA_DIR/.terraform/providers/registry.terraform.io/$provider" ]]; then
        warn "Provider sin instalar en infra/: $provider"
      fi
    done
    info "Inicializando providers y backend en infra/ (puede requerir internet)"
    "${TF[@]}" init -input=false -lockfile=readonly >/dev/null \
      || die "No se pudo inicializar Terraform. Revisa el backend y la disponibilidad de los providers indicados."
    "${TF[@]}" validate -no-color >/dev/null || die "Configuración de Terraform inválida."
    "${TF[@]}" workspace list -no-color >/dev/null || die "El backend local no está disponible."
    ok "Terraform inicializado"
  fi
}

# Selecciona el workspace del entorno, creándolo solo si se pide.
select_workspace() {
  local env="$1" create="${2:-no}"
  if workspace_exists "$env"; then
    "${TF[@]}" workspace select "$env" >/dev/null
  elif [[ "$create" == "create" ]]; then
    "${TF[@]}" workspace new "$env" >/dev/null
  else
    die "El workspace \"$env\" no existe."
  fi
  local current
  current="$("${TF[@]}" workspace show)"
  [[ "$current" == "$env" ]] || die "Workspace activo \"$current\" distinto de \"$env\"."
  export TF_WORKSPACE="$env"
  ok "Workspace: $current"
}

# Pide escribir un texto exacto; cualquier otra respuesta cancela.
confirm() {
  local prompt="$1" expected="$2" answer
  IFS= read -r -p "$prompt " answer || die "Operación cancelada."
  [[ "$answer" == "$expected" ]] || die "Operación cancelada."
}

print_links() {
  local url="${1%/}"
  printf '\nAbre la aplicación en tu navegador:\n'
  printf '  Inicio:    %s/\n' "$url"
  printf '  Estado:    %s/estado\n' "$url"
  printf '  Registros: %s/registros\n' "$url"
}
