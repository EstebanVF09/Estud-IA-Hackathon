FROM python:3.12-slim

# Usuario sin privilegios; sin secretos dentro de la imagen.
RUN useradd --system --no-create-home --uid 10001 nodoruta
WORKDIR /srv
COPY app.py .

ENV PORT=8000 \
    DATA_FILE=/data/pedidos.json \
    PYTHONUNBUFFERED=1

USER nodoruta
EXPOSE 8000

# Health check a nivel de contenedor: el proceso responde y los datos son válidos.
HEALTHCHECK --interval=5s --timeout=3s --start-period=5s --retries=3 \
  CMD python -c "import urllib.request,sys; sys.exit(0 if urllib.request.urlopen('http://127.0.0.1:8000/health', timeout=2).status == 200 else 1)"

CMD ["python", "app.py"]
