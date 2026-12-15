# Implementación de una infraestructura como código en un entorno local mediante Terraform y Docker

**Despliegue y verificación de una aplicación web de tres capas**

Ingeniería en Informática · Computación en la Nube

Panel de verificación IaC · Versión 0.2.0

15 de diciembre de 2026

Universidad, facultad o escuela, docente, sección, integrantes y ciudad: Pendiente de definir.

---

## Resumen

¿Cómo comprobamos que, al actualizar una aplicación, sus datos siguen disponibles? Para responder, desplegamos el **Panel de verificación IaC** con Terraform y Docker en un equipo local. Definimos dos redes, tres contenedores y un volumen independiente para PostgreSQL. Antes de actualizar la web y la API, guardamos el identificador de un registro. Después, la aplicación reconoció otra instancia de la API y encontró el mismo registro. Al repetir el plan, Terraform no propuso acciones. El ejercicio nos permitió distinguir tres preguntas: qué infraestructura declaramos, qué servicios responden y qué información se conserva.

**Palabras clave:** infraestructura como código, Terraform, Docker, persistencia, nube.

---

## 1. Preliminares

#### Introducción

Una página puede abrir correctamente aunque su base de datos no esté disponible. También puede ocurrir que dos instalaciones de la misma aplicación se comporten de forma distinta porque alguien cambió un puerto o conectó un servicio a otra red. Para entender esas diferencias necesitamos conocer tanto el programa como el entorno donde se ejecuta.

Construimos el Panel de verificación IaC para observar esa relación. Desde una interfaz en Angular 21 consultamos una API desarrollada con Express 5 que guarda los registros en PostgreSQL 17. NGINX sirve la interfaz y dirige las solicitudes a la API. El panel permite comprobar si un registro sigue en el listado después de actualizar la aplicación.

#### Planteamiento del problema

Cuando la configuración depende de una secuencia de pasos manuales, reproducir una instalación exige recordar qué se hizo y en qué orden. Al actualizar el sistema aparece una preocupación adicional: distinguir los componentes que se pueden reemplazar de aquellos que contienen información que debemos conservar.

> ¿Cómo desplegar de manera repetible una aplicación de tres capas y verificar, antes y después de un cambio, qué componentes se modifican y qué datos permanecen?

#### Justificación y alcance

Elegimos Terraform local para poder revisar las decisiones de infraestructura en archivos de texto y contrastarlas con recursos reales de Docker. El laboratorio permite experimentar en un solo equipo, sin contratar servicios externos. El acceso se limita al equipo anfitrión y se utilizan datos de demostración. El proyecto no ofrece autenticación, redundancia ni alta disponibilidad.

---

## 2. Objetivos

#### Objetivo general

Implementar una infraestructura como código en un entorno local mediante Terraform y Docker para automatizar el despliegue de una aplicación web de tres capas y verificar su configuración, disponibilidad y persistencia ante cambios controlados.

#### Objetivos específicos

Definimos una comprobación para cada objetivo. De este modo, el resultado puede evaluarse con el código, el plan de Terraform o una operación de la aplicación.

| Objetivo específico | Criterio de verificación |
|---|---|
| Organizar la infraestructura en módulos reutilizables. | Identificar en el código las redes, la base de datos y los servicios de aplicación que administra cada módulo. |
| Separar los entornos de desarrollo y producción local. | Verificar que cada entorno tenga su propio estado, nombres, puerto de acceso y volumen. |
| Limitar la exposición de los servicios. | Comprobar que solo NGINX publique un puerto y que PostgreSQL pertenezca únicamente a la red interna. |
| Verificar la disponibilidad de extremo a extremo. | Consultar la API, ejecutar una comprobación de la base de datos y completar un ciclo de creación, lectura y eliminación. |
| Evaluar la persistencia al actualizar la aplicación. | Comparar la instancia de la API y buscar el identificador del mismo registro después del reemplazo. |
| Comprobar la idempotencia y detectar desviaciones. | Repetir el plan sin cambiar las entradas y contrastarlo con un cambio de puerto y con la ausencia de un recurso. |

*Tabla 1. Objetivos y criterios de verificación. Fuente: elaboración propia.*

---

## 3. Temas seleccionados por el grupo

#### Computación en la nube e infraestructura local

El NIST define la computación en la nube como un modelo de acceso por red, bajo demanda, a un conjunto compartido de recursos configurables que pueden aprovisionarse y liberarse rápidamente [1]. Una característica importante para quien desarrolla software es poder solicitar capacidad de cómputo, redes y almacenamiento cuando los necesita.

Nuestro laboratorio usa la capacidad de un solo equipo. Lo que practicamos en él es la forma de describir, aprovisionar y verificar recursos. En una nube pública tendríamos que decidir también la región, los permisos de cada identidad, la capacidad contratada y el costo de mantener los servicios activos.

#### Infraestructura como código

La infraestructura como código (IaC, por sus siglas en inglés) permite versionar y revisar la configuración igual que el código de una aplicación. En un procedimiento imperativo indicaríamos cómo crear una red y conectar cada servicio paso a paso. Con Terraform declaramos el resultado deseado. El proveedor consulta los recursos existentes y Terraform calcula qué debe cambiar [2].

| Decisión | Configuración manual | En nuestro proyecto |
|---|---|---|
| Cambiar un puerto | Modificar la publicación y probar el acceso. | Proponer otro valor y examinar el plan antes de aplicarlo. |
| Preparar otro entorno | Repetir la instalación y recordar sus diferencias. | Reutilizar módulos con variables y estados separados. |
| Revisar una actualización | Comparar las instalaciones una vez modificadas. | Revisar el código y el alcance del cambio antes de autorizarlo. |

*Tabla 2. Dos formas de abordar las mismas tareas. Fuente: elaboración propia.*

---

### Terraform, Docker y el estado

#### Del archivo de configuración al recurso

Escribimos la configuración de Terraform en HCL (*HashiCorp Configuration Language*). En ella declaramos recursos, agrupamos definiciones relacionadas en módulos y usamos variables para las diferencias entre entornos. El proveedor de Docker comunica Terraform con el motor local; el proveedor `random` genera las dos contraseñas de cada entorno [2, 7].

En `infra/modules/app/main.tf`, la variable `host_port` permite elegir el puerto local sin cambiar el puerto en el que escucha NGINX.

```hcl
ports {
  internal = 8080
  external = var.host_port
  ip       = "127.0.0.1"
}
```

#### Imágenes, contenedores y volúmenes

Una imagen reúne lo necesario para ejecutar un servicio. Un contenedor es una instancia de esa imagen. Construimos las imágenes de la aplicación antes de desplegarla y usamos su identidad para determinar cuándo corresponde reemplazar un contenedor. PostgreSQL guarda los datos en un volumen independiente, cuyo ciclo de vida puede superar al del contenedor [5].

#### ¿Qué guarda Terraform?

El estado vincula los recursos declarados con los objetos que administra Terraform. Cada espacio de trabajo, o *workspace*, mantiene su propio estado [3]. En nuestro proyecto, ese archivo local contiene credenciales y se excluye del repositorio. Para mostrar resultados en el panel usamos un resumen del plan que solo incluye campos públicos.

Los registros del panel se guardan en PostgreSQL. Aunque conservemos el estado de Terraform, necesitaríamos una copia de seguridad de la base de datos para recuperar una fila eliminada.

---

## 4. Diagramas de la infraestructura

#### Arquitectura de la aplicación

Cuando creamos un registro, Angular envía una solicitud a NGINX. Este la reenvía a la API, que valida el contenido, genera un identificador único (UUID) y solicita la inserción. La respuesta permite identificar la fila incluso si se repite el título.

![Recorrido de una escritura desde el navegador hasta PostgreSQL.](../Diagramas/arquitectura-general.svg)

*Figura 1. Solicitud de creación y respuesta HTTP 201. Fuente: elaboración propia.*

#### Distribución de las redes Docker

![Red frontend y red backend interna con la API en ambas.](../Diagramas/redes-docker.svg)

*Figura 2. Topología del entorno dev y montaje del volumen. Fuente: elaboración propia.*

Las redes de tipo puente permiten resolver servicios por nombre [6]. NGINX y PostgreSQL no comparten una red. La API participa en ambas y es el único servicio de la aplicación que consulta la base de datos.

---

### Organización de los módulos

El módulo raíz de Terraform conecta las salidas de un módulo con las entradas de otro. Por ejemplo, `network` entrega el nombre de la red interna a `database` y a `app`. Esta relación expresa una dependencia de infraestructura; las solicitudes de los usuarios siguen el recorrido de la figura 1.

![Distribución de los nueve recursos entre la raíz y los módulos.](../Diagramas/infraestructura-terraform.svg)

*Figura 3. Recursos por entorno. Fuente: elaboración propia a partir de infra/main.tf y sus módulos.*

#### Una configuración, dos entornos

| Entorno local | Variables | Acceso web | Volumen |
|---|---|---|---|
| Desarrollo | `dev.tfvars` | 127.0.0.1:8080 | iac-panel-dev-pgdata |
| Producción | `prod.tfvars` | 127.0.0.1:8081 | iac-panel-prod-pgdata |

*Tabla 3. Parámetros declarados para dev y prod. Fuente: configuración del proyecto [7].*

Una precondición impide combinar el espacio de trabajo de un entorno con las variables del otro. Los tres contenedores utilizan imágenes que Terraform consulta como fuentes de datos. Por eso se cuentan nueve recursos administrados y tres fuentes, en lugar de doce recursos.

---

### Ciclo de vida del despliegue

Preparamos las imágenes con `build-images.sh`. Después, `deploy.sh` calcula el plan, pide confirmación y aplica el plan revisado [4]. Una vez disponible PostgreSQL, el script ejecuta las migraciones, asigna permisos y comprueba la salud de la aplicación a través de NGINX.

![Secuencia de preparación, planificación, aplicación y verificación.](../Diagramas/ciclo-vida-infraestructura.svg)

*Figura 4. Flujo de despliegue. Fuente: elaboración propia a partir de los scripts del proyecto [7].*

#### Idempotencia y desviaciones

Al repetir el plan con las mismas entradas en un entorno estable esperamos cero acciones. Este resultado aporta evidencia de idempotencia. Si alguien modifica un recurso fuera de Terraform, puede aparecer una desviación (*drift*) entre lo declarado y lo existente.

En una prueba anterior en Windows, retiramos manualmente la API de desarrollo. NGINX respondió con HTTP 504 y Terraform propuso crear solo el contenedor ausente. Tras aplicar el plan, la consulta de salud respondió con HTTP 200 y el siguiente plan quedó sin cambios [8].

La eliminación completa del entorno tiene otra consecuencia: incluye el volumen y sus datos. Por eso la demostración en vivo utiliza planes de consulta y conserva la infraestructura desplegada.

---

## 5. Impresiones del panel

#### ¿Qué está funcionando?

El panel desplegado en Linux muestra las versiones de la interfaz y de la API. Al pulsar **Actualizar**, consulta la información del entorno y la salud de los servicios. La API comprueba la conexión con PostgreSQL mediante `SELECT 1`.

![Estado de la interfaz, la API y PostgreSQL en dev.](../Evidencias/IMP-015/estado.png)

*Figura 5. Panel 0.2.0 en dev. Fuente: captura propia del despliegue en Linux [7].*

#### ¿Dónde está declarado?

![Extracto del recurso que declara el volumen de PostgreSQL.](../Evidencias/IMP-015/recursos.png)

*Figura 6. Recurso docker_volume.data en el módulo database. Fuente: detalle del explorador HCL [7].*

El explorador muestra extractos de HCL incluidos al compilar. El mapa ilustra lo declarado; las consultas HTTP comprueban qué servicios responden.

---

### El efecto de cambiar un puerto

Primero calculamos el plan sobre el entorno actualizado. Terraform informó dos diferencias al refrescar el estado de los contenedores, pero no propuso crear, modificar ni destruir recursos. El código de salida fue `0`.

![Plan estable sin acciones propuestas.](../Evidencias/IMP-015/plan-estable.png)

*Figura 7. Plan posterior al despliegue: cero acciones. Fuente: resumen importado en el panel [7].*

Después propusimos el puerto 8090 en lugar del 8080. El plan devolvió `2` y señaló únicamente al contenedor web. El reemplazo de un recurso se contabiliza como una creación y una destrucción [4].

![Propuesta de cambio a 8090 con NGINX como único componente afectado.](../Evidencias/IMP-015/plan-puerto.png)

*Figura 8. Cambio de 8080 a 8090: reemplazo de la web. Fuente: resumen importado en el panel [7].*

El puerto de acceso siguió siendo **8080**. El panel recibió el resumen de un plan calculado en la terminal y no ejecutó ninguna modificación.

---

### Una nueva instancia, el mismo registro

Antes de actualizar el entorno de desarrollo de 0.1.0 a 0.2.0, creamos un registro testigo. Para guardar la referencia utilizamos la interfaz nueva con la API anterior. Por eso la tabla muestra la misma versión de interfaz en las dos columnas.

![Comparación del identificador de la API y del UUID del testigo tras el despliegue.](../Evidencias/IMP-015/comparacion.png)

*Figura 9. Cambio de instancia y verificación del UUID. Fuente: detalle de la comparación real en dev [7].*

Terraform reemplazó la web y la API. PostgreSQL, las redes y el volumen se conservaron. Tras recargar, encontramos el mismo UUID. Retiramos el testigo temporal y comprobamos que el listado original permanecía íntegro.

#### Resultados de las pruebas

| Verificación | Resultado | Qué se comprobó |
|---|---|---|
| Interfaz Angular | 78 de 78 | Componentes, formularios, planes y comparación. |
| API Express | 130 de 130 | 116 pruebas unitarias y 14 con PostgreSQL descartable. |
| Infraestructura | 7 de 7 suites | Scripts con dependencias simuladas para las pruebas. |
| Prueba integrada en dev | 7 de 7 | Acceso, salud, creación, lectura y eliminación reales. |

*Tabla 4. Validaciones del 14 de diciembre de 2026. Fuente: registro de pruebas de la versión 0.2.0 [7].*

---

## 6. Conclusiones grupales

#### Lo que comprobamos con nuestra aplicación

El momento que mejor resume nuestro trabajo fue volver a buscar el registro testigo después de actualizar el Panel de verificación IaC. La API tenía un identificador de instancia distinto y el registro conservaba el mismo UUID. Al contrastar esos datos con el plan aplicado, pudimos explicar qué había cambiado: Terraform reemplazó la web y la API, mientras PostgreSQL siguió utilizando el mismo volumen.

Esta prueba nos ayudó a precisar qué entendemos por persistencia. En la actualización de diciembre mantuvimos el contenedor de la base de datos. En noviembre habíamos hecho una prueba distinta: recreamos PostgreSQL, volvimos a montar su volumen y recuperamos el registro de aquella prueba [8]. Así entendimos por qué, al revisar un plan, debemos prestar especial atención a cualquier acción sobre el volumen.

#### Cómo cambió nuestra manera de resolver problemas

Al trabajar en el panel aprendimos a formular preguntas más precisas. Si la interfaz abre, sabemos que NGINX pudo entregarla. Si la API responde, podemos consultar su versión. Solo al comprobar la base de datos y recuperar el registro tenemos evidencia de que el dato sigue accesible. Esta manera de razonar nos ayuda a localizar una falla antes de intentar corregirla.

#### Lo que nos llevamos a nuestros proyectos personales

En lo personal, valoramos la autonomía que nos da poder reconstruir un entorno. Si cambiamos de equipo o retomamos una idea después de varios meses, podemos consultar los archivos para recordar qué servicios necesitamos, cómo se conectan y dónde guardan los datos. También sabemos qué debemos respaldar antes de mover el proyecto.

Esto cambia nuestra forma de aprender. Podemos plantear una pregunta pequeña, como qué ocurriría al cambiar un puerto, hacer una predicción y contrastarla con el plan. Si el resultado nos sorprende, tenemos un punto concreto desde el cual investigar antes de modificar el sistema.

---

### Nuestra formación como ingenieros

#### En el trabajo con otros profesionales

Como futuros ingenieros en informática, necesitamos explicar cómo una decisión técnica afecta a las personas que usan un sistema. El ejercicio del puerto nos da un ejemplo concreto. Antes de cambiarlo podemos señalar qué servicio se reemplazaría, qué dirección tendrían que usar los usuarios y cómo verificaríamos el acceso. Esa información permite acordar el cambio con quienes desarrollan, prueban y mantienen la aplicación.

Cuando nos toque revisar el trabajo de un compañero, podremos preguntar por qué un servicio necesita determinada conexión o advertir que un cambio afecta al almacenamiento. Estas competencias nos sirven al desarrollar software y nos preparan para trabajar en equipos de operaciones, arquitectura y DevOps.

#### De un laboratorio local a la nube

Si nos encargaran publicar el panel en AWS, Azure o Google Cloud, tendríamos que revisar una decisión que aquí fue sencilla: quién puede entrar. En el laboratorio solo accedemos desde nuestro equipo. Para atender a usuarios por internet necesitaríamos definir identidades, permisos y una forma segura de acceso antes de exponer el servicio.

También tendríamos que preguntar cuánto tiempo de interrupción es aceptable y cuánto podemos gastar cada mes. Para un emprendimiento propio, aprender a estimar ese costo y a retirar recursos que ya no usamos puede determinar si podemos sostener el servicio. El laboratorio nos dio criterios para comparar opciones; la elección final exigiría probar el diseño con el proveedor elegido.

#### Nuestro criterio para futuros proyectos

Queremos incorporar desde el inicio de cada proyecto tres hábitos: describir cómo se despliega, revisar qué cambiará y comprobar qué se conservó. En nuestra formación, esto vincula programación, redes, sistemas operativos y bases de datos con una responsabilidad profesional concreta: entregar una solución que otra persona pueda entender, mantener y recuperar.

---

## 7. Demo funcional

La demostración parte de `dev` desplegado en la versión 0.2.0. Se necesita Docker activo, Terraform inicializado, las imágenes locales y `jq` para generar los resúmenes. Los comandos se ejecutan desde la raíz del repositorio.

#### 1. Comprobar el entorno

```bash
bash infra/scripts/status.sh dev
```

Esperamos el resultado `OPERATIVO`. Abrimos **http://127.0.0.1:8080/estado**, pulsamos **Demostración** y seguimos el recorrido del navegador a PostgreSQL. En el explorador identificamos dónde se declara el volumen.

#### 2. Seguir un registro

En el paso 8 pulsamos **Ir a Registros**, creamos un registro, lo marcamos como testigo y pulsamos **Comprobar persistencia**. Volvemos a la demostración en la misma pestaña y, al confirmar el UUID, pulsamos **Guardar referencia**.

#### 3. Comparar dos planes

```bash
bash infra/scripts/plan.sh dev --panel
bash infra/scripts/plan.sh dev --port 8090 --panel
```

En el paso 9 pegamos el primer resumen y pulsamos **Visualizar plan**. En el paso 10 aparece el puerto 8090 e importamos el segundo resumen. Esperamos que solo se proponga reemplazar la web. En el paso 11 repetimos el primer plan. El acceso sigue en 8080.

#### 4. Interpretar la comparación

En el paso 12 pulsamos **Actualizar**. Esperamos encontrar el mismo UUID y la misma instancia, pues solo calculamos planes. Mostramos la figura 9 para explicar la actualización real anterior. Al terminar retiramos únicamente el registro creado durante la demostración.

---

## Referencias y fuentes del proyecto

#### Documentación técnica

[1] Mell, P. y Grance, T. (2011). *The NIST Definition of Cloud Computing*. NIST Special Publication 800-145. National Institute of Standards and Technology.

<https://doi.org/10.6028/NIST.SP.800-145>

[2] HashiCorp. (s. f.). *What is Terraform?* HashiCorp Developer.

<https://developer.hashicorp.com/terraform/intro>

[3] HashiCorp. (s. f.). *Workspaces*. Terraform Language.

<https://developer.hashicorp.com/terraform/language/state/workspaces>

[4] HashiCorp. (s. f.). *terraform plan command*. Terraform CLI.

<https://developer.hashicorp.com/terraform/cli/commands/plan>

[5] Docker. (s. f.). *Volumes*. Docker Engine.

<https://docs.docker.com/engine/storage/volumes/>

[6] Docker. (s. f.). *Bridge network driver*. Docker Engine.

<https://docs.docker.com/engine/network/drivers/bridge/>

#### Fuentes de elaboración propia

[7] Equipo del proyecto. (2026). *Panel de verificación IaC*, versión 0.2.0. Código, [arquitectura](../arquitectura.md), [resultados de pruebas](../pruebas.md) y [capturas de la actualización en Linux](../Evidencias/IMP-015/) del 14 de diciembre. Repositorio del proyecto:

<https://github.com/kelvin272122/terraform-docker-iac-platform>

[8] Equipo del proyecto. (2026). *Pruebas de infraestructura en Windows*, 8 de noviembre. [PI-06: recreación de PostgreSQL con el volumen existente](../Evidencias/IMP-011/pi06-recrear-bd-volumen.txt) y [PI-12 y PI-13: detección y recuperación de la API](../Evidencias/IMP-011/pi12-13-drift-recuperacion.txt). Archivo del proyecto: `docs/Evidencias/IMP-011/`.
