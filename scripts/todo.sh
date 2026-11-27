#!/usr/bin/env bash
# Levanta el MVP y ejecuta las cuatro pruebas en orden. Los registros quedan en ./evidencias
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."

docker compose up -d --build
for s in app1 app2 proxy; do
  for _ in $(seq 1 60); do
    id=$(docker compose ps -q "$s")
    [ "$(docker inspect -f '{{.State.Health.Status}}' "$id" 2>/dev/null || true)" = healthy ] && break
    sleep 1
  done
done

for p in prueba1_normal prueba2_caida_instancia prueba3_persistencia prueba4_respaldo_restauracion; do
  bash "scripts/$p.sh" || echo ">> $p terminó con falla; revisa evidencias/"
  echo
done
