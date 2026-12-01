# Entrega — Laboratorio 15: PagosYA y despliegue

**Estudiante:** Austin Bernal (8-1017-760)  
**Fecha de ejecución local:** 2026-12-01 (CachyOS, Docker Engine 29.9.3, Compose v2 5.7.0)
**Entorno:** CachyOS Linux, Bash

## 1. Bitácora de la práctica

El tag por defecto del script es el hash corto de siete caracteres del commit actual; también puede pasarse explícitamente. Registra el valor real de cada ejecución.

| Paso | Acción y comando | Resultado/evidencia de esta ejecución |
|---|---|---|
| 0 | Iniciar registry: `docker run -d --name registry -p 127.0.0.1:5000:5000 registry:2` | Iniciado; ID `9bbb40b050aa`, estado `Up`, publicado en `127.0.0.1:5000->5000/tcp`. |
| 1 | Elegir tags | Bueno: `lab15-v1-3ffa9d5`; bueno final verificado: `lab15-v1b-3ffa9d5`; fallo manual: `lab15-v2-puerto9000`; fallo del script: `lab15-script-falla-2`. |
| 2 | Construir imagen con `APP_VERSION` | Build correcto; imagen buena final publicada con digest `sha256:8b33836bc8387b16954e4896de093d4b08b50eb8a987f5fcefdd4138a8bad0f5`. |
| 3 | Verificar versión horneada: `docker run --rm ... cat /app/VERSION` | Imprimió `lab15-v1b-3ffa9d5`. Se verificó también que la app sana escucha en el puerto interno 8000. |
| 4 | Publicar y listar | Catálogo: `{"repositories":["pagosya-api"]}`. Tags al terminar: `lab15-v1-3ffa9d5`, `lab15-v2-puerto9000`, `lab15-v1b-3ffa9d5`, `lab15-script-falla-2`. |
| 5 | Desplegar explícitamente con Compose | Contenedor `laboratorio-15-devops-despliegue-api-1`; `8000/tcp -> 0.0.0.0:8080` y `[::]:8080`. `ss` mostró el registry en `127.0.0.1:5000` y la app en `0.0.0.0:8080`. |
| 6 | Smoke test verde | `PagosYA api lab15-v1b-3ffa9d5`; `/health` respondió `ok`. |
| 7 | Guardar versión buena | `.last-good`: `lab15-v1b-3ffa9d5`. |
| 8 | Desplegar la app que escucha en 9000, conservando el mapeo a 8000 | Smoke fallido: `curl` exit `56`, HTTP `000`, `Recv failure: Connection reset by peer`. `docker port` confirmó que el host 8080 sigue mapeando al 8000 interno. |
| 9 | Rollback manual cronometrado hasta que el smoke confirmó la versión previa | `compose up` + smoke: **1,143 ms**. Volvió `PagosYA api lab15-v1-3ffa9d5`. |
| 10 | Listar tags | Registry conservó ambos escenarios fallidos junto a las versiones buenas; salida completa en `evidencias/ejecucion-local.txt`. |

La automatización del paso 11 está en [`deploy.sh`](deploy.sh). Desde esta carpeta, con el registry local activo:

```bash
chmod +x deploy.sh
./deploy.sh v1
cat .last-good
```

`deploy.sh lab15-v1b-3ffa9d5` terminó en verde con código `0`. Luego se cambió temporalmente el listener de `app/app.py` a 9000 y se ejecutó `deploy.sh lab15-script-falla-2`: smoke fallido, rollback a `lab15-v1b-3ffa9d5` confirmado por el script y código de salida `1`. Se restauró `app.py`; al terminar, `/` sirve `PagosYA api lab15-v1b-3ffa9d5` y `/health` responde `ok`.

Durante la práctica hubo dos errores observados y corregidos: el primer `curl` inmediato tras `compose up` llegó antes de que la API estuviera lista (reset transitorio; al esperar disponibilidad el smoke pasó), y una capa reutilizada en una reconstrucción apuntó un tag bueno a la app con puerto 9000. Se cambió `deploy.sh` para construir sin caché, se validó de nuevo y se volvió a publicar `lab15-v1-3ffa9d5` desde la imagen buena. La bitácora conserva las salidas iniciales y las pruebas corregidas.

## 2. Mapa de los cinco flujos de red

| Flujo | Origen → destino | Puerto/protocolo | Si se bloquea |
|---|---|---|---|
| Código | Host del desarrollador → Git remoto | TCP 22 (SSH) o 443 (HTTPS) | No se puede obtener/publicar el commit. |
| Push | Docker Engine local → registry local | TCP 5000, publicado en `127.0.0.1` | La imagen no llega al registry. |
| Pull | Docker Engine/Compose → registry local | TCP 5000 | Compose no puede obtener el tag que debe desplegar. |
| Servicio | Cliente/curl → host → contenedor PagosYA | TCP 8080 → 8000; publicación Docker/DNAT | Conexión rechazada/reset; detrás de proxy puede verse como 502. |
| Interno | API → servicio de base de datos `db` | TCP 5432 y DNS interno de Compose | La aplicación falla si intenta conectarse. Este laboratorio no levanta una base de datos; es un flujo contextual. |

El registry local se enlaza a `127.0.0.1:5000`, así que solo el host puede acceder directamente. El puerto de servicio se publica en `8080` y Docker lo dirige al puerto `8000` del contenedor.

## 3. Evidencias que se deben adjuntar

Captura o salida de terminal para cada comprobación:

- [x] `docker ps --filter name=registry` y catálogo del registry.
- [x] Versión horneada, smoke verde, puertos y salud.
- [x] `docker port` y `ss` con puertos 5000/8080.
- [x] Smoke fallido con salida 56/HTTP 000 al usar el puerto interno incorrecto.
- [x] Rollback cronometrado: 1,143 ms; respuesta de la versión buena.
- [x] Catálogo de tags al final: contiene ambos tags fallidos y las versiones buenas.
- [x] `deploy.sh` ejecutado verde (0) y con rollback automático (1).

Las salidas completas de terminal se guardaron en [`evidencias/ejecucion-local.txt`](evidencias/ejecucion-local.txt).

**Valores medidos:** tiempo de rollback: **1,143 ms**; tag bueno activo: **`lab15-v1b-3ffa9d5`**; tags fallidos: **`lab15-v2-puerto9000`**, **`lab15-script-falla-2`**.

## 4. Postmortem del caso PagosYA

### Línea de tiempo del caso del laboratorio

| Hora | Evento |
|---|---|
| 15:30 | Se fusiona a `main` el PR de descuentos de temporada. |
| 15:45 | Se construye la imagen en la laptop y se copia el Compose al servidor. |
| 16:10 | Se ejecuta `git pull` y `docker compose up -d --build`; la aplicación se cae. |
| 16:20 | Un cliente reporta 502 porque Nginx no tiene upstream disponible. |
| 16:35 | El contenedor entra en reinicios; dependencias sin fijar hacen que reconstruir no sea repetible. |
| 17:00–18:30 | No se conoce la imagen anterior; se intenta reconstruir y finalmente se restaura el backup de base de datos de las 02:00, perdiendo ocho horas de pagos. |
| 20:10 | Servicio estable; caída total: 3 h 50 min. |

### Cinco porqués

1. **¿Por qué los usuarios recibieron 502?** La API dejó de responder y el proxy no tenía un upstream sano.
2. **¿Por qué dejó de responder?** El despliegue nuevo arrancó con un problema de ejecución/configuración y entró en reinicios.
3. **¿Por qué se detectó tarde?** No había smoke test automático que verificara la respuesta desde el puerto publicado.
4. **¿Por qué no se volvió a la versión anterior?** Todo se etiquetaba como `latest`; no había un artefacto versionado ni registro de la última versión buena.
5. **¿Por qué la recuperación duró horas y afectó pagos?** El proceso dependía de pasos manuales y reconstruir el commit antiguo no era confiable por dependencias no fijadas; se usó un backup antiguo de la base de datos como sustituto de rollback de aplicación.

### Causas y acciones

- Versionar imágenes por commit, para identificar exactamente el artefacto desplegado.
- Mantener una referencia `.last-good` y usarla para volver a una imagen ya construida.
- Ejecutar smoke test en `localhost:8080` antes de registrar el tag como bueno.
- Fijar dependencias y repetir el mismo build desde el repositorio.

**Comparación:** el incidente de referencia duró 3 h 50 min; el rollback local medido tardó **1,143 ms** desde el inicio de `compose up` hasta el smoke de la versión buena.

## 5. Repositorio y pipeline local

El repositorio incluye [`deploy.sh`](deploy.sh). El historial se adjunta al ejecutar:

```bash
git log --oneline
```

Ejecución verde local: `OK lab15-v1b-3ffa9d5` (código `0`).

Ejecución con fallo local: smoke fallido y `Rollback OK: lab15-v1b-3ffa9d5` (código `1`).

Tag bueno final: `lab15-v1b-3ffa9d5`; tag fallido del script: `lab15-script-falla-2`.

## 6. GitHub Actions

Workflow: [`.github/workflows/pagosya.yml`](../../.github/workflows/pagosya.yml).

- [Ejecución verde restaurada](https://github.com/austinrbg/Lab-10-DevOps/actions/runs/46735569733)
- [Ejecución roja del smoke test](https://github.com/austinrbg/Lab-10-DevOps/actions/runs/46734524581)

La ejecución roja fue intencional: se cambió temporalmente el texto esperado por el smoke test; después se restauró el workflow y el run del commit final volvió a verde. La explicación de triggers, concurrencia, `GITHUB_TOKEN`, tag, smoke y publicación está en la sección “Implementación en este repositorio” del README del laboratorio.
