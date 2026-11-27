#!/usr/bin/env bash
# Funciones comunes para los scripts de prueba. Se usa con: source scripts/lib.sh
set -euo pipefail

RAIZ="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$RAIZ"

URL="${URL:-http://localhost:8080}"
VOLUMEN="nodo-ruta-datos"
IMAGEN="nodo-ruta-app:latest"
mkdir -p evidencias respaldos

# Guarda todo lo que imprime el script en evidencias/<nombre>-<fecha>.log
iniciar_log() {
  LOG="evidencias/$1-$(date +%Y%m%d-%H%M%S).log"
  exec > >(tee -a "$LOG") 2>&1
}

# Hora actual en segundos con decimales (en macOS cae a segundos enteros).
ahora() {
  local t
  t=$(date +%s.%N)
  case "$t" in *N) t=$(date +%s) ;; esac
  echo "$t"
}
transcurrido() { awk -v a="$1" -v b="$2" 'BEGIN { printf "%.1f", b - a }'; }

# Una consulta a /pedidos por el punto de acceso común.
# Imprime: <código HTTP> <instancia que respondió> <segundos>
solicitud() {
  local tmp r inst
  tmp=$(mktemp)
  r=$(curl -s -o /dev/null -D "$tmp" -w '%{http_code} %{time_total}' --max-time 5 "$URL/pedidos" || echo "000 5.000")
  inst=$(tr -d '\r' <"$tmp" | awk -F': ' 'tolower($1)=="x-instancia"{print $2}')
  rm -f "$tmp"
  echo "${r% *} ${inst:--} ${r#* }"
}

# Versión de los datos y total de pedidos que ve el usuario por el proxy.
version_datos() { curl -s --max-time 5 "$URL/pedidos" | grep -o '"version_datos": *"[^"]*"' | cut -d'"' -f4 || true; }
total_pedidos() { curl -s --max-time 5 "$URL/pedidos" | grep -o '"total": *[0-9]*' | grep -o '[0-9]*$' || true; }

# Espera a que un servicio de Compose esté "healthy" (máx. $2 segundos).
esperar_saludable() {
  local servicio="$1" max="${2:-60}" id limite=$((SECONDS + ${2:-60}))
  while [ "$SECONDS" -lt "$limite" ]; do
    id=$(docker compose ps -q "$servicio" 2>/dev/null || true)
    if [ -n "$id" ] && [ "$(docker inspect -f '{{.State.Health.Status}}' "$id" 2>/dev/null || true)" = "healthy" ]; then
      return 0
    fi
    sleep 1
  done
  echo "AVISO: $servicio no llegó a 'healthy' en ${max}s" >&2
  return 1
}

# SHA-256 de lo que llega por la entrada estándar.
hash_stdin() {
  if command -v sha256sum >/dev/null 2>&1; then sha256sum | cut -d' ' -f1; else shasum -a 256 | cut -d' ' -f1; fi
}

# Contenido del archivo de datos que hay en el volumen (copia de trabajo).
leer_volumen() {
  docker run --rm --entrypoint cat -v "$VOLUMEN":/datos:ro "$IMAGEN" /datos/pedidos.json
}

requiere_servicio_arriba() {
  if ! curl -s -o /dev/null --max-time 3 "$URL/health"; then
    echo "El servicio no responde en $URL. Ejecuta primero: docker compose up -d --build" >&2
    exit 1
  fi
}
