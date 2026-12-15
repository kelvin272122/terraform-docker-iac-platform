#!/usr/bin/env bash
set -eu
[[ "$1" == -q && "$2" == --noproxy && "$3" == '*' ]] || exit 94
url="${!#}"
method=GET
output=""
prefix=""
while (( $# > 1 )); do
  case "$1" in
    -o) output="$2"; shift ;;
    -w) prefix="${2%%\%*}"; shift ;;
    -X) method="$2"; shift ;;
    --data) printf '%s' "$2" > "$SANDBOX/record"; shift ;;
  esac
  shift
done
printf 'http %s %s\n' "$method" "$url" >> "$SANDBOX/events"
if [[ -n "${CURL_ERROR:-}" ]]; then exit "$CURL_ERROR"; fi
env=dev
if [[ "$url" == *:8081/* ]]; then env=prod; fi
code=200
case "$url" in
  */api/info) body="{\"environment\":\"${HTTP_ENV:-$env}\",\"appVersion\":\"1.2.3\"}" ;;
  */api/health) body='{"status":"ok","api":"up","database":"up"}'; code="${HEALTH_CODE:-200}" ;;
  */api/records*)
    case "$method" in
      POST) code=201; body='{"id":"00000000-0000-4000-8000-000000000000"}' ;;
      DELETE) code=204; body=""; : > "$SANDBOX/record" ;;
      GET) body="$(cat "$SANDBOX/record" 2>/dev/null || true)" ;;
    esac ;;
  */) body='<app-root></app-root>' ;;
  *) exit 95 ;;
esac
if [[ -n "$output" ]]; then printf '%s' "$body" > "$output"; else printf '%s' "$body"; fi
printf '%s%s' "$prefix" "$code"
