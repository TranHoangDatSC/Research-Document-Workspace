FROM python:3.13-slim

ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1

WORKDIR /app

COPY requirements.txt .

RUN pip install --no-cache-dir -r requirements.txt \
    && groupadd --gid 10001 appgroup \
    && useradd --uid 10001 --gid 10001 --no-create-home --shell /usr/sbin/nologin appuser

# Transfer ownership to a non-root user
COPY --chown=10001:10001 app ./app
RUN chown 10001:10001 /app

USER 10001:10001

EXPOSE 8000

# Bootstrap is idempotent: creates tables/index/bucket if missing, then starts the API.
CMD ["sh", "-c", "python -m app.bootstrap && exec python -m uvicorn app.main:app --host 0.0.0.0 --port 8000"]