#!/usr/bin/env bash
# Respalda el archivo de datos del volumen en ./respaldos (fuera de la copia que se modifica).
# Uso: scripts/respaldar.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

sello=$(date +%Y%m%d-%H%M%S)
destino="respaldos/pedidos-$sello.json"
leer_volumen >"$destino"
cp "$destino" respaldos/ultimo.json
echo "Respaldo creado: $destino"
echo "SHA-256: $(hash_stdin <"$destino")"
