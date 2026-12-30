from datetime import date, datetime, timezone
from typing import Any, Literal
from uuid import UUID

from fastapi import APIRouter, Depends, HTTPException, Query, status
from fastapi.responses import Response
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer

from app.core.config import settings
from pydantic import BaseModel, Field, field_validator, model_validator

from app.core.supabase_auth import (
    SupabaseAuthError,
    verify_superadmin_access_token,
)
from app.db.supabase import (
    SupabaseAPIError,
    supabase_service_count,
    supabase_service_page,
    supabase_service_request,
)
from app.schemas.admin_schema import (
    AdminSellerApplicationsBulkDelete,
    AdminSellerApplicationReview,
    AdminUserUpdate,
    AdminUsersBulkDelete,
)
from app.services.notification_service import create_notification
from app.services.ai_policy import (
    create_ai_policy,
    delete_ai_policy,
    list_ai_policies,
    list_policy_businesses,
    set_ai_policy_active,
    update_ai_policy,
)
from app.services.ai_approval import (
    decide_ai_approval,
    list_ai_approvals,
)
from app.services.ai_monitoring import get_ai_monitoring_snapshot
from app.services.admin_complaints import (
    ComplaintStatus,
    get_admin_complaint_attachment_url,
    get_admin_complaint,
    handle_admin_complaint,
    list_admin_complaints,
)
from app.services.admin_user_exports import (
    build_users_csv,
    build_users_docx,
    build_users_pdf,
)


router = APIRouter(prefix="/admin", tags=["superadmin"])
bearer_scheme = HTTPBearer()
_USER_DETAIL_PAGE_SIZE = 10


class AdminAiPolicyUpsert(BaseModel):
    scope: Literal["GLOBAL", "BUSINESS"]
    business_id: UUID | None = None
    agent_id: UUID | None = None
    name: str = Field(min_length=1, max_length=120)
    ai_enabled: bool = True
    max_discount_percent: float | None = Field(default=None, ge=0, le=100)
    sales_regions: list[str] = Field(default_factory=list, max_length=100)
    offer_timeout_seconds: int = Field(default=300, gt=0, le=2_592_000)
    auto_approve_transactions: bool = False
    rules: dict[str, Any] = Field(default_factory=dict)
    is_active: bool = True

    @field_validator("name")
    @classmethod
    def normalize_name(cls, value: str) -> str:
        normalized = value.strip()
        if not normalized:
            raise ValueError("Nama kebijakan wajib diisi.")
        return normalized

    @field_validator("sales_regions")
    @classmethod
    def normalize_sales_regions(cls, value: list[str]) -> list[str]:
        regions = [region.strip() for region in value if region.strip()]
        if any(len(region) > 100 for region in regions):
            raise ValueError("Nama wilayah maksimal 100 karakter.")
        return list(dict.fromkeys(regions))

    @field_validator("auto_approve_transactions")
    @classmethod
    def require_manual_approval(cls, value: bool) -> bool:
        if value:
            raise ValueError("Transaksi harus tetap memerlukan konfirmasi manual.")
        return value

    @field_validator("rules")
    @classmethod
    def validate_policy_rules(cls, value: dict[str, Any]) -> dict[str, Any]:
        for role_field in ("buyer_enabled", "seller_enabled", "superadmin_enabled"):
            if role_field in value and type(value[role_field]) is not bool:
                raise ValueError(f"{role_field} harus bernilai boolean.")
        instructions = value.get("custom_instructions")
        if instructions is not None and (
            not isinstance(instructions, str) or len(instructions) > 3000
        ):
            raise ValueError("Instruksi khusus AI maksimal 3000 karakter.")
        return value

    @model_validator(mode="after")
    def validate_scope(self):
        if self.scope == "GLOBAL" and self.business_id is not None:
            raise ValueError("Kebijakan GLOBAL tidak boleh memiliki business_id.")
        if self.scope == "BUSINESS" and self.business_id is None:
            raise ValueError("Kebijakan BUSINESS wajib memiliki business_id.")
        return self


class AdminAiPolicyActiveUpdate(BaseModel):
    is_active: bool


class AdminAiApprovalDecision(BaseModel):
    decision: Literal["approve", "reject"]
    decision_note: str | None = Field(default=None, max_length=1000)

    @field_validator("decision_note")
    @classmethod
    def normalize_decision_note(cls, value: str | None) -> str | None:
        normalized = value.strip() if value is not None else None
        return normalized or None


class AdminComplaintMessage(BaseModel):
    body: str = Field(min_length=1, max_length=5000)
    is_internal: bool = False

    @field_validator("body")
    @classmethod
    def normalize_body(cls, value: str) -> str:
        normalized = value.strip()
        if not normalized:
            raise ValueError("Isi pesan wajib diisi.")
        return normalized


class AdminComplaintStatusUpdate(BaseModel):
    status: Literal["UNDER_REVIEW", "WAITING_BUYER", "WAITING_SELLER"]
    note: str | None = Field(default=None, max_length=1000)

    @field_validator("note")
    @classmethod
    def normalize_note(cls, value: str | None) -> str | None:
        normalized = value.strip() if value is not None else None
        return normalized or None


class AdminComplaintDecision(BaseModel):
    resolution_type: Literal["REFUND", "RESHIP", "VOUCHER", "CANCEL", "REJECT"]
    note: str = Field(min_length=1, max_length=3000)

    @field_validator("note")
    @classmethod
    def normalize_note(cls, value: str) -> str:
        normalized = value.strip()
        if not normalized:
            raise ValueError("Alasan keputusan wajib diisi.")
        return normalized


class AdminComplaintClose(BaseModel):
    note: str | None = Field(default=None, max_length=1000)

    @field_validator("note")
    @classmethod
    def normalize_note(cls, value: str | None) -> str | None:
        normalized = value.strip() if value is not None else None
        return normalized or None


def _verified_admin(
    credentials: HTTPAuthorizationCredentials = Depends(bearer_scheme),
) -> dict[str, str]:
    try:
        identity = verify_superadmin_access_token(credentials.credentials)
    except SupabaseAuthError as exc:
        raise HTTPException(
            status_code=exc.status_code,
            detail=exc.detail,
        ) from exc
    return {**identity, "access_token": credentials.credentials}


@router.get("/ai-monitoring")
def read_ai_monitoring(
    current_admin: dict[str, str] = Depends(_verified_admin),
) -> dict[str, Any]:
    _ = current_admin
    try:
        return get_ai_monitoring_snapshot()
    except SupabaseAPIError as exc:
        raise HTTPException(
            status_code=503,
            detail=f"Gagal memuat monitoring AI dari Supabase: {exc}",
        ) from exc
    except RuntimeError as exc:
        raise HTTPException(status_code=503, detail=str(exc)) from exc


@router.get("/ai-approvals")
def read_ai_approvals(
    approval_status: Literal[
        "ALL", "PENDING", "APPROVED", "REJECTED", "EXPIRED"
    ] = Query(default="PENDING", alias="status"),
    limit: int = Query(default=20, ge=1, le=100),
    offset: int = Query(default=0, ge=0),
    current_admin: dict[str, str] = Depends(_verified_admin),
) -> dict[str, Any]:
    _ = current_admin
    try:
        return list_ai_approvals(
            status=approval_status,
            current_admin_id=current_admin["user_id"],
            limit=limit,
            offset=offset,
        )
    except SupabaseAPIError as exc:
        raise HTTPException(
            status_code=503,
            detail=f"Gagal memuat daftar persetujuan AI: {exc}",
        ) from exc
    except RuntimeError as exc:
        raise HTTPException(status_code=503, detail=str(exc)) from exc


@router.post("/ai-approvals/{approval_id}/decision")
def decide_admin_ai_approval(
    approval_id: UUID,
    payload: AdminAiApprovalDecision,
    current_admin: dict[str, str] = Depends(_verified_admin),
) -> dict[str, Any]:
    try:
        return decide_ai_approval(
            approval_id=str(approval_id),
            decision=payload.decision,
            decided_by=current_admin["user_id"],
            decision_note=payload.decision_note,
        )
    except SupabaseAPIError as exc:
        if exc.code == "P0002":
            raise HTTPException(status_code=404, detail=str(exc)) from exc
        if exc.code == "42501":
            raise HTTPException(status_code=403, detail=str(exc)) from exc
        if exc.code == "P0001":
            raise HTTPException(status_code=409, detail=str(exc)) from exc
        raise HTTPException(
            status_code=503,
            detail=f"Gagal menyimpan keputusan persetujuan AI: {exc}",
        ) from exc
    except RuntimeError as exc:
        raise HTTPException(status_code=503, detail=str(exc)) from exc


@router.get("/complaints")
def read_admin_complaints(
    complaint_status: ComplaintStatus = Query(default="OPEN", alias="status"),
    search: str | None = Query(default=None, max_length=100),
    limit: int = Query(default=20, ge=1, le=100),
    offset: int = Query(default=0, ge=0),
    current_admin: dict[str, str] = Depends(_verified_admin),
) -> dict[str, Any]:
    _ = current_admin
    try:
        return list_admin_complaints(
            status=complaint_status,
            search=search,
            limit=limit,
            offset=offset,
        )
    except SupabaseAPIError as exc:
        raise HTTPException(
            status_code=503,
            detail=f"Gagal memuat daftar komplain: {exc}",
        ) from exc
    except ValueError as exc:
        raise HTTPException(status_code=422, detail=str(exc)) from exc
    except RuntimeError as exc:
        raise HTTPException(status_code=503, detail=str(exc)) from exc


@router.get("/complaints/{complaint_id}")
def read_admin_complaint(
    complaint_id: UUID,
    current_admin: dict[str, str] = Depends(_verified_admin),
) -> dict[str, Any]:
    _ = current_admin
    try:
        return get_admin_complaint(complaint_id=str(complaint_id))
    except LookupError as exc:
        raise HTTPException(status_code=404, detail=str(exc)) from exc
    except SupabaseAPIError as exc:
        raise HTTPException(
            status_code=503,
            detail=f"Gagal memuat detail komplain: {exc}",
        ) from exc
    except RuntimeError as exc:
        raise HTTPException(status_code=503, detail=str(exc)) from exc


@router.get("/complaints/{complaint_id}/attachments/{attachment_id}/signed-url")
def read_admin_complaint_attachment_url(
    complaint_id: UUID,
    attachment_id: UUID,
    current_admin: dict[str, str] = Depends(_verified_admin),
) -> dict[str, str]:
    _ = current_admin
    try:
        return {
            "url": get_admin_complaint_attachment_url(
                complaint_id=complaint_id,
                attachment_id=attachment_id,
            )
        }
    except LookupError as exc:
        raise HTTPException(status_code=404, detail=str(exc)) from exc
    except SupabaseAPIError as exc:
        raise HTTPException(
            status_code=503,
            detail=f"Gagal membuat tautan bukti komplain: {exc}",
        ) from exc
    except RuntimeError as exc:
        raise HTTPException(status_code=503, detail=str(exc)) from exc


@router.post("/complaints/{complaint_id}/review")
def start_admin_complaint_review(
    complaint_id: UUID,
    current_admin: dict[str, str] = Depends(_verified_admin),
) -> dict[str, Any]:
    return _handle_admin_complaint_action(
        complaint_id=complaint_id,
        actor_id=current_admin["user_id"],
        action="SET_STATUS",
        target_status="UNDER_REVIEW",
    )


@router.patch("/complaints/{complaint_id}/status")
def update_admin_complaint_status(
    complaint_id: UUID,
    payload: AdminComplaintStatusUpdate,
    current_admin: dict[str, str] = Depends(_verified_admin),
) -> dict[str, Any]:
    return _handle_admin_complaint_action(
        complaint_id=complaint_id,
        actor_id=current_admin["user_id"],
        action="SET_STATUS",
        body=payload.note,
        target_status=payload.status,
    )


@router.post("/complaints/{complaint_id}/messages")
def add_admin_complaint_message(
    complaint_id: UUID,
    payload: AdminComplaintMessage,
    current_admin: dict[str, str] = Depends(_verified_admin),
) -> dict[str, Any]:
    return _handle_admin_complaint_action(
        complaint_id=complaint_id,
        actor_id=current_admin["user_id"],
        action="INTERNAL_NOTE" if payload.is_internal else "PUBLIC_REPLY",
        body=payload.body,
    )


@router.post("/complaints/{complaint_id}/decision")
def decide_admin_complaint(
    complaint_id: UUID,
    payload: AdminComplaintDecision,
    current_admin: dict[str, str] = Depends(_verified_admin),
) -> dict[str, Any]:
    return _handle_admin_complaint_action(
        complaint_id=complaint_id,
        actor_id=current_admin["user_id"],
        action="DECIDE",
        body=payload.note,
        resolution_type=payload.resolution_type,
    )


@router.post("/complaints/{complaint_id}/close")
def close_admin_complaint(
    complaint_id: UUID,
    payload: AdminComplaintClose,
    current_admin: dict[str, str] = Depends(_verified_admin),
) -> dict[str, Any]:
    return _handle_admin_complaint_action(
        complaint_id=complaint_id,
        actor_id=current_admin["user_id"],
        action="CLOSE",
        body=payload.note,
    )


def _handle_admin_complaint_action(
    *,
    complaint_id: UUID,
    actor_id: str,
    action: Literal[
        "START_REVIEW",
        "SET_STATUS",
        "PUBLIC_REPLY",
        "INTERNAL_NOTE",
        "DECIDE",
        "CLOSE",
    ],
    body: str | None = None,
    resolution_type: str | None = None,
    target_status: str | None = None,
) -> dict[str, Any]:
    try:
        return handle_admin_complaint(
            complaint_id=complaint_id,
            actor_id=UUID(actor_id),
            action=action,
            body=body,
            resolution_type=resolution_type,
            target_status=target_status,
        )
    except SupabaseAPIError as exc:
        if exc.code == "P0002":
            raise HTTPException(status_code=404, detail=str(exc)) from exc
        if exc.code == "42501":
            raise HTTPException(status_code=403, detail=str(exc)) from exc
        if exc.code == "P0001":
            raise HTTPException(status_code=409, detail=str(exc)) from exc
        if exc.code == "22023":
            raise HTTPException(status_code=422, detail=str(exc)) from exc
        raise HTTPException(
            status_code=503,
            detail=f"Gagal menyimpan perubahan komplain: {exc}",
        ) from exc
    except RuntimeError as exc:
        raise HTTPException(status_code=503, detail=str(exc)) from exc


@router.get("/ai-policies")
def read_ai_policies(
    current_admin: dict[str, str] = Depends(_verified_admin),
) -> list[dict[str, Any]]:
    _ = current_admin
    try:
        return list_ai_policies()
    except RuntimeError as exc:
        raise HTTPException(status_code=503, detail=str(exc)) from exc


@router.get("/ai-policies/businesses")
def read_ai_policy_businesses(
    current_admin: dict[str, str] = Depends(_verified_admin),
) -> list[dict[str, Any]]:
    _ = current_admin
    try:
        return list_policy_businesses()
    except RuntimeError as exc:
        raise HTTPException(status_code=503, detail=str(exc)) from exc


@router.post("/ai-policies", status_code=status.HTTP_201_CREATED)
def add_ai_policy(
    payload: AdminAiPolicyUpsert,
    current_admin: dict[str, str] = Depends(_verified_admin),
) -> dict[str, Any]:
    try:
        return create_ai_policy(
            policy=payload.model_dump(mode="json"),
            admin_id=current_admin["user_id"],
        )
    except RuntimeError as exc:
        raise HTTPException(status_code=503, detail=str(exc)) from exc


@router.put("/ai-policies/{policy_id}")
def edit_ai_policy(
    policy_id: UUID,
    payload: AdminAiPolicyUpsert,
    current_admin: dict[str, str] = Depends(_verified_admin),
) -> dict[str, Any]:
    _ = current_admin
    try:
        return update_ai_policy(
            policy_id=str(policy_id),
            policy=payload.model_dump(mode="json"),
        )
    except LookupError as exc:
        raise HTTPException(status_code=404, detail=str(exc)) from exc
    except ValueError as exc:
        raise HTTPException(status_code=422, detail=str(exc)) from exc
    except RuntimeError as exc:
        raise HTTPException(status_code=503, detail=str(exc)) from exc


@router.patch("/ai-policies/{policy_id}/active")
def change_ai_policy_active(
    policy_id: UUID,
    payload: AdminAiPolicyActiveUpdate,
    current_admin: dict[str, str] = Depends(_verified_admin),
) -> dict[str, Any]:
    _ = current_admin
    try:
        return set_ai_policy_active(
            policy_id=str(policy_id),
            is_active=payload.is_active,
        )
    except LookupError as exc:
        raise HTTPException(status_code=404, detail=str(exc)) from exc
    except RuntimeError as exc:
        raise HTTPException(status_code=503, detail=str(exc)) from exc


@router.delete("/ai-policies/{policy_id}", status_code=status.HTTP_204_NO_CONTENT)
def remove_ai_policy(
    policy_id: UUID,
    current_admin: dict[str, str] = Depends(_verified_admin),
) -> Response:
    _ = current_admin
    try:
        delete_ai_policy(policy_id=str(policy_id))
    except LookupError as exc:
        raise HTTPException(status_code=404, detail=str(exc)) from exc
    except RuntimeError as exc:
        raise HTTPException(status_code=503, detail=str(exc)) from exc
    return Response(status_code=status.HTTP_204_NO_CONTENT)


def _service_request(method: str, resource: str, **kwargs: object):
    try:
        return supabase_service_request(method, resource, **kwargs)
    except RuntimeError as exc:
        raise HTTPException(status_code=503, detail=str(exc)) from exc


def _service_count(resource: str, **kwargs: object) -> int:
    try:
        return supabase_service_count(resource, **kwargs)
    except RuntimeError as exc:
        raise HTTPException(status_code=503, detail=str(exc)) from exc


def _service_page(
    resource: str,
    *,
    params: dict[str, str],
    offset: int,
    limit: int,
) -> tuple[object, int]:
    try:
        return supabase_service_page(
            resource,
            params=params,
            offset=offset,
            limit=limit,
        )
    except RuntimeError as exc:
        raise HTTPException(status_code=503, detail=str(exc)) from exc


def _profile_request_with_optional_avatar(
    method: str,
    *,
    params: dict[str, str],
    payload: dict[str, object] | None = None,
    prefer: str | None = None,
):
    try:
        return _service_request(
            method,
            "rest/v1/profiles",
            params=params,
            payload=payload,
            prefer=prefer,
        )
    except SupabaseAPIError as exc:
        if (
            exc.code not in {"42703", "PGRST204"}
            or "avatar_url" not in str(exc).lower()
        ):
            raise
        compatible_params = dict(params)
        compatible_params["select"] = compatible_params["select"].replace(
            "avatar_url,",
            "",
        )
        return _service_request(
            method,
            "rest/v1/profiles",
            params=compatible_params,
            payload=payload,
            prefer=prefer,
        )


def _profile_page_with_optional_avatar(
    *,
    params: dict[str, str],
    offset: int,
    limit: int,
) -> tuple[object, int]:
    try:
        return _service_page(
            "rest/v1/profiles",
            params=params,
            offset=offset,
            limit=limit,
        )
    except SupabaseAPIError as exc:
        if (
            exc.code not in {"42703", "PGRST204"}
            or "avatar_url" not in str(exc).lower()
        ):
            raise
        compatible_params = dict(params)
        compatible_params["select"] = compatible_params["select"].replace(
            "avatar_url,",
            "",
        )
        return _service_page(
            "rest/v1/profiles",
            params=compatible_params,
            offset=offset,
            limit=limit,
        )


def _user_filters(
    role: str,
    search: str | None,
    created_after: datetime | None = None,
) -> dict[str, str]:
    filters = {"is_superadmin": "eq.false"}
    role_filter = "(is_buyer.eq.true,is_seller.eq.true)"

    if role == "buyer":
        filters["is_buyer"] = "eq.true"
    elif role == "seller":
        filters["is_seller"] = "eq.true"
    else:
        filters["or"] = role_filter

    search_term = ""
    if search is not None:
        search_term = "".join(
            character
            for character in search.strip()
            if character not in "%*(),\\"
        )
    if search_term:
        search_filter = (
            f"(full_name.ilike.*{search_term}*,email.ilike.*{search_term}*)"
        )
        if role == "all":
            filters.pop("or", None)
            filters["and"] = (
                f"(or{role_filter},or{search_filter})"
            )
        else:
            filters["or"] = search_filter
    if created_after is not None:
        if created_after.tzinfo is None:
            created_after = created_after.replace(tzinfo=timezone.utc)
        filters["created_at"] = f"gte.{created_after.isoformat()}"
    return filters


@router.get("/dashboard")
def dashboard_summary(
    current_admin: dict[str, str] = Depends(_verified_admin),
) -> dict[str, object]:
    _ = current_admin
    base_metric_names = (
        "users_total",
        "buyers_total",
        "sellers_total",
        "products_total",
        "orders_total",
        "orders_today",
        "orders_pending",
        "orders_completed",
        "orders_cancelled",
    )
    summary = _service_request(
        "POST",
        "rest/v1/rpc/admin_dashboard_summary",
        payload={},
    )
    if not isinstance(summary, dict) or any(
        type(summary.get(name)) is not int for name in base_metric_names
    ):
        raise HTTPException(
            status_code=502,
            detail="Supabase mengembalikan format ringkasan dashboard yang tidak valid.",
        )
    metrics = {name: summary[name] for name in base_metric_names}
    unavailable: list[str] = []
    stock_metric_names = ("products_in_stock", "products_out_of_stock")
    stock_metrics_present = [name in summary for name in stock_metric_names]
    if all(stock_metrics_present):
        if any(
            type(summary[name]) is not int or summary[name] < 0
            for name in stock_metric_names
        ):
            raise HTTPException(
                status_code=502,
                detail="Supabase mengembalikan format metrik stok yang tidak valid.",
            )
        metrics.update({name: summary[name] for name in stock_metric_names})
    elif any(stock_metrics_present):
        raise HTTPException(
            status_code=502,
            detail="Supabase mengembalikan metrik stok yang tidak lengkap.",
        )
    else:
        unavailable.append("dashboard_metrics_migration")

    if "trend" not in summary:
        trend: list[dict[str, object]] = []
        if "dashboard_metrics_migration" not in unavailable:
            unavailable.append("dashboard_metrics_migration")
    else:
        raw_trend = summary["trend"]
        if not isinstance(raw_trend, list) or len(raw_trend) != 7:
            raise HTTPException(
                status_code=502,
                detail="Data tren dashboard dari Supabase tidak valid.",
            )
        trend = []
        for point in raw_trend:
            if (
                not isinstance(point, dict)
                or not isinstance(point.get("date"), str)
                or any(
                    type(point.get(metric)) is not int or point[metric] < 0
                    for metric in ("users", "products", "orders")
                )
            ):
                raise HTTPException(
                    status_code=502,
                    detail="Supabase mengembalikan format tren dashboard yang tidak valid.",
                )
            try:
                date.fromisoformat(point["date"])
            except ValueError as exc:
                raise HTTPException(
                    status_code=502,
                    detail="Tanggal pada tren dashboard tidak valid.",
                ) from exc
            trend.append(point)

    return {
        "metrics": metrics,
        "trend": trend,
        "system": {
            "api": "healthy",
            "supabase_auth": "healthy",
            "database": {"status": "healthy", "engine": "postgresql"},
            "ai": {
                "provider": "Gemini",
                "status": (
                    "configured"
                    if settings.gemini_api_key.strip()
                    else "not_configured"
                ),
                "model": settings.gemini_model,
            },
        },
        "unavailable": unavailable,
    }


@router.get("/users")
def list_users(
    role: Literal["all", "buyer", "seller"] = Query(default="all"),
    search: str | None = Query(default=None, max_length=100),
    created_after: datetime | None = Query(default=None),
    limit: int = Query(default=15, ge=1, le=100),
    offset: int = Query(default=0, ge=0),
    current_admin: dict[str, str] = Depends(_verified_admin),
) -> dict[str, object]:
    _ = current_admin
    filters = _user_filters(role, search, created_after)
    users, total = _profile_page_with_optional_avatar(
        params={
            "select": (
                "id,full_name,email,phone,avatar_url,account_status,"
                "is_buyer,is_seller,created_at"
            ),
            **filters,
            "order": "created_at.desc",
        },
        offset=offset,
        limit=limit,
    )
    if not isinstance(users, list):
        raise HTTPException(
            status_code=502,
            detail="Supabase mengembalikan format daftar pengguna yang tidak valid.",
        )
    return {
        "items": users,
        "total": total,
        "limit": limit,
        "offset": offset,
    }


@router.get("/users/{user_id}/details")
def user_details(
    user_id: UUID,
    current_admin: dict[str, str] = Depends(_verified_admin),
) -> dict[str, object]:
    _ = current_admin
    profile_rows = _profile_request_with_optional_avatar(
        "GET",
        params={
            "select": (
                "id,full_name,name,email,phone,avatar_url,account_status,"
                "is_buyer,is_seller,is_superadmin,role,created_at,updated_at"
            ),
            "id": f"eq.{user_id}",
            "limit": "1",
        },
    )
    if not isinstance(profile_rows, list) or not all(
        isinstance(profile, dict) for profile in profile_rows
    ):
        raise HTTPException(
            status_code=502,
            detail="Data profil untuk detail akun tidak valid.",
        )
    if not profile_rows:
        raise HTTPException(status_code=404, detail="Akun tidak ditemukan.")

    businesses = _service_request(
        "GET",
        "rest/v1/businesses",
        params={
            "select": "*",
            "owner_id": f"eq.{user_id}",
            "order": "created_at.desc",
        },
    )
    applications = _service_request(
        "GET",
        "rest/v1/seller_applications",
        params={
            "select": "*",
            "user_id": f"eq.{user_id}",
            "order": "created_at.desc",
            "limit": "10",
        },
    )
    if not isinstance(businesses, list) or not all(
        isinstance(business, dict) for business in businesses
    ):
        raise HTTPException(
            status_code=502,
            detail="Data bisnis pengguna tidak valid.",
        )
    if any(not isinstance(business.get("id"), str) for business in businesses):
        raise HTTPException(
            status_code=502,
            detail="ID bisnis pengguna tidak valid.",
        )
    if not isinstance(applications, list) or not all(
        isinstance(application, dict) for application in applications
    ):
        raise HTTPException(
            status_code=502,
            detail="Data pengajuan seller pengguna tidak valid.",
        )

    try:
        business_ids = [str(UUID(business["id"])) for business in businesses]
    except ValueError as exc:
        raise HTTPException(
            status_code=502,
            detail="ID bisnis pengguna tidak valid.",
        ) from exc
    product_filters = (
        {
            "or": (
                f"(seller_id.eq.{user_id},"
                f"business_id.in.({','.join(business_ids)}))"
            )
        }
        if business_ids
        else {"seller_id": f"eq.{user_id}"}
    )
    products, products_total = _service_page(
        "rest/v1/products",
        params={
            "select": "*",
            **product_filters,
            "order": "created_at.desc",
        },
        offset=0,
        limit=_USER_DETAIL_PAGE_SIZE,
    )
    order_filters = (
        {
            "or": (
                f"(seller_id.eq.{user_id},"
                f"business_id.in.({','.join(business_ids)}))"
            )
        }
        if business_ids
        else {"seller_id": f"eq.{user_id}"}
    )
    orders, orders_total = _service_page(
        "rest/v1/orders",
        params={
            "select": (
                "id,order_number,business_id,product_id,product_name,unit,"
                "quantity,unit_price,total_amount,status,created_at,completed_at"
            ),
            **order_filters,
            "order": "created_at.desc",
        },
        offset=0,
        limit=_USER_DETAIL_PAGE_SIZE,
    )
    if not isinstance(products, list) or not all(
        isinstance(product, dict) for product in products
    ):
        raise HTTPException(
            status_code=502,
            detail="Data produk pengguna tidak valid.",
        )
    if not isinstance(orders, list) or not all(
        isinstance(order, dict) for order in orders
    ):
        raise HTTPException(
            status_code=502,
            detail="Data pesanan pengguna tidak valid.",
        )

    return {
        "profile": profile_rows[0],
        "businesses": businesses,
        "seller_applications": applications,
        "products": {
            "items": products,
            "total": products_total,
            "limit": _USER_DETAIL_PAGE_SIZE,
            "offset": 0,
        },
        "orders": {
            "items": orders,
            "total": orders_total,
            "limit": _USER_DETAIL_PAGE_SIZE,
            "offset": 0,
        },
    }


@router.get("/products")
def list_products(
    limit: int = Query(default=20, ge=1, le=100),
    offset: int = Query(default=0, ge=0),
    current_admin: dict[str, str] = Depends(_verified_admin),
) -> dict[str, object]:
    _ = current_admin
    products, total = _service_page(
        "rest/v1/products",
        params={
            "select": "*",
            "order": "created_at.desc",
        },
        offset=offset,
        limit=limit,
    )
    if not isinstance(products, list) or not all(
        isinstance(product, dict) for product in products
    ):
        raise HTTPException(
            status_code=502,
            detail="Supabase mengembalikan format daftar produk yang tidak valid.",
        )
    columns = list(dict.fromkeys(column for product in products for column in product))
    return {
        "items": products,
        "columns": columns,
        "total": total,
        "limit": limit,
        "offset": offset,
    }


@router.get("/audit-logs")
def list_audit_logs(
    limit: int = Query(default=20, ge=1, le=100),
    offset: int = Query(default=0, ge=0),
    current_admin: dict[str, str] = Depends(_verified_admin),
) -> dict[str, object]:
    _ = current_admin
    logs, total = _service_page(
        "rest/v1/seller_audit_logs",
        params={
            "select": "*",
            "order": "created_at.desc,id.desc",
        },
        offset=offset,
        limit=limit,
    )
    if not isinstance(logs, list) or not all(
        isinstance(log, dict) for log in logs
    ):
        raise HTTPException(
            status_code=502,
            detail="Supabase mengembalikan format audit log yang tidak valid.",
        )
    columns = list(dict.fromkeys(column for log in logs for column in log))
    profile_ids: set[str] = set()
    for log in logs:
        for field in ("actor_id", "seller_id"):
            user_id = log.get(field)
            if not isinstance(user_id, str):
                continue
            try:
                profile_ids.add(str(UUID(user_id)))
            except ValueError:
                continue

    names_by_profile_id: dict[str, str] = {}
    if profile_ids:
        profiles = _service_request(
            "GET",
            "rest/v1/profiles",
            params={
                "select": "id,full_name,email",
                "id": f"in.({','.join(sorted(profile_ids))})",
            },
        )
        if not isinstance(profiles, list) or not all(
            isinstance(profile, dict) for profile in profiles
        ):
            raise HTTPException(
                status_code=502,
                detail="Data nama pengguna untuk audit log tidak valid.",
            )
        for profile in profiles:
            profile_id = profile.get("id")
            if not isinstance(profile_id, str):
                continue
            try:
                normalized_id = str(UUID(profile_id))
            except ValueError:
                continue
            full_name = profile.get("full_name")
            email = profile.get("email")
            display_name = full_name if isinstance(full_name, str) else ""
            if not display_name.strip() and isinstance(email, str):
                display_name = email
            if display_name.strip():
                names_by_profile_id[normalized_id] = display_name.strip()

    for log in logs:
        for field in ("actor_id", "seller_id"):
            name_field = "actor_name" if field == "actor_id" else "seller_name"
            user_id = log.get(field)
            if isinstance(user_id, str):
                try:
                    log[name_field] = names_by_profile_id.get(str(UUID(user_id)))
                except ValueError:
                    log[name_field] = None

    return {
        "items": logs,
        "columns": columns,
        "total": total,
        "limit": limit,
        "offset": offset,
    }


@router.get("/seller-applications")
def list_seller_applications(
    limit: int = Query(default=15, ge=1, le=100),
    offset: int = Query(default=0, ge=0),
    current_admin: dict[str, str] = Depends(_verified_admin),
) -> dict[str, object]:
    _ = current_admin
    applications, total = _service_page(
        "rest/v1/seller_applications",
        params={
            "select": "*",
            "order": "created_at.desc,id.desc",
        },
        offset=offset,
        limit=limit,
    )
    if not isinstance(applications, list):
        raise HTTPException(
            status_code=502,
            detail=(
                "Supabase mengembalikan format daftar pengajuan seller "
                "yang tidak valid."
            ),
        )
    if not all(isinstance(application, dict) for application in applications):
        raise HTTPException(
            status_code=502,
            detail="Data pengajuan seller dari Supabase tidak valid.",
        )

    user_ids: set[str] = set()
    for application in applications:
        user_id = application.get("user_id")
        if not isinstance(user_id, str):
            raise HTTPException(
                status_code=502,
                detail="ID pemohon pada pengajuan seller tidak valid.",
            )
        try:
            user_ids.add(str(UUID(user_id)))
        except ValueError as exc:
            raise HTTPException(
                status_code=502,
                detail="ID pemohon pada pengajuan seller tidak valid.",
            ) from exc

    names_by_user_id: dict[str, str] = {}
    if user_ids:
        profiles = _service_request(
            "GET",
            "rest/v1/profiles",
            params={
                "select": "id,full_name,email",
                "id": f"in.({','.join(sorted(user_ids))})",
            },
        )
        if not isinstance(profiles, list) or not all(
            isinstance(profile, dict) for profile in profiles
        ):
            raise HTTPException(
                status_code=502,
                detail="Data profil pemohon dari Supabase tidak valid.",
            )
        for profile in profiles:
            profile_id = profile.get("id")
            full_name = profile.get("full_name")
            email = profile.get("email")
            if not isinstance(profile_id, str):
                continue
            display_name = full_name if isinstance(full_name, str) else ""
            if not display_name.strip() and isinstance(email, str):
                display_name = email
            if display_name.strip():
                names_by_user_id[profile_id] = display_name.strip()

    for application in applications:
        application["applicant_name"] = names_by_user_id.get(
            str(UUID(application["user_id"])),
            "Nama tidak tersedia",
        )

    return {
        "items": applications,
        "total": total,
        "limit": limit,
        "offset": offset,
    }


@router.post("/seller-applications/{application_id}/review")
def review_seller_application(
    application_id: UUID,
    payload: AdminSellerApplicationReview,
    current_admin: dict[str, str] = Depends(_verified_admin),
) -> dict[str, object]:
    try:
        result = _service_request(
            "POST",
            "rest/v1/rpc/review_seller_application",
            payload={
                "p_application_id": str(application_id),
                "p_decision": payload.decision,
                "p_reviewed_by": current_admin["user_id"],
            },
        )
    except SupabaseAPIError as exc:
        message = str(exc).lower()
        if "seller application not found" in message:
            raise HTTPException(
                status_code=status.HTTP_404_NOT_FOUND,
                detail="Pengajuan seller tidak ditemukan.",
            ) from exc
        if "seller application is not pending" in message:
            raise HTTPException(
                status_code=status.HTTP_409_CONFLICT,
                detail="Pengajuan ini sudah pernah diproses.",
            ) from exc
        raise

    if not isinstance(result, dict):
        raise HTTPException(
            status_code=502,
            detail="Respons review pengajuan seller dari Supabase tidak valid.",
        )
    applicant_id = str(result.get("user_id") or "").strip()
    if applicant_id:
        approved = payload.decision == "approve"
        create_notification(
            user_id=applicant_id,
            recipient_role="seller" if approved else "buyer",
            notif_type="seller_application_approved" if approved else "seller_application_rejected",
            title="Pengajuan Toko Disetujui" if approved else "Pengajuan Toko Ditolak",
            body=(
                "Selamat! Akun Anda kini aktif sebagai Penjual Nusaniaga."
                if approved
                else "Pengajuan toko Anda belum disetujui. Silakan periksa data lalu ajukan kembali."
            ),
            entity_type="seller_application",
            entity_id=str(application_id),
        )
    return result


@router.delete("/seller-applications/{application_id}")
def delete_seller_application(
    application_id: UUID,
    current_admin: dict[str, str] = Depends(_verified_admin),
) -> dict[str, str]:
    _ = current_admin
    deleted = _service_request(
        "DELETE",
        "rest/v1/seller_applications",
        params={"id": f"eq.{application_id}", "select": "id"},
        prefer="return=representation",
    )
    if not isinstance(deleted, list) or not deleted:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Pengajuan seller tidak ditemukan.",
        )
    if not isinstance(deleted[0], dict) or deleted[0].get("id") != str(
        application_id
    ):
        raise HTTPException(
            status_code=502,
            detail="Respons penghapusan pengajuan seller tidak valid.",
        )
    return {"deleted_id": str(application_id)}


@router.post("/seller-applications/bulk-delete")
def bulk_delete_seller_applications(
    payload: AdminSellerApplicationsBulkDelete,
    current_admin: dict[str, str] = Depends(_verified_admin),
) -> dict[str, object]:
    _ = current_admin
    application_ids = [str(application_id) for application_id in payload.application_ids]
    deleted = _service_request(
        "DELETE",
        "rest/v1/seller_applications",
        params={
            "id": f"in.({','.join(application_ids)})",
            "select": "id",
        },
        prefer="return=representation",
    )
    if not isinstance(deleted, list) or not all(
        isinstance(application, dict)
        and isinstance(application.get("id"), str)
        for application in deleted
    ):
        raise HTTPException(
            status_code=502,
            detail="Respons penghapusan massal pengajuan seller tidak valid.",
        )

    deleted_ids = [application["id"] for application in deleted]
    if not deleted_ids:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Pengajuan yang dipilih tidak ditemukan.",
        )
    missing_ids = sorted(set(application_ids) - set(deleted_ids))
    if missing_ids:
        raise HTTPException(
            status_code=status.HTTP_207_MULTI_STATUS,
            detail={
                "message": (
                    f"{len(deleted_ids)} pengajuan berhasil dihapus. "
                    "Sebagian pengajuan tidak ditemukan; muat ulang daftar."
                ),
                "deleted_ids": deleted_ids,
                "missing_ids": missing_ids,
            },
        )
    return {"deleted_ids": deleted_ids}


@router.get("/users/export")
def export_users(
    role: Literal["all", "buyer", "seller"] = Query(default="all"),
    search: str | None = Query(default=None, max_length=100),
    created_after: datetime | None = Query(default=None),
    file_format: Literal["pdf", "docx", "csv"] = Query(alias="format"),
    current_admin: dict[str, str] = Depends(_verified_admin),
) -> Response:
    _ = current_admin
    filters = _user_filters(role, search, created_after)
    total = _service_count(
        "rest/v1/profiles",
        params={"select": "id", **filters},
    )
    users: list[dict[str, object]] = []
    for offset in range(0, total, 1000):
        batch = _service_request(
            "GET",
            "rest/v1/profiles",
            params={
                "select": (
                    "id,full_name,email,phone,account_status,"
                    "is_buyer,is_seller,created_at"
                ),
                **filters,
                "order": "created_at.desc",
                "limit": "1000",
                "offset": str(offset),
            },
        )
        if not isinstance(batch, list) or not all(
            isinstance(user, dict) for user in batch
        ):
            raise HTTPException(
                status_code=502,
                detail="Data pengguna untuk ekspor tidak valid.",
            )
        if not batch:
            raise HTTPException(
                status_code=409,
                detail="Data berubah saat ekspor. Silakan coba kembali.",
            )
        users.extend(batch)
    if len(users) != total:
        raise HTTPException(
            status_code=409,
            detail="Data berubah saat ekspor. Silakan coba kembali.",
        )

    exporters = {
        "csv": (build_users_csv, "text/csv; charset=utf-8"),
        "docx": (
            build_users_docx,
            "application/vnd.openxmlformats-officedocument.wordprocessingml.document",
        ),
        "pdf": (build_users_pdf, "application/pdf"),
    }
    build_file, media_type = exporters[file_format]
    content = build_file(users)
    filename = (
        f"daftar-pengguna-{datetime.now(timezone.utc).strftime('%Y%m%d')}."
        f"{file_format}"
    )
    return Response(
        content=content,
        media_type=media_type,
        headers={"Content-Disposition": f'attachment; filename="{filename}"'},
    )


def _managed_profile_exists(user_id: UUID) -> None:
    profiles = _service_request(
        "GET",
        "rest/v1/profiles",
        params={
            "select": "id,is_buyer,is_seller,is_superadmin",
            "id": f"eq.{user_id}",
        },
    )
    if not isinstance(profiles, list) or not profiles:
        raise HTTPException(status_code=404, detail="Akun tidak ditemukan.")
    profile = profiles[0]
    if (
        profile.get("is_superadmin") is not False
        or not profile.get("is_buyer") and not profile.get("is_seller")
    ):
        raise HTTPException(
            status_code=404,
            detail="Akun Buyer/Seller tidak ditemukan.",
        )


@router.patch("/users/{user_id}")
def update_user(
    user_id: UUID,
    payload: AdminUserUpdate,
    current_admin: dict[str, str] = Depends(_verified_admin),
) -> dict[str, object]:
    _ = current_admin
    _managed_profile_exists(user_id)
    updates = payload.model_dump(exclude_unset=True)
    requested_role = updates.pop("role", None)
    if requested_role is not None:
        updates["is_buyer"] = requested_role == "buyer"
        updates["is_seller"] = requested_role == "seller"
        updates["role"] = (
            "pembeli" if requested_role == "buyer" else "penjual"
        )
    users = _profile_request_with_optional_avatar(
        "PATCH",
        params={
            "select": (
                "id,full_name,email,phone,avatar_url,account_status,"
                "role,is_buyer,is_seller,created_at"
            ),
            "id": f"eq.{user_id}",
            "is_superadmin": "eq.false",
            "or": "(is_buyer.eq.true,is_seller.eq.true)",
        },
        payload=updates,
        prefer="return=representation",
    )
    if not isinstance(users, list) or not users:
        raise HTTPException(
            status_code=404,
            detail="Akun Buyer/Seller tidak ditemukan.",
        )
    return users[0]


def _delete_auth_and_profile(user_id: UUID) -> None:
    try:
        _service_request("DELETE", f"auth/v1/admin/users/{user_id}")
    except SupabaseAPIError as exc:
        if exc.status_code != 404:
            raise

    _service_request(
        "DELETE",
        "rest/v1/profiles",
        params={
            "id": f"eq.{user_id}",
            "is_superadmin": "eq.false",
            "or": "(is_buyer.eq.true,is_seller.eq.true)",
        },
    )


@router.delete("/users/{user_id}")
def delete_user(
    user_id: UUID,
    current_admin: dict[str, str] = Depends(_verified_admin),
) -> dict[str, str]:
    _ = current_admin
    _managed_profile_exists(user_id)
    _delete_auth_and_profile(user_id)
    return {"deleted_id": str(user_id)}


@router.post("/users/bulk-delete")
def bulk_delete_users(
    payload: AdminUsersBulkDelete,
    current_admin: dict[str, str] = Depends(_verified_admin),
) -> dict[str, object]:
    _ = current_admin
    user_ids = payload.user_ids
    id_filter = f"in.({','.join(str(user_id) for user_id in user_ids)})"
    profiles = _service_request(
        "GET",
        "rest/v1/profiles",
        params={
            "select": "id,is_buyer,is_seller,is_superadmin",
            "id": id_filter,
        },
    )
    if not isinstance(profiles, list) or len(profiles) != len(user_ids):
        raise HTTPException(
            status_code=404,
            detail="Sebagian akun yang dipilih tidak ditemukan.",
        )
    if any(
        profile.get("is_superadmin") is not False
        or not profile.get("is_buyer") and not profile.get("is_seller")
        for profile in profiles
    ):
        raise HTTPException(
            status_code=400,
            detail="Hanya akun Buyer/Seller yang dapat dihapus.",
        )

    deleted_ids: list[str] = []
    for user_id in user_ids:
        try:
            _delete_auth_and_profile(user_id)
        except SupabaseAPIError as exc:
            if not deleted_ids:
                raise
            raise HTTPException(
                status_code=status.HTTP_207_MULTI_STATUS,
                detail={
                    "message": (
                        f"{len(deleted_ids)} akun berhasil dihapus sebelum "
                        "proses terhenti. Muat ulang daftar."
                    ),
                    "deleted_ids": deleted_ids,
                    "failed_id": str(user_id),
                },
            ) from exc
        deleted_ids.append(str(user_id))
    return {"deleted_ids": deleted_ids}
