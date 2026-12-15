#!/usr/bin/env bash
set -eu
printf 'docker %s\n' "$*" >> "$SANDBOX/events"
env="${TF_WORKSPACE:-$(cat "$SANDBOX/workspace")}"
port=8080
if [[ "$env" == prod ]]; then port=8081; fi
case "$1" in
  context) printf 'unix:///test/docker.sock\n' ;;
  info) exit "${DOCKER_ERROR:-0}" ;;
  version) printf '29.9.3\n' ;;
  ps) printf '%s\n' "${OCCUPIED:-}" ;;
  port)
    if [[ "$2" == web ]]; then printf '8080/tcp -> 127.0.0.1:%s\n' "$port"; fi ;;
  container|network|volume)
    [[ "$2" == inspect ]] || exit 90
    key="${5#iac-panel-"$env"-}"
    key="${key%-net}"
    if [[ "${MISSING:-}" == "$key" || ( "$5" == iac-panel-prod-* && -n "${ONLY_DEV:-}" ) ]]; then
      printf 'No such %s: %s\n' "$1" "$5" >&2
      exit 1
    fi
    case "$4" in
      *com.iac-panel.project*)
        id="$key"
        component=""
        case "$key" in
          web|api) component=" $key" ;;
          postgres) component=" database" ;;
          pgdata) id="$5" ;;
        esac
        if [[ "${REPLACED:-}" == "$key" ]]; then id=foreign; fi
        if [[ "$key" == postgres && -f "$SANDBOX/applied" && -n "${FOREIGN_AFTER_APPLY:-}" ]]; then env=foreign; fi
        printf '%s iac-panel %s terraform%s\n' "$id" "$env" "$component" ;;
      *State.Health*) printf '%s\n' "${HEALTH:-healthy}" ;;
      *Mounts*) printf 'iac-panel-%s-pgdata\n' "$env" ;;
      *Containers*)
        if [[ "$key" == backend ]]; then
          printf 'bridge true api postgres%s\n' "${EXTRA_MEMBER:-}"
        else
          printf 'bridge false web api\n'
        fi ;;
      *) exit 91 ;;
    esac ;;
  image)
    [[ "$2" == inspect ]] || exit 0
    if [[ "$3" == --format ]]; then tag="$5"; else tag="$3"; fi
    if [[ "$tag" == postgres:* ]]; then printf 'postgres-id\n'; exit 0; fi
    metadata="$SANDBOX/${tag%%:*}.image"
    if [[ ! -s "$metadata" ]]; then printf 'No such image: %s\n' "$tag" >&2; exit 1; fi
    cat "$metadata" ;;
  build)
    [[ -z "${BUILD_ERROR:-}" ]] || exit 1
    for arg in "$@"; do
      case "$arg" in
        com.iac-panel.project=*) project="${arg#*=}" ;;
        com.iac-panel.component=*) component="${arg#*=}" ;;
        org.opencontainers.image.version=*) version="${arg#*=}" ;;
        com.iac-panel.source-sha256=*) hash="${arg#*=}" ;;
        iac-panel-*:*) tag="${arg%%:*}" ;;
      esac
    done
    printf 'id-%s|%s|%s|%s|%s\n' "$component" "$project" "$component" "$version" "$hash" > "$SANDBOX/$tag.image" ;;
  exec) if [[ "$2" == -i ]]; then cat >/dev/null; fi ;;
  run)
    [[ "${MIGRATION_DATABASE_URL:-}" == *TEST_PRIVATE_VALUE* && "${!#}" == id-api-migrate ]] || exit 92
    exit "${MIGRATION_ERROR:-0}" ;;
  *) exit 93 ;;
esac
