from typing import Any

import httpx

from app.core.config import settings


class SupabaseAuthError(Exception):
    def __init__(self, status_code: int, detail: str) -> None:
        self.status_code = status_code
        self.detail = detail
        super().__init__(detail)


def verify_superadmin_access_token(access_token: str) -> dict[str, str]:
    if not settings.supabase_url or not settings.supabase_publishable_key:
        raise SupabaseAuthError(503, "Supabase belum dikonfigurasi di backend.")

    try:
        response = httpx.get(
            f"{settings.supabase_url.rstrip('/')}/auth/v1/user",
            headers={
                "apikey": settings.supabase_publishable_key,
                "Authorization": f"Bearer {access_token}",
            },
            timeout=10.0,
        )
    except httpx.TimeoutException as exc:
        raise SupabaseAuthError(504, "Verifikasi Supabase melewati batas waktu.") from exc
    except httpx.RequestError as exc:
        raise SupabaseAuthError(502, "Supabase tidak dapat dihubungi.") from exc

    if response.status_code in {401, 403}:
        raise SupabaseAuthError(401, "Sesi Supabase tidak valid atau sudah berakhir.")
    if not response.is_success:
        raise SupabaseAuthError(502, "Supabase gagal memverifikasi sesi.")

    try:
        user: Any = response.json()
    except ValueError as exc:
        raise SupabaseAuthError(502, "Respons Supabase tidak valid.") from exc

    if not isinstance(user, dict) or not isinstance(user.get("id"), str):
        raise SupabaseAuthError(502, "Respons Supabase tidak memuat identitas pengguna.")

    app_metadata = user.get("app_metadata")
    if (
        not isinstance(app_metadata, dict)
        or app_metadata.get("role") != "superadmin"
        or app_metadata.get("status") != "active"
    ):
        raise SupabaseAuthError(
            403,
            "Akun tidak memiliki role superadmin aktif.",
        )

    return {
        "user_id": user["id"],
        "email": user.get("email") or "",
        "role": "superadmin",
    }
