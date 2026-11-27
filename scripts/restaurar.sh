#!/usr/bin/env bash
# Restaura el archivo de datos del volumen desde un respaldo.
# Uso: scripts/restaurar.sh [respaldos/pedidos-AAAAMMDD-HHMMSS.json]   (por defecto: respaldos/ultimo.json)
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

origen="${1:-respaldos/ultimo.json}"
[ -f "$origen" ] || { echo "No existe el respaldo: $origen" >&2; exit 1; }
nombre=$(basename "$origen")

docker run --rm --user root --entrypoint sh \
  -v "$VOLUMEN":/datos \
  -v "$RAIZ/respaldos":/respaldos:ro \
  "$IMAGEN" -c "cp /respaldos/$nombre /datos/pedidos.json && chmod 644 /datos/pedidos.json"
echo "Restaurado desde $origen"
