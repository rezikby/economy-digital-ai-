from collections.abc import Mapping
from typing import Any

import httpx

from app.core.config import settings


class SupabaseAPIError(Exception):
    def __init__(self, status_code: int, payload: Any) -> None:
        self.status_code = status_code
        self.code = payload.get("code") if isinstance(payload, dict) else None
        if isinstance(payload, dict):
            message = (
                payload.get("msg")
                or payload.get("message")
                or payload.get("error_description")
                or payload.get("error")
            )
        else:
            message = None
        super().__init__(message or "Supabase API request failed")


def supabase_request(
    method: str,
    resource: str,
    *,
    access_token: str | None = None,
    params: Mapping[str, str] | None = None,
    payload: Mapping[str, Any] | None = None,
    prefer: str | None = None,
) -> Any:
    if not settings.supabase_url or not settings.supabase_publishable_key:
        raise RuntimeError(
            "SUPABASE_URL and SUPABASE_PUBLISHABLE_KEY must be configured"
        )

    headers = {
        "apikey": settings.supabase_publishable_key,
        "Authorization": f"Bearer {access_token or settings.supabase_publishable_key}",
    }
    if payload is not None:
        headers["Content-Type"] = "application/json"
    if prefer is not None:
        headers["Prefer"] = prefer

    try:
        response = httpx.request(
            method,
            f"{settings.supabase_url.rstrip('/')}/{resource.lstrip('/')}",
            headers=headers,
            params=params,
            json=payload,
            timeout=10.0,
        )
    except httpx.TimeoutException as exc:
        raise SupabaseAPIError(504, "Supabase request timed out") from exc
    except httpx.RequestError as exc:
        raise SupabaseAPIError(502, "Supabase is unavailable") from exc

    if not response.is_success:
        try:
            error_payload = response.json()
        except ValueError:
            error_payload = {"message": "Supabase returned an invalid error response"}
        raise SupabaseAPIError(response.status_code, error_payload)

    if not response.content:
        return None

    try:
        return response.json()
    except ValueError as exc:
        raise SupabaseAPIError(502, "Supabase returned an invalid response") from exc


def supabase_service_request(
    method: str,
    resource: str,
    *,
    params: Mapping[str, str] | None = None,
    payload: Mapping[str, Any] | None = None,
    prefer: str | None = None,
) -> Any:
    response = _supabase_service_response(
        method,
        resource,
        params=params,
        payload=payload,
        prefer=prefer,
    )
    return _json_response(response)


def supabase_service_page(
    resource: str,
    *,
    params: Mapping[str, str],
    offset: int,
    limit: int,
) -> tuple[Any, int]:
    response = _supabase_service_response(
        "GET",
        resource,
        params=params,
        prefer="count=exact",
        range_header=f"{offset}-{offset + limit - 1}",
    )
    total = response.headers.get("content-range", "").rpartition("/")[2]
    if not total.isdecimal():
        raise SupabaseAPIError(
            502,
            {"message": "Supabase did not return an exact row count"},
        )
    return _json_response(response), int(total)


def _supabase_service_response(
    method: str,
    resource: str,
    *,
    params: Mapping[str, str] | None = None,
    payload: Mapping[str, Any] | None = None,
    prefer: str | None = None,
    range_header: str | None = None,
) -> httpx.Response:
    if not settings.supabase_url or not settings.supabase_service_role_key:
        raise RuntimeError(
            "SUPABASE_URL and SUPABASE_SERVICE_ROLE_KEY must be configured "
            "for Super Admin account management"
        )

    headers = {
        "apikey": settings.supabase_service_role_key,
        "Authorization": f"Bearer {settings.supabase_service_role_key}",
    }
    if payload is not None:
        headers["Content-Type"] = "application/json"
    if prefer is not None:
        headers["Prefer"] = prefer
    if range_header is not None:
        headers["Range"] = range_header

    try:
        response = httpx.request(
            method,
            f"{settings.supabase_url.rstrip('/')}/{resource.lstrip('/')}",
            headers=headers,
            params=params,
            json=payload,
            timeout=10.0,
        )
    except httpx.TimeoutException as exc:
        raise SupabaseAPIError(504, "Supabase request timed out") from exc
    except httpx.RequestError as exc:
        raise SupabaseAPIError(502, "Supabase is unavailable") from exc

    if not response.is_success:
        try:
            error_payload = response.json()
        except ValueError:
            error_payload = {"message": "Supabase returned an invalid error response"}
        raise SupabaseAPIError(response.status_code, error_payload)

    return response


def _json_response(response: httpx.Response) -> Any:
    if not response.content:
        return None

    try:
        return response.json()
    except ValueError as exc:
        raise SupabaseAPIError(502, "Supabase returned an invalid response") from exc


def supabase_count(
    resource: str,
    *,
    access_token: str,
    params: Mapping[str, str] | None = None,
) -> int:
    if not settings.supabase_url or not settings.supabase_publishable_key:
        raise RuntimeError(
            "SUPABASE_URL and SUPABASE_PUBLISHABLE_KEY must be configured"
        )

    try:
        response = httpx.request(
            "HEAD",
            f"{settings.supabase_url.rstrip('/')}/{resource.lstrip('/')}",
            headers={
                "apikey": settings.supabase_publishable_key,
                "Authorization": f"Bearer {access_token}",
                "Prefer": "count=exact",
                "Range": "0-0",
            },
            params=params,
            timeout=10.0,
        )
    except httpx.TimeoutException as exc:
        raise SupabaseAPIError(504, "Supabase request timed out") from exc
    except httpx.RequestError as exc:
        raise SupabaseAPIError(502, "Supabase is unavailable") from exc

    if not response.is_success:
        try:
            error_payload = response.json()
        except ValueError:
            error_payload = {"message": "Supabase returned an invalid error response"}
        raise SupabaseAPIError(response.status_code, error_payload)

    content_range = response.headers.get("content-range", "")
    total = content_range.rpartition("/")[2]
    if not total.isdecimal():
        raise SupabaseAPIError(
            502,
            {"message": "Supabase did not return an exact row count"},
        )
    return int(total)


def supabase_service_count(
    resource: str,
    *,
    params: Mapping[str, str] | None = None,
) -> int:
    if not settings.supabase_url or not settings.supabase_service_role_key:
        raise RuntimeError(
            "SUPABASE_URL and SUPABASE_SERVICE_ROLE_KEY must be configured "
            "for Super Admin account management"
        )

    try:
        response = httpx.request(
            "HEAD",
            f"{settings.supabase_url.rstrip('/')}/{resource.lstrip('/')}",
            headers={
                "apikey": settings.supabase_service_role_key,
                "Authorization": f"Bearer {settings.supabase_service_role_key}",
                "Prefer": "count=exact",
                "Range": "0-0",
            },
            params=params,
            timeout=10.0,
        )
    except httpx.TimeoutException as exc:
        raise SupabaseAPIError(504, "Supabase request timed out") from exc
    except httpx.RequestError as exc:
        raise SupabaseAPIError(502, "Supabase is unavailable") from exc

    if not response.is_success:
        try:
            error_payload = response.json()
        except ValueError:
            error_payload = {"message": "Supabase returned an invalid error response"}
        raise SupabaseAPIError(response.status_code, error_payload)

    content_range = response.headers.get("content-range", "")
    total = content_range.rpartition("/")[2]
    if not total.isdecimal():
        raise SupabaseAPIError(
            502,
            {"message": "Supabase did not return an exact row count"},
        )
    return int(total)


def supabase_storage_upload(
    *,
    bucket: str,
    path: str,
    content: bytes,
    content_type: str,
    upsert: bool = False,
) -> Any:
    if not settings.supabase_url or not settings.supabase_service_role_key:
        raise RuntimeError(
            "SUPABASE_URL and SUPABASE_SERVICE_ROLE_KEY must be configured"
        )

    clean_path = path.lstrip("/")
    headers = {
        "apikey": settings.supabase_service_role_key,
        "Authorization": f"Bearer {settings.supabase_service_role_key}",
        "Content-Type": content_type,
        "x-upsert": "true" if upsert else "false",
    }

    try:
        response = httpx.post(
            f"{settings.supabase_url.rstrip('/')}/storage/v1/object/{bucket}/{clean_path}",
            headers=headers,
            content=content,
            timeout=20.0,
        )
    except httpx.TimeoutException as exc:
        raise SupabaseAPIError(504, "Supabase storage upload timed out") from exc
    except httpx.RequestError as exc:
        raise SupabaseAPIError(502, "Supabase storage is unavailable") from exc

    if not response.is_success:
        try:
            error_payload = response.json()
        except ValueError:
            error_payload = {"message": "Supabase storage upload failed"}
        raise SupabaseAPIError(response.status_code, error_payload)

    return _json_response(response)


def supabase_storage_create_signed_url(
    *,
    bucket: str,
    path: str,
    expires_in: int = 3600,
) -> str | None:
    if not settings.supabase_url or not settings.supabase_service_role_key:
        return None

    clean_path = path.lstrip("/")
    try:
        response = httpx.post(
            f"{settings.supabase_url.rstrip('/')}/storage/v1/object/sign/{bucket}/{clean_path}",
            headers={
                "apikey": settings.supabase_service_role_key,
                "Authorization": f"Bearer {settings.supabase_service_role_key}",
                "Content-Type": "application/json",
            },
            json={"expiresIn": expires_in},
            timeout=10.0,
        )
    except httpx.RequestError:
        return None

    if not response.is_success:
        return None

    try:
        data = response.json()
    except ValueError:
        return None
    if not isinstance(data, dict):
        return None
    signed = data.get("signedURL") or data.get("signedUrl")
    if not isinstance(signed, str) or not signed:
        return None
    if signed.startswith("http://") or signed.startswith("https://"):
        return signed
    base = settings.supabase_url.rstrip("/")
    if signed.startswith("/storage/v1"):
        return f"{base}{signed}"
    if signed.startswith("/"):
        return f"{base}/storage/v1{signed}"
    return f"{base}/storage/v1/{signed}"
