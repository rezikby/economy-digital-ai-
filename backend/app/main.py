import logging

from fastapi import FastAPI, Request
from fastapi.responses import JSONResponse
from fastapi.middleware.cors import CORSMiddleware

from app.api.v1.admin import router as admin_router
from app.api.v1.ai import router as ai_router
from app.api.v1.auth import router as auth_router
from app.api.v1.pembeli import router as pembeli_router
from app.api.v1.penjual import router as penjual_router
from app.core.config import settings
from app.db.supabase import SupabaseAPIError


logger = logging.getLogger(__name__)

app = FastAPI(
    title=settings.app_name,
    debug=settings.debug,
)
app.add_middleware(
    CORSMiddleware,
    allow_origins=settings.cors_origins,
    allow_origin_regex=settings.cors_origin_regex,
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)


@app.exception_handler(SupabaseAPIError)
async def handle_supabase_error(
    _: Request,
    exc: SupabaseAPIError,
) -> JSONResponse:
    logger.error("Supabase API request failed: %s", exc)
    return JSONResponse(
        status_code=502,
        content={
            "detail": str(exc) if settings.debug else "Supabase API request failed"
        },
    )


app.include_router(auth_router, prefix="/api/v1")
app.include_router(pembeli_router, prefix="/api/v1")
app.include_router(penjual_router, prefix="/api/v1")
app.include_router(admin_router, prefix="/api/v1")
app.include_router(ai_router, prefix="/api/v1")


@app.get("/health")
def health_check():
    return {"status": "ok"}

