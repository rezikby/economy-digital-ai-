from fastapi import APIRouter, Depends, HTTPException, status
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer

from app.core.supabase_auth import (
    SupabaseAuthError,
    verify_superadmin_access_token,
)
from app.core.security import UserRole
from app.db.supabase import SupabaseAPIError, supabase_request
from app.schemas.user_schema import (
    TokenResponse,
    UserLogin,
    UserRegister,
    UserResponse,
)


router = APIRouter(prefix="/auth", tags=["auth"])
bearer_scheme = HTTPBearer()


@router.get("/admin/verify")
def verify_admin_session(
    credentials: HTTPAuthorizationCredentials = Depends(bearer_scheme),
) -> dict[str, str]:
    try:
        return verify_superadmin_access_token(credentials.credentials)
    except SupabaseAuthError as exc:
        raise HTTPException(
            status_code=exc.status_code,
            detail=exc.detail,
        ) from exc


@router.post("/register", response_model=UserResponse, status_code=status.HTTP_201_CREATED)
def register(payload: UserRegister):
    role = UserRole.PENJUAL if payload.role == UserRole.PENJUAL else UserRole.PEMBELI
    try:
        result = supabase_request(
            "POST",
            "auth/v1/signup",
            payload={
                "email": str(payload.email),
                "password": payload.password,
                "data": {"name": payload.name, "role": role.value},
            },
        )
    except SupabaseAPIError as exc:
        message = str(exc).lower()
        if exc.status_code == 422 and (
            exc.code in {"user_already_exists", "email_exists"}
            or "already registered" in message
            or "already exists" in message
        ):
            raise HTTPException(
                status_code=status.HTTP_409_CONFLICT,
                detail="Email sudah terdaftar",
            ) from exc
        raise HTTPException(
            status_code=status.HTTP_502_BAD_GATEWAY,
            detail="Supabase Auth gagal mendaftarkan user",
        ) from exc

    user = result.get("user", result) if isinstance(result, dict) else {}
    if not user.get("id") or not user.get("email"):
        raise HTTPException(
            status_code=status.HTTP_502_BAD_GATEWAY,
            detail="Supabase Auth mengembalikan data user yang tidak valid",
        )
    return UserResponse(
        id=user["id"],
        name=payload.name,
        email=user["email"],
        role=role,
    )


@router.post("/login", response_model=TokenResponse)
def login(payload: UserLogin):
    try:
        result = supabase_request(
            "POST",
            "auth/v1/token",
            params={"grant_type": "password"},
            payload={
                "email": str(payload.email),
                "password": payload.password,
            },
        )
    except SupabaseAPIError as exc:
        if exc.status_code in {400, 401, 403}:
            raise HTTPException(
                status_code=status.HTTP_401_UNAUTHORIZED,
                detail="Email atau password salah",
            ) from exc
        raise HTTPException(
            status_code=status.HTTP_502_BAD_GATEWAY,
            detail="Supabase Auth gagal memproses login",
        ) from exc

    if not isinstance(result, dict) or not result.get("access_token"):
        raise HTTPException(
            status_code=status.HTTP_502_BAD_GATEWAY,
            detail="Supabase Auth tidak mengembalikan access token",
        )
    return TokenResponse(access_token=result["access_token"])

