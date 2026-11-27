#!/usr/bin/env bash
# Prueba 3: recrear los contenedores y verificar que los datos se conservan
# porque viven en un volumen, no en el sistema de archivos efímero del contenedor.
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
iniciar_log prueba3-persistencia
requiere_servicio_arriba

echo "== Prueba 3: persistencia al recrear contenedores ($(date -Is)) =="
antes_version=$(version_datos)
antes_total=$(total_pedidos)
antes_ids=$(docker compose ps -q app1 app2 | tr '\n' ' ')
echo "Antes:   version_datos=$antes_version total=$antes_total"
echo "Contenedores antes: $antes_ids"

t0=$(ahora)
docker compose up -d --force-recreate --no-deps app1 app2 >/dev/null
esperar_saludable app1 60
esperar_saludable app2 60
echo "Contenedores recreados y saludables en $(transcurrido "$t0" "$(ahora)") s"

despues_version=$(version_datos)
despues_total=$(total_pedidos)
despues_ids=$(docker compose ps -q app1 app2 | tr '\n' ' ')
echo "Después: version_datos=$despues_version total=$despues_total"
echo "Contenedores después: $despues_ids"

if [ "$antes_ids" = "$despues_ids" ]; then
  echo "RESULTADO: FALLA (los contenedores no se recrearon)"
  exit 1
fi
if [ "$antes_version" = "$despues_version" ] && [ "$antes_total" = "$despues_total" ]; then
  echo "RESULTADO: PASA (contenedores nuevos, mismos datos)"
else
  echo "RESULTADO: FALLA (los datos cambiaron al recrear)"
  exit 1
fi
