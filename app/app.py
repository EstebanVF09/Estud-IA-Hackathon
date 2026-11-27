"""Servicio de consulta de entregas de Nodo Ruta (aplicación demostrativa).

Rutas: /  (inicio), /pedidos, /health, /metrics
- Solo biblioteca estándar de Python: no hay dependencias que instalar.
- Cada respuesta incluye el identificador de la instancia que la atendió
  (cabecera X-Instancia y campo "instancia" en el JSON).
- Los datos se leen del archivo JSON en cada solicitud, de modo que una
  alteración o restauración del archivo se refleja de inmediato.
- Los registros salen por la salida estándar, una línea JSON por solicitud.
"""

import json
import os
import socket
import threading
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

INSTANCIA = os.environ.get("INSTANCE_ID") or socket.gethostname()
ARCHIVO_DATOS = os.environ.get("DATA_FILE", "/data/pedidos.json")
PUERTO = int(os.environ.get("PORT", "8000"))
INICIO = time.time()

_lock = threading.Lock()
_contadores = {}


def registrar(ruta, codigo, ms):
    with _lock:
        clave = (ruta, codigo)
        _contadores[clave] = _contadores.get(clave, 0) + 1
    print(
        json.dumps(
            {
                "ts": time.strftime("%Y-%m-%dT%H:%M:%S%z"),
                "instancia": INSTANCIA,
                "ruta": ruta,
                "codigo": codigo,
                "ms": round(ms, 2),
            },
            ensure_ascii=False,
        ),
        flush=True,
    )


def leer_datos():
    """Devuelve (datos, error). error es None si el archivo es válido."""
    try:
        with open(ARCHIVO_DATOS, encoding="utf-8") as f:
            datos = json.load(f)
        if "version_datos" not in datos or not isinstance(datos.get("pedidos"), list):
            return None, "estructura de datos inválida"
        return datos, None
    except FileNotFoundError:
        return None, "archivo de datos no encontrado"
    except (ValueError, OSError) as e:
        return None, f"archivo de datos ilegible: {e}"


class Manejador(BaseHTTPRequestHandler):
    server_version = "NodoRuta/1.0"

    def log_message(self, *args):
        pass  # los registros propios salen en formato JSON

    def responder(self, codigo, cuerpo, tipo="application/json"):
        if isinstance(cuerpo, (dict, list)):
            cuerpo = json.dumps(cuerpo, ensure_ascii=False, indent=2)
        datos = cuerpo.encode("utf-8")
        self.send_response(codigo)
        self.send_header("Content-Type", f"{tipo}; charset=utf-8")
        self.send_header("Content-Length", str(len(datos)))
        self.send_header("X-Instancia", INSTANCIA)
        self.end_headers()
        self.wfile.write(datos)

    def do_GET(self):
        t0 = time.perf_counter()
        ruta = self.path.split("?")[0]
        codigo = self.despachar(ruta)
        registrar(ruta, codigo, (time.perf_counter() - t0) * 1000)

    def despachar(self, ruta):
        if ruta == "/":
            datos, error = leer_datos()
            version = datos["version_datos"] if datos else "no disponible"
            html = (
                "<h1>Nodo Ruta · consulta de entregas</h1>"
                f"<p>Instancia que atendió esta solicitud: <b>{INSTANCIA}</b></p>"
                f"<p>Versión de los datos: <b>{version}</b></p>"
                '<p><a href="/pedidos">/pedidos</a> · <a href="/health">/health</a>'
                ' · <a href="/metrics">/metrics</a></p>'
            )
            self.responder(200, html, "text/html")
            return 200

        if ruta == "/pedidos":
            datos, error = leer_datos()
            if error:
                self.responder(503, {"instancia": INSTANCIA, "error": error})
                return 503
            self.responder(
                200,
                {
                    "instancia": INSTANCIA,
                    "version_datos": datos["version_datos"],
                    "total": len(datos["pedidos"]),
                    "pedidos": datos["pedidos"],
                },
            )
            return 200

        if ruta == "/health":
            # Tres niveles: contenedor (el proceso responde), API (este
            # endpoint) y datos (el archivo existe y es válido).
            datos, error = leer_datos()
            estado = {
                "instancia": INSTANCIA,
                "contenedor": "ok",
                "api": "ok",
                "datos": "ok" if not error else f"falla: {error}",
                "version_datos": datos["version_datos"] if datos else None,
                "segundos_activa": round(time.time() - INICIO, 1),
            }
            codigo = 200 if not error else 503
            estado["estado"] = "ok" if codigo == 200 else "degradado"
            self.responder(codigo, estado)
            return codigo

        if ruta == "/metrics":
            lineas = [
                "# HELP nodoruta_solicitudes_total Solicitudes atendidas por ruta y código",
                "# TYPE nodoruta_solicitudes_total counter",
            ]
            with _lock:
                for (r, c), n in sorted(_contadores.items()):
                    lineas.append(
                        f'nodoruta_solicitudes_total{{instancia="{INSTANCIA}",'
                        f'ruta="{r}",codigo="{c}"}} {n}'
                    )
            lineas += [
                "# TYPE nodoruta_segundos_activa gauge",
                (
                    f'nodoruta_segundos_activa{{instancia="{INSTANCIA}"}} '
                    f"{time.time() - INICIO:.1f}"
                ),
            ]
            self.responder(200, "\n".join(lineas) + "\n", "text/plain")
            return 200

        self.responder(404, {"instancia": INSTANCIA, "error": "ruta no encontrada"})
        return 404


if __name__ == "__main__":
    servidor = ThreadingHTTPServer(("0.0.0.0", PUERTO), Manejador)
    print(
        json.dumps(
            {"evento": "inicio", "instancia": INSTANCIA, "puerto": PUERTO,
             "datos": ARCHIVO_DATOS}
        ),
        flush=True,
    )
    try:
        servidor.serve_forever()
    except KeyboardInterrupt:
        pass
