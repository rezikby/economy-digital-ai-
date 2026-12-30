from uuid import UUID

from fastapi import APIRouter, Depends, HTTPException, Query
from pydantic import BaseModel, Field

from app.api.deps import get_current_user
from app.db.supabase import SupabaseAPIError, supabase_service_request
from app.models.user import User
from app.services.fcm_service import send_push_to_user
from app.services.notification_service import (
    list_user_notifications,
    mark_all_notifications_read,
    mark_notification_read,
)

router = APIRouter(prefix="/notifications", tags=["notifications"])


class ChatPushRequest(BaseModel):
    conversation_id: UUID
    body: str = Field(min_length=1, max_length=500)


@router.post("/push-chat")
def push_chat_notification(
    payload: ChatPushRequest,
    current_user: User = Depends(get_current_user),
):
    """Kirim push notification FCM ke lawan bicara setelah pesan chat tersimpan."""
    try:
        rows = supabase_service_request(
            "GET",
            "rest/v1/direct_conversations",
            params={
                "select": "id,buyer_id,seller_id,buyer_name,store_name,product_name",
                "id": f"eq.{payload.conversation_id}",
                "limit": "1",
            },
        )
    except (SupabaseAPIError, RuntimeError) as exc:
        raise HTTPException(status_code=502, detail="Gagal membaca data percakapan.") from exc

    if not isinstance(rows, list) or not rows:
        raise HTTPException(status_code=404, detail="Percakapan tidak ditemukan.")

    conv = rows[0]
    buyer_id = str(conv.get("buyer_id") or "")
    seller_id = str(conv.get("seller_id") or "")
    sender_id = str(current_user.id)

    if sender_id == buyer_id:
        recipient_id = seller_id
        sender_name = str(conv.get("buyer_name") or current_user.name or "Pembeli").strip()
    elif sender_id == seller_id:
        recipient_id = buyer_id
        sender_name = str(conv.get("store_name") or current_user.name or "Penjual").strip()
    else:
        raise HTTPException(status_code=403, detail="Bukan peserta percakapan ini.")

    prod_name = str(conv.get("product_name") or "").strip()
    title = f"{sender_name} ({prod_name})" if prod_name else f"Chat dari {sender_name}"
    sent = send_push_to_user(
        user_id=recipient_id,
        title=title,
        body=payload.body.strip(),
        data={
            "type": "direct_chat",
            "conversation_id": str(payload.conversation_id),
        },
    )
    return {"sent": sent}


@router.get("")
def get_my_notifications(
    limit: int = Query(default=30, ge=1, le=100),
    offset: int = Query(default=0, ge=0),
    unread_only: bool = Query(default=False),
    current_user: User = Depends(get_current_user),
):
    return list_user_notifications(
        user_id=str(current_user.id),
        limit=limit,
        offset=offset,
        unread_only=unread_only,
    )


@router.post("/{notification_id}/read")
def read_notification(
    notification_id: UUID,
    current_user: User = Depends(get_current_user),
):
    updated = mark_notification_read(
        user_id=str(current_user.id),
        notification_id=str(notification_id),
    )
    if updated is None:
        raise HTTPException(status_code=404, detail="Notifikasi tidak ditemukan.")
    return updated


@router.post("/read-all")
def read_all_notifications(
    current_user: User = Depends(get_current_user),
):
    updated_count = mark_all_notifications_read(user_id=str(current_user.id))
    return {"updated_count": updated_count}
