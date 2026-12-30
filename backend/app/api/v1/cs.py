from fastapi import APIRouter, Depends, HTTPException, Query, status
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer
from pydantic import BaseModel, Field

from app.api.deps import get_current_user
from app.core.supabase_auth import SupabaseAuthError, verify_superadmin_access_token
from app.db.supabase import SupabaseAPIError, supabase_service_request
from app.models.user import User
from app.services.cs_service import (
    add_cs_message,
    create_cs_ticket,
    get_cs_ticket,
    list_cs_tickets,
    update_cs_status,
)
from app.services.notification_service import (
    create_notification,
    create_notifications_for_superadmins,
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
    order_id: str | None = Field(default=None, max_length=80)
    store_name: str | None = Field(default=None, max_length=140)


class CsMessagePayload(BaseModel):
    body: str = Field(min_length=1, max_length=2000)


class CsStatusUpdatePayload(BaseModel):
    status: str = Field(pattern="^(OPEN|IN_PROGRESS|RESOLVED|CLOSED)$")


class NotifySellerPayload(BaseModel):
    message: str = Field(min_length=3, max_length=1000)
    seller_id: str | None = Field(default=None, max_length=80)


def _lookup_order_and_seller(order_id: str) -> dict[str, str | None]:
    info: dict[str, str | None] = {
        "order_summary": None,
        "seller_id": None,
        "seller_name": None,
        "seller_phone": None,
        "store_name": None,
    }
    try:
        rows = supabase_service_request(
            "GET",
            "rest/v1/orders",
            params={
                "select": "id,seller_id,status,total,created_at",
                "id": f"eq.{order_id}",
                "limit": "1",
            },
        )
        if not isinstance(rows, list) or not rows:
            return info
        order = rows[0]
        seller_id = str(order.get("seller_id") or "").strip()
        order_status = str(order.get("status") or "").strip()
        total = order.get("total") or 0
        info["seller_id"] = seller_id or None
        info["order_summary"] = f"#{order_id[:8].upper()} • {order_status} • Rp {int(float(total)):,}".replace(",", ".")

        if seller_id:
            prof = supabase_service_request(
                "GET",
                "rest/v1/profiles",
                params={
                    "select": "id,full_name,email,phone",
                    "id": f"eq.{seller_id}",
                    "limit": "1",
                },
            )
            if isinstance(prof, list) and prof:
                p = prof[0]
                info["seller_name"] = str(p.get("full_name") or p.get("email") or "").strip() or None
                info["seller_phone"] = str(p.get("phone") or "").strip() or None

            biz = supabase_service_request(
                "GET",
                "rest/v1/businesses",
                params={
                    "select": "name",
                    "owner_id": f"eq.{seller_id}",
                    "limit": "1",
                },
            )
            if isinstance(biz, list) and biz:
                info["store_name"] = str(biz[0].get("name") or "").strip() or None
    except (SupabaseAPIError, RuntimeError, ValueError, TypeError):
        pass
    return info


# ============================================================================
# USER (PEMBELI & PENJUAL) CS ENDPOINTS
# ============================================================================
@router.get("/cs/my-orders")
def list_my_cs_orders(
    current_user: User = Depends(get_current_user),
):
    uid = str(current_user.id)
    try:
        rows = supabase_service_request(
            "GET",
            "rest/v1/orders",
            params={
                "select": "id,seller_id,status,total,created_at",
                "buyer_id": f"eq.{uid}",
                "order": "created_at.desc",
                "limit": "20",
            },
        )
        if not isinstance(rows, list):
            return []
        seller_ids = sorted(
            {
                str(r.get("seller_id") or "").strip()
                for r in rows
                if isinstance(r, dict) and r.get("seller_id")
            }
        )
        store_by_owner: dict[str, str] = {}
        name_by_seller: dict[str, str] = {}
        if seller_ids:
            in_filter = f"in.({','.join(seller_ids)})"
            try:
                biz_rows = supabase_service_request(
                    "GET",
                    "rest/v1/businesses",
                    params={"select": "owner_id,name", "owner_id": in_filter},
                )
                if isinstance(biz_rows, list):
                    for b in biz_rows:
                        oid = str(b.get("owner_id") or "")
                        nm = str(b.get("name") or "").strip()
                        if oid and nm:
                            store_by_owner[oid] = nm
            except (SupabaseAPIError, RuntimeError):
                pass
            try:
                prof_rows = supabase_service_request(
                    "GET",
                    "rest/v1/profiles",
                    params={"select": "id,full_name,email", "id": in_filter},
                )
                if isinstance(prof_rows, list):
                    for p in prof_rows:
                        pid = str(p.get("id") or "")
                        nm = str(p.get("full_name") or p.get("email") or "").strip()
                        if pid and nm:
                            name_by_seller[pid] = nm
            except (SupabaseAPIError, RuntimeError):
                pass

        items = []
        for r in rows:
            oid = str(r.get("id") or "")
            sid = str(r.get("seller_id") or "")
            st = str(r.get("status") or "-")
            total = int(float(r.get("total") or 0))
            store = store_by_owner.get(sid) or name_by_seller.get(sid) or "Penjual"
            items.append(
                {
                    "order_id": oid,
                    "seller_id": sid,
                    "store_name": store,
                    "status": st,
                    "total": total,
                    "label": f"#{oid[:8].upper()} • {store} • Rp {total:,} ({st})".replace(",", "."),
                }
            )
        return items
    except (SupabaseAPIError, RuntimeError, ValueError, TypeError):
        return []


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
    extra: dict[str, str | None] = {
        "order_summary": None,
        "seller_id": None,
        "seller_name": None,
        "seller_phone": None,
        "store_name": (payload.store_name or "").strip() or None,
    }
    if payload.order_id and payload.order_id.strip():
        looked = _lookup_order_and_seller(payload.order_id.strip())
        extra["order_summary"] = looked["order_summary"]
        extra["seller_id"] = looked["seller_id"]
        extra["seller_name"] = looked["seller_name"]
        extra["seller_phone"] = looked["seller_phone"]
        if looked["store_name"]:
            extra["store_name"] = looked["store_name"]

    ticket = create_cs_ticket(
        user_id=str(current_user.id),
        user_name=current_user.name or current_user.email,
        user_email=current_user.email,
        user_role=current_user.role.value,
        category=payload.category,
        subject=payload.subject,
        message=payload.message,
        order_id=payload.order_id,
        order_summary=extra["order_summary"],
        seller_id=extra["seller_id"],
        seller_name=extra["seller_name"],
        seller_phone=extra["seller_phone"],
        store_name=extra["store_name"],
    )
    create_notifications_for_superadmins(
        notif_type="cs_ticket_created",
        title=f"Tiket CS Baru: {payload.subject[:60]}",
        body=f"{current_user.name or current_user.email}: {payload.message.strip()[:120]}",
        entity_type="cs_ticket",
        entity_id=str(ticket.get("id") or ""),
    )
    return ticket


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
    create_notifications_for_superadmins(
        notif_type="cs_ticket_reply",
        title=f"Balasan Tiket CS: {ticket.get('subject') or ticket_id}",
        body=f"{current_user.name or current_user.email}: {payload.body.strip()[:120]}",
        entity_type="cs_ticket",
        entity_id=ticket_id,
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
    owner_id = str(updated.get("user_id") or "").strip()
    if owner_id:
        create_notification(
            user_id=owner_id,
            recipient_role=str(updated.get("user_role") or "buyer"),
            notif_type="cs_admin_reply",
            title=f"Balasan CS: {updated.get('subject') or 'Tiket Anda'}",
            body=payload.body.strip()[:160],
            entity_type="cs_ticket",
            entity_id=ticket_id,
        )
    return updated


@router.post("/admin/cs/tickets/{ticket_id}/notify-seller", status_code=status.HTTP_201_CREATED)
def admin_notify_seller_from_cs(
    ticket_id: str,
    payload: NotifySellerPayload,
    admin: dict[str, str] = Depends(_verified_superadmin),
):
    ticket = get_cs_ticket(ticket_id)
    if not ticket:
        raise HTTPException(status_code=404, detail="Pengajuan CS tidak ditemukan.")

    target_seller_id = (payload.seller_id or ticket.get("seller_id") or "").strip()
    if not target_seller_id:
        raise HTTPException(
            status_code=400,
            detail="Tiket ini belum terhubung dengan ID penjual.",
        )

    order_tag = f" ({ticket.get('order_summary')})" if ticket.get("order_summary") else ""
    create_notification(
        user_id=target_seller_id,
        recipient_role="seller",
        notif_type="cs_admin_warning",
        title=f"Peringatan Admin CS{order_tag}",
        body=payload.message.strip(),
        entity_type="cs_ticket",
        entity_id=ticket_id,
        metadata={
            "ticket_number": ticket.get("ticket_number"),
            "order_id": ticket.get("order_id"),
        },
    )

    target_label = ticket.get("store_name") or ticket.get("seller_name") or "Penjual"
    updated = add_cs_message(
        ticket_id=ticket_id,
        sender_id=str(admin.get("user_id") or "superadmin"),
        sender_name=str(admin.get("display_name") or admin.get("email") or "Super Admin"),
        sender_role="superadmin",
        body=f"[Peringatan terkirim ke {target_label}]: {payload.message.strip()}",
    )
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
    owner_id = str(updated.get("user_id") or "").strip()
    if owner_id:
        create_notification(
            user_id=owner_id,
            recipient_role=str(updated.get("user_role") or "buyer"),
            notif_type="cs_status_updated",
            title="Status Tiket CS Diperbarui",
            body=f"Tiket '{updated.get('subject') or ticket_id}' kini berstatus {payload.status}.",
            entity_type="cs_ticket",
            entity_id=ticket_id,
        )
    return updated
