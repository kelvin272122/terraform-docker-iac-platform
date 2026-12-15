#!/usr/bin/env bash
# Destruye por completo UN entorno: contenedores, redes y volumen con sus datos.
# Uso: infra/scripts/destroy.sh ENTORNO   (ENTORNO: dev | prod)
# No elimina las imágenes compartidas ni recursos de otros entornos.

source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
source "$SCRIPTS_DIR/lib/resources.sh"

[[ $# == 1 ]] || die "Uso: bash infra/scripts/destroy.sh dev|prod"
ENVIRONMENT="${1:-}"
require_env "$ENVIRONMENT"
check_terraform
host_port_for "$ENVIRONMENT" >/dev/null
setup_docker

lock_operation
protect_state "$ENVIRONMENT"
tf_init
select_workspace "$ENVIRONMENT"
read_inventory "$ENVIRONMENT" || die "No se destruirán recursos de procedencia desconocida."

# La versión desplegada se lee del estado para que el plan use las mismas imágenes.
VERSION="$("${TF[@]}" output -raw application_version 2>/dev/null || true)"
[[ -n "$VERSION" ]] || die "No hay un despliegue de $ENVIRONMENT en el estado."
require_version "$VERSION"

info "Plan de destrucción de $ENVIRONMENT"
plan_inputs "$ENVIRONMENT" "$VERSION"
"${TF[@]}" plan -destroy -input=false "${VARS[@]}" -out="$PLAN_FILE"

warn "Se eliminarán los contenedores, las redes y el volumen iac-panel-$ENVIRONMENT-pgdata."
warn "TODOS LOS DATOS de $ENVIRONMENT se perderán de forma permanente."
confirm "Para confirmar escribe el nombre del entorno ($ENVIRONMENT):" "$ENVIRONMENT"

read_inventory "$ENVIRONMENT" || die "Cambió la identidad de los recursos; destrucción cancelada."
if ! "${TF[@]}" apply -input=false "$PLAN_FILE"; then
  die "La destrucción falló; revisa el error. No edites el estado manualmente."
fi
info "Entorno $ENVIRONMENT destruido. Las imágenes compartidas se conservan."
