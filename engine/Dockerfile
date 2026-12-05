# Sunucu imajı: deploy/docker-compose.yml kurar. Ayarlar ortamdan gelir (engine/.env, env_file ile).
FROM ghcr.io/astral-sh/uv:python3.13-bookworm-slim
WORKDIR /app
ENV UV_COMPILE_BYTECODE=1 \
    UV_LINK_MODE=copy \
    PYTHONUNBUFFERED=1
COPY pyproject.toml uv.lock .python-version ./
RUN uv sync --locked --no-dev --no-install-project
COPY kalkan ./kalkan
RUN uv sync --locked --no-dev
EXPOSE 8000
CMD ["uv", "run", "--no-sync", "uvicorn", "kalkan.server:app", "--host", "0.0.0.0", "--port", "8000"]
