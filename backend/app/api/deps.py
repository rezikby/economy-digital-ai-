from collections.abc import Callable

from fastapi import Depends, HTTPException, status
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer

from app.core.security import UserRole
from app.db.supabase import SupabaseAPIError, supabase_request
from app.models.user import User


bearer_scheme = HTTPBearer()


def _resolve_role(profile: dict) -> UserRole:
    if profile.get("is_superadmin") is True:
        return UserRole.SUPERADMIN
    if "is_seller" in profile or "is_buyer" in profile:
        if profile.get("is_seller") is True:
            return UserRole.PENJUAL
        if profile.get("is_buyer") is True:
            return UserRole.PEMBELI

    raw_role = profile.get("role")
    if raw_role in {role.value for role in UserRole}:
        return UserRole(raw_role)
    return UserRole.PEMBELI


def get_current_user(
    credentials: HTTPAuthorizationCredentials = Depends(bearer_scheme),
) -> User:
    credentials_exception = HTTPException(
        status_code=status.HTTP_401_UNAUTHORIZED,
        detail="Tidak dapat memvalidasi kredensial",
        headers={"WWW-Authenticate": "Bearer"},
    )

    try:
        auth_user = supabase_request(
            "GET",
            "auth/v1/user",
            access_token=credentials.credentials,
        )
    except SupabaseAPIError as exc:
        if exc.status_code in {401, 403}:
            raise credentials_exception from exc
        raise HTTPException(
            status_code=status.HTTP_502_BAD_GATEWAY,
            detail="Gagal memvalidasi user ke Supabase",
        ) from exc

    user_id = auth_user.get("id") if isinstance(auth_user, dict) else None
    if user_id is None:
        raise credentials_exception

    try:
        profiles = supabase_request(
            "GET",
            "rest/v1/profiles",
            access_token=credentials.credentials,
            params={
                "select": "*",
                "id": f"eq.{user_id}",
                "limit": "1",
            },
        )
    except SupabaseAPIError as exc:
        if exc.status_code in {401, 403}:
            raise credentials_exception from exc
        raise HTTPException(
            status_code=status.HTTP_502_BAD_GATEWAY,
            detail="Gagal mengambil profil user dari Supabase",
        ) from exc

    if not isinstance(profiles, list) or not profiles:
        raise credentials_exception

    profile = profiles[0]
    account_status = profile.get("account_status")
    if isinstance(account_status, str) and account_status.upper() != "ACTIVE":
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Akun pengguna tidak aktif",
        )

    display_name = profile.get("name") or profile.get("full_name") or ""
    email = profile.get("email") or auth_user.get("email") or ""

    return User(
        id=profile["id"],
        name=display_name,
        email=email,
        role=_resolve_role(profile),
        access_token=credentials.credentials,
    )


def require_roles(*allowed_roles: UserRole) -> Callable:
    def role_checker(current_user: User = Depends(get_current_user)) -> User:
        if current_user.role not in allowed_roles:
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail="Hak akses tidak mencukupi",
            )
        return current_user

    return role_checker
