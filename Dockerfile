# ── Stage 1: build deps in isolation ──────────────────────────────────────────
FROM python:3.11-slim AS builder

WORKDIR /app

# Install dependencies into a local dir so Stage 2 can copy just that
COPY requirements.txt .
RUN pip install --upgrade pip \
    && pip install --prefix=/install -r requirements.txt

# ── Stage 2: lean runtime image ───────────────────────────────────────────────
FROM python:3.11-slim

WORKDIR /app

# Pull installed packages from builder (no pip, no build cache in final image)
COPY --from=builder /install /usr/local

# Copy application code
COPY app.py .

# Never run as root inside a container
RUN useradd --no-create-home appuser
USER appuser

EXPOSE 5000

CMD ["python", "app.py"]
