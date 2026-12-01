# Entrega — Laboratorio 15: PagosYA y despliegue

**Estudiante:** ____________________  
**Fecha de ejecución local:** ____________________  
**Entorno:** Linux / macOS / WSL: ____________________

> Este documento prepara el informe y el script. La ejecución Docker local no se pudo realizar en este equipo porque no están disponibles `docker` ni un shell Bash/WSL funcionales. Por eso, los valores de tiempos, salidas del registry y capturas que requieren correr Docker están marcados como pendientes; no se inventaron. Ejecuta el procedimiento en una máquina con Docker Compose v2 para completar esos campos.

## 1. Bitácora de la práctica

El tag por defecto del script es el hash corto de siete caracteres del commit actual; también puede pasarse explícitamente. Registra el valor real de cada ejecución.

| Paso | Acción y comando | Resultado/evidencia de esta ejecución |
|---|---|---|
| 0 | Iniciar registry: `docker run -d --name registry -p 127.0.0.1:5000:5000 registry:2` | Pendiente: ID del contenedor y `docker ps`. |
| 1 | Elegir tag: `TAG=v1` | Pendiente: anotar tag utilizado. |
| 2 | Construir imagen con `APP_VERSION`: `docker build --build-arg APP_VERSION="$TAG" -t localhost:5000/pagosya-api:$TAG app/` | Pendiente: salida de build. |
| 3 | Verificar versión horneada: `docker run --rm localhost:5000/pagosya-api:$TAG cat /app/VERSION` | Pendiente: debe imprimir el tag. |
| 4 | Publicar y listar: `docker push localhost:5000/pagosya-api:$TAG` y `curl -s localhost:5000/v2/_catalog` | Pendiente: digest y catálogo. |
| 5 | Desplegar explícitamente: `TAG="$TAG" docker compose up -d` | Pendiente: contenedor y `docker port`. |
| 6 | Smoke test: `curl -fsS localhost:8080/` | Pendiente: debe mostrar `PagosYA api <tag>`. |
| 7 | Guardar versión buena: `echo "$TAG" > .last-good` | Pendiente: contenido real de `.last-good`. |
| 8 | Romper el puerto de la app, construir y desplegar `v2` siguiendo el paso 8 del README | Pendiente: registrar el fallo y salida de `docker port`. No edites el archivo hasta haber guardado la versión buena. |
| 9 | Rollback: `TAG=$(cat .last-good) docker compose up -d`; medir desde el inicio hasta que el smoke vuelva a responder | Pendiente: tiempo medido y respuesta de la versión anterior. |
| 10 | Listar tags: `curl -s localhost:5000/v2/pagosya-api/tags/list` | Pendiente: salida con el tag bueno y el fallido. |

La automatización del paso 11 está en [`deploy.sh`](deploy.sh). Desde esta carpeta, con el registry local activo:

```bash
chmod +x deploy.sh
./deploy.sh v1
cat .last-good
```

Para comprobar el rollback automático, guarda primero `v1` como versión buena, rompe el puerto interno en `app/app.py`, crea un commit y ejecuta `./deploy.sh v2`. Debe terminar con código `1` y volver a servir la versión guardada. Luego restaura `app.py` y confirma que el smoke responde correctamente.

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

- [ ] `docker ps --filter name=registry` y `curl -s localhost:5000/v2/_catalog`.
- [ ] `docker run ... cat /app/VERSION` y `curl localhost:8080/` con el tag real.
- [ ] `docker port <contenedor>` y `ss -ltnp | grep -E ':(5000|8080)'` (en Linux/WSL).
- [ ] Smoke fallido tras desplegar el puerto incorrecto, con código de salida.
- [ ] Tiempo cronometrado del rollback y respuesta de la versión anterior.
- [ ] `curl -s localhost:5000/v2/pagosya-api/tags/list` mostrando ambos tags.
- [ ] Ejecución local del script en verde y ejecución de rollback en rojo.

**Valores medidos:** tiempo de rollback: __________; tag bueno: __________; tag fallido: __________.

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

**Comparación:** el incidente de referencia duró 3 h 50 min. El tiempo real del rollback local debe completarse después de ejecutar el laboratorio: __________. No se reemplaza ese dato por el valor teórico de “segundos”.

## 5. Repositorio y pipeline local

El repositorio incluye [`deploy.sh`](deploy.sh). El historial se adjunta al ejecutar:

```bash
git log --oneline
```

Ejecución verde local: pendiente de Docker.  
Ejecución roja local: pendiente de provocar el fallo y registrar salida/código.  
Tag de la ejecución: __________.  
Código de salida del fallo: __________.

## 6. GitHub Actions

Workflow: [`.github/workflows/pagosya.yml`](../../.github/workflows/pagosya.yml).

- [Ejecución verde restaurada](https://github.com/austinrbg/Lab-10-DevOps/actions/runs/46734534618)
- [Ejecución roja del smoke test](https://github.com/austinrbg/Lab-10-DevOps/actions/runs/46734524581)

La ejecución roja fue intencional: se cambió temporalmente el texto esperado por el smoke test; después se restauró el workflow y el run del commit final volvió a verde. La explicación de triggers, concurrencia, `GITHUB_TOKEN`, tag, smoke y publicación está en la sección “Implementación en este repositorio” del README del laboratorio.
