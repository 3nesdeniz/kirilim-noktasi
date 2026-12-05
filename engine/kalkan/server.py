"""Motorun HTTP ucu. .NET API buraya konuşur.

    uv run uvicorn kalkan.server:app --port 8000

POST /analyze  AnalyzeRequest -> AnalyzeResponse   (docs/mimari.md, "API ile motor arasındaki sözleşme")
POST /url/check    {domain} -> {flagged, kind, institution}   (web koruması, kalkan/webguard.py)
GET  /health

Motor durum tutmaz; ham mesaj loglanmaz ve diske yazılmaz.
"""

from contextlib import asynccontextmanager
from typing import Literal, Protocol

from fastapi import FastAPI, Request
from fastapi.exceptions import RequestValidationError
from fastapi.responses import JSONResponse
from pydantic import BaseModel, Field

from .engine import Engine
from .models import ModelConfigError
from .schema import AnalyzeRequest, AnalyzeResponse
from .webguard import CheckUnavailable


class Analyzer(Protocol):
    def analyze(self, request: AnalyzeRequest) -> AnalyzeResponse: ...


class DomainRequest(BaseModel):
    domain: str = Field(min_length=1, max_length=253)


class DomainVerdict(BaseModel):
    flagged: bool
    kind: Literal["listed", "similar"] | None = None
    institution: str | None = None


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

    @app.exception_handler(CheckUnavailable)
    async def check_unavailable(_: Request, __: CheckUnavailable):
        # Zararlı liste yanıt vermedi: "temiz" denmez, arıza olarak döner.
        return JSONResponse(status_code=503, content={"error": "check_unavailable"})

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

    @app.post("/url/check", response_model=DomainVerdict)
    def check_domain(request: DomainRequest, http: Request) -> dict:
        # Web koruması: alan adı loglanmaz, saklanmaz ve cevapta geri yazılmaz.
        return http.app.state.engine.check_domain(request.domain)

    return app


app = create_app()
