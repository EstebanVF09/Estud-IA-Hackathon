#!/usr/bin/env bash
# Prueba 4: respaldar, alterar la copia de trabajo, restaurar y comparar.
# Mide el tiempo de recuperación (desde que se lanza la restauración hasta que
# el servicio devuelve de nuevo la versión y el contenido originales).
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
iniciar_log prueba4-respaldo
requiere_servicio_arriba

echo "== Prueba 4: respaldo, alteración y restauración ($(date -Is)) =="
version_original=$(version_datos)
total_original=$(total_pedidos)
hash_original=$(leer_volumen | hash_stdin)
echo "Original:  version_datos=$version_original total=$total_original sha256=$hash_original"

echo
echo "-- 1) Respaldo --"
bash scripts/respaldar.sh

echo
echo "-- 2) Se altera la copia de trabajo (versión falsa y sin pedidos) --"
docker run --rm --user root --entrypoint sh -v "$VOLUMEN":/datos "$IMAGEN" \
  -c "printf '{\"version_datos\": \"datos-ALTERADO\", \"pedidos\": []}' > /datos/pedidos.json"
echo "El servicio ve:  version_datos=$(version_datos) total=$(total_pedidos)"
echo "/health responde: $(curl -s -o /dev/null -w '%{http_code}' "$URL/health") (el archivo es JSON válido, por eso la salud no detecta la alteración; se detecta comparando versión y hash)"

echo
echo "-- 3) Restauración y medición --"
t0=$(ahora)
bash scripts/restaurar.sh
limite=$((SECONDS + 60))
recuperado=no
while [ "$SECONDS" -lt "$limite" ]; do
  if [ "$(version_datos)" = "$version_original" ] && [ "$(total_pedidos)" = "$total_original" ]; then
    recuperado=si
    break
  fi
  sleep 0.5
done
t1=$(ahora)
tiempo=$(transcurrido "$t0" "$t1")

hash_restaurado=$(leer_volumen | hash_stdin)
echo "Restaurado: version_datos=$(version_datos) total=$(total_pedidos) sha256=$hash_restaurado"
echo "TIEMPO DE RECUPERACIÓN: ${tiempo} s (restauración + verificación por el punto de acceso común)"

if [ "$recuperado" = si ] && [ "$hash_original" = "$hash_restaurado" ]; then
  echo "RESULTADO: PASA (versión y contenido idénticos a los originales)"
else
  echo "RESULTADO: FALLA (versión o contenido distintos de los originales)"
  exit 1
fi
