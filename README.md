# Panel de verificación IaC

La meta del proyecto es una plataforma web local completa de tres capas
(Angular, API Express y PostgreSQL), con NGINX como servidor web y reverse
proxy, desplegada con Terraform y Docker. La plataforma completa ya se
despliega con Terraform en dos entornos locales (dev y prod); ver
[Despliegue con Terraform](#despliegue-con-terraform).
El alcance, la arquitectura y el despliegue detallados están en `docs/`.

**Panel interactivo 0.2.0:** [mapa de infraestructura](docs/Evidencias/IMP-015/estado.png),
[recursos HCL](docs/Evidencias/IMP-015/recursos.png),
[plan de cambios](docs/Evidencias/IMP-015/plan-puerto.png),
[comparación de despliegues](docs/Evidencias/IMP-015/comparacion.png) y
[modo demostración](docs/Evidencias/IMP-015/demostracion.png).

## Inicio rápido

Desde la raíz del repositorio, con Docker local activo, Terraform >= 1.9 y
< 2.0, Bash 4+, `curl` y las [utilidades indicadas](#prerrequisitos):

```bash
bash infra/scripts/start.sh
```

El comando construye las imágenes si no existen y despliega el entorno
`dev` con Terraform. Muestra el plan y solicita escribir `si` antes de
aplicarlo; después ejecuta las migraciones y verifica la salud. Si termina
correctamente, muestra los enlaces de inicio, Estado y Registros. Por defecto
abre <http://127.0.0.1:8080>. Para `prod`, utiliza
`bash infra/scripts/start.sh prod` y accede a <http://127.0.0.1:8081>.

La primera ejecución necesita internet si faltan imágenes, dependencias o
providers. Las versiones de `app/frontend/package.json` y
`app/backend/package.json` deben coincidir. El arranque comprueba la procedencia
y la huella de las entradas de compilación antes de reutilizar una imagen.
Si cambian esas entradas, usa una versión nueva en ambos paquetes.
El estado local de Terraform contiene secretos: no lo compartas ni lo
versiones. Este nuevo comando tiene pruebas aisladas, pero su despliegue
integral en Linux aún está pendiente de validación.
Si ejecutas Terraform manualmente desde la raíz, usa
`terraform -chdir=infra init`: la configuración está en `infra/`, no en la
raíz. El comando de arranque inicializa Terraform cuando es necesario.

### Consultar la infraestructura y simular cambios

Desde la raíz, con Docker local, Terraform inicializado y el workspace existente:

```bash
bash infra/scripts/status.sh                # estado de dev, redes, volumen y HTTP
bash infra/scripts/plan.sh                  # plan de dev con las imágenes locales
bash infra/scripts/plan.sh dev --port 8090  # simular otro puerto sin aplicarlo
bash infra/scripts/plan.sh dev --panel      # resumen para el panel (requiere jq)
bash infra/scripts/plan.sh dev --port 8090 --panel
```

Ambos admiten `prod` en lugar de `dev`. No cambian el workspace activo.
`status.sh` devuelve `0` solo si el entorno está operativo. `plan.sh` conserva
los códigos de Terraform: `0` sin cambios, `1` error, `2` cambios propuestos.

### Demostrar la infraestructura desde la aplicación

1. Abre **Estado → Demostración**. Usa las flechas, los botones o los 12
   indicadores para cambiar de paso. `Esc` cierra el diálogo. **Actualizar**
   consulta la API; el mapa ilustra el recorrido y distingue la salud de la
   topología declarada. Selecciona un nodo y pulsa **Ver HCL**.
2. En **Plan de cambios**, pega solo el JSON de `plan.sh --panel` y pulsa
   **Visualizar plan**. El navegador no ejecuta Terraform. Los planes dependen
   de las imágenes disponibles y del entorno real al hacer la consulta.
3. Para probar persistencia, marca un testigo en **Registros** y guarda una
   referencia en **Comparar**. Tras una recreación externa autorizada que
   conserve el volumen, actualiza en la misma pestaña y origen. Compara el
   identificador de la API y comprueba el UUID contra el listado actual.

### Apagar y eliminar un entorno

**Advertencia: estos comandos destruyen el entorno y borran permanentemente
su volumen de PostgreSQL y todos sus datos.** No son una pausa temporal.
Desde la raíz del repositorio:

```bash
bash infra/scripts/down.sh       # destruye dev
bash infra/scripts/down.sh prod  # destruye prod
```

Cada comando muestra el plan y pide escribir el nombre exacto del entorno
antes de destruirlo. Solo afecta al entorno elegido; si ambos están desplegados,
hay que ejecutar ambos comandos por separado. Las imágenes compartidas se
conservan. La nueva entrada tiene pruebas aisladas; su destrucción real en
Linux no se ha verificado.

## Estado actual

- Frontend Angular 21 inicializado en `app/frontend/` y compilable.
- Base creada con componentes standalone, routing, SCSS, TypeScript estricto,
  modo zoneless y sin SSR.
- Interfaz con Material/CDK 21.2.14: navegación «Estado» y
  «Registros», rutas `/estado` y `/registros`, redirección desde `/`, página
  404, logo local y diseño adaptable.
- Estado y Registros consumen la API real: `/api/info`, `/api/health` y
  `/api/records`. El frontend no usa datos simulados ni activa simulación ante
  fallos.
- Desarrollo con proxy `/api/**` hacia el alias `api`; rutas relativas y
  versión de interfaz generada desde `package.json`.
- Panel 0.2.0 desplegado y verificado en `dev` en Linux. Chromium comprobó los
  12 pasos, la escritura y la persistencia del testigo al actualizar la web
  y la API. El plan posterior de Terraform devolvió `0` (sin cambios).
  [Validaciones y evidencias](docs/pruebas.md).
- Backend con `/api/info`, `/api/health` y `/api/records`, pool PostgreSQL,
  configuración `DB_*` y migraciones versionadas implementados y validados con
  PostgreSQL 17 real. Dockerfiles, imágenes y NGINX implementados y
  verificados.
- Terraform (módulos network, database y app), workspaces dev/prod y scripts
  de construcción, despliegue, smoke test y destrucción implementados y
  verificados en Windows con Docker Desktop (IMP-011). Pruebas PI-01 a PI-19
  aprobadas (PI-18, sin internet, en simulación).
- `/api/info` sigue disponible y `/api/health` responde 503 cuando PostgreSQL
  no está accesible.
- La imagen NGINX final proxifica `/api` y `/api/` hacia `api:3000`. El modo
  sin backend con 404 JSON `API_NOT_CONFIGURED` queda como decisión documental
  separada; si la API configurada falla, NGINX devuelve 502/504 JSON.

## Deuda de seguridad pendiente

`npm audit` del frontend mantiene 16 alertas moderadas en dependencias de
desarrollo (`glob` y `minimatch`) que llegan por Angular CLI 21. No están
corregidas y no se silencian. El detalle, la cadena afectada y las condiciones
de revisión están en `BITACORA.md` (IMP-003).

El backend incorpora 3 alertas moderadas en dependencias de
desarrollo/migración (`node-pg-migrate`, `glob` y `minimatch`), registradas
por separado. El runtime de la API no requiere `node-pg-migrate`.
`npm audit --omit=dev` da 0 en el alcance auditado; eso no corrige las CVE ni
sustituye la auditoría completa.

## Prerrequisitos

- Docker Engine o Docker Desktop operativo y acceso al daemon local por
  socket Unix o canal `npipe` de Docker Desktop.
- Soporte de cgroups v2 para aplicar límites de CPU, memoria y PIDs.
- Bash 4+ y utilidades GNU (`timeout`, `sha256sum`, `sort`, `find`, `xargs`,
  `cut`, `grep`, `sed`; en Windows, Git Bash).
- Terraform >= 1.9 y < 2.0 y `curl` para el despliegue.
- `jq` para `plan.sh --panel` y su suite aislada (verificado con 1.8.1).
- Puertos TCP 8080 (dev) y 8081 (prod) libres en `127.0.0.1`.
- Acceso a internet para descargar la imagen y las dependencias
  cuando no estén disponibles localmente.
- No se requiere Node.js, npm ni Angular CLI instalados en el host.
- Puerto TCP 4200 libre en `127.0.0.1` para el servidor de desarrollo.
- Para desarrollar el frontend por separado se necesita
  `app/frontend/node_modules/`; no se requiere para el inicio rápido.

## Frontend dentro de contenedores

Versiones usadas y verificadas:

- Node.js 24.13.1 mediante la imagen `node:24.13.1-bookworm-slim`
  (digest `sha256:a81a03dd965b4052269a57fac857004022b522a4bf06e7a739e25e18bce45af2`).
- Angular CLI 21.2.29 y `@angular/build` 21.2.29.
- Angular 21.2.26, Angular Material 21.2.14, Angular CDK 21.2.14 y
  TypeScript 5.9.3 resueltos por `app/frontend/package-lock.json`.

Ejecutar desde la raíz del repositorio.

La versión de interfaz se genera de forma determinista desde
`app/frontend/package.json` con `npm run generate:version`; los hooks
`prestart`, `prebuild`, `prewatch` y `pretest` regeneran también el catálogo
público con `npm run generate:catalog`. Se montan solo la configuración raíz,
los módulos y los entornos de Terraform en lectura; ambos archivos generados
están ignorados por Git. El proxy de desarrollo está en `app/frontend/proxy.conf.json`
y se aplica por defecto desde `angular.json`: `/api/**` se reenvía a
`http://api:3000` conservando el prefijo; `/api-docs` no se reenvía.

Los comandos siguientes usan el perfil endurecido validado en IMP-005:
usuario no root, `--cap-drop=ALL`, `no-new-privileges`, límites por
contenedor, raíz de solo lectura y `/tmp` en tmpfs. El montaje
`app/frontend` permanece `rw` porque npm y Angular necesitan escribir.
Límites: instalación usa 2 CPU y 2 GiB. Pruebas y servidor de desarrollo usan
4 CPU y 4 GiB porque Angular compila; con 2 GiB `ng test` fue terminado
(exit 137). Compilación usa 4 CPU y 4 GiB; 512 PIDs; swap igual a memoria. En
esta validación `/tmp` quedó con `noexec` por Docker; no se asume como
comportamiento universal.
Estas medidas son compensatorias: no corrigen las alertas de IMP-003. Docker
sigue en modo rootful y `app/frontend` continúa montado `rw`.

Instalación reproducible:

```bash
docker run --rm \
  --user "$(id -u):$(id -g)" \
  --cap-drop=ALL \
  --security-opt=no-new-privileges:true \
  --pids-limit=512 \
  --cpus=2 --memory=2g --memory-swap=2g \
  --read-only \
  --tmpfs /tmp:rw,nosuid,nodev,size=1g,mode=1777 \
  -e HOME=/tmp/ng-home -e npm_config_cache=/tmp/npm-cache \
  -v "$PWD/app/frontend:/app:rw" -w /app \
  node:24.13.1-bookworm-slim@sha256:a81a03dd965b4052269a57fac857004022b522a4bf06e7a739e25e18bce45af2 \
  sh -lc 'mkdir -p "$HOME" "$npm_config_cache" && npm ci'
```

Compilación:

```bash
docker run --rm \
  --user "$(id -u):$(id -g)" \
  --cap-drop=ALL \
  --security-opt=no-new-privileges:true \
  --pids-limit=512 \
  --cpus=4 --memory=4g --memory-swap=4g \
  --read-only \
  --tmpfs /tmp:rw,nosuid,nodev,size=1g,mode=1777 \
  -e HOME=/tmp/ng-home -e npm_config_cache=/tmp/npm-cache \
  -v "$PWD/app/frontend:/app:rw" -w /app \
  -v "$PWD/infra/main.tf:/infra/main.tf:ro" \
  -v "$PWD/infra/modules:/infra/modules:ro" \
  -v "$PWD/infra/environments:/infra/environments:ro" \
  node:24.13.1-bookworm-slim@sha256:a81a03dd965b4052269a57fac857004022b522a4bf06e7a739e25e18bce45af2 \
  sh -lc 'mkdir -p "$HOME" "$npm_config_cache" && npm run build'
```

La salida de compilación queda en
`app/frontend/dist/iac-panel-frontend/browser/`.

### Pruebas unitarias

Ejecución única, sin modo watch (verificada con el perfil endurecido):

```bash
docker run --rm \
  --user "$(id -u):$(id -g)" \
  --cap-drop=ALL \
  --security-opt=no-new-privileges:true \
  --pids-limit=512 \
  --cpus=4 --memory=4g --memory-swap=4g \
  --read-only \
  --tmpfs /tmp:rw,nosuid,nodev,size=1g,mode=1777 \
  -e HOME=/tmp/ng-home -e npm_config_cache=/tmp/npm-cache \
  -e CI=true \
  -v "$PWD/app/frontend:/app:rw" -w /app \
  -v "$PWD/infra/main.tf:/infra/main.tf:ro" \
  -v "$PWD/infra/modules:/infra/modules:ro" \
  -v "$PWD/infra/environments:/infra/environments:ro" \
  node:24.13.1-bookworm-slim@sha256:a81a03dd965b4052269a57fac857004022b522a4bf06e7a739e25e18bce45af2 \
  sh -lc 'mkdir -p "$HOME" "$npm_config_cache" && npm test -- --watch=false'
```

Resultado verificado: 16 archivos y 78 pruebas aprobadas. La compilación de
pruebas requiere el perfil 4 CPU/4 GiB.

### Servidor de desarrollo

Escucha en `0.0.0.0:4200` dentro del contenedor y se publica únicamente en
`127.0.0.1:4200` (verificado con el perfil endurecido):

```bash
docker run --rm --init \
  --user "$(id -u):$(id -g)" \
  --cap-drop=ALL \
  --security-opt=no-new-privileges:true \
  --pids-limit=512 \
  --cpus=4 --memory=4g --memory-swap=4g \
  --read-only \
  --tmpfs /tmp:rw,nosuid,nodev,size=1g,mode=1777 \
  -e HOME=/tmp/ng-home -e npm_config_cache=/tmp/npm-cache \
  -p 127.0.0.1:4200:4200 \
  -v "$PWD/app/frontend:/app:rw" -w /app \
  -v "$PWD/infra/main.tf:/infra/main.tf:ro" \
  -v "$PWD/infra/modules:/infra/modules:ro" \
  -v "$PWD/infra/environments:/infra/environments:ro" \
  node:24.13.1-bookworm-slim@sha256:a81a03dd965b4052269a57fac857004022b522a4bf06e7a739e25e18bce45af2 \
  sh -lc 'mkdir -p "$HOME" "$npm_config_cache" && npm start -- --host 0.0.0.0 --port 4200'
```

Acceso local: `http://127.0.0.1:4200/`. Para detenerlo, usar `Ctrl+C`.

### Entorno integrado de desarrollo

- Red frontend no interna: Angular y API; alias `api`.
- Red backend interna: API y PostgreSQL; alias `postgres`.
- API en ambas redes; PostgreSQL solo en la backend.
- Solo Angular publica `127.0.0.1:4200`. API y PostgreSQL no publican puertos.
- Comando de proxy: `npm start -- --host 0.0.0.0 --port 4200`.
- Las instrucciones completas con nombres únicos y variables están en
  [app/frontend/README.md](app/frontend/README.md).

Resultado verificado: el contenedor escuchó en `0.0.0.0:4200`, el host publicó
solo `127.0.0.1:4200` y la respuesta HTTP fue 200.

Comprobación HTTP: `/`, `/estado`, `/registros` y una ruta desconocida
respondieron 200 con el HTML de la aplicación; `/logo.svg` respondió 200.
El título y `lang="es"` están presentes. Esto no sustituye una validación de
renderizado en navegador.

La validación del perfil endurecido fue por ejecución de comandos y HTTP; no
se repitió la validación visual en navegador con este perfil. La validación
visual de IMP-004 corresponde a aquella ejecución y no se reutiliza como
prueba de este perfil.

Validación manual del usuario (2026-11-05): se aprobaron el renderizado de
Estado, la redirección `/` → `/estado`, la navegación Estado/Registros, el
acceso directo y la recarga de `/registros`, la página 404, la consola sin
errores de la aplicación observados, la red sin solicitudes a `/api`, la
ausencia de recursos externos de la aplicación, la vista de 360 px, el cambio
entre 959 y 960 px, el menú móvil, la navegación por teclado, el foco visible
y el enlace «Saltar al contenido». No se observaron incidencias y no se
tomaron capturas. Esta comprobación no fue ejecutada ni automatizada por el
agente y no verifica NGINX, Terraform ni el despliegue final.

La deuda de seguridad sigue pendiente según `BITACORA.md`.

## Backend (API)

Base Express 5 + TypeScript en `app/backend/`. Implementa `GET /api/info`,
`GET /api/health` con `SELECT 1` real, `GET/POST/DELETE /api/records`,
respuestas JSON para rutas desconocidas, límite JSON de 16 KiB, errores seguros,
pool de PostgreSQL y cierre ordenado ante SIGTERM.

Registros usa SQL parametrizado, UUID generado por el servidor, validación de
tipos y longitudes en puntos de código Unicode, y el listado obtiene `items` y
`total` en una sola consulta. Está integrado con la interfaz.

Variables requeridas: `APP_ENV` (`dev` o `prod`), `APP_VERSION`, `DB_HOST`,
`DB_NAME`, `DB_USER` y `DB_PASSWORD`; `PORT` y `DB_PORT` son opcionales y valen
3000 y 5432. `MIGRATION_DATABASE_URL` se usa solo durante la migración
administrativa; la API no la recibe.

Migraciones SQL en `app/database/migrations/`; el comando es `npm run db:migrate`
desde `app/backend` con las dependencias de migración instaladas. Los
privilegios del rol de aplicación se aplican con
`app/database/scripts/grant-app-privileges.sql`.

Los comandos endurecidos, las pruebas, la migración y la comprobación HTTP en
red Docker dedicada están en [app/backend/README.md](app/backend/README.md).

## Imágenes y NGINX

Imágenes construidas y verificadas para la versión actual:

- `iac-panel-web:0.2.0`, basada en
  `nginx/nginx-unprivileged:1.30.6-alpine3.24-slim@sha256:016193c18ef1ce19dc2229d3305f69af1b05e0bc0e8fe6ee724a58bd305f3855`.
- `iac-panel-api:0.2.0`, con Node 24.13.1 y dependencias de producción.
- `iac-panel-api-migrate:0.2.0`, con `node-pg-migrate` y las migraciones SQL.

Para construirlas con sus metadatos de versión y huella, desde la raíz con
Docker local y las utilidades indicadas: `bash infra/scripts/build-images.sh 0.2.0`.

NGINX escucha en 8080, corre como usuario 101 y usa `SIGQUIT`. El proxy usa el
alias `api:3000`, resolución dinámica de Docker, conserva el prefijo y la query
string, no cachea API y devuelve JSON para fallos de upstream. Las evidencias
están en `docs/Evidencias/IMP-010/`.

## Despliegue con Terraform

Con los [prerrequisitos](#prerrequisitos), ejecuta los comandos desde la
raíz del repositorio. Los scripts previos se verificaron en Windows 11 con
Docker Desktop 29.6.2 y Terraform 1.17.0. En Linux se verificó la actualización
de `dev` de 0.1.0 a 0.2.0 por etapas (`build-images.sh`, `deploy.sh` y
`smoke-test.sh`). La validación integral de `start.sh` sigue pendiente.

```bash
# Inicio en un comando; el plan requiere confirmación
bash infra/scripts/start.sh              # dev: http://127.0.0.1:8080
bash infra/scripts/start.sh prod         # prod: http://127.0.0.1:8081

# Alternativa: ejecutar las etapas por separado
bash infra/scripts/build-images.sh 0.2.0
bash infra/scripts/deploy.sh dev 0.2.0

# Comprobar info, salud y ciclo crear/listar/eliminar un registro temporal
bash infra/scripts/smoke-test.sh dev

# Destruir un entorno (pide escribir su nombre; borra su volumen y datos)
bash infra/scripts/destroy.sh dev
```

- Solo NGINX publica un puerto, en `127.0.0.1`. La API y PostgreSQL no
  publican puertos; la red backend es interna.
- Cada entorno tiene su workspace, su estado local, sus redes, su volumen y
  sus contraseñas (`random_password`). El plan se bloquea si el workspace no
  coincide con el entorno.
- `deploy.sh` no usa `-auto-approve`: muestra el plan y pide confirmación.
- El estado (`infra/terraform.tfstate.d/`) contiene secretos en texto plano y
  no se versiona.
- La versión de `package.json` debe coincidir con la etiqueta que se
  construye.
- Sin internet: conserva `infra/.terraform/` inicializado y las cuatro imágenes
  locales verificadas. En Linux se probó hasta el plan con la CLI sin red.

El detalle de módulos, variables y operación está en
[docs/despliegue.md](docs/despliegue.md); los resultados y evidencias, en
[docs/pruebas.md](docs/pruebas.md) y `docs/Evidencias/IMP-011/`.

## Estructura

- `app/frontend/`: aplicación Angular.
- `app/backend/`: API Express.
- `app/database/`: migraciones SQL y script administrativo de privilegios.
- `app/nginx/`: configuración de NGINX y proxy de API.
- `docs/`: documentación técnica, evidencias, informe y material de defensa.
- `infra/`: Terraform (módulos, entornos) y scripts de despliegue.

## Documentación

- [Requerimientos](docs/requerimientos.md)
- [Arquitectura](docs/arquitectura.md)
- [Despliegue](docs/despliegue.md)
- [Pruebas](docs/pruebas.md)
- Informe académico: [PDF para imprimir](docs/Informe/Informe-Proyecto-Final.pdf) ·
  [Word editable](docs/Informe/Informe-Proyecto-Final.docx) ·
  [Texto](docs/Informe/informe-proyecto.md) · [Diagramas](docs/Diagramas/)
- Guion de defensa: [PDF de dos páginas](docs/Defensa/guion-demo.pdf) ·
  [Recorrido y comandos](docs/Defensa/guion-demo.md)
