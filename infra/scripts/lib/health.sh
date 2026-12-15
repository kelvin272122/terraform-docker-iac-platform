# Las peticiones son exclusivamente a loopback. No se reenvía el tráfico de
# Docker, Terraform ni de las descargas por una configuración de red distinta.
probe_http() {
  local url="$1" path="$2" seconds="$3" response code body rc
  local args=(-q --noproxy '*' --max-time "$seconds" -s -w $'\n%{http_code}')
  [[ "$path" != /api/records ]] || args+=(-o /dev/null)
  if response="$(curl "${args[@]}" "$url$path")"; then
    code="${response##*$'\n'}"
    body="${response%$'\n'*}"
    PROBE_RESULT="HTTP $code"
  else
    rc=$?
    case "$rc" in
      7) PROBE_RESULT="conexión rechazada o puerto inaccesible (curl 7)" ;;
      28) PROBE_RESULT="tiempo de espera agotado (curl 28)" ;;
      56) PROBE_RESULT="conexión interrumpida al recibir datos (curl 56)" ;;
      *) PROBE_RESULT="fallo de conexión (curl $rc)" ;;
    esac
    return 1
  fi
  [[ "$code" == 200 ]] || return 1
  case "$path" in
    /) [[ "$body" == *'<app-root'* ]] && return 0 ;;
    /api/info) [[ "$body" == *"\"environment\":\"$ENVIRONMENT\""* && "$body" == *"\"appVersion\":\"$VERSION\""* ]] && return 0 ;;
    /api/health)
      [[ "$body" == *'"status":"ok"'* && "$body" == *'"api":"up"'* && "$body" == *'"database":"up"'* ]] && return 0 ;;
    /api/records) return 0 ;;
  esac
  PROBE_RESULT+=" (respuesta inesperada)"
  return 1
}

diagnose() {
  local env="$1" internal=0
  info "Diagnóstico de $env"
  if timeout 5 docker info >/dev/null 2>&1; then
    ok "Docker Engine disponible"
  else
    warn "Docker Engine no responde"
    return 1
  fi
  if [[ "$("${TF[@]}" workspace show 2>/dev/null)" != "$env" ]]; then
    warn "Terraform no pudo confirmar el workspace $env"
    return 1
  fi
  ok "Terraform · workspace $env"
  read_inventory "$env" || return 1
  local db="${RESOURCE_IDS[postgres]}" api="${RESOURCE_IDS[api]}" web="${RESOURCE_IDS[web]}"
  if [[ -n "$db" ]] && timeout 5 docker exec "$db" pg_isready -q -t 3 -h 127.0.0.1 -U iac_app -d iac_panel >/dev/null 2>&1; then
    ok "PostgreSQL acepta conexiones"
  else
    warn "PostgreSQL ausente o no disponible"
  fi
  if [[ -n "$api" ]] && timeout 6 docker exec "$api" node -e \
    "fetch('http://127.0.0.1:3000/api/health').then(r=>process.exit(r.ok?0:1)).catch(()=>process.exit(1))" >/dev/null 2>&1; then
    ok "API y conexión a PostgreSQL"
  else
    warn "La API interna no está disponible o no alcanza PostgreSQL"
  fi
  if [[ -n "$web" ]] && timeout 6 docker exec "$web" wget -T 4 -qO /dev/null http://127.0.0.1:8080/ >/dev/null 2>&1; then
    ok "NGINX sirve la interfaz"
    if timeout 6 docker exec "$web" wget -T 4 -qO /dev/null http://127.0.0.1:8080/api/health >/dev/null 2>&1; then
      ok "Comunicación interna NGINX → API → PostgreSQL"
      internal=1
    else
      warn "Falló la comunicación entre NGINX y la API"
    fi
  else
    warn "NGINX ausente o no disponible"
  fi
  if probe_http "$URL" /api/health 5; then
    ok "Acceso desde el anfitrión: $PROBE_RESULT"
  else
    warn "Acceso desde el anfitrión: $PROBE_RESULT ($URL/api/health)"
    if (( internal )); then
      warn "El servicio responde dentro de Docker. Revisa la publicación del puerto, la VPN o el firewall del equipo."
    fi
  fi
}

# El plazo incluye peticiones y pausas. No se repite una petición exitosa.
wait_for_stage() {
  local stage="$1" deadline=$((SECONDS + STAGE_TIMEOUT)) remaining limit
  PROBE_RESULT="sin respuesta"
  while (( SECONDS < deadline )); do
    remaining=$((deadline - SECONDS))
    (( remaining > 0 )) || break
    limit=$((remaining < 5 ? remaining : 5))
    if [[ "$stage" == PostgreSQL ]]; then
      PROBE_RESULT="$(timeout "$limit" docker container inspect --format '{{.State.Health.Status}}' "$POSTGRES_CONTAINER" 2>/dev/null)" || PROBE_RESULT="sin respuesta"
      if [[ "$PROBE_RESULT" == healthy ]]; then ok "PostgreSQL disponible"; return 0; fi
    elif probe_http "$URL" /api/health "$limit"; then
      ok "$URL/api/health: $PROBE_RESULT, API y PostgreSQL disponibles"
      return 0
    fi
    remaining=$((deadline - SECONDS))
    if (( remaining > 0 )); then sleep "$((remaining < 3 ? remaining : 3))"; fi
  done
  warn "$stage no respondió correctamente en ${STAGE_TIMEOUT}s. Último resultado: $PROBE_RESULT."
  diagnose "$ENVIRONMENT" || warn "Diagnóstico incompleto; verifica las identidades del entorno."
  die "Despliegue incompleto. Revisa el diagnóstico antes de volver a intentarlo."
}
