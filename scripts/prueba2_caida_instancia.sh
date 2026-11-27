#!/usr/bin/env bash
# Prueba 2: detener una instancia y comprobar que el servicio sigue respondiendo
# por la instancia restante. Registra errores e interrupciones.
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
iniciar_log prueba2-caida
requiere_servicio_arriba

INSTANCIA_A_DETENER="${1:-app1}"
echo "== Prueba 2: caída de una instancia ($(date -Is)) =="
echo "Se detendrá: $INSTANCIA_A_DETENER"

t_stop=$(ahora)
docker compose stop "$INSTANCIA_A_DETENER" >/dev/null
echo "Instancia detenida (la parada tardó $(transcurrido "$t_stop" "$(ahora)") s)"
echo
echo "-- 20 consultas con la instancia caída (código · instancia · segundos) --"
resultados=$(for _ in $(seq 1 20); do solicitud; sleep 0.3; done)
echo "$resultados"
errores=$(echo "$resultados" | awk '$1 != 200' | wc -l | tr -d ' ')
lentas=$(echo "$resultados" | awk '$3 > 0.8' | wc -l | tr -d ' ')
echo
echo "-- Instancias que respondieron --"
echo "$resultados" | awk '{print $2}' | sort | uniq -c
echo "Consultas con error: $errores / 20 · consultas > 0.8 s (reintento hacia la otra instancia): $lentas"

echo
echo "-- Recuperación: se vuelve a iniciar $INSTANCIA_A_DETENER --"
t_start=$(ahora)
docker compose start "$INSTANCIA_A_DETENER" >/dev/null
esperar_saludable "$INSTANCIA_A_DETENER" 60 || true
echo "Instancia 'healthy' otra vez en $(transcurrido "$t_start" "$(ahora)") s"
sleep 6 # el proxy reintenta una instancia marcada como caída tras unos segundos
echo "-- 10 consultas tras recuperar --"
for _ in $(seq 1 10); do solicitud; sleep 0.2; done | awk '{print $2}' | sort | uniq -c

if [ "$errores" -eq 0 ]; then
  echo "RESULTADO: PASA (0 errores con una instancia caída)"
else
  echo "RESULTADO: HAY ERRORES ($errores). Documentarlos como interrupción observada."
  exit 1
fi
