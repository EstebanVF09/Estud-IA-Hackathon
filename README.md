# Nodo Ruta · MVP de despliegue y recuperación (caso ficticio)

Servicio de consulta de entregas (`/pedidos`, `/health`, `/metrics`, `/`) desplegado en
contenedores con dos instancias detrás de un punto de acceso común, datos fuera del
contenedor, respaldo y restauración, y pruebas repetibles. Todo usa datos sintéticos.

> **Alcance honesto.** Lo que se **probó** es una demo local con Docker Compose en un solo
> computador. Eso demuestra la conmutación entre instancias y la recuperación de datos, pero
> **no demuestra alta disponibilidad de infraestructura** ni tolerancia al fallo de un centro
> de datos. La versión en AWS (ECS + ALB + EFS + AWS Backup) es **diseño documentado**, no
> desplegado: no se contrató ningún recurso de pago.

## Qué está probado y qué es diseño

| Mecanismo | Estado |
|---|---|
| 2 instancias + proxy inverso (nginx), reintento hacia la instancia sana | Implementado en Compose; se prueba con `prueba2` |
| Identificar qué instancia atendió (cabecera `X-Instancia`, campo `instancia`, registros) | Implementado |
| Health check en 3 niveles: contenedor, API, datos | Implementado (`/health`, `HEALTHCHECK` del Dockerfile) |
| Datos fuera del sistema de archivos efímero (volumen `nodo-ruta-datos`) | Implementado; se prueba con `prueba3` |
| Respaldo y restauración con comparación de versión y hash | Implementado; se prueba con `prueba4` |
| Métricas para Prometheus (`/metrics`) | Implementado el endpoint; Prometheus/Grafana **no** incluidos |
| Pipeline CI con análisis estático | Escrito en `.github/workflows/ci.yml`; sin ejecutar |
| OpenTelemetry SDK, Grafana, Kiali | Mejora pendiente (encuentro 3) |
| ECS Fargate, ALB, EFS, AWS Backup | Solo diseño (ver más abajo) |

## Estructura

```
app/               app.py (solo biblioteca estándar de Python) y Dockerfile
data/              pedidos.json: 6 pedidos ficticios + identificador de versión
nginx/nginx.conf   proxy inverso con reintento y registros JSON
docker-compose.yml 2 instancias + proxy + volumen de datos
scripts/           pruebas 1-4, respaldar.sh, restaurar.sh, todo.sh
evidencias/        registros de cada corrida (se generan al ejecutar)
respaldos/         copias del archivo de datos (fuera de la copia que se altera)
.github/workflows/ pipeline CI
```

La aplicación de este repositorio es una versión mínima compatible con las rutas que
describe la ficha (`/pedidos`, `/health`, página de inicio). Si el paquete oficial de recursos
trae su propia app, el resto (Compose, proxy, scripts) funciona igual siempre que lea el
archivo de `DATA_FILE`, exponga `/health` y responda `X-Instancia`.

## Cómo ejecutarlo

Requisitos: Docker con Compose v2, `bash` y `curl`.

```bash
docker compose up -d --build        # levanta todo
curl -i http://localhost:8080/pedidos   # mira la cabecera X-Instancia
bash scripts/todo.sh                # ejecuta las 4 pruebas y guarda evidencias/
docker compose down                 # apaga (el volumen de datos se conserva)
docker compose down -v              # apaga y borra también el volumen
```

El puerto `8080` es el punto de acceso común. Si la subred `172.29.77.0/24` choca con otra
de tu red, cámbiala en `docker-compose.yml` y en `nginx/nginx.conf`.

## Pruebas (alineadas con la ficha)

| # | Script | Qué verifica | Criterio |
|---|---|---|---|
| 1 | `prueba1_normal.sh` | Consulta por el punto común e identifica las instancias | Todo 200 y responden 2 instancias |
| 2 | `prueba2_caida_instancia.sh` | Detiene `app1` y sigue consultando | 0 errores; registra consultas lentas por el reintento |
| 3 | `prueba3_persistencia.sh` | Recrea los contenedores | Contenedores nuevos, misma versión y mismo total de datos |
| 4 | `prueba4_respaldo_restauracion.sh` | Respalda, altera la copia, restaura | Versión y SHA-256 idénticos; imprime el tiempo de recuperación |

Detalles que conviene explicar en el pitch:

- **Prueba 2:** al detener un contenedor, su IP deja de responder; el proxy espera hasta 1 s
  (`proxy_connect_timeout`) y reintenta con la otra instancia, así que no hay errores pero sí
  alguna consulta más lenta. Esa interrupción parcial se registra.
- **Prueba 4:** la alteración deja un JSON válido con versión falsa, por lo que `/health`
  sigue en 200. La alteración se detecta comparando versión y hash, no con el health check.
  Es una limitación real del health check actual.
- El archivo de datos se lee en cada solicitud, por eso una restauración se refleja de
  inmediato sin reiniciar nada.

### Evidencias y resultados

Ejecuta `bash scripts/todo.sh` y completa aquí con lo que salga en `evidencias/`:

| Prueba | Resultado | Observaciones |
|---|---|---|
| 1 · normal | _pendiente_ | |
| 2 · caída de instancia | _pendiente_ | Errores: _ · consultas lentas: _ |
| 3 · persistencia | _pendiente_ | |
| 4 · restauración | _pendiente_ | Tiempo de recuperación: _ s |

## Registros: cómo ver qué instancia atendió

```bash
docker compose logs --no-log-prefix proxy | tail      # JSON con "instancia" y "upstream"
docker compose logs --no-log-prefix app1 | tail       # cada solicitud con su instancia
curl -s http://localhost:8080/metrics                 # contadores en formato Prometheus
```

## Diseño equivalente en AWS (no desplegado)

```
Equipo operativo → ALB (health check /health) → 2 tareas ECS Fargate en 2 zonas
                                                     ├─ montan EFS (archivo de datos)
                                                     ├─ logs → CloudWatch
                                                     └─ imagen desde ECR
AWS Backup → copias programadas de EFS (restauración a un punto en el tiempo)
CI (GitHub Actions) → build → push a ECR → actualiza el servicio ECS
```

- **Datos:** el volumen local equivale a EFS montado en ambas tareas. Si se prefiere una base
  de datos (como en las notas del equipo), RDS gestionado con AWS Backup cumple el mismo papel.
  La ficha no exige base distribuida ni multirregión.
- **Distribución y salud:** el target group del ALB usa `/health`; una tarea que falla se
  saca de rotación y ECS la reemplaza.
- **Seguridad:** tareas en subredes privadas, solo el ALB expuesto, grupos de seguridad
  mínimos, rol de tarea con permisos mínimos, TLS en el ALB, sin secretos en la imagen ni en
  el repositorio (Secrets Manager si hicieran falta), usuario sin privilegios y sistema de
  archivos de solo lectura en el contenedor.
- **Factores de costo** (sin comprar nada para el ejercicio): horas de vCPU y memoria de
  Fargate por tarea, horas del ALB y capacidad consumida, almacenamiento de EFS y de Backup,
  ingesta y retención de logs en CloudWatch, almacenamiento en ECR, transferencia de datos y,
  si las tareas están en subredes privadas, la NAT Gateway (suele ser el costo oculto más
  grande en demos). Con una cuenta educativa sin cobros, revisar límites y **borrar los
  recursos de prueba** al terminar.
- **ECS frente a EKS:** para este alcance ECS es más simple y barato; EKS cobra el plano de
  control aparte y solo se justifica si el equipo necesita Kubernetes. Kiali requiere
  Kubernetes con Istio, por eso no aplica con ECS.

## Limitaciones conocidas

- Dos contenedores en un mismo computador **no** son alta disponibilidad: si cae el equipo,
  cae todo.
- El proxy nginx y el volumen son puntos únicos de fallo en la demo local.
- El health check de datos solo valida que el archivo exista y sea JSON válido.
- El respaldo es manual en la demo; en AWS sería programado con AWS Backup.
- El tiempo de recuperación medido corresponde a datos de seis registros en una máquina local.

## Mejoras para el encuentro 3

OpenTelemetry SDK en la app, Prometheus y Grafana, publicación a ECR y despliegue a ECS desde
el pipeline, respaldo programado, validación de integridad (hash) dentro del health check y
una prueba de carga pequeña.

## Reparto del equipo (según las notas del equipo)

| Persona | Responsabilidad | Dónde se refleja |
|---|---|---|
| Esteban | SRE, ECS (2 instancias) | `docker-compose.yml`, `nginx/` |
| Diego | Health check de la API | `/health` en `app/app.py` |
| Paola | DevOps, health check y monitoreo | `HEALTHCHECK`, `/metrics` |
| Jhon Smith | Monitoreo | `/metrics`, registros, mejoras de observabilidad |
| Juan David y Julián | CI y automatización de procesos manuales | `.github/workflows/ci.yml`, `scripts/` |
| Julián | Automatizar configuraciones manuales de la app | variables de entorno en Compose |

## Scripts para consultar trazabilidad en Grafana

nodoruta_solicitudes_total{job="backend", ruta="/pedidos", codigo="200"}
