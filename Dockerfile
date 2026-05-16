# ─────────────────────────────────────────────────────────────
# Etapa 1: Build – instala dependencias
# ─────────────────────────────────────────────────────────────
FROM python:3.12-slim AS builder

WORKDIR /app

# Instala dependencias del sistema necesarias para compilar paquetes
RUN apt-get update && apt-get install -y --no-install-recommends \
    gcc \
    && rm -rf /var/lib/apt/lists/*

# Copia e instala requerimientos Python en directorio aislado
COPY app/requirements.txt .
RUN pip install --no-cache-dir --prefix=/install -r requirements.txt


# ─────────────────────────────────────────────────────────────
# Etapa 2: Runtime – imagen final liviana
# ─────────────────────────────────────────────────────────────
FROM python:3.12-slim

WORKDIR /app

# Copia las dependencias ya instaladas desde la etapa builder
COPY --from=builder /install /usr/local

# Copia el código fuente de la aplicación
COPY app/app.py .

# Variables de entorno por defecto
ENV PORT=5000 \
    ENVIRONMENT=production \
    DEBUG=false \
    PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1

# Expone el puerto de la aplicación
EXPOSE 5000

# Healthcheck integrado en el contenedor
HEALTHCHECK --interval=30s --timeout=10s --start-period=5s --retries=3 \
    CMD python -c "import urllib.request; urllib.request.urlopen('http://localhost:5000/health')"

# Usuario no-root para mayor seguridad
RUN addgroup --system appgroup && adduser --system --ingroup appgroup appuser
USER appuser

# Comando de inicio: Gunicorn como servidor WSGI de producción
CMD ["gunicorn", "--bind", "0.0.0.0:5000", "--workers", "2", "--timeout", "120", "app:app"]
