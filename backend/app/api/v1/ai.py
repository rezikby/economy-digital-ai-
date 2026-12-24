from fastapi import APIRouter, Depends, HTTPException, status
from fastapi.security import HTTPAuthorizationCredentials
from pydantic import BaseModel, Field

from app.api.deps import bearer_scheme, get_current_user
from app.core.security import UserRole
from app.db.supabase import SupabaseAPIError, supabase_request
from app.services.ai_agent import resolve_ai_action, run_ai_chat


router = APIRouter(prefix="/ai", tags=["ai"])


class AiHistoryItem(BaseModel):
    role: str = Field(pattern="^(user|assistant)$")
    text: str = Field(min_length=1, max_length=2000)


class AiChatRequest(BaseModel):
    message: str = Field(min_length=1, max_length=2000)
    history: list[AiHistoryItem] = Field(default_factory=list, max_length=12)


class AiActionDecisionRequest(BaseModel):
    decision: str = Field(pattern="^(approve|reject)$")


def _resolve_ai_caller(
    credentials: HTTPAuthorizationCredentials = Depends(bearer_scheme),
) -> tuple[str, str, str, UserRole]:
    # Cek apakah caller adalah Super Admin lewat app_metadata Supabase Auth
    try:
        auth_user = supabase_request(
            "GET",
            "auth/v1/user",
            access_token=credentials.credentials,
        )
    except SupabaseAPIError as exc:
        if exc.status_code in {401, 403}:
            raise HTTPException(
                status_code=status.HTTP_401_UNAUTHORIZED,
                detail="Sesi login tidak valid. Silakan login ulang.",
            ) from exc
        raise HTTPException(
            status_code=status.HTTP_502_BAD_GATEWAY,
            detail="Gagal memvalidasi sesi ke Supabase.",
        ) from exc

    if isinstance(auth_user, dict):
        app_meta = auth_user.get("app_metadata") or {}
        if isinstance(app_meta, dict) and app_meta.get("role") == UserRole.SUPERADMIN.value:
            user_meta = auth_user.get("user_metadata") or {}
            name = (
                user_meta.get("full_name")
                or user_meta.get("name")
                or auth_user.get("email")
                or "Super Admin"
            )
            return (
                str(auth_user.get("id") or ""),
                str(name),
                str(auth_user.get("email") or ""),
                UserRole.SUPERADMIN,
            )

    current_user = get_current_user(credentials)
    return (
        str(current_user.id),
        current_user.name,
        current_user.email,
        current_user.role,
    )


@router.post("/chat")
def ai_chat(
    payload: AiChatRequest,
    caller: tuple[str, str, str, UserRole] = Depends(_resolve_ai_caller),
):
    user_id, user_name, user_email, role = caller
    try:
        return run_ai_chat(
            message=payload.message,
            history=[item.model_dump() for item in payload.history],
            user_id=user_id,
            user_name=user_name,
            user_email=user_email,
            role=role,
        )
    except RuntimeError as exc:
        raise HTTPException(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            detail=str(exc),
        ) from exc
    except Exception as exc:
        message = str(exc)
        if "429" in message or "RESOURCE_EXHAUSTED" in message:
            raise HTTPException(
                status_code=status.HTTP_429_TOO_MANY_REQUESTS,
                detail="Kuota gratis Gemini sedang penuh. Tunggu sebentar lalu coba lagi.",
            ) from exc
        if "503" in message or "UNAVAILABLE" in message:
            raise HTTPException(
                status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
                detail="Server AI Gemini sedang sibuk sementara. Silakan kirim ulang pesanmu beberapa detik lagi.",
            ) from exc
        raise HTTPException(
            status_code=status.HTTP_502_BAD_GATEWAY,
            detail=f"AI Assistant gagal merespons: {message}",
        ) from exc


@router.post("/actions/{action_id}/decision")
def ai_action_decision(
    action_id: str,
    payload: AiActionDecisionRequest,
    caller: tuple[str, str, str, UserRole] = Depends(_resolve_ai_caller),
):
    user_id, _user_name, _user_email, role = caller
    try:
        return resolve_ai_action(
            action_id=action_id,
            decision=payload.decision,
            user_id=user_id,
            role=role,
        )
    except LookupError as exc:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail=str(exc),
        ) from exc
    except PermissionError as exc:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail=str(exc),
        ) from exc
    except ValueError as exc:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail=str(exc),
        ) from exc
    except SupabaseAPIError as exc:
        raise HTTPException(
            status_code=status.HTTP_502_BAD_GATEWAY,
            detail=f"Gagal mengeksekusi aksi ke database: {exc}",
        ) from exc
