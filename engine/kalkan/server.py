"""Motorun HTTP ucu. .NET API buraya konuşur.

    uv run uvicorn kalkan.server:app --port 8000

POST /analyze  AnalyzeRequest -> AnalyzeResponse   (docs/mimari.md, "API ile motor arasındaki sözleşme")
GET  /health

Motor durum tutmaz; ham mesaj loglanmaz ve diske yazılmaz.
"""

from contextlib import asynccontextmanager
from typing import Protocol

from fastapi import FastAPI, Request
from fastapi.exceptions import RequestValidationError
from fastapi.responses import JSONResponse

from .engine import Engine
from .models import ModelConfigError
from .schema import AnalyzeRequest, AnalyzeResponse


class Analyzer(Protocol):
    def analyze(self, request: AnalyzeRequest) -> AnalyzeResponse: ...


def create_app(engine: Analyzer | None = None) -> FastAPI:
    """engine verilmezse ilk açılışta .env ayarlarıyla gerçek motor kurulur."""

    @asynccontextmanager
    async def lifespan(app: FastAPI):
        app.state.engine = engine or Engine.from_env()
        yield
        close = getattr(app.state.engine, "close", None)
        if close and engine is None:
            close()

    app = FastAPI(title="Dolandırıcılık Kalkanı karar motoru", lifespan=lifespan)

    @app.exception_handler(ModelConfigError)
    async def config_error(_: Request, exc: ModelConfigError):
        # Yanlış ayar "bilinen tehdit yok" gibi görünmesin; API bunu hata olarak görür.
        return JSONResponse(status_code=503, content={"error": "model_config", "detail": str(exc)})

    @app.exception_handler(RequestValidationError)
    async def invalid_request(_: Request, __: RequestValidationError):
        # Varsayılan cevap gönderilen içeriği geri yazar; ham mesaj hata gövdesine girmesin.
        return JSONResponse(status_code=422, content={"error": "invalid_request"})

    @app.get("/health")
    def health():
        return {"status": "ok"}

    @app.post("/analyze", response_model=AnalyzeResponse)
    def analyze(request: AnalyzeRequest, http: Request) -> AnalyzeResponse:
        # Senkron uç: motor bloklayan HTTP çağrıları yapar, FastAPI bunu iş parçacığı havuzunda çalıştırır.
        return http.app.state.engine.analyze(request)

    return app


app = create_app()
