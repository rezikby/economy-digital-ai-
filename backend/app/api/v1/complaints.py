from datetime import datetime, timezone
from uuid import UUID

from fastapi import APIRouter, Depends, File, Form, HTTPException, Query, UploadFile, status
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer
from pydantic import BaseModel, Field

from app.api.deps import require_roles
from app.core.security import UserRole
from app.core.supabase_auth import SupabaseAuthError, verify_superadmin_access_token
from app.db.supabase import SupabaseAPIError, supabase_service_request
from app.models.user import User
from app.services.refund_service import (
    get_complaint_refund,
    save_buyer_refund_account,
    save_seller_refund_proof,
)
from app.services.shipment_tracking import add_tracking_event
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
from app.services.complaint_service import (
    admin_close_complaint,
    admin_decide_complaint,
    admin_moderate_attachment,
    admin_reopen_complaint,
    admin_update_complaint_status,
    create_buyer_complaint,
    escalate_complaint_to_admin,
    get_complaint_detail,
    list_complaints_for_admin,
    list_complaints_for_buyer,
    list_complaints_for_seller,
    post_complaint_message,
    respond_to_seller_proposal,
    submit_seller_proposal,
    upload_complaint_attachment,
)

router = APIRouter(tags=["complaints"])

_BUYER_ROLES = (UserRole.PEMBELI, UserRole.PENJUAL)
_bearer_scheme = HTTPBearer()


def _verified_admin(
    credentials: HTTPAuthorizationCredentials = Depends(_bearer_scheme),
) -> dict[str, str]:
    try:
        identity = verify_superadmin_access_token(credentials.credentials)
    except SupabaseAuthError as exc:
        raise HTTPException(
            status_code=exc.status_code,
            detail=exc.detail,
        ) from exc
    return {**identity, "access_token": credentials.credentials}


async def _read_upload_bytes(file: UploadFile) -> bytes:
    content = await file.read()
    await file.close()
    return content


# ============================================================================
# PEMBELI COMPLAINT ENDPOINTS
# ============================================================================
@router.get("/pembeli/complaints")
def get_buyer_complaints(
    status_filter: str | None = Query(default=None, alias="status"),
    order_id: str | None = Query(default=None),
    current_user: User = Depends(require_roles(*_BUYER_ROLES)),
):
    return list_complaints_for_buyer(
        buyer_id=str(current_user.id),
        status_filter=status_filter,
        order_id=order_id,
    )


@router.post("/pembeli/complaints", status_code=status.HTTP_201_CREATED)
def create_complaint(
    payload: CreateComplaintRequest,
    current_user: User = Depends(require_roles(*_BUYER_ROLES)),
):
    return create_buyer_complaint(current_user=current_user, payload=payload)


@router.get("/pembeli/complaints/{complaint_id}")
def get_buyer_complaint_detail(
    complaint_id: UUID,
    current_user: User = Depends(require_roles(*_BUYER_ROLES)),
):
    return get_complaint_detail(
        complaint_id=str(complaint_id),
        actor_id=str(current_user.id),
        viewer_role="pembeli",
    )


@router.post("/pembeli/complaints/{complaint_id}/messages", status_code=status.HTTP_201_CREATED)
def buyer_reply_complaint(
    complaint_id: UUID,
    payload: ComplaintMessageCreate,
    current_user: User = Depends(require_roles(*_BUYER_ROLES)),
):
    return post_complaint_message(
        complaint_id=str(complaint_id),
        actor_id=str(current_user.id),
        sender_role="pembeli",
        payload=ComplaintMessageCreate(body=payload.body, is_internal=False),
    )


@router.post("/pembeli/complaints/{complaint_id}/attachments", status_code=status.HTTP_201_CREATED)
async def buyer_upload_complaint_attachment(
    complaint_id: UUID,
    file: UploadFile = File(...),
    message_id: UUID | None = Form(default=None),
    current_user: User = Depends(require_roles(*_BUYER_ROLES)),
):
    content = await _read_upload_bytes(file)
    return upload_complaint_attachment(
        complaint_id=str(complaint_id),
        actor_id=str(current_user.id),
        uploader_role="pembeli",
        filename=file.filename or "bukti.jpg",
        content_type=file.content_type,
        content=content,
        message_id=str(message_id) if message_id else None,
    )


@router.post("/pembeli/complaints/{complaint_id}/proposal-response")
def buyer_respond_proposal(
    complaint_id: UUID,
    payload: BuyerProposalResponse,
    current_user: User = Depends(require_roles(*_BUYER_ROLES)),
):
    return respond_to_seller_proposal(
        complaint_id=str(complaint_id),
        buyer=current_user,
        payload=payload,
    )


@router.post("/pembeli/complaints/{complaint_id}/escalate")
def buyer_escalate_complaint(
    complaint_id: UUID,
    payload: BuyerEscalateRequest,
    current_user: User = Depends(require_roles(*_BUYER_ROLES)),
):
    return escalate_complaint_to_admin(
        complaint_id=str(complaint_id),
        buyer=current_user,
        payload=payload,
    )


# ============================================================================
# PENJUAL COMPLAINT ENDPOINTS
# ============================================================================
@router.get("/penjual/complaints")
def get_seller_complaints(
    status_filter: str | None = Query(default=None, alias="status"),
    current_user: User = Depends(require_roles(UserRole.PENJUAL)),
):
    return list_complaints_for_seller(
        seller_id=str(current_user.id),
        status_filter=status_filter,
    )


@router.get("/penjual/complaints/{complaint_id}")
def get_seller_complaint_detail(
    complaint_id: UUID,
    current_user: User = Depends(require_roles(UserRole.PENJUAL)),
):
    return get_complaint_detail(
        complaint_id=str(complaint_id),
        actor_id=str(current_user.id),
        viewer_role="penjual",
    )


@router.post("/penjual/complaints/{complaint_id}/messages", status_code=status.HTTP_201_CREATED)
def seller_reply_complaint(
    complaint_id: UUID,
    payload: ComplaintMessageCreate,
    current_user: User = Depends(require_roles(UserRole.PENJUAL)),
):
    return post_complaint_message(
        complaint_id=str(complaint_id),
        actor_id=str(current_user.id),
        sender_role="penjual",
        payload=ComplaintMessageCreate(body=payload.body, is_internal=False),
    )


@router.post("/penjual/complaints/{complaint_id}/attachments", status_code=status.HTTP_201_CREATED)
async def seller_upload_complaint_attachment(
    complaint_id: UUID,
    file: UploadFile = File(...),
    message_id: UUID | None = Form(default=None),
    current_user: User = Depends(require_roles(UserRole.PENJUAL)),
):
    content = await _read_upload_bytes(file)
    return upload_complaint_attachment(
        complaint_id=str(complaint_id),
        actor_id=str(current_user.id),
        uploader_role="penjual",
        filename=file.filename or "bukti_penjual.jpg",
        content_type=file.content_type,
        content=content,
        message_id=str(message_id) if message_id else None,
    )


@router.post("/penjual/complaints/{complaint_id}/propose-resolution")
def seller_propose_resolution(
    complaint_id: UUID,
    payload: SellerProposalCreate,
    current_user: User = Depends(require_roles(UserRole.PENJUAL)),
):
    return submit_seller_proposal(
        complaint_id=str(complaint_id),
        seller=current_user,
        payload=payload,
    )


@router.post("/penjual/complaints/{complaint_id}/reship-order", status_code=status.HTTP_201_CREATED)
def seller_create_reship_order(
    complaint_id: UUID,
    current_user: User = Depends(require_roles(UserRole.PENJUAL)),
):
    cid = str(complaint_id)
    complaints = supabase_service_request(
        "GET",
        "rest/v1/complaints",
        params={"select": "*", "id": f"eq.{cid}", "limit": "1"},
    )
    if not isinstance(complaints, list) or not complaints:
        raise HTTPException(status_code=404, detail="Komplain tidak ditemukan.")
    comp = complaints[0]
    if str(comp.get("seller_id") or "") != str(current_user.id):
        raise HTTPException(
            status_code=403,
            detail="Anda bukan penjual untuk komplain ini.",
        )

    decision_type = str(comp.get("decision_resolution_type") or "").upper()
    proposed_type = str(comp.get("proposed_resolution_type") or "").upper()
    if decision_type != "RESHIP" and proposed_type != "RESHIP":
        raise HTTPException(
            status_code=400,
            detail="Komplain ini bukan keputusan Pengiriman Ulang (RESHIP).",
        )

    complaint_number = str(comp.get("complaint_number") or cid[:8])
    tag = f"[RESHIP:{complaint_number}]"

    # Cegah duplikasi pesanan pengiriman ulang untuk komplain yang sama
    existing = supabase_service_request(
        "GET",
        "rest/v1/orders",
        params={
            "select": "id,status,product_name",
            "seller_id": f"eq.{current_user.id}",
            "notes": f"ilike.*{tag}*",
            "limit": "1",
        },
    )
    if isinstance(existing, list) and existing:
        return {
            "ok": True,
            "already_exists": True,
            "order_id": str(existing[0].get("id") or ""),
            "message": "Pesanan pengiriman ulang untuk komplain ini sudah dibuat sebelumnya. Buka Pesanan Masuk → tab Diproses untuk mengirim.",
        }

    orig_order_id = str(comp.get("order_id") or "").strip()
    orig_orders = supabase_service_request(
        "GET",
        "rest/v1/orders",
        params={"select": "*", "id": f"eq.{orig_order_id}", "limit": "1"},
    )
    if not isinstance(orig_orders, list) or not orig_orders:
        raise HTTPException(status_code=404, detail="Pesanan asal tidak ditemukan.")
    orig = orig_orders[0]

    product_name = str(orig.get("product_name") or "Produk Pengganti")
    unit = str(orig.get("unit") or "pcs")
    quantity = int(float(orig.get("quantity") or 1))
    orig_unit_price = max(1, int(float(orig.get("unit_price") or 1)))
    business_id = orig.get("business_id")

    new_offer_id: str | None = None
    if business_id is not None and orig.get("product_id") is not None:
        try:
            created_offers = supabase_service_request(
                "POST",
                "rest/v1/offers",
                payload={
                    "product_id": orig.get("product_id"),
                    "business_id": str(business_id),
                    "buyer_id": orig.get("buyer_id"),
                    "product_name": f"[Pengganti] {product_name}",
                    "unit": unit,
                    "quantity": quantity,
                    "unit_price": orig_unit_price,
                    "shipping_cost": 0,
                    "total_price": orig_unit_price * quantity,
                    "status": "ACCEPTED",
                    "responded_at": datetime.now(timezone.utc).isoformat(),
                },
                prefer="return=representation",
            )
            if isinstance(created_offers, list) and created_offers:
                new_offer_id = str(created_offers[0]["id"])
        except SupabaseAPIError as exc:
            raise HTTPException(
                status_code=502,
                detail=f"Gagal menyiapkan offer pengiriman ulang: {exc}",
            ) from exc

    order_payload = {
        "buyer_id": orig.get("buyer_id"),
        "seller_id": str(current_user.id),
        "buyer_name": orig.get("buyer_name"),
        "business_id": business_id,
        "offer_id": new_offer_id,
        "product_id": orig.get("product_id"),
        "product_name": f"[Pengganti] {product_name}",
        "unit": unit,
        "quantity": quantity,
        "unit_price": 0,
        "shipping_cost": 0,
        "total": 0,
        "total_amount": 0,
        "status": "PREPARING",
        "shipping_address": orig.get("shipping_address") or "-",
        "notes": f"{tag} Pengiriman ulang pengganti untuk komplain {complaint_number}",
    }
    order_payload = {k: v for k, v in order_payload.items() if v is not None}

    try:
        created = supabase_service_request(
            "POST",
            "rest/v1/orders",
            payload=order_payload,
            prefer="return=representation",
        )
    except SupabaseAPIError as exc:
        raise HTTPException(
            status_code=502,
            detail=f"Gagal membuat pesanan pengiriman ulang: {exc}",
        ) from exc

    new_order = created[0] if isinstance(created, list) and created else {}
    new_order_id = str(new_order.get("id") or "")

    if new_order_id:
        add_tracking_event(
            order_id=new_order_id,
            status_title=f"Pesanan pengganti ({complaint_number}) sedang dikemas",
            location="Toko Penjual",
            note="Penjual menyiapkan barang pengganti tanpa biaya tambahan (Rp 0).",
            is_safe=True,
            updated_by=current_user.name or "Penjual",
        )

    try:
        post_complaint_message(
            complaint_id=cid,
            actor_id=str(current_user.id),
            sender_role="penjual",
            payload=ComplaintMessageCreate(
                body=(
                    f"Pesanan pengiriman ulang (Rp 0) telah dibuat (#{new_order_id[:8]}). "
                    "Silakan pantau pengiriman barang pengganti di menu Pesanan Saya."
                ),
                is_internal=False,
            ),
        )
    except Exception:
        pass

    return {
        "ok": True,
        "already_exists": False,
        "order_id": new_order_id,
        "message": "Pesanan pengiriman ulang (Rp 0) berhasil dibuat! Buka Pesanan Masuk → tab Diproses untuk klik Kirim & input resi baru.",
    }


class RefundAccountPayload(BaseModel):
    bank_name: str = Field(min_length=2, max_length=60)
    account_number: str = Field(min_length=4, max_length=40)
    account_holder: str = Field(min_length=2, max_length=100)


class RefundProofPayload(BaseModel):
    amount: int = Field(ge=0)
    proof_url: str = Field(default="", max_length=1000)
    note: str = Field(default="", max_length=400)


@router.get("/complaints/{complaint_id}/refund")
def get_refund_info(
    complaint_id: UUID,
    credentials: HTTPAuthorizationCredentials = Depends(HTTPBearer()),
):
    # Dapat diakses pembeli, penjual, maupun superadmin yang sudah login
    _ = credentials.credentials
    return get_complaint_refund(str(complaint_id))


@router.post("/pembeli/complaints/{complaint_id}/refund-account")
def buyer_set_refund_account(
    complaint_id: UUID,
    payload: RefundAccountPayload,
    current_user: User = Depends(require_roles(UserRole.PEMBELI, UserRole.PENJUAL)),
):
    cid = str(complaint_id)
    complaints = supabase_service_request(
        "GET",
        "rest/v1/complaints",
        params={"select": "id,buyer_id", "id": f"eq.{cid}", "limit": "1"},
    )
    if not isinstance(complaints, list) or not complaints:
        raise HTTPException(status_code=404, detail="Komplain tidak ditemukan.")
    if str(complaints[0].get("buyer_id") or "") != str(current_user.id):
        raise HTTPException(status_code=403, detail="Anda bukan pembeli untuk komplain ini.")

    saved = save_buyer_refund_account(
        complaint_id=cid,
        bank_name=payload.bank_name,
        account_number=payload.account_number,
        account_holder=payload.account_holder,
    )
    try:
        post_complaint_message(
            complaint_id=cid,
            actor_id=str(current_user.id),
            sender_role="pembeli",
            payload=ComplaintMessageCreate(
                body=(
                    f"Rekening tujuan pengembalian dana (Refund): "
                    f"{payload.bank_name.strip()} {payload.account_number.strip()} "
                    f"a.n. {payload.account_holder.strip()}."
                ),
                is_internal=False,
            ),
        )
    except Exception:
        pass
    return saved


@router.post("/penjual/complaints/{complaint_id}/refund-proof")
def seller_submit_refund_proof(
    complaint_id: UUID,
    payload: RefundProofPayload,
    current_user: User = Depends(require_roles(UserRole.PENJUAL)),
):
    cid = str(complaint_id)
    complaints = supabase_service_request(
        "GET",
        "rest/v1/complaints",
        params={"select": "id,seller_id", "id": f"eq.{cid}", "limit": "1"},
    )
    if not isinstance(complaints, list) or not complaints:
        raise HTTPException(status_code=404, detail="Komplain tidak ditemukan.")
    if str(complaints[0].get("seller_id") or "") != str(current_user.id):
        raise HTTPException(status_code=403, detail="Anda bukan penjual untuk komplain ini.")

    saved = save_seller_refund_proof(
        complaint_id=cid,
        amount=payload.amount,
        proof_url=payload.proof_url,
        note=payload.note,
    )
    amount_fmt = f"Rp {payload.amount:,}".replace(",", ".")
    msg_body = f"Pengembalian dana (Refund) sebesar {amount_fmt} telah ditransfer oleh penjual."
    if payload.note.strip():
        msg_body += f" Catatan: {payload.note.strip()}"
    try:
        post_complaint_message(
            complaint_id=cid,
            actor_id=str(current_user.id),
            sender_role="penjual",
            payload=ComplaintMessageCreate(body=msg_body, is_internal=False),
        )
    except Exception:
        pass
    return saved


# ============================================================================
# SUPERADMIN COMPLAINT ENDPOINTS
# ============================================================================
@router.get("/admin/complaints")
def get_admin_complaints(
    status_filter: str | None = Query(default=None, alias="status"),
    category: str | None = Query(default=None),
    search: str | None = Query(default=None, max_length=100),
    limit: int = Query(default=20, ge=1, le=100),
    offset: int = Query(default=0, ge=0),
    current_admin: dict[str, str] = Depends(_verified_admin),
):
    _ = current_admin
    return list_complaints_for_admin(
        status_filter=status_filter,
        category=category,
        search=search,
        limit=limit,
        offset=offset,
    )


@router.get("/admin/complaints/{complaint_id}")
def get_admin_complaint_detail(
    complaint_id: UUID,
    current_admin: dict[str, str] = Depends(_verified_admin),
):
    return get_complaint_detail(
        complaint_id=str(complaint_id),
        actor_id=current_admin["user_id"],
        viewer_role="superadmin",
    )


@router.post("/admin/complaints/{complaint_id}/messages", status_code=status.HTTP_201_CREATED)
def admin_reply_complaint(
    complaint_id: UUID,
    payload: ComplaintMessageCreate,
    current_admin: dict[str, str] = Depends(_verified_admin),
):
    return post_complaint_message(
        complaint_id=str(complaint_id),
        actor_id=current_admin["user_id"],
        sender_role="superadmin",
        payload=payload,
    )


@router.post("/admin/complaints/{complaint_id}/attachments", status_code=status.HTTP_201_CREATED)
async def admin_upload_complaint_attachment(
    complaint_id: UUID,
    file: UploadFile = File(...),
    message_id: UUID | None = Form(default=None),
    current_admin: dict[str, str] = Depends(_verified_admin),
):
    content = await _read_upload_bytes(file)
    return upload_complaint_attachment(
        complaint_id=str(complaint_id),
        actor_id=current_admin["user_id"],
        uploader_role="superadmin",
        filename=file.filename or "bukti_admin.jpg",
        content_type=file.content_type,
        content=content,
        message_id=str(message_id) if message_id else None,
    )


@router.patch("/admin/complaints/{complaint_id}/status")
def admin_change_complaint_status(
    complaint_id: UUID,
    payload: AdminComplaintStatusUpdate,
    current_admin: dict[str, str] = Depends(_verified_admin),
):
    return admin_update_complaint_status(
        complaint_id=str(complaint_id),
        admin_id=current_admin["user_id"],
        payload=payload,
    )


@router.post("/admin/complaints/{complaint_id}/decision")
def admin_make_complaint_decision(
    complaint_id: UUID,
    payload: AdminComplaintDecisionRequest,
    current_admin: dict[str, str] = Depends(_verified_admin),
):
    return admin_decide_complaint(
        complaint_id=str(complaint_id),
        admin_id=current_admin["user_id"],
        payload=payload,
    )


@router.post("/admin/complaints/{complaint_id}/close")
def admin_close_complaint_endpoint(
    complaint_id: UUID,
    payload: AdminComplaintCloseRequest | None = None,
    current_admin: dict[str, str] = Depends(_verified_admin),
):
    return admin_close_complaint(
        complaint_id=str(complaint_id),
        admin_id=current_admin["user_id"],
        payload=payload or AdminComplaintCloseRequest(),
    )


@router.post("/admin/complaints/{complaint_id}/reopen")
def admin_reopen_complaint_endpoint(
    complaint_id: UUID,
    payload: AdminComplaintReopenRequest,
    current_admin: dict[str, str] = Depends(_verified_admin),
):
    return admin_reopen_complaint(
        complaint_id=str(complaint_id),
        admin_id=current_admin["user_id"],
        payload=payload,
    )


@router.patch("/admin/complaints/{complaint_id}/attachments/{attachment_id}/moderate")
def admin_moderate_complaint_attachment(
    complaint_id: UUID,
    attachment_id: UUID,
    payload: AdminAttachmentModerateRequest,
    current_admin: dict[str, str] = Depends(_verified_admin),
):
    return admin_moderate_attachment(
        complaint_id=str(complaint_id),
        attachment_id=str(attachment_id),
        admin_id=current_admin["user_id"],
        payload=payload,
    )
