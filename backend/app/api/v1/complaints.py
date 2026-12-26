from uuid import UUID

from fastapi import APIRouter, Depends, File, Form, HTTPException, Query, UploadFile, status
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer

from app.api.deps import require_roles
from app.core.security import UserRole
from app.core.supabase_auth import SupabaseAuthError, verify_superadmin_access_token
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
