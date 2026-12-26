import logging
import re
import secrets
from datetime import datetime, timedelta, timezone
from pathlib import Path
from typing import Any

from fastapi import HTTPException, status

from app.db.supabase import (
    SupabaseAPIError,
    supabase_service_page,
    supabase_service_request,
    supabase_storage_create_signed_url,
    supabase_storage_upload,
)
from app.models.user import User
from app.schemas.complaint_schema import (
    AdminAttachmentModerateRequest,
    AdminComplaintCloseRequest,
    AdminComplaintDecisionRequest,
    AdminComplaintReopenRequest,
    AdminComplaintStatusUpdate,
    BuyerEscalateRequest,
    BuyerProposalResponse,
    ComplaintMessageCreate,
    CreateComplaintRequest,
    SellerProposalCreate,
)
from app.services.notification_service import (
    create_notification,
    create_notifications_for_superadmins,
)
from app.services.seller_audit import record_seller_audit

logger = logging.getLogger(__name__)

_BUCKET_NAME = "complaint-attachments"
_MAX_ATTACHMENT_BYTES = 5 * 1024 * 1024  # 5 MB
_ALLOWED_CONTENT_TYPES = {
    "image/jpeg": {".jpg", ".jpeg"},
    "image/png": {".png"},
    "image/webp": {".webp"},
    "application/pdf": {".pdf"},
}

_ALL_STATUSES = (
    "OPEN",
    "WAITING_SELLER",
    "WAITING_BUYER",
    "UNDER_REVIEW",
    "RESOLVED",
    "REJECTED",
    "CLOSED",
)

_CATEGORY_LABELS = {
    "DAMAGED": "Barang Rusak / Cacat",
    "NOT_AS_DESCRIBED": "Tidak Sesuai Deskripsi",
    "MISSING_ITEM": "Barang Kurang / Tidak Lengkap",
    "WRONG_ITEM": "Salah Kirim Produk",
    "LATE_DELIVERY": "Pengiriman Terlambat",
    "OTHER": "Lainnya",
}

_RESOLUTION_LABELS = {
    "REFUND": "Pengembalian Dana (Refund)",
    "RESHIP": "Pengiriman Ulang",
    "VOUCHER": "Kompensasi Voucher",
    "CANCEL": "Pembatalan Pesanan",
    "REJECT": "Penolakan Komplain",
}


def _generate_ticket_number() -> str:
    stamp = datetime.now(timezone.utc).strftime("%Y%m%d")
    suffix = secrets.token_hex(3).upper()
    return f"CMP-{stamp}-{suffix}"


def _sanitize_filename(filename: str) -> str:
    base = Path(filename or "lampiran").name
    cleaned = re.sub(r"[^A-Za-z0-9._-]+", "_", base).strip("._")
    return cleaned[:100] or "lampiran"


def _detect_magic_mime(content: bytes) -> str | None:
    if content.startswith(b"\xff\xd8\xff"):
        return "image/jpeg"
    if content.startswith(b"\x89PNG\r\n\x1a\n"):
        return "image/png"
    if len(content) >= 12 and content[:4] == b"RIFF" and content[8:12] == b"WEBP":
        return "image/webp"
    if content.startswith(b"%PDF-"):
        return "application/pdf"
    return None


def validate_attachment_file(
    *,
    filename: str,
    content_type: str | None,
    content: bytes,
) -> tuple[str, str]:
    if not content:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="File lampiran tidak boleh kosong.",
        )
    if len(content) > _MAX_ATTACHMENT_BYTES:
        raise HTTPException(
            status_code=status.HTTP_413_CONTENT_TOO_LARGE,
            detail="Ukuran file lampiran maksimal 5 MB.",
        )

    safe_name = _sanitize_filename(filename)
    ext = Path(safe_name).suffix.lower()
    normalized_type = (content_type or "").split(";")[0].strip().lower()
    detected_type = _detect_magic_mime(content)

    if detected_type is None:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Format file tidak didukung. Gunakan JPG, PNG, WEBP, atau PDF.",
        )

    if normalized_type and normalized_type != "application/octet-stream":
        if normalized_type not in _ALLOWED_CONTENT_TYPES:
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail="Tipe konten lampiran harus JPG, PNG, WEBP, atau PDF.",
            )
        if normalized_type != detected_type:
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail="Isi file tidak sesuai dengan tipe konten yang dikirim.",
            )

    allowed_exts = _ALLOWED_CONTENT_TYPES[detected_type]
    if ext and ext not in allowed_exts:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Ekstensi file tidak sesuai dengan isi file.",
        )
    if not ext:
        safe_name = f"{safe_name}{next(iter(allowed_exts))}"

    return safe_name, detected_type


def _record_event(
    *,
    complaint_id: str,
    actor_id: str | None,
    actor_role: str,
    event_type: str,
    from_status: str | None = None,
    to_status: str | None = None,
    note: str | None = None,
    metadata: dict[str, Any] | None = None,
) -> dict[str, Any] | None:
    rows = supabase_service_request(
        "POST",
        "rest/v1/complaint_events",
        payload={
            "complaint_id": complaint_id,
            "actor_id": actor_id,
            "actor_role": actor_role,
            "event_type": event_type,
            "from_status": from_status,
            "to_status": to_status,
            "note": note,
            "metadata": metadata or {},
        },
        prefer="return=representation",
    )
    if isinstance(rows, list) and rows:
        return rows[0]
    return None


def _record_admin_audit(
    *,
    admin_id: str,
    action: str,
    details: dict[str, Any],
) -> None:
    try:
        supabase_service_request(
            "POST",
            "rest/v1/ai_audit_logs",
            payload={
                "actor_id": admin_id,
                "actor_role": "superadmin",
                "action": action,
                "details": details,
                "requires_approval": False,
            },
        )
    except (SupabaseAPIError, RuntimeError) as exc:
        logger.warning("Failed to record admin complaint audit %s: %s", action, exc)


def _load_profile_map(user_ids: set[str]) -> dict[str, dict[str, Any]]:
    clean_ids = sorted({uid for uid in user_ids if uid})
    if not clean_ids:
        return {}
    try:
        rows = supabase_service_request(
            "GET",
            "rest/v1/profiles",
            params={
                "select": "id,name,full_name,email,role",
                "id": f"in.({','.join(clean_ids)})",
            },
        )
    except SupabaseAPIError:
        return {}
    if not isinstance(rows, list):
        return {}
    result: dict[str, dict[str, Any]] = {}
    for row in rows:
        if isinstance(row, dict) and row.get("id"):
            result[str(row["id"])] = row
    return result


def _display_name(profile: dict[str, Any] | None, fallback: str) -> str:
    if not profile:
        return fallback
    for key in ("full_name", "name", "email"):
        val = profile.get(key)
        if isinstance(val, str) and val.strip():
            return val.strip()
    return fallback


def _load_orders_map(order_ids: set[str]) -> dict[str, dict[str, Any]]:
    clean_ids = sorted({oid for oid in order_ids if oid})
    if not clean_ids:
        return {}
    try:
        rows = supabase_service_request(
            "GET",
            "rest/v1/orders",
            params={
                "select": "id,status,total,product_name,quantity,buyer_name,created_at",
                "id": f"in.({','.join(clean_ids)})",
            },
        )
    except SupabaseAPIError:
        return {}
    if not isinstance(rows, list):
        return {}
    return {
        str(row["id"]): row
        for row in rows
        if isinstance(row, dict) and row.get("id") is not None
    }


def _hydrate_complaints(rows: list[dict[str, Any]]) -> list[dict[str, Any]]:
    if not rows:
        return []
    profile_ids: set[str] = set()
    order_ids: set[str] = set()
    for row in rows:
        for field in ("buyer_id", "seller_id", "proposed_by", "decided_by", "closed_by"):
            if row.get(field):
                profile_ids.add(str(row[field]))
        if row.get("order_id") is not None:
            order_ids.add(str(row["order_id"]))

    profiles = _load_profile_map(profile_ids)
    orders = _load_orders_map(order_ids)

    enriched: list[dict[str, Any]] = []
    for row in rows:
        item = dict(row)
        buyer_id = str(item.get("buyer_id") or "")
        seller_id = str(item.get("seller_id") or "")
        order_id = str(item.get("order_id") or "")
        order = orders.get(order_id)
        item["buyer_name"] = _display_name(profiles.get(buyer_id), "Pembeli")
        item["seller_name"] = _display_name(profiles.get(seller_id), "Penjual")
        item["category_label"] = _CATEGORY_LABELS.get(
            str(item.get("category") or ""), str(item.get("category") or "")
        )
        if order:
            item["order_summary"] = {
                "id": str(order.get("id")),
                "status": order.get("status"),
                "total": order.get("total"),
                "product_name": order.get("product_name"),
                "quantity": order.get("quantity"),
                "created_at": order.get("created_at"),
            }
        else:
            item["order_summary"] = None
        enriched.append(item)
    return enriched


def _fetch_complaint_or_404(complaint_id: str) -> dict[str, Any]:
    rows = supabase_service_request(
        "GET",
        "rest/v1/complaints",
        params={
            "select": "*",
            "id": f"eq.{complaint_id}",
            "limit": "1",
        },
    )
    if not isinstance(rows, list) or not rows:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Komplain tidak ditemukan.",
        )
    return rows[0]


def _assert_participant_access(
    complaint: dict[str, Any],
    *,
    actor_id: str,
    viewer_role: str,
) -> None:
    if viewer_role == "superadmin":
        return
    if viewer_role == "pembeli" and str(complaint.get("buyer_id")) == actor_id:
        return
    if viewer_role == "penjual" and str(complaint.get("seller_id")) == actor_id:
        return
    raise HTTPException(
        status_code=status.HTTP_403_FORBIDDEN,
        detail="Anda tidak memiliki akses ke komplain ini.",
    )


def _assert_not_closed(complaint: dict[str, Any]) -> None:
    if str(complaint.get("status") or "").upper() == "CLOSED":
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail="Komplain sudah ditutup oleh superadmin dan tidak dapat diubah tanpa dibuka kembali.",
        )


def create_buyer_complaint(
    *,
    current_user: User,
    payload: CreateComplaintRequest,
) -> dict[str, Any]:
    orders = supabase_service_request(
        "GET",
        "rest/v1/orders",
        params={
            "select": "id,buyer_id,seller_id,business_id,status,total,product_name",
            "id": f"eq.{payload.order_id}",
            "buyer_id": f"eq.{current_user.id}",
            "limit": "1",
        },
    )
    if not isinstance(orders, list) or not orders:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Pesanan tidak ditemukan atau bukan milik Anda.",
        )
    order = orders[0]
    order_status = str(order.get("status") or "").lower()
    if order_status in {"cancelled"}:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Pesanan yang sudah dibatalkan tidak dapat dikomplain.",
        )

    seller_id = order.get("seller_id")
    if not seller_id and order.get("business_id"):
        biz_rows = supabase_service_request(
            "GET",
            "rest/v1/businesses",
            params={
                "select": "owner_id",
                "id": f"eq.{order['business_id']}",
                "limit": "1",
            },
        )
        if isinstance(biz_rows, list) and biz_rows:
            seller_id = biz_rows[0].get("owner_id")

    if not seller_id:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Penjual pada pesanan ini tidak ditemukan.",
        )

    existing_active = supabase_service_request(
        "GET",
        "rest/v1/complaints",
        params={
            "select": "id,ticket_number,status",
            "order_id": f"eq.{payload.order_id}",
            "status": "neq.CLOSED",
            "limit": "1",
        },
    )
    if isinstance(existing_active, list) and existing_active:
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail=(
                f"Pesanan ini sudah memiliki komplain aktif "
                f"({existing_active[0].get('ticket_number')})."
            ),
        )

    now = datetime.now(timezone.utc)
    ticket_number = _generate_ticket_number()
    created_rows = supabase_service_request(
        "POST",
        "rest/v1/complaints",
        payload={
            "ticket_number": ticket_number,
            "order_id": order["id"],
            "buyer_id": str(current_user.id),
            "seller_id": str(seller_id),
            "category": payload.category,
            "title": payload.title,
            "description": payload.description,
            "status": "OPEN",
            "estimated_response_at": (now + timedelta(hours=24)).isoformat(),
            "sla_due_at": (now + timedelta(hours=48)).isoformat(),
            "proposal_status": "NONE",
        },
        prefer="return=representation",
    )
    if not isinstance(created_rows, list) or not created_rows:
        raise HTTPException(
            status_code=status.HTTP_502_BAD_GATEWAY,
            detail="Gagal membuat tiket komplain.",
        )
    complaint = created_rows[0]
    complaint_id = str(complaint["id"])

    # Initial buyer description as first thread message
    supabase_service_request(
        "POST",
        "rest/v1/complaint_messages",
        payload={
            "complaint_id": complaint_id,
            "sender_id": str(current_user.id),
            "sender_role": "pembeli",
            "body": payload.description,
            "is_internal": False,
            "message_type": "MESSAGE",
            "metadata": {"initial": True},
        },
    )

    _record_event(
        complaint_id=complaint_id,
        actor_id=str(current_user.id),
        actor_role="pembeli",
        event_type="COMPLAINT_CREATED",
        from_status=None,
        to_status="OPEN",
        note=payload.title,
        metadata={"ticket_number": ticket_number, "category": payload.category},
    )

    create_notification(
        user_id=str(seller_id),
        recipient_role="penjual",
        notif_type="COMPLAINT_CREATED",
        title=f"Komplain Baru {ticket_number}",
        body=f"Pembeli mengajukan komplain: {payload.title}",
        entity_id=complaint_id,
        metadata={"ticket_number": ticket_number, "order_id": str(order["id"])},
    )
    create_notifications_for_superadmins(
        notif_type="COMPLAINT_CREATED",
        title=f"Tiket Komplain Baru {ticket_number}",
        body=f"Kategori {payload.category}: {payload.title}",
        entity_id=complaint_id,
        metadata={"ticket_number": ticket_number, "order_id": str(order["id"])},
    )

    return _hydrate_complaints([complaint])[0]


def list_complaints_for_buyer(
    *,
    buyer_id: str,
    status_filter: str | None = None,
    order_id: str | None = None,
) -> list[dict[str, Any]]:
    params: dict[str, str] = {
        "select": "*",
        "buyer_id": f"eq.{buyer_id}",
        "order": "updated_at.desc,created_at.desc",
    }
    if status_filter and status_filter.upper() in _ALL_STATUSES:
        params["status"] = f"eq.{status_filter.upper()}"
    if order_id:
        params["order_id"] = f"eq.{order_id}"
    rows = supabase_service_request("GET", "rest/v1/complaints", params=params)
    if not isinstance(rows, list):
        return []
    return _hydrate_complaints(rows)


def list_complaints_for_seller(
    *,
    seller_id: str,
    status_filter: str | None = None,
) -> list[dict[str, Any]]:
    params: dict[str, str] = {
        "select": "*",
        "seller_id": f"eq.{seller_id}",
        "order": "updated_at.desc,created_at.desc",
    }
    if status_filter and status_filter.upper() in _ALL_STATUSES:
        params["status"] = f"eq.{status_filter.upper()}"
    rows = supabase_service_request("GET", "rest/v1/complaints", params=params)
    if not isinstance(rows, list):
        return []
    return _hydrate_complaints(rows)


def list_complaints_for_admin(
    *,
    status_filter: str | None = None,
    category: str | None = None,
    search: str | None = None,
    limit: int = 20,
    offset: int = 0,
) -> dict[str, Any]:
    params: dict[str, str] = {
        "select": "*",
        "order": "updated_at.desc,created_at.desc",
    }
    if status_filter and status_filter.upper() in _ALL_STATUSES:
        params["status"] = f"eq.{status_filter.upper()}"
    if category and category.upper() in _CATEGORY_LABELS:
        params["category"] = f"eq.{category.upper()}"
    if search and search.strip():
        clean = search.strip().replace(",", " ")
        params["or"] = f"(ticket_number.ilike.*{clean}*,title.ilike.*{clean}*,description.ilike.*{clean}*)"

    rows, total = supabase_service_page(
        "rest/v1/complaints",
        params=params,
        offset=offset,
        limit=limit,
    )
    items = _hydrate_complaints(rows if isinstance(rows, list) else [])

    # Compute status summary across all complaints
    all_status_rows = supabase_service_request(
        "GET",
        "rest/v1/complaints",
        params={"select": "status"},
    )
    summary = {s: 0 for s in _ALL_STATUSES}
    if isinstance(all_status_rows, list):
        for r in all_status_rows:
            if isinstance(r, dict):
                st = str(r.get("status") or "").upper()
                if st in summary:
                    summary[st] += 1

    return {
        "items": items,
        "total": total,
        "limit": limit,
        "offset": offset,
        "summary": summary,
    }


def get_complaint_detail(
    *,
    complaint_id: str,
    actor_id: str,
    viewer_role: str,
) -> dict[str, Any]:
    raw_complaint = _fetch_complaint_or_404(complaint_id)
    _assert_participant_access(
        raw_complaint,
        actor_id=actor_id,
        viewer_role=viewer_role,
    )
    complaint = _hydrate_complaints([raw_complaint])[0]

    msg_params: dict[str, str] = {
        "select": "*",
        "complaint_id": f"eq.{complaint_id}",
        "order": "created_at.asc",
    }
    if viewer_role != "superadmin":
        msg_params["is_internal"] = "eq.false"
    raw_messages = supabase_service_request(
        "GET",
        "rest/v1/complaint_messages",
        params=msg_params,
    )
    messages = [
        dict(m)
        for m in (raw_messages if isinstance(raw_messages, list) else [])
        if isinstance(m, dict) and (viewer_role == "superadmin" or not m.get("is_internal"))
    ]

    att_params: dict[str, str] = {
        "select": "*",
        "complaint_id": f"eq.{complaint_id}",
        "order": "created_at.asc",
    }
    if viewer_role != "superadmin":
        att_params["moderation_status"] = "neq.REMOVED"
    raw_attachments = supabase_service_request(
        "GET",
        "rest/v1/complaint_attachments",
        params=att_params,
    )
    attachments: list[dict[str, Any]] = []
    if isinstance(raw_attachments, list):
        for att in raw_attachments:
            if not isinstance(att, dict):
                continue
            if viewer_role != "superadmin" and att.get("moderation_status") == "REMOVED":
                continue
            att_copy = dict(att)
            bucket = str(att_copy.get("storage_bucket") or _BUCKET_NAME)
            storage_path = str(att_copy.get("storage_path") or "")
            att_copy["signed_url"] = (
                supabase_storage_create_signed_url(
                    bucket=bucket,
                    path=storage_path,
                    expires_in=3600,
                )
                if storage_path
                else None
            )
            attachments.append(att_copy)

    evt_params: dict[str, str] = {
        "select": "*",
        "complaint_id": f"eq.{complaint_id}",
        "order": "created_at.asc",
    }
    if viewer_role != "superadmin":
        evt_params["event_type"] = "neq.INTERNAL_NOTE_ADDED"
    raw_events = supabase_service_request(
        "GET",
        "rest/v1/complaint_events",
        params=evt_params,
    )
    events = [
        dict(e)
        for e in (raw_events if isinstance(raw_events, list) else [])
        if isinstance(e, dict)
        and (viewer_role == "superadmin" or e.get("event_type") != "INTERNAL_NOTE_ADDED")
    ]

    sender_ids: set[str] = set()
    for m in messages:
        if m.get("sender_id"):
            sender_ids.add(str(m["sender_id"]))
    for e in events:
        if e.get("actor_id"):
            sender_ids.add(str(e["actor_id"]))
    for a in attachments:
        if a.get("uploader_id"):
            sender_ids.add(str(a["uploader_id"]))

    profiles = _load_profile_map(sender_ids)
    for m in messages:
        m["sender_name"] = _display_name(
            profiles.get(str(m.get("sender_id") or "")),
            str(m.get("sender_role") or "Pengguna").capitalize(),
        )
    for e in events:
        e["actor_name"] = _display_name(
            profiles.get(str(e.get("actor_id") or "")),
            str(e.get("actor_role") or "Sistem").capitalize(),
        )
    for a in attachments:
        a["uploader_name"] = _display_name(
            profiles.get(str(a.get("uploader_id") or "")),
            str(a.get("uploader_role") or "Pengguna").capitalize(),
        )

    return {
        "complaint": complaint,
        "messages": messages,
        "attachments": attachments,
        "events": events,
    }


def post_complaint_message(
    *,
    complaint_id: str,
    actor_id: str,
    sender_role: str,
    payload: ComplaintMessageCreate,
) -> dict[str, Any]:
    complaint = _fetch_complaint_or_404(complaint_id)
    _assert_participant_access(
        complaint,
        actor_id=actor_id,
        viewer_role=sender_role,
    )

    is_internal = bool(payload.is_internal)
    if is_internal and sender_role != "superadmin":
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Hanya superadmin yang dapat membuat catatan internal.",
        )

    current_status = str(complaint.get("status") or "OPEN").upper()
    if sender_role != "superadmin":
        _assert_not_closed(complaint)
    elif current_status == "CLOSED" and not is_internal:
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail="Komplain berstatus CLOSED. Buka kembali komplain terlebih dahulu sebelum mengirim balasan publik.",
        )

    message_type = "INTERNAL_NOTE" if is_internal else "MESSAGE"
    created_msgs = supabase_service_request(
        "POST",
        "rest/v1/complaint_messages",
        payload={
            "complaint_id": complaint_id,
            "sender_id": actor_id,
            "sender_role": sender_role,
            "body": payload.body,
            "is_internal": is_internal,
            "message_type": message_type,
        },
        prefer="return=representation",
    )
    if not isinstance(created_msgs, list) or not created_msgs:
        raise HTTPException(status_code=502, detail="Gagal mengirim pesan komplain.")
    message = created_msgs[0]

    next_status = current_status
    if not is_internal:
        if sender_role == "penjual" and current_status in {"OPEN", "WAITING_SELLER"}:
            next_status = "WAITING_BUYER"
        elif sender_role == "pembeli" and current_status in {"WAITING_BUYER", "RESOLVED", "REJECTED"}:
            next_status = "WAITING_SELLER"

        if next_status != current_status:
            supabase_service_request(
                "PATCH",
                "rest/v1/complaints",
                params={"id": f"eq.{complaint_id}"},
                payload={"status": next_status},
            )
        else:
            supabase_service_request(
                "PATCH",
                "rest/v1/complaints",
                params={"id": f"eq.{complaint_id}"},
                payload={"updated_at": datetime.now(timezone.utc).isoformat()},
            )

    event_type = (
        "INTERNAL_NOTE_ADDED"
        if is_internal
        else {
            "pembeli": "BUYER_REPLIED",
            "penjual": "SELLER_REPLIED",
            "superadmin": "ADMIN_REPLIED",
        }.get(sender_role, "MESSAGE_ADDED")
    )
    _record_event(
        complaint_id=complaint_id,
        actor_id=actor_id,
        actor_role=sender_role,
        event_type=event_type,
        from_status=current_status,
        to_status=next_status,
        note=None if is_internal else payload.body[:160],
    )

    ticket = str(complaint.get("ticket_number") or complaint_id)
    if not is_internal:
        if sender_role == "pembeli":
            create_notification(
                user_id=str(complaint["seller_id"]),
                recipient_role="penjual",
                notif_type="COMPLAINT_REPLY",
                title=f"Balasan Pembeli di {ticket}",
                body=payload.body[:120],
                entity_id=complaint_id,
                metadata={"ticket_number": ticket},
            )
        elif sender_role == "penjual":
            create_notification(
                user_id=str(complaint["buyer_id"]),
                recipient_role="pembeli",
                notif_type="COMPLAINT_REPLY",
                title=f"Balasan Penjual di {ticket}",
                body=payload.body[:120],
                entity_id=complaint_id,
                metadata={"ticket_number": ticket},
            )
        elif sender_role == "superadmin":
            for uid, r_role in (
                (str(complaint["buyer_id"]), "pembeli"),
                (str(complaint["seller_id"]), "penjual"),
            ):
                create_notification(
                    user_id=uid,
                    recipient_role=r_role,
                    notif_type="COMPLAINT_MEDIATION",
                    title=f"Pesan Mediator Admin di {ticket}",
                    body=payload.body[:120],
                    entity_id=complaint_id,
                    metadata={"ticket_number": ticket},
                )

    return message


def upload_complaint_attachment(
    *,
    complaint_id: str,
    actor_id: str,
    uploader_role: str,
    filename: str,
    content_type: str | None,
    content: bytes,
    message_id: str | None = None,
) -> dict[str, Any]:
    complaint = _fetch_complaint_or_404(complaint_id)
    _assert_participant_access(
        complaint,
        actor_id=actor_id,
        viewer_role=uploader_role,
    )
    if uploader_role != "superadmin":
        _assert_not_closed(complaint)

    safe_name, detected_mime = validate_attachment_file(
        filename=filename,
        content_type=content_type,
        content=content,
    )
    stamp = datetime.now(timezone.utc).strftime("%Y%m%d%H%M%S")
    nonce = secrets.token_hex(4)
    storage_path = f"{complaint_id}/{actor_id}/{stamp}_{nonce}_{safe_name}"

    supabase_storage_upload(
        bucket=_BUCKET_NAME,
        path=storage_path,
        content=content,
        content_type=detected_mime,
    )

    rows = supabase_service_request(
        "POST",
        "rest/v1/complaint_attachments",
        payload={
            "complaint_id": complaint_id,
            "message_id": message_id,
            "uploader_id": actor_id,
            "uploader_role": uploader_role,
            "storage_bucket": _BUCKET_NAME,
            "storage_path": storage_path,
            "file_name": safe_name,
            "content_type": detected_mime,
            "file_size_bytes": len(content),
            "moderation_status": "APPROVED",
        },
        prefer="return=representation",
    )
    if not isinstance(rows, list) or not rows:
        raise HTTPException(
            status_code=status.HTTP_502_BAD_GATEWAY,
            detail="Gagal menyimpan metadata lampiran komplain.",
        )

    attachment = dict(rows[0])
    attachment["signed_url"] = supabase_storage_create_signed_url(
        bucket=_BUCKET_NAME,
        path=storage_path,
        expires_in=3600,
    )

    _record_event(
        complaint_id=complaint_id,
        actor_id=actor_id,
        actor_role=uploader_role,
        event_type="ATTACHMENT_UPLOADED",
        note=safe_name,
        metadata={"content_type": detected_mime, "size": len(content)},
    )

    return attachment


def submit_seller_proposal(
    *,
    complaint_id: str,
    seller: User,
    payload: SellerProposalCreate,
) -> dict[str, Any]:
    complaint = _fetch_complaint_or_404(complaint_id)
    _assert_participant_access(
        complaint,
        actor_id=str(seller.id),
        viewer_role="penjual",
    )
    _assert_not_closed(complaint)

    current_status = str(complaint.get("status") or "OPEN").upper()
    if current_status in {"RESOLVED", "REJECTED"}:
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail=f"Komplain berstatus {current_status} tidak dapat diberi proposal baru.",
        )

    next_status = "UNDER_REVIEW" if current_status == "UNDER_REVIEW" else "WAITING_BUYER"
    now_iso = datetime.now(timezone.utc).isoformat()
    updated = supabase_service_request(
        "PATCH",
        "rest/v1/complaints",
        params={"id": f"eq.{complaint_id}"},
        payload={
            "proposed_resolution_type": payload.resolution_type,
            "proposed_resolution_note": payload.note,
            "proposed_by": str(seller.id),
            "proposed_at": now_iso,
            "proposal_status": "PROPOSED",
            "status": next_status,
        },
        prefer="return=representation",
    )

    res_label = _RESOLUTION_LABELS.get(payload.resolution_type, payload.resolution_type)
    supabase_service_request(
        "POST",
        "rest/v1/complaint_messages",
        payload={
            "complaint_id": complaint_id,
            "sender_id": str(seller.id),
            "sender_role": "penjual",
            "body": f"Proposal Penyelesaian ({res_label}): {payload.note}",
            "is_internal": False,
            "message_type": "PROPOSAL",
            "metadata": {"resolution_type": payload.resolution_type},
        },
    )

    _record_event(
        complaint_id=complaint_id,
        actor_id=str(seller.id),
        actor_role="penjual",
        event_type="PROPOSAL_SUBMITTED",
        from_status=current_status,
        to_status=next_status,
        note=f"{res_label}: {payload.note[:150]}",
        metadata={"resolution_type": payload.resolution_type},
    )
    record_seller_audit(
        access_token=seller.access_token,
        seller_id=str(seller.id),
        action="COMPLAINT_PROPOSAL_SUBMITTED",
        entity_type="complaint",
        entity_id=complaint_id,
        metadata={"resolution_type": payload.resolution_type},
    )

    ticket = str(complaint.get("ticket_number") or complaint_id)
    create_notification(
        user_id=str(complaint["buyer_id"]),
        recipient_role="pembeli",
        notif_type="PROPOSAL_SUBMITTED",
        title=f"Proposal Solusi untuk {ticket}",
        body=f"Penjual mengajukan {res_label}. Tinjau dan beri tanggapan.",
        entity_id=complaint_id,
        metadata={"ticket_number": ticket, "resolution_type": payload.resolution_type},
    )

    row = updated[0] if isinstance(updated, list) and updated else complaint
    return _hydrate_complaints([row])[0]


def respond_to_seller_proposal(
    *,
    complaint_id: str,
    buyer: User,
    payload: BuyerProposalResponse,
) -> dict[str, Any]:
    complaint = _fetch_complaint_or_404(complaint_id)
    _assert_participant_access(
        complaint,
        actor_id=str(buyer.id),
        viewer_role="pembeli",
    )
    _assert_not_closed(complaint)

    if str(complaint.get("proposal_status") or "").upper() != "PROPOSED":
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail="Belum ada proposal penyelesaian aktif dari penjual.",
        )

    current_status = str(complaint.get("status") or "OPEN").upper()
    now_iso = datetime.now(timezone.utc).isoformat()
    note = payload.note.strip()

    if payload.action == "accept":
        res_type = complaint.get("proposed_resolution_type") or "REFUND"
        update_payload = {
            "proposal_status": "ACCEPTED",
            "status": "RESOLVED",
            "decision_resolution_type": res_type,
            "decision_note": note or complaint.get("proposed_resolution_note") or "Disetujui pembeli",
            "decided_by": str(buyer.id),
            "decided_at": now_iso,
        }
        next_status = "RESOLVED"
        event_type = "PROPOSAL_ACCEPTED"
        msg_body = "Pembeli menyetujui proposal penyelesaian penjual." + (
            f" Catatan: {note}" if note else ""
        )
    else:
        next_status = "UNDER_REVIEW" if payload.escalate_to_admin else "WAITING_SELLER"
        update_payload = {
            "proposal_status": "REJECTED",
            "status": next_status,
        }
        event_type = "PROPOSAL_REJECTED"
        msg_body = "Pembeli menolak proposal penyelesaian penjual." + (
            f" Alasan: {note}" if note else ""
        )

    updated = supabase_service_request(
        "PATCH",
        "rest/v1/complaints",
        params={"id": f"eq.{complaint_id}"},
        payload=update_payload,
        prefer="return=representation",
    )
    supabase_service_request(
        "POST",
        "rest/v1/complaint_messages",
        payload={
            "complaint_id": complaint_id,
            "sender_id": str(buyer.id),
            "sender_role": "pembeli",
            "body": msg_body,
            "is_internal": False,
            "message_type": "SYSTEM",
        },
    )
    _record_event(
        complaint_id=complaint_id,
        actor_id=str(buyer.id),
        actor_role="pembeli",
        event_type=event_type,
        from_status=current_status,
        to_status=next_status,
        note=note or msg_body,
    )

    ticket = str(complaint.get("ticket_number") or complaint_id)
    create_notification(
        user_id=str(complaint["seller_id"]),
        recipient_role="penjual",
        notif_type=event_type,
        title=f"Tanggapan Pembeli di {ticket}",
        body=msg_body,
        entity_id=complaint_id,
        metadata={"ticket_number": ticket, "status": next_status},
    )
    if next_status in {"RESOLVED", "UNDER_REVIEW"}:
        create_notifications_for_superadmins(
            notif_type=event_type,
            title=f"Update Tiket {ticket}: {next_status}",
            body=msg_body,
            entity_id=complaint_id,
            metadata={"ticket_number": ticket, "status": next_status},
        )

    row = updated[0] if isinstance(updated, list) and updated else complaint
    return _hydrate_complaints([row])[0]


def escalate_complaint_to_admin(
    *,
    complaint_id: str,
    buyer: User,
    payload: BuyerEscalateRequest,
) -> dict[str, Any]:
    complaint = _fetch_complaint_or_404(complaint_id)
    _assert_participant_access(
        complaint,
        actor_id=str(buyer.id),
        viewer_role="pembeli",
    )
    _assert_not_closed(complaint)

    current_status = str(complaint.get("status") or "OPEN").upper()
    if current_status == "UNDER_REVIEW":
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail="Komplain sudah dalam tinjauan superadmin.",
        )

    updated = supabase_service_request(
        "PATCH",
        "rest/v1/complaints",
        params={"id": f"eq.{complaint_id}"},
        payload={"status": "UNDER_REVIEW"},
        prefer="return=representation",
    )
    supabase_service_request(
        "POST",
        "rest/v1/complaint_messages",
        payload={
            "complaint_id": complaint_id,
            "sender_id": str(buyer.id),
            "sender_role": "pembeli",
            "body": f"Pembeli meminta tinjauan superadmin: {payload.reason}",
            "is_internal": False,
            "message_type": "SYSTEM",
        },
    )
    _record_event(
        complaint_id=complaint_id,
        actor_id=str(buyer.id),
        actor_role="pembeli",
        event_type="ESCALATED_TO_ADMIN",
        from_status=current_status,
        to_status="UNDER_REVIEW",
        note=payload.reason,
    )

    ticket = str(complaint.get("ticket_number") or complaint_id)
    create_notification(
        user_id=str(complaint["seller_id"]),
        recipient_role="penjual",
        notif_type="COMPLAINT_ESCALATED",
        title=f"Komplain {ticket} Dieskalasi ke Admin",
        body=f"Alasan pembeli: {payload.reason[:120]}",
        entity_id=complaint_id,
        metadata={"ticket_number": ticket},
    )
    create_notifications_for_superadmins(
        notif_type="COMPLAINT_ESCALATED",
        title=f"Eskalasi Komplain {ticket}",
        body=f"Pembeli meminta mediasi admin: {payload.reason[:120]}",
        entity_id=complaint_id,
        metadata={"ticket_number": ticket},
    )

    row = updated[0] if isinstance(updated, list) and updated else complaint
    return _hydrate_complaints([row])[0]


def admin_update_complaint_status(
    *,
    complaint_id: str,
    admin_id: str,
    payload: AdminComplaintStatusUpdate,
) -> dict[str, Any]:
    complaint = _fetch_complaint_or_404(complaint_id)
    current_status = str(complaint.get("status") or "OPEN").upper()
    target_status = payload.status
    note = payload.note.strip()

    update_fields: dict[str, Any] = {"status": target_status}
    if target_status == "CLOSED":
        update_fields["closed_by"] = admin_id
        update_fields["closed_at"] = datetime.now(timezone.utc).isoformat()
    elif current_status == "CLOSED" and target_status != "CLOSED":
        update_fields["reopened_count"] = int(complaint.get("reopened_count") or 0) + 1
        update_fields["closed_by"] = None
        update_fields["closed_at"] = None

    updated = supabase_service_request(
        "PATCH",
        "rest/v1/complaints",
        params={"id": f"eq.{complaint_id}"},
        payload=update_fields,
        prefer="return=representation",
    )

    event_type = (
        "COMPLAINT_REOPENED"
        if current_status == "CLOSED" and target_status != "CLOSED"
        else ("COMPLAINT_CLOSED" if target_status == "CLOSED" else "STATUS_CHANGED")
    )
    _record_event(
        complaint_id=complaint_id,
        actor_id=admin_id,
        actor_role="superadmin",
        event_type=event_type,
        from_status=current_status,
        to_status=target_status,
        note=note or f"Status diubah oleh superadmin ke {target_status}",
    )
    _record_admin_audit(
        admin_id=admin_id,
        action=f"COMPLAINT_{event_type}",
        details={
            "complaint_id": complaint_id,
            "ticket_number": complaint.get("ticket_number"),
            "from_status": current_status,
            "to_status": target_status,
            "note": note,
        },
    )

    ticket = str(complaint.get("ticket_number") or complaint_id)
    for uid, r_role in (
        (str(complaint["buyer_id"]), "pembeli"),
        (str(complaint["seller_id"]), "penjual"),
    ):
        create_notification(
            user_id=uid,
            recipient_role=r_role,
            notif_type="COMPLAINT_STATUS_CHANGED",
            title=f"Status Komplain {ticket}: {target_status}",
            body=note or f"Superadmin mengubah status menjadi {target_status}.",
            entity_id=complaint_id,
            metadata={"ticket_number": ticket, "status": target_status},
        )

    row = updated[0] if isinstance(updated, list) and updated else complaint
    return _hydrate_complaints([row])[0]


def admin_decide_complaint(
    *,
    complaint_id: str,
    admin_id: str,
    payload: AdminComplaintDecisionRequest,
) -> dict[str, Any]:
    complaint = _fetch_complaint_or_404(complaint_id)
    current_status = str(complaint.get("status") or "OPEN").upper()
    now_iso = datetime.now(timezone.utc).isoformat()

    final_status = "CLOSED" if payload.close_immediately else payload.decision_status
    update_fields: dict[str, Any] = {
        "status": final_status,
        "decision_resolution_type": payload.resolution_type,
        "decision_note": payload.decision_note,
        "decided_by": admin_id,
        "decided_at": now_iso,
    }
    if final_status == "CLOSED":
        update_fields["closed_by"] = admin_id
        update_fields["closed_at"] = now_iso

    updated = supabase_service_request(
        "PATCH",
        "rest/v1/complaints",
        params={"id": f"eq.{complaint_id}"},
        payload=update_fields,
        prefer="return=representation",
    )

    res_label = _RESOLUTION_LABELS.get(payload.resolution_type, payload.resolution_type)
    supabase_service_request(
        "POST",
        "rest/v1/complaint_messages",
        payload={
            "complaint_id": complaint_id,
            "sender_id": admin_id,
            "sender_role": "superadmin",
            "body": f"Keputusan Superadmin ({res_label} • {final_status}): {payload.decision_note}",
            "is_internal": False,
            "message_type": "DECISION",
            "metadata": {
                "resolution_type": payload.resolution_type,
                "decision_status": final_status,
            },
        },
    )

    _record_event(
        complaint_id=complaint_id,
        actor_id=admin_id,
        actor_role="superadmin",
        event_type="DECISION_MADE",
        from_status=current_status,
        to_status=final_status,
        note=f"{res_label}: {payload.decision_note}",
        metadata={
            "resolution_type": payload.resolution_type,
            "close_immediately": payload.close_immediately,
        },
    )
    _record_admin_audit(
        admin_id=admin_id,
        action="COMPLAINT_DECISION_MADE",
        details={
            "complaint_id": complaint_id,
            "ticket_number": complaint.get("ticket_number"),
            "decision_status": final_status,
            "resolution_type": payload.resolution_type,
            "decision_note": payload.decision_note,
        },
    )

    ticket = str(complaint.get("ticket_number") or complaint_id)
    for uid, r_role in (
        (str(complaint["buyer_id"]), "pembeli"),
        (str(complaint["seller_id"]), "penjual"),
    ):
        create_notification(
            user_id=uid,
            recipient_role=r_role,
            notif_type="COMPLAINT_DECISION",
            title=f"Keputusan Komplain {ticket}",
            body=f"{res_label}: {payload.decision_note[:120]}",
            entity_id=complaint_id,
            metadata={
                "ticket_number": ticket,
                "status": final_status,
                "resolution_type": payload.resolution_type,
            },
        )

    row = updated[0] if isinstance(updated, list) and updated else complaint
    return _hydrate_complaints([row])[0]


def admin_close_complaint(
    *,
    complaint_id: str,
    admin_id: str,
    payload: AdminComplaintCloseRequest,
) -> dict[str, Any]:
    return admin_update_complaint_status(
        complaint_id=complaint_id,
        admin_id=admin_id,
        payload=AdminComplaintStatusUpdate(
            status="CLOSED",
            note=payload.note.strip() or "Komplain ditutup oleh superadmin.",
        ),
    )


def admin_reopen_complaint(
    *,
    complaint_id: str,
    admin_id: str,
    payload: AdminComplaintReopenRequest,
) -> dict[str, Any]:
    complaint = _fetch_complaint_or_404(complaint_id)
    if str(complaint.get("status") or "").upper() != "CLOSED":
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail="Hanya komplain berstatus CLOSED yang perlu dibuka kembali.",
        )
    return admin_update_complaint_status(
        complaint_id=complaint_id,
        admin_id=admin_id,
        payload=AdminComplaintStatusUpdate(
            status="UNDER_REVIEW",
            note=payload.note,
        ),
    )


def admin_moderate_attachment(
    *,
    complaint_id: str,
    attachment_id: str,
    admin_id: str,
    payload: AdminAttachmentModerateRequest,
) -> dict[str, Any]:
    _fetch_complaint_or_404(complaint_id)
    updated = supabase_service_request(
        "PATCH",
        "rest/v1/complaint_attachments",
        params={
            "id": f"eq.{attachment_id}",
            "complaint_id": f"eq.{complaint_id}",
        },
        payload={
            "moderation_status": payload.moderation_status,
            "moderation_note": payload.note.strip() or None,
        },
        prefer="return=representation",
    )
    if not isinstance(updated, list) or not updated:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Lampiran komplain tidak ditemukan.",
        )

    _record_event(
        complaint_id=complaint_id,
        actor_id=admin_id,
        actor_role="superadmin",
        event_type="ATTACHMENT_MODERATED",
        note=f"Status lampiran {updated[0].get('file_name')}: {payload.moderation_status}",
        metadata={
            "attachment_id": attachment_id,
            "moderation_status": payload.moderation_status,
            "moderation_note": payload.note.strip(),
        },
    )
    _record_admin_audit(
        admin_id=admin_id,
        action="COMPLAINT_ATTACHMENT_MODERATED",
        details={
            "complaint_id": complaint_id,
            "attachment_id": attachment_id,
            "moderation_status": payload.moderation_status,
        },
    )
    return updated[0]
