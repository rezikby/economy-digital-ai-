import logging
from datetime import datetime, timezone
from typing import Any

from app.db.supabase import (
    SupabaseAPIError,
    supabase_service_count,
    supabase_service_request,
)
from app.services.fcm_service import send_push_to_user

logger = logging.getLogger(__name__)


def _is_missing_relation_error(exc: SupabaseAPIError) -> bool:
    return exc.code in {"42P01", "PGRST205"}


def create_notification(
    *,
    user_id: str,
    recipient_role: str,
    notif_type: str,
    title: str,
    body: str,
    entity_type: str = "complaint",
    entity_id: str,
    metadata: dict[str, Any] | None = None,
) -> None:
    if not user_id:
        return
    try:
        supabase_service_request(
            "POST",
            "rest/v1/notifications",
            payload={
                "user_id": user_id,
                "recipient_role": recipient_role,
                "type": notif_type,
                "title": title,
                "body": body,
                "entity_type": entity_type,
                "entity_id": str(entity_id),
                "metadata": metadata or {},
                "is_read": False,
            },
        )
        send_push_to_user(
            user_id=user_id,
            title=title,
            body=body,
            data={
                "type": notif_type,
                "entity_type": entity_type,
                "entity_id": str(entity_id),
            },
        )
    except (SupabaseAPIError, RuntimeError) as exc:
        if isinstance(exc, SupabaseAPIError) and _is_missing_relation_error(exc):
            logger.warning("notifications table unavailable; skipping notification")
            return
        logger.warning("Failed to create notification for %s: %s", user_id, exc)


def create_notifications_for_superadmins(
    *,
    notif_type: str,
    title: str,
    body: str,
    entity_type: str = "complaint",
    entity_id: str,
    metadata: dict[str, Any] | None = None,
) -> None:
    try:
        admins = supabase_service_request(
            "GET",
            "rest/v1/profiles",
            params={
                "select": "id",
                "or": "(is_superadmin.eq.true,role.eq.superadmin)",
                "account_status": "eq.ACTIVE",
            },
        )
    except (SupabaseAPIError, RuntimeError) as exc:
        logger.warning("Failed to load superadmins for notification: %s", exc)
        return

    if not isinstance(admins, list):
        return
    for row in admins:
        if not isinstance(row, dict) or not row.get("id"):
            continue
        create_notification(
            user_id=str(row["id"]),
            recipient_role="superadmin",
            notif_type=notif_type,
            title=title,
            body=body,
            entity_type=entity_type,
            entity_id=entity_id,
            metadata=metadata,
        )


def list_user_notifications(
    *,
    user_id: str,
    limit: int = 30,
    offset: int = 0,
    unread_only: bool = False,
) -> dict[str, Any]:
    params: dict[str, str] = {
        "select": "id,user_id,recipient_role,type,title,body,entity_type,entity_id,metadata,is_read,read_at,created_at",
        "user_id": f"eq.{user_id}",
        "order": "created_at.desc",
        "limit": str(limit),
        "offset": str(offset),
    }
    if unread_only:
        params["is_read"] = "eq.false"

    try:
        rows = supabase_service_request("GET", "rest/v1/notifications", params=params)
        unread_count = supabase_service_count(
            "rest/v1/notifications",
            params={
                "select": "id",
                "user_id": f"eq.{user_id}",
                "is_read": "eq.false",
            },
        )
    except SupabaseAPIError as exc:
        if _is_missing_relation_error(exc):
            return {"items": [], "unread_count": 0}
        raise
    except RuntimeError:
        return {"items": [], "unread_count": 0}

    items = rows if isinstance(rows, list) else []
    return {"items": items, "unread_count": unread_count}


def mark_notification_read(*, user_id: str, notification_id: str) -> dict[str, Any] | None:
    try:
        updated = supabase_service_request(
            "PATCH",
            "rest/v1/notifications",
            params={
                "id": f"eq.{notification_id}",
                "user_id": f"eq.{user_id}",
            },
            payload={
                "is_read": True,
                "read_at": datetime.now(timezone.utc).isoformat(),
            },
            prefer="return=representation",
        )
    except SupabaseAPIError as exc:
        if _is_missing_relation_error(exc):
            return None
        raise
    if isinstance(updated, list) and updated:
        return updated[0]
    return None


def mark_all_notifications_read(*, user_id: str) -> int:
    try:
        updated = supabase_service_request(
            "PATCH",
            "rest/v1/notifications",
            params={
                "user_id": f"eq.{user_id}",
                "is_read": "eq.false",
            },
            payload={
                "is_read": True,
                "read_at": datetime.now(timezone.utc).isoformat(),
            },
            prefer="return=representation",
        )
    except SupabaseAPIError as exc:
        if _is_missing_relation_error(exc):
            return 0
        raise
    return len(updated) if isinstance(updated, list) else 0
