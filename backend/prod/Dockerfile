# ---------- Production backend ----------
# Gunicorn WSGI server instead of Flask's debug server, non-root user.
FROM python:3.12-slim

WORKDIR /app
ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    PORT=3002 \
    GUNICORN_WORKERS=2

COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt

COPY . .

RUN useradd --create-home --uid 1000 appuser && chown -R appuser /app
USER appuser

EXPOSE 3002
CMD ["sh", "-c", "exec gunicorn --workers ${GUNICORN_WORKERS} --bind 0.0.0.0:${PORT} --access-logfile - --error-logfile - app:app"]
