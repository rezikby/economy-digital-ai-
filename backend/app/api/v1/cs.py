from fastapi import APIRouter, Depends, HTTPException, Query, status
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer
from pydantic import BaseModel, Field

from app.api.deps import get_current_user
from app.core.supabase_auth import SupabaseAuthError, verify_superadmin_access_token
from app.models.user import User
from app.services.cs_service import (
    add_cs_message,
    create_cs_ticket,
    get_cs_ticket,
    list_cs_tickets,
    update_cs_status,
)


router = APIRouter(tags=["customer-service"])
_bearer = HTTPBearer()


def _verified_superadmin(
    credentials: HTTPAuthorizationCredentials = Depends(_bearer),
) -> dict[str, str]:
    try:
        return verify_superadmin_access_token(credentials.credentials)
    except SupabaseAuthError as exc:
        raise HTTPException(
            status_code=exc.status_code,
            detail=exc.detail,
        ) from exc


class CreateCsTicketPayload(BaseModel):
    category: str = Field(default="Lainnya", min_length=2, max_length=60)
    subject: str = Field(min_length=3, max_length=140)
    message: str = Field(min_length=3, max_length=2000)


class CsMessagePayload(BaseModel):
    body: str = Field(min_length=1, max_length=2000)


class CsStatusUpdatePayload(BaseModel):
    status: str = Field(pattern="^(OPEN|IN_PROGRESS|RESOLVED|CLOSED)$")


# ============================================================================
# USER (PEMBELI & PENJUAL) CS ENDPOINTS
# ============================================================================
@router.get("/cs/tickets")
def list_my_cs_tickets(
    status_filter: str | None = Query(default=None, alias="status"),
    current_user: User = Depends(get_current_user),
):
    return list_cs_tickets(
        user_id=str(current_user.id),
        status_filter=status_filter,
    )


@router.post("/cs/tickets", status_code=status.HTTP_201_CREATED)
def create_my_cs_ticket(
    payload: CreateCsTicketPayload,
    current_user: User = Depends(get_current_user),
):
    return create_cs_ticket(
        user_id=str(current_user.id),
        user_name=current_user.name or current_user.email,
        user_email=current_user.email,
        user_role=current_user.role.value,
        category=payload.category,
        subject=payload.subject,
        message=payload.message,
    )


@router.get("/cs/tickets/{ticket_id}")
def get_my_cs_ticket(
    ticket_id: str,
    current_user: User = Depends(get_current_user),
):
    ticket = get_cs_ticket(ticket_id)
    if not ticket or str(ticket.get("user_id")) != str(current_user.id):
        raise HTTPException(status_code=404, detail="Pengajuan CS tidak ditemukan.")
    return ticket


@router.post("/cs/tickets/{ticket_id}/messages", status_code=status.HTTP_201_CREATED)
def reply_my_cs_ticket(
    ticket_id: str,
    payload: CsMessagePayload,
    current_user: User = Depends(get_current_user),
):
    ticket = get_cs_ticket(ticket_id)
    if not ticket or str(ticket.get("user_id")) != str(current_user.id):
        raise HTTPException(status_code=404, detail="Pengajuan CS tidak ditemukan.")
    updated = add_cs_message(
        ticket_id=ticket_id,
        sender_id=str(current_user.id),
        sender_name=current_user.name or current_user.email,
        sender_role=current_user.role.value,
        body=payload.body,
    )
    return updated


# ============================================================================
# SUPER ADMIN CS ENDPOINTS
# ============================================================================
@router.get("/admin/cs/tickets")
def admin_list_cs_tickets(
    status_filter: str | None = Query(default=None, alias="status"),
    _admin: dict[str, str] = Depends(_verified_superadmin),
):
    return list_cs_tickets(status_filter=status_filter)


@router.get("/admin/cs/tickets/{ticket_id}")
def admin_get_cs_ticket(
    ticket_id: str,
    _admin: dict[str, str] = Depends(_verified_superadmin),
):
    ticket = get_cs_ticket(ticket_id)
    if not ticket:
        raise HTTPException(status_code=404, detail="Pengajuan CS tidak ditemukan.")
    return ticket


@router.post("/admin/cs/tickets/{ticket_id}/messages", status_code=status.HTTP_201_CREATED)
def admin_reply_cs_ticket(
    ticket_id: str,
    payload: CsMessagePayload,
    admin: dict[str, str] = Depends(_verified_superadmin),
):
    updated = add_cs_message(
        ticket_id=ticket_id,
        sender_id=str(admin.get("user_id") or "superadmin"),
        sender_name=str(admin.get("display_name") or admin.get("email") or "Super Admin"),
        sender_role="superadmin",
        body=payload.body,
    )
    if not updated:
        raise HTTPException(status_code=404, detail="Pengajuan CS tidak ditemukan.")
    return updated


@router.patch("/admin/cs/tickets/{ticket_id}/status")
def admin_update_cs_ticket_status(
    ticket_id: str,
    payload: CsStatusUpdatePayload,
    _admin: dict[str, str] = Depends(_verified_superadmin),
):
    try:
        updated = update_cs_status(ticket_id=ticket_id, new_status=payload.status)
    except ValueError as exc:
        raise HTTPException(status_code=400, detail=str(exc)) from exc
    if not updated:
        raise HTTPException(status_code=404, detail="Pengajuan CS tidak ditemukan.")
    return updated
