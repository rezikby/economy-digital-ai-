from datetime import datetime, timezone
import math
from typing import Any, Literal

from fastapi import APIRouter, Depends, HTTPException, Query, status
from pydantic import BaseModel, Field, model_validator

from app.api.deps import require_roles
from app.core.security import UserRole
from app.db.supabase import (
    SupabaseAPIError,
    supabase_request,
    supabase_service_request,
)
from app.models.user import User
from app.services.notification_service import create_notification
from app.services.seller_bank import get_seller_bank_account
from app.services.shipment_tracking import (
    add_tracking_event,
    get_order_tracking,
)
from app.services.seller_statistics import normalize_order_status


router = APIRouter(prefix="/pembeli", tags=["pembeli"])

_BUYER_ROLES = (UserRole.PEMBELI, UserRole.PENJUAL)

_ORDER_SELECT_FULL = (
    "id,buyer_id,seller_id,business_id,buyer_name,status,total,total_amount,"
    "product_id,product_name,quantity,unit_price,shipping_address,"
    "shipping_latitude,shipping_longitude,shipping_location_updated_at,notes,"
    "courier,tracking_number,cancel_reason,created_at,updated_at"
)
_ORDER_SELECT_CORE = (
    "id,buyer_id,seller_id,buyer_name,status,total,shipping_address,"
    "notes,courier,tracking_number,cancel_reason,created_at,updated_at"
)

_STATUS_FILTER_DB_VALUES: dict[str, str] = {
    "pending": "in.(pending,PENDING_PAYMENT,PAID)",
    "processing": "in.(processing,PREPARING,READY_TO_SHIP)",
    "shipped": "in.(shipped,SHIPPED,DELIVERED)",
    "completed": "in.(completed,COMPLETED)",
    "cancelled": "in.(cancelled,CANCELLED)",
}


def _validate_coord_pair(
    latitude: float | None,
    longitude: float | None,
) -> None:
    if (latitude is None) != (longitude is None):
        raise ValueError("Latitude dan longitude harus diisi bersamaan.")
    if latitude is not None and not math.isfinite(latitude):
        raise ValueError("Latitude tidak valid.")
    if longitude is not None and not math.isfinite(longitude):
        raise ValueError("Longitude tidak valid.")


class AcceptOfferRequest(BaseModel):
    shipping_address: str = Field(default="", max_length=300)
    shipping_latitude: float | None = Field(default=None, ge=-90, le=90)
    shipping_longitude: float | None = Field(default=None, ge=-180, le=180)
    shipping_location_updated_at: datetime | None = None
    phone: str = Field(default="", max_length=30)
    notes: str = Field(default="", max_length=300)

    @model_validator(mode="after")
    def validate_coordinates(self) -> "AcceptOfferRequest":
        _validate_coord_pair(self.shipping_latitude, self.shipping_longitude)
        return self


class CancelOrderRequest(BaseModel):
    reason: str = Field(default="", max_length=300)


class PayOrderRequest(BaseModel):
    proof_url: str = Field(default="", max_length=500)


class CreateDirectOrderRequest(BaseModel):
    product_id: str = Field(min_length=1, max_length=120)
    quantity: int = Field(ge=1, le=10000)
    shipping_address: str = Field(min_length=1, max_length=300)
    shipping_latitude: float | None = Field(default=None, ge=-90, le=90)
    shipping_longitude: float | None = Field(default=None, ge=-180, le=180)
    shipping_location_updated_at: datetime | None = None
    phone: str = Field(default="", max_length=30)
    notes: str = Field(default="", max_length=300)

    @model_validator(mode="after")
    def validate_coordinates(self) -> "CreateDirectOrderRequest":
        _validate_coord_pair(self.shipping_latitude, self.shipping_longitude)
        return self


def _is_missing_column_error(exc: SupabaseAPIError) -> bool:
    return exc.code in {"42703", "PGRST204"}


def _is_missing_relation_error(exc: SupabaseAPIError) -> bool:
    return exc.code in {"42P01", "PGRST205"}


def _parse_iso_dt(value: Any) -> datetime | None:
    if not isinstance(value, str) or not value:
        return None
    try:
        dt = datetime.fromisoformat(value.replace("Z", "+00:00"))
        if dt.tzinfo is None:
            dt = dt.replace(tzinfo=timezone.utc)
        return dt
    except ValueError:
        return None


def _orders_request_with_fallback(
    method: str,
    *,
    access_token: str,
    params: dict[str, str] | None = None,
    payload: dict[str, Any] | None = None,
    prefer: str | None = None,
) -> Any:
    try:
        return supabase_request(
            method,
            "rest/v1/orders",
            access_token=access_token,
            params=params,
            payload=payload,
            prefer=prefer,
        )
    except SupabaseAPIError as exc:
        if not _is_missing_column_error(exc):
            raise
        fallback_params = dict(params) if params else None
        if fallback_params and "select" in fallback_params:
            fallback_params["select"] = _ORDER_SELECT_CORE
        return supabase_request(
            method,
            "rest/v1/orders",
            access_token=access_token,
            params=fallback_params,
            payload=payload,
            prefer=prefer,
        )


def _attach_buyer_order_items(
    *,
    orders: list[dict[str, Any]],
    access_token: str,
) -> list[dict[str, Any]]:
    if not orders:
        return []
    order_ids = [str(order["id"]) for order in orders if order.get("id") is not None]
    items_by_order: dict[str, list[dict[str, Any]]] = {}
    if order_ids:
        try:
            items = supabase_request(
                "GET",
                "rest/v1/order_items",
                access_token=access_token,
                params={
                    "select": "id,order_id,product_id,product_name,unit_price,quantity,subtotal",
                    "order_id": f"in.({','.join(order_ids)})",
                    "order": "id.asc",
                },
            )
            if isinstance(items, list):
                for item in items:
                    order_id = item.get("order_id")
                    if order_id is not None:
                        items_by_order.setdefault(str(order_id), []).append(item)
        except SupabaseAPIError:
            pass

    product_images_by_id: dict[str, str] = {}
    product_images_by_name: dict[str, str] = {}
    try:
        prod_rows = supabase_request(
            "GET",
            "rest/v1/products",
            access_token=access_token,
            params={"select": "id,name,image_url"},
        )
        if isinstance(prod_rows, list):
            for p in prod_rows:
                if not isinstance(p, dict):
                    continue
                img = str(p.get("image_url") or "").strip()
                if not img:
                    continue
                pid = str(p.get("id") or "").strip()
                pname = str(p.get("name") or "").strip().lower()
                if pid:
                    product_images_by_id[pid] = img
                if pname:
                    product_images_by_name[pname] = img
    except SupabaseAPIError:
        pass

    def _resolve_image(item: dict[str, Any]) -> str | None:
        pid = str(item.get("product_id") or "").strip()
        if pid and pid in product_images_by_id:
            return product_images_by_id[pid]
        raw_name = str(item.get("product_name") or "").strip().lower()
        if raw_name in product_images_by_name:
            return product_images_by_name[raw_name]
        # Strip prefix seperti "[pengganti] " agar pesanan kirim ulang tetap tampil foto produknya
        for prefix in ("[pengganti] ", "[pengganti]", "pengganti "):
            if raw_name.startswith(prefix):
                cleaned = raw_name[len(prefix):].strip()
                if cleaned in product_images_by_name:
                    return product_images_by_name[cleaned]
        return None

    enriched: list[dict[str, Any]] = []
    for order in orders:
        order_copy = dict(order)
        order_id_str = str(order.get("id"))
        order_copy["raw_status"] = str(order_copy.get("status") or "").upper()
        order_copy["status"] = normalize_order_status(order_copy.get("status"))
        if order_copy.get("total") is None:
            order_copy["total"] = int(float(order_copy.get("total_amount") or 0))
        order_items = items_by_order.get(order_id_str, [])
        if not order_items and order_copy.get("product_name"):
            qty = int(float(order_copy.get("quantity") or 1))
            unit_price = int(float(order_copy.get("unit_price") or order_copy["total"]))
            order_items = [
                {
                    "id": f"order-{order_id_str}",
                    "order_id": order_id_str,
                    "product_id": order_copy.get("product_id"),
                    "product_name": order_copy["product_name"],
                    "unit_price": unit_price,
                    "quantity": qty,
                    "subtotal": unit_price * qty,
                }
            ]
        final_items: list[dict[str, Any]] = []
        for item in order_items:
            item_copy = dict(item)
            if not item_copy.get("image_url"):
                resolved = _resolve_image(item_copy)
                if resolved:
                    item_copy["image_url"] = resolved
            final_items.append(item_copy)
        order_copy["items"] = final_items
        enriched.append(order_copy)
    return enriched


@router.get("/dashboard")
def buyer_dashboard(
    current_user: User = Depends(require_roles(*_BUYER_ROLES)),
):
    return {"message": "Dashboard pembeli", "user": current_user.email}


# ============================================================================
# PENAWARAN MASUK (TIMER 5 MENIT)
# ============================================================================
@router.get("/offers")
def list_buyer_offers(
    status_filter: Literal[
        "all", "PENDING", "ACCEPTED", "REJECTED", "WITHDRAWN", "EXPIRED"
    ] = Query(default="all", alias="status"),
    current_user: User = Depends(require_roles(*_BUYER_ROLES)),
):
    try:
        buyer_requests = supabase_request(
            "GET",
            "rest/v1/buyer_requests",
            access_token=current_user.access_token,
            params={
                "select": "id,buyer_id,product_name,category,quantity,location,budget,status,created_at",
                "buyer_id": f"eq.{current_user.id}",
                "order": "created_at.desc",
            },
        )
    except SupabaseAPIError as exc:
        if _is_missing_relation_error(exc):
            return []
        raise

    if not isinstance(buyer_requests, list) or not buyer_requests:
        return []

    requests_by_id = {
        str(req["id"]): req
        for req in buyer_requests
        if isinstance(req, dict) and req.get("id") is not None
    }
    request_ids = list(requests_by_id.keys())
    if not request_ids:
        return []

    offer_params: dict[str, str] = {
        "select": (
            "id,request_id,seller_id,product_id,offered_price,offered_quantity,"
            "message,status,expires_at,created_at"
        ),
        "request_id": f"in.({','.join(request_ids)})",
        "order": "created_at.desc",
    }

    try:
        offers = supabase_request(
            "GET",
            "rest/v1/seller_offers",
            access_token=current_user.access_token,
            params=offer_params,
        )
    except SupabaseAPIError as exc:
        if _is_missing_relation_error(exc):
            return []
        raise

    if not isinstance(offers, list):
        return []

    now = datetime.now(timezone.utc)
    result: list[dict[str, Any]] = []
    for offer in offers:
        if not isinstance(offer, dict):
            continue
        copy = dict(offer)
        current_status = str(copy.get("status") or "PENDING").upper()
        expires_dt = _parse_iso_dt(copy.get("expires_at"))

        if current_status == "PENDING" and expires_dt is not None and expires_dt <= now:
            current_status = "EXPIRED"
            copy["status"] = "EXPIRED"
            try:
                supabase_request(
                    "PATCH",
                    "rest/v1/seller_offers",
                    access_token=current_user.access_token,
                    params={"id": f"eq.{copy['id']}"},
                    payload={"status": "EXPIRED"},
                )
            except SupabaseAPIError:
                pass
        else:
            copy["status"] = current_status

        if status_filter != "all" and current_status != status_filter:
            continue

        req = requests_by_id.get(str(copy.get("request_id")))
        if req:
            copy["request_product_name"] = req.get("product_name")
            copy["request_category"] = req.get("category")
            copy["request_quantity"] = req.get("quantity")
            copy["request_budget"] = req.get("budget")
            copy["request_location"] = req.get("location")
        result.append(copy)

    return result


def _load_owned_offer(offer_id: str, current_user: User) -> tuple[dict[str, Any], dict[str, Any]]:
    offers = supabase_request(
        "GET",
        "rest/v1/seller_offers",
        access_token=current_user.access_token,
        params={
            "select": (
                "id,request_id,seller_id,product_id,offered_price,offered_quantity,"
                "message,status,expires_at,created_at"
            ),
            "id": f"eq.{offer_id}",
            "limit": "1",
        },
    )
    if not isinstance(offers, list) or not offers:
        raise HTTPException(status_code=404, detail="Penawaran tidak ditemukan.")
    offer = offers[0]

    requests = supabase_request(
        "GET",
        "rest/v1/buyer_requests",
        access_token=current_user.access_token,
        params={
            "select": "id,buyer_id,product_name,location,quantity,budget,status",
            "id": f"eq.{offer['request_id']}",
            "buyer_id": f"eq.{current_user.id}",
            "limit": "1",
        },
    )
    if not isinstance(requests, list) or not requests:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Penawaran ini bukan milik akun Anda.",
        )
    return offer, requests[0]


@router.post("/offers/{offer_id}/accept")
def accept_buyer_offer(
    offer_id: str,
    payload: AcceptOfferRequest,
    current_user: User = Depends(require_roles(*_BUYER_ROLES)),
):
    offer, buyer_request = _load_owned_offer(offer_id, current_user)
    offer_status = str(offer.get("status") or "").upper()
    if offer_status != "PENDING":
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail=f"Penawaran sudah berstatus {offer_status}.",
        )

    expires_dt = _parse_iso_dt(offer.get("expires_at"))
    if expires_dt is not None and expires_dt <= datetime.now(timezone.utc):
        try:
            supabase_request(
                "PATCH",
                "rest/v1/seller_offers",
                access_token=current_user.access_token,
                params={"id": f"eq.{offer_id}"},
                payload={"status": "EXPIRED"},
            )
        except SupabaseAPIError:
            pass
        raise HTTPException(
            status_code=status.HTTP_410_GONE,
            detail="Penawaran sudah kedaluwarsa (lewat batas waktu 5 menit).",
        )

    # Siapkan data produk, bisnis, dan entri public.offers (orders.offer_id bersifat NOT NULL)
    seller_id = str(offer["seller_id"])
    unit_price = int(float(offer.get("offered_price") or 0))
    qty = max(1, int(float(offer.get("offered_quantity") or 1)))
    total_price = unit_price * qty
    product_id = offer.get("product_id")
    product_name = str(buyer_request.get("product_name") or "Produk Penawaran")
    unit = "pcs"
    business_id: str | None = None

    if product_id is not None:
        try:
            prod_rows = supabase_service_request(
                "GET",
                "rest/v1/products",
                params={"select": "*", "id": f"eq.{product_id}", "limit": "1"},
            )
            if isinstance(prod_rows, list) and prod_rows:
                p0 = prod_rows[0]
                if p0.get("business_id") is not None:
                    business_id = str(p0["business_id"])
                if p0.get("unit"):
                    unit = str(p0["unit"]).strip() or "pcs"
                if p0.get("name"):
                    product_name = str(p0["name"])
        except SupabaseAPIError:
            pass

    if product_id is None:
        try:
            seller_prods = supabase_service_request(
                "GET",
                "rest/v1/products",
                params={
                    "select": "id,name,business_id,unit",
                    "seller_id": f"eq.{seller_id}",
                    "limit": "50",
                },
            )
            if isinstance(seller_prods, list) and seller_prods:
                target_name = product_name.strip().lower()
                matched_prod = next(
                    (
                        row
                        for row in seller_prods
                        if str(row.get("name") or "").strip().lower() == target_name
                    ),
                    None,
                )
                if matched_prod is None and target_name:
                    matched_prod = next(
                        (
                            row
                            for row in seller_prods
                            if target_name in str(row.get("name") or "").strip().lower()
                            or str(row.get("name") or "").strip().lower() in target_name
                        ),
                        None,
                    )
                chosen_prod = matched_prod or seller_prods[0]
                product_id = chosen_prod.get("id")
                if business_id is None and chosen_prod.get("business_id") is not None:
                    business_id = str(chosen_prod["business_id"])
                if chosen_prod.get("unit"):
                    unit = str(chosen_prod["unit"]).strip() or "pcs"
        except SupabaseAPIError:
            pass

    if business_id is None:
        try:
            biz_rows = supabase_service_request(
                "GET",
                "rest/v1/businesses",
                params={"select": "id", "owner_id": f"eq.{seller_id}", "limit": "1"},
            )
            if isinstance(biz_rows, list) and biz_rows:
                business_id = str(biz_rows[0]["id"])
        except SupabaseAPIError:
            pass

    shipping_address = payload.shipping_address.strip() or str(
        buyer_request.get("location") or "-"
    )
    if payload.phone.strip():
        shipping_address = f"{shipping_address} (HP: {payload.phone.strip()})"

    public_offer_id: str | None = None
    public_offer_error: SupabaseAPIError | None = None
    if business_id is not None and product_id is not None:
        try:
            created_offers = supabase_service_request(
                "POST",
                "rest/v1/offers",
                payload={
                    "product_id": product_id,
                    "business_id": business_id,
                    "buyer_id": str(current_user.id),
                    "buyer_request_id": buyer_request["id"],
                    "product_name": product_name,
                    "unit": unit,
                    "quantity": qty,
                    "unit_price": unit_price,
                    "shipping_cost": 0,
                    "total_price": total_price,
                    "status": "ACCEPTED",
                    "responded_at": datetime.now(timezone.utc).isoformat(),
                },
                prefer="return=representation",
            )
            if isinstance(created_offers, list) and created_offers:
                public_offer_id = str(created_offers[0]["id"])
        except SupabaseAPIError as exc:
            public_offer_error = exc

    if public_offer_id is None and public_offer_error is not None:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail=f"Gagal membuat data penawaran: {public_offer_error}",
        )

    order_payload_full: dict[str, Any] = {
        "buyer_id": str(current_user.id),
        "seller_id": seller_id,
        "buyer_name": current_user.name or current_user.email,
        "status": "PENDING_PAYMENT",
        "product_id": product_id,
        "product_name": product_name,
        "unit": unit,
        "quantity": qty,
        "unit_price": unit_price,
        "shipping_cost": 0,
        "total": total_price,
        "total_amount": total_price,
        "shipping_address": shipping_address,
        "notes": payload.notes.strip() or offer.get("message") or "",
    }
    if payload.shipping_latitude is not None and payload.shipping_longitude is not None:
        order_payload_full["shipping_latitude"] = payload.shipping_latitude
        order_payload_full["shipping_longitude"] = payload.shipping_longitude
        order_payload_full["shipping_location_updated_at"] = (
            payload.shipping_location_updated_at or datetime.now(timezone.utc)
        ).isoformat()
    if business_id is not None:
        order_payload_full["business_id"] = business_id
    if public_offer_id is not None:
        order_payload_full["offer_id"] = public_offer_id

    created_order: dict[str, Any] | None = None
    try:
        try:
            created = supabase_service_request(
                "POST",
                "rest/v1/orders",
                payload=order_payload_full,
                prefer="return=representation",
            )
        except SupabaseAPIError as exc:
            if not _is_missing_column_error(exc):
                raise
            fallback_payload = {
                k: v
                for k, v in order_payload_full.items()
                if k
                not in {
                    "shipping_latitude",
                    "shipping_longitude",
                    "shipping_location_updated_at",
                }
            }
            created = supabase_service_request(
                "POST",
                "rest/v1/orders",
                payload=fallback_payload,
                prefer="return=representation",
            )
        if isinstance(created, list) and created:
            created_order = created[0]
    except SupabaseAPIError as exc:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail=f"Gagal membuat pesanan dari penawaran: {exc}",
        ) from exc

    # Tandai penawaran sebagai ACCEPTED setelah pesanan berhasil dibuat
    try:
        supabase_service_request(
            "PATCH",
            "rest/v1/seller_offers",
            params={"id": f"eq.{offer_id}"},
            payload={"status": "ACCEPTED"},
        )
    except SupabaseAPIError:
        pass

    # Tutup permintaan pembeli agar tidak menerima penawaran baru
    try:
        supabase_service_request(
            "PATCH",
            "rest/v1/buyer_requests",
            params={"id": f"eq.{buyer_request['id']}"},
            payload={"status": "CLOSED"},
        )
    except SupabaseAPIError:
        pass

    seller_id_notif = str(offer.get("seller_id") or created_order.get("seller_id") or "").strip()
    if seller_id_notif:
        prod_notif = str(created_order.get("product_name") or buyer_request.get("product_name") or "produk").strip()
        buyer_label = current_user.name or "Pembeli"
        create_notification(
            user_id=seller_id_notif,
            recipient_role="seller",
            notif_type="offer_accepted",
            title=f"Penawaran Diterima: {prod_notif}",
            body=f"{buyer_label} menerima penawaran Anda. Pesanan baru menunggu pembayaran.",
            entity_type="offer",
            entity_id=str(offer_id),
        )

    return {
        "status": "ACCEPTED",
        "offer_id": offer_id,
        "order": created_order,
    }


@router.post("/offers/{offer_id}/reject")
def reject_buyer_offer(
    offer_id: str,
    current_user: User = Depends(require_roles(*_BUYER_ROLES)),
):
    offer, _ = _load_owned_offer(offer_id, current_user)
    offer_status = str(offer.get("status") or "").upper()
    if offer_status != "PENDING":
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail=f"Penawaran sudah berstatus {offer_status}.",
        )

    supabase_request(
        "PATCH",
        "rest/v1/seller_offers",
        access_token=current_user.access_token,
        params={"id": f"eq.{offer_id}"},
        payload={"status": "REJECTED"},
    )
    seller_id_notif = str(offer.get("seller_id") or "").strip()
    if seller_id_notif:
        buyer_label = current_user.name or "Pembeli"
        create_notification(
            user_id=seller_id_notif,
            recipient_role="seller",
            notif_type="offer_rejected",
            title="Penawaran Ditolak",
            body=f"{buyer_label} menolak penawaran Anda.",
            entity_type="offer",
            entity_id=str(offer_id),
        )
    return {"status": "REJECTED", "offer_id": offer_id}


# ============================================================================
# PESANAN SAYA (BAYAR, LACAK RESI, KONFIRMASI PENERIMAAN)
# ============================================================================
@router.get("/sellers/{seller_id}/bank-account")
def get_seller_bank_for_buyer(
    seller_id: str,
    _: User = Depends(require_roles(*_BUYER_ROLES)),
):
    return get_seller_bank_account(seller_id)


@router.post("/orders", status_code=status.HTTP_201_CREATED)
def create_direct_buyer_order(
    payload: CreateDirectOrderRequest,
    current_user: User = Depends(require_roles(*_BUYER_ROLES)),
):
    products = supabase_request(
        "GET",
        "rest/v1/products",
        access_token=current_user.access_token,
        params={
            "select": "*",
            "id": f"eq.{payload.product_id}",
            "limit": "1",
        },
    )
    if not isinstance(products, list) or not products:
        raise HTTPException(status_code=404, detail="Produk tidak ditemukan.")

    product = products[0]
    stock = product.get("stock")
    if isinstance(stock, (int, float)) and stock < payload.quantity:
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail=f"Stok tidak mencukupi (tersedia: {int(stock)}).",
        )

    unit_price = int(float(product.get("price") or 0))
    total_price = unit_price * payload.quantity
    seller_id = product.get("seller_id")
    business_id = product.get("business_id")
    if business_id is None and seller_id is not None:
        try:
            biz_rows = supabase_service_request(
                "GET",
                "rest/v1/businesses",
                params={"select": "id", "owner_id": f"eq.{seller_id}", "limit": "1"},
            )
            if isinstance(biz_rows, list) and biz_rows:
                business_id = biz_rows[0].get("id")
        except SupabaseAPIError:
            pass

    product_name = str(product.get("name") or "Produk")
    unit = str(product.get("unit") or "pcs").strip() or "pcs"
    shipping_address = payload.shipping_address.strip()
    if payload.phone.strip():
        shipping_address = f"{shipping_address} (HP: {payload.phone.strip()})"

    # Buat entri offer otomatis (pembelian langsung) karena orders.offer_id bersifat NOT NULL
    offer_id: str | None = None
    if business_id is not None:
        try:
            created_offers = supabase_service_request(
                "POST",
                "rest/v1/offers",
                payload={
                    "product_id": product["id"],
                    "business_id": str(business_id),
                    "buyer_id": str(current_user.id),
                    "product_name": product_name,
                    "unit": unit,
                    "quantity": payload.quantity,
                    "unit_price": unit_price,
                    "shipping_cost": 0,
                    "total_price": total_price,
                    "status": "ACCEPTED",
                    "responded_at": datetime.now(timezone.utc).isoformat(),
                },
                prefer="return=representation",
            )
            if isinstance(created_offers, list) and created_offers:
                offer_id = str(created_offers[0]["id"])
        except SupabaseAPIError:
            pass

    order_payload_full: dict[str, Any] = {
        "buyer_id": str(current_user.id),
        "seller_id": str(seller_id) if seller_id is not None else None,
        "buyer_name": current_user.name or current_user.email,
        "status": "PENDING_PAYMENT",
        "product_id": product["id"],
        "product_name": product_name,
        "unit": unit,
        "quantity": payload.quantity,
        "unit_price": unit_price,
        "shipping_cost": 0,
        "total": total_price,
        "total_amount": total_price,
        "shipping_address": shipping_address,
        "notes": payload.notes.strip(),
    }
    if payload.shipping_latitude is not None and payload.shipping_longitude is not None:
        order_payload_full["shipping_latitude"] = payload.shipping_latitude
        order_payload_full["shipping_longitude"] = payload.shipping_longitude
        order_payload_full["shipping_location_updated_at"] = (
            payload.shipping_location_updated_at or datetime.now(timezone.utc)
        ).isoformat()
    if business_id is not None:
        order_payload_full["business_id"] = str(business_id)
    if offer_id is not None:
        order_payload_full["offer_id"] = offer_id

    order_payload_without_coords = {
        k: v
        for k, v in order_payload_full.items()
        if k
        not in {
            "shipping_latitude",
            "shipping_longitude",
            "shipping_location_updated_at",
        }
    }

    created = None
    last_error: SupabaseAPIError | None = None
    candidates = [
        order_payload_full,
        order_payload_without_coords,
        {
            **order_payload_without_coords,
            "status": "pending",
        },
        {
            "buyer_id": str(current_user.id),
            "seller_id": str(seller_id) if seller_id is not None else None,
            **({"business_id": str(business_id)} if business_id is not None else {}),
            **({"offer_id": offer_id} if offer_id is not None else {}),
            "buyer_name": current_user.name or current_user.email,
            "status": "PENDING_PAYMENT",
            "total": total_price,
            "total_amount": total_price,
            "shipping_address": shipping_address,
            "notes": payload.notes.strip(),
        },
    ]

    for candidate in candidates:
        try:
            created = supabase_service_request(
                "POST",
                "rest/v1/orders",
                payload=candidate,
                prefer="return=representation",
            )
            last_error = None
            break
        except SupabaseAPIError as exc:
            last_error = exc
            if _is_missing_column_error(exc) or exc.code in {"23514", "23502"}:
                continue
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail=f"Gagal membuat pesanan: {exc}",
            ) from exc

    if last_error is not None:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail=f"Gagal membuat pesanan: {last_error}",
        )

    if not isinstance(created, list) or not created:
        raise HTTPException(
            status_code=status.HTTP_502_BAD_GATEWAY,
            detail="Supabase tidak mengembalikan pesanan yang dibuat.",
        )
    order_out = _attach_buyer_order_items(
        orders=created,
        access_token=current_user.access_token,
    )[0]
    if seller_id:
        prod_notif = str(order_out.get("product_name") or "produk").strip()
        buyer_label = current_user.name or "Pembeli"
        create_notification(
            user_id=str(seller_id),
            recipient_role="seller",
            notif_type="order_created",
            title=f"Pesanan Baru: {prod_notif}",
            body=f"{buyer_label} memesan {prod_notif} (total Rp{int(total_price):,}).".replace(",", "."),
            entity_type="order",
            entity_id=str(order_out.get("id") or ""),
        )
    return order_out


@router.get("/orders")
def list_buyer_orders(
    status_filter: Literal[
        "all", "pending", "processing", "shipped", "completed", "cancelled"
    ] = Query(default="all", alias="status"),
    current_user: User = Depends(require_roles(*_BUYER_ROLES)),
):
    params: dict[str, str] = {
        "select": _ORDER_SELECT_FULL,
        "buyer_id": f"eq.{current_user.id}",
        "order": "created_at.desc",
    }
    if status_filter != "all":
        params["status"] = _STATUS_FILTER_DB_VALUES[status_filter]

    orders = _orders_request_with_fallback(
        "GET",
        access_token=current_user.access_token,
        params=params,
    )
    if not isinstance(orders, list):
        return []
    return _attach_buyer_order_items(
        orders=orders,
        access_token=current_user.access_token,
    )


def _update_buyer_order_status(
    *,
    order_id: str,
    current_user: User,
    allowed_from: set[str],
    target_lower: str,
    target_upper: str,
    extra_fields: dict[str, Any] | None = None,
) -> dict[str, Any]:
    existing = supabase_request(
        "GET",
        "rest/v1/orders",
        access_token=current_user.access_token,
        params={
            "select": "id,status,buyer_id",
            "id": f"eq.{order_id}",
            "buyer_id": f"eq.{current_user.id}",
            "limit": "1",
        },
    )
    if not isinstance(existing, list) or not existing:
        raise HTTPException(status_code=404, detail="Pesanan tidak ditemukan.")

    raw_status = str(existing[0].get("status") or "")
    normalized = normalize_order_status(raw_status)
    if normalized not in allowed_from:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail=f"Aksi ini tidak dapat dilakukan pada pesanan berstatus '{normalized}'.",
        )

    use_upper = raw_status.isupper()
    update_payload: dict[str, Any] = {
        "status": target_upper if use_upper else target_lower,
        "updated_at": datetime.now(timezone.utc).isoformat(),
    }
    if extra_fields:
        update_payload.update(extra_fields)

    try:
        updated = supabase_service_request(
            "PATCH",
            "rest/v1/orders",
            params={"id": f"eq.{order_id}", "buyer_id": f"eq.{current_user.id}"},
            payload=update_payload,
            prefer="return=representation",
        )
    except SupabaseAPIError as exc:
        if exc.code == "23514":
            update_payload["status"] = target_lower if use_upper else target_upper
            updated = supabase_service_request(
                "PATCH",
                "rest/v1/orders",
                params={"id": f"eq.{order_id}", "buyer_id": f"eq.{current_user.id}"},
                payload=update_payload,
                prefer="return=representation",
            )
        else:
            raise

    if not isinstance(updated, list) or not updated:
        raise HTTPException(status_code=404, detail="Pesanan tidak ditemukan.")
    return _attach_buyer_order_items(
        orders=updated,
        access_token=current_user.access_token,
    )[0]


@router.get("/orders/{order_id}/payment-info")
def get_buyer_order_payment_info(
    order_id: str,
    current_user: User = Depends(require_roles(*_BUYER_ROLES)),
):
    existing = _orders_request_with_fallback(
        "GET",
        access_token=current_user.access_token,
        params={
            "select": _ORDER_SELECT_FULL,
            "id": f"eq.{order_id}",
            "buyer_id": f"eq.{current_user.id}",
            "limit": "1",
        },
    )
    if not isinstance(existing, list) or not existing:
        raise HTTPException(status_code=404, detail="Pesanan tidak ditemukan.")

    order = existing[0]
    seller_id = str(order.get("seller_id") or "")
    bank = get_seller_bank_account(seller_id) if seller_id else {
        "bank_name": "",
        "account_number": "",
        "account_holder": "",
        "is_configured": False,
    }
    total = int(float(order.get("total") or order.get("total_amount") or 0))
    return {
        "order_id": str(order["id"]),
        "total": total,
        "status": normalize_order_status(order.get("status")),
        "bank_name": bank["bank_name"],
        "account_number": bank["account_number"],
        "account_holder": bank["account_holder"],
        "is_configured": bank["is_configured"],
    }


@router.post("/orders/{order_id}/pay")
def pay_buyer_order(
    order_id: str,
    payload: PayOrderRequest | None = None,
    current_user: User = Depends(require_roles(*_BUYER_ROLES)),
):
    proof_url = payload.proof_url.strip() if payload and payload.proof_url else ""
    extra_fields: dict[str, Any] = {}
    if proof_url:
        try:
            existing_rows = supabase_service_request(
                "GET",
                "rest/v1/orders",
                params={"select": "notes", "id": f"eq.{order_id}", "limit": "1"},
            )
            old_notes = (
                str(existing_rows[0].get("notes") or "").strip()
                if isinstance(existing_rows, list) and existing_rows
                else ""
            )
            proof_tag = f"Bukti transfer: {proof_url}"
            extra_fields["notes"] = (
                f"{old_notes}\n{proof_tag}".strip() if old_notes else proof_tag
            )
        except SupabaseAPIError:
            pass

    updated_order = _update_buyer_order_status(
        order_id=order_id,
        current_user=current_user,
        allowed_from={"pending"},
        target_lower="PAID",
        target_upper="PAID",
        extra_fields=extra_fields or None,
    )

    # Kurangi stok produk secara otomatis (jika informasi product_id & quantity tersedia)
    product_id = updated_order.get("product_id")
    qty = int(float(updated_order.get("quantity") or 0))
    if product_id is not None and qty > 0:
        try:
            products = supabase_service_request(
                "GET",
                "rest/v1/products",
                params={"select": "id,stock", "id": f"eq.{product_id}", "limit": "1"},
            )
            if isinstance(products, list) and products:
                current_stock = int(float(products[0].get("stock") or 0))
                next_stock = max(0, current_stock - qty)
                supabase_service_request(
                    "PATCH",
                    "rest/v1/products",
                    params={"id": f"eq.{product_id}"},
                    payload={"stock": next_stock},
                )
        except SupabaseAPIError:
            pass

    # Catat transaksi ke tabel payments (opsional, aman jika skema berbeda)
    try:
        supabase_service_request(
            "POST",
            "rest/v1/payments",
            payload={
                "order_id": updated_order["id"],
                "amount": int(float(updated_order.get("total") or 0)),
                "method": "BANK_TRANSFER",
                "status": "PAID",
            },
        )
    except SupabaseAPIError:
        pass

    seller_id_notif = str(updated_order.get("seller_id") or "").strip()
    if seller_id_notif:
        prod_notif = str(updated_order.get("product_name") or "pesanan").strip()
        buyer_label = current_user.name or "Pembeli"
        create_notification(
            user_id=seller_id_notif,
            recipient_role="seller",
            notif_type="order_paid",
            title=f"Pembayaran Masuk: {prod_notif}",
            body=f"{buyer_label} mengonfirmasi pembayaran. Silakan cek bukti & proses pesanan.",
            entity_type="order",
            entity_id=str(updated_order.get("id") or order_id),
        )

    return updated_order


@router.post("/orders/{order_id}/confirm")
def confirm_buyer_order(
    order_id: str,
    current_user: User = Depends(require_roles(*_BUYER_ROLES)),
):
    updated = _update_buyer_order_status(
        order_id=order_id,
        current_user=current_user,
        allowed_from={"shipped"},
        target_lower="completed",
        target_upper="COMPLETED",
    )
    add_tracking_event(
        order_id=order_id,
        status_title="Pesanan diterima pembeli",
        location="Alamat Pembeli",
        note="Pembeli mengonfirmasi barang telah tiba dalam kondisi aman.",
        is_safe=True,
        updated_by=current_user.name or "Pembeli",
    )
    seller_id_notif = str(updated.get("seller_id") or "").strip()
    if seller_id_notif:
        prod_notif = str(updated.get("product_name") or "pesanan").strip()
        buyer_label = current_user.name or "Pembeli"
        create_notification(
            user_id=seller_id_notif,
            recipient_role="seller",
            notif_type="order_completed",
            title=f"Pesanan Diterima: {prod_notif}",
            body=f"{buyer_label} mengonfirmasi pesanan telah diterima.",
            entity_type="order",
            entity_id=str(updated.get("id") or order_id),
        )
    return updated


@router.get("/orders/{order_id}/tracking")
def get_buyer_order_tracking(
    order_id: str,
    current_user: User = Depends(require_roles(*_BUYER_ROLES)),
):
    try:
        rows = supabase_service_request(
            "GET",
            "rest/v1/orders",
            params={
                "select": (
                    "id,status,courier,tracking_number,shipping_address,"
                    "shipping_latitude,shipping_longitude"
                ),
                "id": f"eq.{order_id}",
                "buyer_id": f"eq.{current_user.id}",
                "limit": "1",
            },
        )
    except SupabaseAPIError as exc:
        if not _is_missing_column_error(exc):
            raise
        rows = supabase_service_request(
            "GET",
            "rest/v1/orders",
            params={
                "select": "id,status,courier,tracking_number,shipping_address",
                "id": f"eq.{order_id}",
                "buyer_id": f"eq.{current_user.id}",
                "limit": "1",
            },
        )
    if not isinstance(rows, list) or not rows:
        raise HTTPException(status_code=404, detail="Pesanan tidak ditemukan.")
    order = rows[0]
    return {
        "order_id": str(order.get("id")),
        "status": normalize_order_status(order.get("status")),
        "courier": order.get("courier"),
        "tracking_number": order.get("tracking_number"),
        "shipping_address": order.get("shipping_address"),
        "shipping_latitude": order.get("shipping_latitude"),
        "shipping_longitude": order.get("shipping_longitude"),
        "events": get_order_tracking(order_id),
    }


@router.post("/orders/{order_id}/cancel")
def cancel_buyer_order(
    order_id: str,
    payload: CancelOrderRequest,
    current_user: User = Depends(require_roles(*_BUYER_ROLES)),
):
    extra: dict[str, Any] = {}
    if payload.reason.strip():
        extra["cancel_reason"] = payload.reason.strip()
    updated = _update_buyer_order_status(
        order_id=order_id,
        current_user=current_user,
        allowed_from={"pending"},
        target_lower="cancelled",
        target_upper="CANCELLED",
        extra_fields=extra,
    )
    seller_id_notif = str(updated.get("seller_id") or "").strip()
    if seller_id_notif:
        prod_notif = str(updated.get("product_name") or "pesanan").strip()
        buyer_label = current_user.name or "Pembeli"
        reason_text = f" Alasan: {payload.reason.strip()}" if payload.reason.strip() else ""
        create_notification(
            user_id=seller_id_notif,
            recipient_role="seller",
            notif_type="order_cancelled",
            title=f"Pesanan Dibatalkan: {prod_notif}",
            body=f"{buyer_label} membatalkan pesanan.{reason_text}",
            entity_type="order",
            entity_id=str(updated.get("id") or order_id),
        )
    return updated

