#!/usr/bin/env bash
# Despliega un entorno con Terraform y completa la migración de la base.
# Uso: infra/scripts/deploy.sh ENTORNO VERSION   (ENTORNO: dev | prod)
#
# Etapas: validaciones -> init -> workspace -> plan -> aprobación -> apply
#         -> espera de PostgreSQL -> migraciones -> privilegios -> salud.
# El despliegue solo se da por terminado tras la migración y la salud.

source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
source "$SCRIPTS_DIR/lib/images.sh"
source "$SCRIPTS_DIR/lib/resources.sh"
source "$SCRIPTS_DIR/lib/health.sh"

prepare_deployment() {
  local port expected
  require_env "$ENVIRONMENT"
  require_version "$VERSION"
  require_tools curl timeout
  [[ -r "$REPO_ROOT/app/database/scripts/grant-app-privileges.sql" ]] || die "Falta el script de privilegios de PostgreSQL."
  check_terraform
  port="$(host_port_for "$ENVIRONMENT")"
  expected="$(project_version)"
  [[ "$VERSION" == "$expected" ]] || die "La versión solicitada no coincide con los package.json ($expected)."
  setup_docker
  lock_operation
  protect_state "$ENVIRONMENT"
  info "Preparando $ENVIRONMENT: Terraform $TF_VERSION, aplicación $VERSION"
  tf_init
  select_workspace "$ENVIRONMENT" create
  read_inventory "$ENVIRONMENT" || die "No se puede garantizar la propiedad de los recursos."
  check_port_available "$port"
  URL="http://127.0.0.1:$port"
}

# Asegura que el rol de aplicación exista y use la contraseña vigente del
# estado. Normalmente lo crea el script de inicialización del volumen; esta
# etapa es idempotente y repara el caso en que ese script no se ejecutó.
# Las credenciales se leen del entorno del propio contenedor, no de argumentos.
ensure_app_role() {
  local current
  current="$(resource_id "$ENVIRONMENT" postgres)" || return 1
  [[ -n "$current" && "$current" == "$POSTGRES_CONTAINER" ]] || return 1
  docker exec -i "$POSTGRES_CONTAINER" bash -c \
    'psql -X -v ON_ERROR_STOP=1 -q -U "$POSTGRES_USER" -d "$POSTGRES_DB" -v app_user="$APP_DB_USER"' <<'SQL' >/dev/null 2>&1
\getenv app_password APP_DB_PASSWORD
SELECT format('CREATE ROLE %I LOGIN PASSWORD %L NOSUPERUSER NOCREATEDB NOCREATEROLE NOREPLICATION',
              :'app_user', :'app_password')
WHERE NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = :'app_user')
\gexec
SELECT format('ALTER ROLE %I WITH LOGIN PASSWORD %L', :'app_user', :'app_password')
\gexec
SQL
}

apply_deployment() {
  info "Comprobando imágenes $VERSION"
  verify_images "$VERSION"
  info "Generando plan para $ENVIRONMENT"
  plan_inputs "$ENVIRONMENT" "$VERSION"
  "${TF[@]}" plan -input=false "${VARS[@]}" -out="$PLAN_FILE"
  confirm "¿Aplicar este plan en \"$ENVIRONMENT\" y ejecutar las migraciones? Escribe \"si\" para continuar:" "si"
  read_inventory "$ENVIRONMENT" || die "Cambió la identidad de los recursos; revisa el plan."
  info "Aplicando plan"
  if ! "${TF[@]}" apply -input=false "$PLAN_FILE"; then
    # Solo recuperar el rol si Terraform registró exactamente este contenedor.
    if POSTGRES_CONTAINER="$(resource_id "$ENVIRONMENT" postgres)" && [[ -n "$POSTGRES_CONTAINER" ]] && ensure_app_role; then
      warn "Se reconcilió el rol de aplicación en PostgreSQL."
    fi
    diagnose "$ENVIRONMENT" || true
    die "terraform apply falló. Revisa el error sin borrar el estado ni los volúmenes."
  fi
  rm -f -- "$PLAN_FILE"
  require_inventory "$ENVIRONMENT" || die "Infraestructura incompleta o ajena; migración cancelada."
  POSTGRES_CONTAINER="${RESOURCE_IDS[postgres]}"
  [[ "$("${TF[@]}" output -raw url)" == "$URL" ]] || die "La URL del estado no coincide con el entorno."
  volume_mounted || die "PostgreSQL no tiene el volumen registrado. Migración cancelada."
  info "Esperando PostgreSQL"
  wait_for_stage PostgreSQL

  info "Reconciliando el rol de aplicación"
  ensure_app_role || die "No se pudo asegurar el rol de aplicación."
  migrate_database
  info "Comprobando salud a través de NGINX"
  wait_for_stage NGINX
  info "Despliegue de $ENVIRONMENT completo: $URL"
}

migrate_database() {
  local db_name admin app password
  network_matches backend || die "Red backend o miembros inesperados. Migración cancelada."
  db_name="$("${TF[@]}" output -raw database_name)"
  admin="$("${TF[@]}" output -raw database_admin_user)"
  app="$("${TF[@]}" output -raw database_app_user)"
  info "Ejecutando migraciones"
  password="$("${TF[@]}" output -raw database_admin_password)"
  # Pasar la URL solo al proceso de migración, nunca en argumentos o logs.
  MIGRATION_DATABASE_URL="postgresql://$admin:$password@postgres:5432/$db_name" \
    docker run --rm --pull=never --network "${RESOURCE_IDS[backend]}" \
      -e MIGRATION_DATABASE_URL "$MIGRATION_IMAGE_ID" >/dev/null 2>&1 \
    || die "La migración falló. Despliegue INCOMPLETO; revisa las migraciones y la conexión a PostgreSQL."
  unset password
  ok "Migraciones aplicadas"
  info "Aplicando privilegios del usuario de aplicación"
  docker exec -i "$POSTGRES_CONTAINER" \
    psql -X -v ON_ERROR_STOP=1 -q -U "$admin" -d "$db_name" \
    -v database_name="$db_name" -v app_user="$app" \
    < "$REPO_ROOT/app/database/scripts/grant-app-privileges.sql" \
    || die "No se pudieron aplicar los privilegios. El despliegue queda INCOMPLETO."
  ok "Privilegios aplicados"
}

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
  [[ $# == 2 ]] || die "Uso: bash infra/scripts/deploy.sh dev|prod VERSION"
  ENVIRONMENT="$1"
  VERSION="$2"
  prepare_deployment
  apply_deployment
fi
