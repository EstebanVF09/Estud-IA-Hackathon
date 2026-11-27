#!/usr/bin/env bash
# Prueba 1: funcionamiento normal. Consulta por el punto de acceso común e
# identifica las instancias que atienden.
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
iniciar_log prueba1-normal
requiere_servicio_arriba

echo "== Prueba 1: funcionamiento normal ($(date -Is)) =="
docker compose ps --format 'table {{.Service}}\t{{.State}}\t{{.Health}}'
echo
echo "-- 10 consultas a $URL/pedidos (código · instancia · segundos) --"
resultados=$(for _ in $(seq 1 10); do solicitud; sleep 0.2; done)
echo "$resultados"
echo
echo "-- Instancias que respondieron --"
echo "$resultados" | awk '{print $2}' | sort | uniq -c
echo
echo "-- Datos vistos por el usuario --"
echo "version_datos=$(version_datos) total_pedidos=$(total_pedidos)"

if [ "$(echo "$resultados" | awk '{print $2}' | sort -u | grep -vc '^-$')" -ge 2 ] \
  && ! echo "$resultados" | awk '{print $1}' | grep -qv '^200$'; then
  echo "RESULTADO: PASA (todas las consultas 200 y atendidas por 2 instancias)"
else
  echo "RESULTADO: FALLA (revisar código HTTP o que ambas instancias respondan)"
  exit 1
fi
