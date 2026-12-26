from uuid import UUID

from fastapi import APIRouter, Depends, HTTPException, Query

from app.api.deps import get_current_user
from app.models.user import User
from app.services.notification_service import (
    list_user_notifications,
    mark_all_notifications_read,
    mark_notification_read,
)

router = APIRouter(prefix="/notifications", tags=["notifications"])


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
