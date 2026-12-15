#!/usr/bin/env bash
set -eu
if [[ "$1" == version ]]; then
  printf '{"terraform_version":"%s"}\n' "${TEST_TF_VERSION:-1.17.0}"
  exit 0
fi
[[ "$1" == -chdir=* ]] || exit 80
shift
env="${TF_WORKSPACE:-$(cat "$SANDBOX/workspace")}"
printf 'tf %s %s\n' "$env" "$*" >> "$SANDBOX/events"
case "$1" in
  validate) exit "${INVALID_CONFIG:-0}" ;;
  init) exit "${INIT_ERROR:-0}" ;;
  workspace)
    case "$2" in
      list) printf '  default\n* dev\n'; if [[ -z "${ONLY_DEV:-}" ]]; then printf '  prod\n'; fi ;;
      new|select) printf '%s\n' "$3" > "$SANDBOX/workspace" ;;
      show) printf '%s\n' "${ACTIVE_ENV:-$env}" ;;
      *) exit 81 ;;
    esac ;;
  state)
    [[ "$2" == list ]] || exit 82
    case "${3:-}" in
      -id=web|-id=api) printf 'module.app.docker_container.%s\n' "${3#-id=}" ;;
      -id=postgres) printf 'module.database.docker_container.postgres\n' ;;
      -id=frontend|-id=backend) printf 'module.network.docker_network.%s\n' "${3#-id=}" ;;
      -id="iac-panel-$env-pgdata") printf 'module.database.docker_volume.data\n' ;;
      '')
        printf '%s\n' module.app.docker_container.{web,api} module.database.docker_container.postgres \
          module.network.docker_network.{frontend,backend} module.database.docker_volume.data \
          module.database.random_password.{admin,app} terraform_data.workspace_guard \
          module.app.data.docker_image.{web,api} module.database.data.docker_image.postgres ;;
    esac ;;
  output)
    case "$3" in
      application_version) printf '1.2.3\n' ;;
      url) [[ "$env" == prod ]] && printf 'http://127.0.0.1:8081\n' || printf 'http://127.0.0.1:8080\n' ;;
      database_admin_password) printf 'TEST_PRIVATE_VALUE\n' ;;
      database_name|database_admin_user|database_app_user) printf 'fixture\n' ;;
      *) exit 83 ;;
    esac ;;
  plan)
    for arg in "$@"; do
      if [[ "$arg" == -out=* ]]; then
        printf 'plan\n' > "${arg#-out=}"
        printf 'plan-mode %s\n' "$(stat -c %a "${arg#-out=}")" >> "$SANDBOX/events"
      fi
    done
    case "${PLAN_RESULT:-0}" in
      0) printf 'No changes. Your infrastructure matches the configuration.\n' ;;
      2) printf '  # module.app.docker_container.web must be replaced\nPlan: 1 to add, 0 to change, 1 to destroy.\n' ;;
      *) printf 'Error de plan simulado\n' >&2 ;;
    esac
    exit "${PLAN_RESULT:-0}" ;;
  apply)
    [[ -s "${!#}" ]] || exit 84
    touch "$SANDBOX/applied"
    exit "${APPLY_ERROR:-0}" ;;
  *) exit 85 ;;
esac
