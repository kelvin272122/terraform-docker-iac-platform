# Identidades Docker del entorno. Un nombre conocido no acredita pertenencia.
declare -A RESOURCE_IDS=()

# Imprime únicamente el ID verificado (vacío si el recurso está ausente).
# state list -id evita leer o imprimir atributos sensibles del estado.
resource_id() {
  local env="$1" key="$2" type name address component="" format result id labels expected registered
  name="iac-panel-$env-$key"
  case "$key" in
    api|web) type=container; component="$key"; address="module.app.docker_container.$key" ;;
    postgres) type=container; component=database; address=module.database.docker_container.postgres ;;
    frontend|backend) type=network; name+="-net"; address="module.network.docker_network.$key" ;;
    pgdata) type=volume; address=module.database.docker_volume.data ;;
    *) return 1 ;;
  esac

  if [[ "$type" == container ]]; then
    format='{{.Id}} {{index .Config.Labels "com.iac-panel.project"}} {{index .Config.Labels "com.iac-panel.environment"}} {{index .Config.Labels "com.iac-panel.managed-by"}} {{index .Config.Labels "com.iac-panel.component"}}'
  else
    format='{{.Id}}'
    [[ "$type" != volume ]] || format='{{.Name}}'
    format+=' {{index .Labels "com.iac-panel.project"}} {{index .Labels "com.iac-panel.environment"}} {{index .Labels "com.iac-panel.managed-by"}}'
  fi
  if ! result="$(docker "$type" inspect --format "$format" "$name" 2>&1)"; then
    case "$result" in
      *"No such $type"*|*"no such $type"*|*"network $name not found"*) return 0 ;;
      *) warn "No se pudo verificar la identidad de $name."; return 1 ;;
    esac
  fi
  id="${result%% *}"
  labels="${result#* }"
  expected="iac-panel $env terraform${component:+ $component}"
  if [[ -z "$id" || "$labels" != "$expected" || "${TF_WORKSPACE:-}" != "$env" ]] ||
     ! registered="$("${TF[@]}" state list -id="$id" 2>/dev/null)" || [[ "$registered" != "$address" ]]; then
    warn "Conflicto: $name no coincide con las etiquetas y el estado de $env ($address)."
    return 1
  fi
  printf '%s\n' "$id"
}

read_inventory() {
  local key id
  RESOURCE_IDS=()
  for key in web api postgres frontend backend pgdata; do
    id="$(resource_id "$1" "$key")" || return 1
    RESOURCE_IDS[$key]="$id"
  done
}

require_inventory() {
  local key
  read_inventory "$1" || return 1
  for key in "${!RESOURCE_IDS[@]}"; do
    [[ -n "${RESOURCE_IDS[$key]}" ]] || { warn "Falta el recurso $key de $1."; return 1; }
  done
}

web_publishes() {
  local web="${RESOURCE_IDS[web]:-}" published
  [[ -n "$web" ]] && published="$(docker port "$web" 2>/dev/null)" &&
    [[ "$published" == "8080/tcp -> 127.0.0.1:$1" ]]
}

# Comprueba también los miembros: una red ajena a la que se haya conectado
# otro contenedor no debe recibir el tráfico administrativo de migración.
network_matches() {
  local key="$1" internal=false peer=web details api="${RESOURCE_IDS[api]}"
  if [[ "$key" == backend ]]; then internal=true; peer=postgres; fi
  local id="${RESOURCE_IDS[$key]}" other="${RESOURCE_IDS[$peer]}"
  [[ -n "$id" && -n "$api" && -n "$other" ]] || return 1
  details="$(docker network inspect --format \
    '{{.Driver}} {{.Internal}}{{range $id,$container := .Containers}} {{$id}}{{end}}' "$id")" || return 1
  [[ "$details" == "bridge $internal $api $other" || "$details" == "bridge $internal $other $api" ]]
}

volume_mounted() {
  local db="${RESOURCE_IDS[postgres]}" volume="${RESOURCE_IDS[pgdata]}" mount
  [[ -n "$db" && -n "$volume" ]] || return 1
  mount="$(docker container inspect --format \
    '{{range .Mounts}}{{if eq .Destination "/var/lib/postgresql/data"}}{{.Name}}{{end}}{{end}}' "$db")" || return 1
  [[ "$mount" == "$volume" ]]
}

check_port_available() {
  local port="$1" published
  if web_publishes "$port"; then return 0; fi
  # El daemon puede publicar mediante NAT sin abrir un socket en el host.
  published="$(docker ps --format '{{.Ports}}')" || die "No se pudieron consultar los puertos Docker."
  if [[ "$published" =~ (127\.0\.0\.1|0\.0\.0\.0):$port-\> ]] ||
     (exec 3<>"/dev/tcp/127.0.0.1/$port") 2>/dev/null; then
    die "127.0.0.1:$port está ocupado por otro servicio. Revisa el puerto del entorno."
  fi
}
