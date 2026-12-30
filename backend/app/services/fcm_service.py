import base64
import json
import logging
from typing import Any

import httpx
from google.auth.transport.requests import Request as GoogleAuthRequest
from google.oauth2 import service_account

from app.core.config import settings
from app.db.supabase import SupabaseAPIError, supabase_service_request

logger = logging.getLogger(__name__)

_FCM_SCOPE = "https://www.googleapis.com/auth/firebase.messaging"
_DEFAULT_CHANNEL_ID = "nusaniaga_alerts_v2"
_cached_creds: service_account.Credentials | None = None
_cached_project_id: str | None = None


def _load_credentials() -> tuple[service_account.Credentials, str] | None:
    global _cached_creds, _cached_project_id
    raw = (settings.firebase_service_account_json or "").strip()
    if not raw:
        return None

    if _cached_creds is None or not _cached_project_id:
        try:
            text = raw
            if not text.startswith("{"):
                text = base64.b64decode(text).decode("utf-8")
            info = json.loads(text)
            project_id = str(info.get("project_id") or "").strip()
            if not project_id:
                logger.warning("FIREBASE_SERVICE_ACCOUNT_JSON missing project_id")
                return None
            _cached_creds = service_account.Credentials.from_service_account_info(
                info,
                scopes=[_FCM_SCOPE],
            )
            _cached_project_id = project_id
        except Exception as exc:
            logger.warning("Failed to parse FIREBASE_SERVICE_ACCOUNT_JSON: %s", exc)
            return None

    if not _cached_creds.valid:
        try:
            _cached_creds.refresh(GoogleAuthRequest())
        except Exception as exc:
            logger.warning("Failed to refresh FCM OAuth token: %s", exc)
            return None

    return _cached_creds, _cached_project_id


def _delete_stale_token(token: str) -> None:
    try:
        supabase_service_request(
            "DELETE",
            "rest/v1/fcm_tokens",
            params={"token": f"eq.{token}"},
        )
    except (SupabaseAPIError, RuntimeError):
        pass


def send_push_to_user(
    *,
    user_id: str,
    title: str,
    body: str,
    data: dict[str, Any] | None = None,
) -> int:
    """Kirim push notification FCM HTTP v1 ke seluruh perangkat Android milik user_id."""
    if not user_id:
        return 0
    creds_info = _load_credentials()
    if creds_info is None:
        return 0
    creds, project_id = creds_info

    try:
        rows = supabase_service_request(
            "GET",
            "rest/v1/fcm_tokens",
            params={"select": "token", "user_id": f"eq.{user_id}"},
        )
    except (SupabaseAPIError, RuntimeError) as exc:
        logger.warning("Failed to load fcm_tokens for %s: %s", user_id, exc)
        return 0

    if not isinstance(rows, list) or not rows:
        return 0

    str_data = {str(k): str(v) for k, v in (data or {}).items()}
    url = f"https://fcm.googleapis.com/v1/projects/{project_id}/messages:send"
    headers = {
        "Authorization": f"Bearer {creds.token}",
        "Content-Type": "application/json",
    }

    sent = 0
    for row in rows:
        token = str(row.get("token") or "").strip()
        if not token:
            continue
        payload = {
            "message": {
                "token": token,
                "notification": {
                    "title": (title or "Nusaniaga")[:100],
                    "body": (body or "")[:240],
                },
                "data": str_data,
                "android": {
                    "priority": "HIGH",
                    "notification": {
                        "channel_id": _DEFAULT_CHANNEL_ID,
                        "icon": "ic_stat_nusaniaga",
                        "color": "#2563EB",
                        "sound": "default",
                        "default_vibrate_timings": True,
                    },
                },
            }
        }
        try:
            resp = httpx.post(url, headers=headers, json=payload, timeout=8.0)
            if resp.is_success:
                sent += 1
            elif resp.status_code in {400, 404}:
                text_upper = resp.text.upper()
                if "UNREGISTERED" in text_upper or "NOT_FOUND" in text_upper:
                    _delete_stale_token(token)
            else:
                logger.warning("FCM send failed (%s): %s", resp.status_code, resp.text[:200])
        except httpx.RequestError as exc:
            logger.warning("FCM request error: %s", exc)
    return sent
