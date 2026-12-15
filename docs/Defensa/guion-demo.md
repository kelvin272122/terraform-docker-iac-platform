# Guion de defensa · Panel de verificación IaC

**Pregunta de apertura:** «Si mañana cambiamos la aplicación, ¿cómo sabemos qué se va a reemplazar y si los datos seguirán allí? Vamos a responder con un plan de Terraform y un registro de PostgreSQL».

Recorrido sugerido: **7 minutos**, ajustable al tiempo disponible. Los números de paso corresponden al botón **Demostración** de la versión 0.2.0. Podemos repartir los bloques entre integrantes sin cambiar de equipo ni de pestaña.

## Antes de presentar

- Usar el equipo con Docker activo, Terraform inicializado, las imágenes locales, Bash, `curl`, `jq` y `dev` ya desplegado. Revisar los [requisitos de preparación](../../README.md#inicio-rápido) antes de la defensa.
- Abrir una terminal en la **raíz del repositorio** y el navegador en <http://127.0.0.1:8080/estado>. Mantener el mismo origen y la misma pestaña para conservar el testigo y la referencia.
- Dejar abierto el [informe en PDF](../Informe/Informe-Proyecto-Final.pdf) en las páginas **11 y 12**. Las figuras 7 a 9 son evidencias previas. La prueba con el equipo y Docker completamente desconectados de internet sigue pendiente.
- Ensayar el recorrido con el proyector. Dentro de la presentación, usar las flechas o **Siguiente**, el botón de pantalla completa y `Esc` para salir.

## 1. De los archivos al entorno · 0:00–1:20 · Pasos 1–4

Desde la raíz:

```bash
bash infra/scripts/status.sh dev
```

**Mostrar:** `OPERATIVO`, tres contenedores sanos, dos redes, un volumen, nueve recursos administrados y tres fuentes de datos. En el navegador, pulsar **Demostración**, avanzar a los recursos y señalar `network`, `database` y `app`.

**Decir:** «Terraform lee el estado deseado en HCL y utiliza el proveedor de Docker para administrar los recursos locales. El módulo raíz conecta los tres módulos y verifica que las variables correspondan al entorno. Las imágenes se preparan antes; Terraform las consulta. El panel nos ayuda a interpretar los resultados».

## 2. Seguir una solicitud · 1:20–2:20 · Pasos 5–7

**Mostrar:** el mapa y las dos redes. Pulsar **Actualizar** en el paso 7.

**Decir:** «Angular se ejecuta en el navegador. Solo NGINX publica un puerto local, el 8080. La API comparte una red con NGINX y otra con PostgreSQL. El mapa muestra el diseño. El estado de la base viene de una consulta real, `SELECT 1`. Si la API no responde, no sabemos todavía si PostgreSQL está caído».

## 3. Identificar un dato · 2:20–3:30 · Paso 8

1. Pulsar **Ir a Registros**. Crear un registro con el título «Defensa IaC» y una descripción breve que lo distinga.
2. En la fila recién creada, pulsar **Marcar como testigo** y **Comprobar persistencia**. Señalar el UUID.
3. Pulsar **Volver a la demostración**. Esperar la confirmación del UUID y pulsar **Guardar referencia**. Si ya existe una referencia de ensayo, comprobar que se está en `dev` antes de reemplazarla.

**Decir:** «Dos registros pueden compartir el título. Por eso guardamos el UUID. La referencia queda en esta pestaña y la fila está en PostgreSQL. Al comprobarla, el navegador vuelve a consultar la API».

## 4. Hacer una predicción y comprobarla · 3:30–5:30 · Pasos 9–11

**Paso 9.** Desde la raíz, ejecutar:

```bash
bash infra/scripts/plan.sh dev --panel
```

Pegar únicamente la línea JSON del resumen en **Resumen de Terraform** y pulsar **Visualizar plan**. En un entorno estable esperamos cero acciones, aunque aparezcan diferencias de refresco.

**Paso 10.** Preguntar: «Si cambiáramos el puerto de entrada, ¿tendríamos que recrear la base de datos?». Comprobar que aparece `8090` y ejecutar por separado:

```bash
bash infra/scripts/plan.sh dev --port 8090 --panel
```

Importar el nuevo resumen. En la prueba de `dev` 0.2.0 el único cambio propuesto fue reemplazar `module.app.docker_container.web`. Un reemplazo cuenta como una creación y una destrucción. La página sigue en **8080**.

**Paso 11.** Volver a calcular e importar el primer plan, sin `--port`. Explicar: «El cambio de puerto fue una propuesta nuestra. Una desviación sería, por ejemplo, que faltara un contenedor declarado. En una prueba anterior Terraform detectó la API ausente y propuso crearla». [Evidencia PI-12 y PI-13](../Evidencias/IMP-011/pi12-13-drift-recuperacion.txt).

Los códigos del script son `0` sin cambios, `1` error y `2` cambios propuestos. Si el resultado difiere, explicar lo observado. Esta demostración no requiere aplicar un plan ni destruir recursos.

## 5. Antes y después · 5:30–6:30 · Paso 12

**Mostrar:** pulsar **Actualizar** y comparar la referencia y el UUID del registro. Como solo se calcularon planes, esperamos la misma instancia. Abrir la [comparación de la actualización real](../Evidencias/IMP-015/comparacion.png) o la figura 9 del informe.

**Decir:** «Esta captura corresponde a la actualización de 0.1.0 a 0.2.0. El plan aplicado reemplazó la web y la API. Cambió el identificador de la API y encontramos el mismo UUID. La referencia se tomó con la interfaz nueva conectada a la API anterior. Por eso la fila de interfaz muestra 0.2.0 en ambas columnas».

## 6. Cierre grupal · 6:30–7:00

«Como futuros ingenieros en informática, queremos poder explicar un cambio antes de hacerlo y demostrar su resultado después. En un proyecto personal eso nos ayuda a reconstruir el entorno. En un equipo de trabajo, permite coordinar una actualización y proteger los datos. En la nube también tendremos que tomar decisiones sobre permisos, disponibilidad y costos».

Al terminar, pulsar **Finalizar**. En **Registros**, comprobar el UUID antes de quitar la marca y eliminar solo el registro de la presentación. La eliminación es definitiva. Quitar la referencia de ensayo en **Comparar**.

## Si algo falla

| Situación | Cómo responder |
|---|---|
| El entorno no figura como operativo | Mostrar el diagnóstico de `status.sh dev`. Usar las [capturas](../Evidencias/IMP-015/) e identificarlas como evidencia previa. |
| Falla `jq` o se rechaza el resumen | Mostrar `bash infra/scripts/plan.sh dev` en la terminal. Para el panel usar solo JSON de `--panel`, nunca el estado o el plan completo. |
| Se perdió la referencia al cambiar de pestaña | Regresar a la original o guardar otra referencia. La pérdida de la marca no demuestra pérdida del registro. |
| Queda poco tiempo | Mostrar Estado, importar el plan estable y el de puerto, y cerrar con la figura 9. |

## Tres preguntas probables

- **¿Por qué usar Terraform si Docker ya crea contenedores?** Docker los ejecuta. Terraform describe el conjunto de recursos y sus dependencias, mantiene estado y anticipa qué debe cambiar.
- **¿Un volumen equivale a una copia de seguridad?** No. Puede sobrevivir al contenedor, pero si se destruye el entorno completo también se elimina su volumen. Se necesita una copia independiente para recuperar datos perdidos.
- **¿Dónde está la nube?** El despliegue es local. Practicamos aprovisionamiento declarativo, separación de redes y persistencia. En una nube pública se adaptarían los recursos y el proveedor, además de definir permisos, costos y recuperación.
