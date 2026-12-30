from datetime import datetime, timedelta, timezone
from typing import Any, Literal

from fastapi import APIRouter, Depends, HTTPException, Query, status

from app.api.deps import require_roles
from app.core.security import UserRole
from app.db.supabase import SupabaseAPIError, supabase_request
from app.models.user import User
from app.schemas.product_schema import (
    ProductCreate,
    ProductResponse,
    ProductUpdate,
)
from app.schemas.seller_schema import (
    OrderStatusUpdate,
    SellerAuditLogResponse,
    SellerOfferCreate,
    SellerOfferResponse,
    SellerOffersBundleResponse,
    SellerOfferUpdate,
    SellerOrderResponse,
    SellerStatisticsResponse,
)
from pydantic import BaseModel, Field
from app.services.notification_service import create_notification
from app.services.seller_bank import get_seller_bank_account, save_seller_bank_account
from app.services.shipment_tracking import add_tracking_event, get_order_tracking
from app.services.seller_audit import record_seller_audit
from app.services.seller_statistics import (
    aggregate_store_statistics,
    normalize_order_status,
)


router = APIRouter(prefix="/penjual", tags=["penjual"])

_PRODUCT_SELECT_FULL = (
    "*"

)
_PRODUCT_SELECT_CORE = "*"
_PRODUCT_OPTIONAL_FIELDS = {
    "business_id",
    "category",
    "location",
    "unit", "quality", "distribution_area",
    "image_url",
    "min_price",
    "status",
    "is_active",
    "updated_at",
}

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

_ORDER_TRANSITIONS: dict[str, set[str]] = {
    "pending": {"processing", "cancelled"},
    "processing": {"shipped", "cancelled"},
    "shipped": {"completed"},
    "completed": set(),
    "cancelled": set(),
}

_STATUS_TO_DB_UPPER: dict[str, str] = {
    "processing": "PREPARING",
    "shipped": "SHIPPED",
    "completed": "COMPLETED",
    "cancelled": "CANCELLED",
}

_STATUS_FILTER_DB_VALUES: dict[str, str] = {
    "pending": "in.(pending,PENDING_PAYMENT,PAID)",
    "processing": "in.(processing,PREPARING,READY_TO_SHIP)",
    "shipped": "in.(shipped,SHIPPED,DELIVERED)",
    "completed": "in.(completed,COMPLETED)",
    "cancelled": "in.(cancelled,CANCELLED)",
}


def _is_missing_column_error(exc: SupabaseAPIError) -> bool:
    return exc.code in {"42703", "PGRST204"}


def _is_missing_relation_error(exc: SupabaseAPIError) -> bool:
    return exc.code in {"42P01", "PGRST205"}


def _normalize_product(row: dict[str, Any]) -> dict[str, Any]:
    item = dict(row)
    if "is_active" not in item or item["is_active"] is None:
        item["is_active"] = str(item.get("status") or "ACTIVE").upper() == "ACTIVE"
    if "stock" not in item or item["stock"] is None:
        item["stock"] = 0
    return item


def _resolve_seller_business_id(current_user: User) -> str | None:
    try:
        businesses = supabase_request(
            "GET",
            "rest/v1/businesses",
            access_token=current_user.access_token,
            params={
                "select": "id",
                "owner_id": f"eq.{current_user.id}",
                "limit": "1",
            },
        )
    except SupabaseAPIError as exc:
        if _is_missing_relation_error(exc):
            return None
        raise

    if isinstance(businesses, list) and businesses:
        return str(businesses[0]["id"])

    try:
        created = supabase_request(
            "POST",
            "rest/v1/businesses",
            access_token=current_user.access_token,
            payload={
                "owner_id": str(current_user.id),
                "name": current_user.name or "Toko Penjual",
                "business_category": "UMKM",
                "address": "-",
                "description": "",
            },
            prefer="return=representation",
        )
    except SupabaseAPIError as exc:
        if _is_missing_relation_error(exc) or exc.status_code in {401, 403}:
            return None
        raise
    if isinstance(created, list) and created:
        return str(created[0]["id"])
    return None


def _product_request_with_fallback(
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
            "rest/v1/products",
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
            fallback_params["select"] = _PRODUCT_SELECT_CORE
        fallback_payload = (
            {
                key: value
                for key, value in payload.items()
                if key not in _PRODUCT_OPTIONAL_FIELDS
            }
            if payload is not None
            else None
        )
        return supabase_request(
            method,
            "rest/v1/products",
            access_token=access_token,
            params=fallback_params,
            payload=fallback_payload,
            prefer=prefer,
        )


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


def _attach_order_items(
    *,
    orders: list[dict[str, Any]],
    access_token: str,
    seller_id: str,
) -> list[dict[str, Any]]:
    if not orders:
        return []
    order_ids = [str(order["id"]) for order in orders if order.get("id") is not None]
    items_by_order: dict[str, list[dict[str, Any]]] = {}
    if order_ids:
        items = supabase_request(
            "GET",
            "rest/v1/order_items",
            access_token=access_token,
            params={
                "select": "id,order_id,product_id,product_name,unit_price,quantity,subtotal",
                "order_id": f"in.({','.join(order_ids)})",
                "seller_id": f"eq.{seller_id}",
                "order": "id.asc",
            },
        )
        if isinstance(items, list):
            for item in items:
                order_id = item.get("order_id")
                if order_id is not None:
                    items_by_order.setdefault(str(order_id), []).append(item)

    enriched: list[dict[str, Any]] = []
    for order in orders:
        order_copy = dict(order)
        order_id_str = str(order.get("id"))
        order_copy["raw_status"] = str(order_copy.get("status") or "").upper()
        order_copy["status"] = normalize_order_status(order_copy.get("status"))
        if order_copy.get("total") is None:
            order_copy["total"] = int(float(order_copy.get("total_amount") or 0))
        if order_copy.get("seller_id") is None:
            order_copy["seller_id"] = seller_id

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
        order_copy["items"] = order_items
        enriched.append(order_copy)
    return enriched


# ============================================================================
# KELOLA PRODUK
# ============================================================================
@router.get("/products", response_model=list[ProductResponse])
def list_seller_products(
    search: str | None = Query(default=None, max_length=100),
    current_user: User = Depends(require_roles(UserRole.PENJUAL)),
):
    params: dict[str, str] = {
        "select": _PRODUCT_SELECT_FULL,
        "seller_id": f"eq.{current_user.id}",
        "order": "created_at.desc",
    }
    if search and search.strip():
        cleaned = "".join(ch for ch in search.strip() if ch not in "%*(),\\")
        if cleaned:
            params["name"] = f"ilike.*{cleaned}*"

    products = _product_request_with_fallback(
        "GET",
        access_token=current_user.access_token,
        params=params,
    )
    if not isinstance(products, list):
        return []
    return [_normalize_product(row) for row in products if isinstance(row, dict)]


@router.post(
    "/products",
    response_model=ProductResponse,
    status_code=status.HTTP_201_CREATED,
)
def create_product(
    payload: ProductCreate,
    current_user: User = Depends(require_roles(UserRole.PENJUAL)),
):
    business_id = _resolve_seller_business_id(current_user)
    insert_payload: dict[str, Any] = {
        **payload.model_dump(exclude_none=True),
        "seller_id": str(current_user.id),
        "min_price": payload.min_price if payload.min_price is not None else payload.price,
        "status": "ACTIVE" if payload.is_active else "INACTIVE",
    }
    if "distribution_area" in insert_payload and isinstance(insert_payload["distribution_area"], str): insert_payload["distribution_area"] = [p.strip() for p in insert_payload["distribution_area"].split(",") if p.strip()]
    if business_id is not None:
        insert_payload["business_id"] = business_id

    products = _product_request_with_fallback(
        "POST",
        access_token=current_user.access_token,
        payload=insert_payload,
        prefer="return=representation",
    )
    if not isinstance(products, list) or not products:
        raise HTTPException(
            status_code=status.HTTP_502_BAD_GATEWAY,
            detail="Supabase tidak mengembalikan produk yang dibuat",
        )
    created = _normalize_product(products[0])
    record_seller_audit(
        access_token=current_user.access_token,
        seller_id=str(current_user.id),
        action="product_created",
        entity_type="product",
        entity_id=created["id"],
        metadata={"name": created.get("name"), "price": created.get("price")},
    )
    return created


@router.patch("/products/{product_id}", response_model=ProductResponse)
def update_product(
    product_id: str,
    payload: ProductUpdate,
    current_user: User = Depends(require_roles(UserRole.PENJUAL)),
):
    updates = payload.model_dump(exclude_unset=True)
    if "is_active" in updates:
        updates["status"] = "ACTIVE" if updates["is_active"] else "INACTIVE"
    if "price" in updates and "min_price" not in updates:
        updates["min_price"] = updates["price"]
    if "distribution_area" in updates and isinstance(updates["distribution_area"], str): updates["distribution_area"] = [p.strip() for p in updates["distribution_area"].split(",") if p.strip()]
    updates["updated_at"] = datetime.now(timezone.utc).isoformat()

    products = _product_request_with_fallback(
        "PATCH",
        access_token=current_user.access_token,
        params={
            "id": f"eq.{product_id}",
            "seller_id": f"eq.{current_user.id}",
        },
        payload=updates,
        prefer="return=representation",
    )
    if not isinstance(products, list) or not products:
        raise HTTPException(status_code=404, detail="Produk tidak ditemukan")

    updated = _normalize_product(products[0])
    record_seller_audit(
        access_token=current_user.access_token,
        seller_id=str(current_user.id),
        action="product_updated",
        entity_type="product",
        entity_id=product_id,
        metadata={"fields": sorted(payload.model_fields_set)},
    )
    return updated


@router.delete("/products/{product_id}")
def delete_product(
    product_id: str,
    current_user: User = Depends(require_roles(UserRole.PENJUAL)),
) -> dict[str, str]:
    deleted = supabase_request(
        "DELETE",
        "rest/v1/products",
        access_token=current_user.access_token,
        params={
            "id": f"eq.{product_id}",
            "seller_id": f"eq.{current_user.id}",
            "select": "id,name",
        },
        prefer="return=representation",
    )
    if not isinstance(deleted, list) or not deleted:
        raise HTTPException(status_code=404, detail="Produk tidak ditemukan")

    record_seller_audit(
        access_token=current_user.access_token,
        seller_id=str(current_user.id),
        action="product_deleted",
        entity_type="product",
        entity_id=product_id,
        metadata={"name": deleted[0].get("name")},
    )
    return {"deleted_id": str(product_id)}


# ============================================================================
# PESANAN MASUK
# ============================================================================
@router.get("/orders", response_model=list[SellerOrderResponse])
def list_seller_orders(
    status_filter: Literal[
        "all", "pending", "processing", "shipped", "completed", "cancelled"
    ] = Query(default="all", alias="status"),
    current_user: User = Depends(require_roles(UserRole.PENJUAL)),
):
    params: dict[str, str] = {
        "select": _ORDER_SELECT_FULL,
        "seller_id": f"eq.{current_user.id}",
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
    return _attach_order_items(
        orders=orders,
        access_token=current_user.access_token,
        seller_id=str(current_user.id),
    )


@router.get("/orders/{order_id}", response_model=SellerOrderResponse)
def get_seller_order(
    order_id: str,
    current_user: User = Depends(require_roles(UserRole.PENJUAL)),
):
    orders = _orders_request_with_fallback(
        "GET",
        access_token=current_user.access_token,
        params={
            "select": _ORDER_SELECT_FULL,
            "id": f"eq.{order_id}",
            "seller_id": f"eq.{current_user.id}",
            "limit": "1",
        },
    )
    if not isinstance(orders, list) or not orders:
        raise HTTPException(status_code=404, detail="Pesanan tidak ditemukan")

    return _attach_order_items(
        orders=orders,
        access_token=current_user.access_token,
        seller_id=str(current_user.id),
    )[0]


@router.patch("/orders/{order_id}/status", response_model=SellerOrderResponse)
def update_order_status(
    order_id: str,
    payload: OrderStatusUpdate,
    current_user: User = Depends(require_roles(UserRole.PENJUAL)),
):
    existing_orders = supabase_request(
        "GET",
        "rest/v1/orders",
        access_token=current_user.access_token,
        params={
            "select": "id,status,seller_id,buyer_id,product_name,notes",
            "id": f"eq.{order_id}",
            "seller_id": f"eq.{current_user.id}",
            "limit": "1",
        },
    )
    if not isinstance(existing_orders, list) or not existing_orders:
        raise HTTPException(status_code=404, detail="Pesanan tidak ditemukan")

    raw_current_status = str(existing_orders[0].get("status") or "")
    current_status = normalize_order_status(raw_current_status)
    allowed_next = _ORDER_TRANSITIONS.get(current_status, set())
    if payload.status not in allowed_next:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail=(
                f"Transisi status dari '{current_status}' ke '{payload.status}' "
                "tidak diizinkan."
            ),
        )
    if payload.status == "processing" and current_status == "pending":
        raw_upper = raw_current_status.strip().upper()
        order_notes = str(existing_orders[0].get("notes") or "")
        has_proof = "http://" in order_notes or "https://" in order_notes
        if raw_upper != "PAID" and not has_proof:
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail="Pembeli belum membayar pesanan ini. Tunggu pembayaran sebelum memproses.",
            )

    use_upper_status = raw_current_status.isupper() or raw_current_status in {
        "PENDING_PAYMENT",
        "PAID",
        "PREPARING",
        "READY_TO_SHIP",
        "SHIPPED",
        "DELIVERED",
        "COMPLETED",
        "CANCELLED",
    }
    target_db_status = (
        _STATUS_TO_DB_UPPER[payload.status] if use_upper_status else payload.status
    )

    update_payload: dict[str, Any] = {
        "status": target_db_status,
        "updated_at": datetime.now(timezone.utc).isoformat(),
    }
    if payload.courier is not None:
        update_payload["courier"] = payload.courier
    if payload.tracking_number is not None:
        update_payload["tracking_number"] = payload.tracking_number
    if payload.cancel_reason is not None:
        update_payload["cancel_reason"] = payload.cancel_reason

    try:
        updated_orders = supabase_request(
            "PATCH",
            "rest/v1/orders",
            access_token=current_user.access_token,
            params={
                "id": f"eq.{order_id}",
                "seller_id": f"eq.{current_user.id}",
            },
            payload=update_payload,
            prefer="return=representation",
        )
    except SupabaseAPIError as exc:
        if exc.code == "23514":
            fallback_status = (
                payload.status
                if use_upper_status
                else _STATUS_TO_DB_UPPER[payload.status]
            )
            update_payload["status"] = fallback_status
            updated_orders = supabase_request(
                "PATCH",
                "rest/v1/orders",
                access_token=current_user.access_token,
                params={
                    "id": f"eq.{order_id}",
                    "seller_id": f"eq.{current_user.id}",
                },
                payload=update_payload,
                prefer="return=representation",
            )
        else:
            raise

    if not isinstance(updated_orders, list) or not updated_orders:
        raise HTTPException(status_code=404, detail="Pesanan tidak ditemukan")
    if payload.status == "processing":
        add_tracking_event(
            order_id=order_id,
            status_title="Pesanan sedang dikemas penjual",
            location="Toko Penjual",
            note="Pembayaran terverifikasi. Paket sedang disiapkan dalam kondisi aman.",
            is_safe=True,
            updated_by=current_user.name or "Penjual",
        )
    elif payload.status == "shipped":
        courier_label = (payload.courier or "Kurir").strip()
        resi_label = (payload.tracking_number or "-").strip()
        add_tracking_event(
            order_id=order_id,
            status_title=f"Paket diserahkan ke kurir ({courier_label})",
            location="Titik Penjemputan Kurir",
            note=f"Resi: {resi_label}. Barang dikemas rapi dan kondisi aman.",
            is_safe=True,
            updated_by=current_user.name or "Penjual",
        )
    if False:
        raise HTTPException(status_code=404, detail="Pesanan tidak ditemukan")

    record_seller_audit(
        access_token=current_user.access_token,
        seller_id=str(current_user.id),
        action="order_status_updated",
        entity_type="order",
        entity_id=order_id,
        metadata={
            "from_status": current_status,
            "to_status": payload.status,
            "tracking_number": payload.tracking_number,
        },
    )
    buyer_id = str(existing_orders[0].get("buyer_id") or "").strip()
    prod_name = str(existing_orders[0].get("product_name") or "pesanan Anda").strip()
    if buyer_id:
        status_messages = {
            "processing": ("Pesanan Sedang Diproses", f"Penjual sedang menyiapkan {prod_name}."),
            "shipped": (
                "Pesanan Telah Dikirim",
                f"{prod_name} dikirim"
                + (f" via {payload.courier.strip()}" if payload.courier else "")
                + (f" (resi: {payload.tracking_number.strip()})" if payload.tracking_number else "")
                + ".",
            ),
            "completed": ("Pesanan Selesai", f"Pesanan {prod_name} telah diselesaikan."),
            "cancelled": (
                "Pesanan Dibatalkan Penjual",
                f"Pesanan {prod_name} dibatalkan"
                + (f": {payload.cancel_reason.strip()}" if payload.cancel_reason else "."),
            ),
        }
        msg_info = status_messages.get(payload.status)
        if msg_info:
            create_notification(
                user_id=buyer_id,
                recipient_role="buyer",
                notif_type=f"order_{payload.status}",
                title=msg_info[0],
                body=msg_info[1],
                entity_type="order",
                entity_id=order_id,
            )
    return _attach_order_items(
        orders=updated_orders,
        access_token=current_user.access_token,
        seller_id=str(current_user.id),
    )[0]


# ============================================================================
# PENAWARAN AKTIF (NEGOSIASI PERMINTAAN PEMBELI)
# ============================================================================
@router.get("/offers", response_model=SellerOffersBundleResponse)
def list_active_offers(
    status_filter: Literal[
        "all", "PENDING", "ACCEPTED", "REJECTED", "WITHDRAWN", "EXPIRED"
    ] = Query(default="all", alias="status"),
    current_user: User = Depends(require_roles(UserRole.PENJUAL)),
):
    requests = supabase_request(
        "GET",
        "rest/v1/buyer_requests",
        access_token=current_user.access_token,
        params={
            "select": (
                "id,buyer_id,buyer_name,product_name,category,quantity,"
                "location,budget,notes,status,created_at"
            ),
            "status": "in.(OPEN,MATCHED,NEGOTIATING)",
            "order": "created_at.desc",
        },
    )
    if not isinstance(requests, list):
        requests = []

    offer_params: dict[str, str] = {
        "select": (
            "id,request_id,seller_id,product_id,offered_price,offered_quantity,"
            "message,status,expires_at,created_at"
        ),
        "seller_id": f"eq.{current_user.id}",
        "order": "created_at.desc",
    }
    if status_filter != "all":
        offer_params["status"] = f"eq.{status_filter}"

    offers = supabase_request(
        "GET",
        "rest/v1/seller_offers",
        access_token=current_user.access_token,
        params=offer_params,
    )
    if not isinstance(offers, list):
        offers = []

    products = _product_request_with_fallback(
        "GET",
        access_token=current_user.access_token,
        params={
            "select": "id,name",
            "seller_id": f"eq.{current_user.id}",
        },
    )
    product_names = (
        {str(p["id"]): p["name"] for p in products if isinstance(p, dict)}
        if isinstance(products, list)
        else {}
    )
    requests_by_id = {
        str(req["id"]): req
        for req in requests
        if isinstance(req, dict) and "id" in req
    }

    enriched_offers: list[dict[str, Any]] = []
    for offer in offers:
        copy = dict(offer)
        req = requests_by_id.get(str(offer.get("request_id")))
        if req:
            copy["request_product_name"] = req.get("product_name")
            copy["request_budget"] = req.get("budget")
            copy["request_location"] = req.get("location")
        prod_id = offer.get("product_id")
        if prod_id is not None and str(prod_id) in product_names:
            copy["product_name"] = product_names[str(prod_id)]
        enriched_offers.append(copy)

    return {"requests": requests, "offers": enriched_offers}


@router.post(
    "/offers",
    response_model=SellerOfferResponse,
    status_code=status.HTTP_201_CREATED,
)
def create_seller_offer(
    payload: SellerOfferCreate,
    current_user: User = Depends(require_roles(UserRole.PENJUAL)),
):
    matching_requests = supabase_request(
        "GET",
        "rest/v1/buyer_requests",
        access_token=current_user.access_token,
        params={
            "select": "id,buyer_id,product_name,budget,location,status",
            "id": f"eq.{payload.request_id}",
            "limit": "1",
        },
    )
    if not isinstance(matching_requests, list) or not matching_requests:
        raise HTTPException(
            status_code=404,
            detail="Permintaan pembeli tidak ditemukan.",
        )
    buyer_request = matching_requests[0]
    if str(buyer_request.get("status") or "").upper() not in {
        "OPEN",
        "MATCHED",
        "NEGOTIATING",
    }:
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail="Permintaan pembeli sudah ditutup dan tidak menerima penawaran.",
        )

    product_name: str | None = None
    if payload.product_id is not None:
        owned_products = supabase_request(
            "GET",
            "rest/v1/products",
            access_token=current_user.access_token,
            params={
                "select": "id,name,seller_id",
                "id": f"eq.{payload.product_id}",
                "seller_id": f"eq.{current_user.id}",
                "limit": "1",
            },
        )
        if not isinstance(owned_products, list) or not owned_products:
            raise HTTPException(
                status_code=status.HTTP_404_NOT_FOUND,
                detail="Produk toko tidak ditemukan atau bukan milik toko Anda.",
            )
        product_name = owned_products[0].get("name")

    expires_at = (
        datetime.now(timezone.utc) + timedelta(minutes=payload.valid_minutes)
    ).isoformat()

    created_offers = supabase_request(
        "POST",
        "rest/v1/seller_offers",
        access_token=current_user.access_token,
        payload={
            "request_id": payload.request_id,
            "seller_id": str(current_user.id),
            "product_id": payload.product_id,
            "offered_price": payload.offered_price,
            "offered_quantity": payload.offered_quantity,
            "message": payload.message.strip(),
            "status": "PENDING",
            "expires_at": expires_at,
        },
        prefer="return=representation",
    )
    if not isinstance(created_offers, list) or not created_offers:
        raise HTTPException(
            status_code=status.HTTP_502_BAD_GATEWAY,
            detail="Supabase tidak mengembalikan penawaran yang dibuat.",
        )

    created = dict(created_offers[0])
    created["product_name"] = product_name
    created["request_product_name"] = buyer_request.get("product_name")
    created["request_budget"] = buyer_request.get("budget")
    created["request_location"] = buyer_request.get("location")

    record_seller_audit(
        access_token=current_user.access_token,
        seller_id=str(current_user.id),
        action="offer_created",
        entity_type="offer",
        entity_id=created["id"],
        metadata={
            "request_id": payload.request_id,
            "offered_price": payload.offered_price,
        },
    )
    buyer_id = str(buyer_request.get("buyer_id") or "").strip()
    if buyer_id:
        offer_prod = str(product_name or buyer_request.get("product_name") or "produk").strip()
        seller_label = current_user.name or "Penjual"
        create_notification(
            user_id=buyer_id,
            recipient_role="buyer",
            notif_type="offer_received",
            title=f"Penawaran Masuk: {offer_prod}",
            body=(
                f"{seller_label} menawarkan Rp{payload.offered_price:,} x "
                f"{payload.offered_quantity} (berlaku {payload.valid_minutes} menit)."
            ).replace(",", "."),
            entity_type="offer",
            entity_id=str(created["id"]),
        )
    return created


@router.patch("/offers/{offer_id}", response_model=SellerOfferResponse)
def update_seller_offer(
    offer_id: str,
    payload: SellerOfferUpdate,
    current_user: User = Depends(require_roles(UserRole.PENJUAL)),
):
    existing = supabase_request(
        "GET",
        "rest/v1/seller_offers",
        access_token=current_user.access_token,
        params={
            "select": "id,status,seller_id",
            "id": f"eq.{offer_id}",
            "seller_id": f"eq.{current_user.id}",
            "limit": "1",
        },
    )
    if not isinstance(existing, list) or not existing:
        raise HTTPException(status_code=404, detail="Penawaran tidak ditemukan")

    if str(existing[0].get("status") or "").upper() != "PENDING":
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail="Hanya penawaran berstatus PENDING yang dapat diubah.",
        )

    updates = payload.model_dump(exclude_unset=True)
    if "message" in updates and isinstance(updates["message"], str):
        updates["message"] = updates["message"].strip()
    if "distribution_area" in updates and isinstance(updates["distribution_area"], str): updates["distribution_area"] = [p.strip() for p in updates["distribution_area"].split(",") if p.strip()]
    updates["updated_at"] = datetime.now(timezone.utc).isoformat()

    updated = supabase_request(
        "PATCH",
        "rest/v1/seller_offers",
        access_token=current_user.access_token,
        params={
            "id": f"eq.{offer_id}",
            "seller_id": f"eq.{current_user.id}",
        },
        payload=updates,
        prefer="return=representation",
    )
    if not isinstance(updated, list) or not updated:
        raise HTTPException(status_code=404, detail="Penawaran tidak ditemukan")

    action = (
        "offer_withdrawn"
        if payload.status == "WITHDRAWN"
        else "offer_updated"
    )
    record_seller_audit(
        access_token=current_user.access_token,
        seller_id=str(current_user.id),
        action=action,
        entity_type="offer",
        entity_id=offer_id,
        metadata={"fields": sorted(payload.model_fields_set)},
    )
    return updated[0]


# ============================================================================
# STATISTIK TOKO
# ============================================================================
@router.get("/statistics", response_model=SellerStatisticsResponse)
def get_store_statistics(
    days: int = Query(default=30, ge=1, le=365),
    current_user: User = Depends(require_roles(UserRole.PENJUAL)),
):
    seller_id = str(current_user.id)
    products = _product_request_with_fallback(
        "GET",
        access_token=current_user.access_token,
        params={
            "select": "id,stock,is_active,status",
            "seller_id": f"eq.{seller_id}",
        },
    )
    orders = _orders_request_with_fallback(
        "GET",
        access_token=current_user.access_token,
        params={
            "select": (
                "id,status,total,total_amount,product_id,product_name,"
                "quantity,created_at"
            ),
            "seller_id": f"eq.{seller_id}",
        },
    )
    order_items = supabase_request(
        "GET",
        "rest/v1/order_items",
        access_token=current_user.access_token,
        params={
            "select": "order_id,product_id,product_name,quantity,subtotal",
            "seller_id": f"eq.{seller_id}",
        },
    )

    try:
        pending_offers = supabase_request(
            "GET",
            "rest/v1/seller_offers",
            access_token=current_user.access_token,
            params={
                "select": "id",
                "seller_id": f"eq.{seller_id}",
                "status": "eq.PENDING",
            },
        )
    except SupabaseAPIError as exc:
        if not _is_missing_relation_error(exc):
            raise
        pending_offers = []

    return aggregate_store_statistics(
        products=products if isinstance(products, list) else [],
        orders=orders if isinstance(orders, list) else [],
        order_items=order_items if isinstance(order_items, list) else [],
        active_offers_count=(
            len(pending_offers) if isinstance(pending_offers, list) else 0
        ),
        period_days=days,
    )


# ============================================================================
# AUDIT LOG TOKO
# ============================================================================
@router.get("/audit-logs", response_model=list[SellerAuditLogResponse])
def list_seller_audit_logs(
    limit: int = Query(default=20, ge=1, le=100),
    current_user: User = Depends(require_roles(UserRole.PENJUAL)),
):
    logs = supabase_request(
        "GET",
        "rest/v1/seller_audit_logs",
        access_token=current_user.access_token,
        params={
            "select": (
                "id,seller_id,actor_id,action,entity_type,entity_id,"
                "metadata,created_at"
            ),
            "seller_id": f"eq.{current_user.id}",
            "order": "created_at.desc",
            "limit": str(limit),
        },
    )
    return logs if isinstance(logs, list) else []


class SellerBankAccountPayload(BaseModel):
    bank_name: str = Field(min_length=2, max_length=60)
    account_number: str = Field(min_length=4, max_length=40)
    account_holder: str = Field(min_length=2, max_length=100)


@router.get("/bank-account")
def get_my_bank_account(
    current_user: User = Depends(require_roles(UserRole.PENJUAL)),
):
    return get_seller_bank_account(str(current_user.id))


@router.put("/bank-account")
def update_my_bank_account(
    payload: SellerBankAccountPayload,
    current_user: User = Depends(require_roles(UserRole.PENJUAL)),
):
    return save_seller_bank_account(
        str(current_user.id),
        bank_name=payload.bank_name,
        account_number=payload.account_number,
        account_holder=payload.account_holder,
    )


class TrackingUpdatePayload(BaseModel):
    status_title: str = Field(min_length=2, max_length=120)
    location: str = Field(min_length=2, max_length=120)
    note: str = Field(default="", max_length=300)
    is_safe: bool = True


@router.get("/orders/{order_id}/tracking")
def get_seller_order_tracking(
    order_id: str,
    current_user: User = Depends(require_roles(UserRole.PENJUAL)),
):
    try:
        rows = supabase_request(
            "GET",
            "rest/v1/orders",
            access_token=current_user.access_token,
            params={
                "select": (
                    "id,status,courier,tracking_number,shipping_address,"
                    "shipping_latitude,shipping_longitude"
                ),
                "id": f"eq.{order_id}",
                "seller_id": f"eq.{current_user.id}",
                "limit": "1",
            },
        )
    except SupabaseAPIError as exc:
        if not _is_missing_column_error(exc):
            raise
        rows = supabase_request(
            "GET",
            "rest/v1/orders",
            access_token=current_user.access_token,
            params={
                "select": "id,status,courier,tracking_number,shipping_address",
                "id": f"eq.{order_id}",
                "seller_id": f"eq.{current_user.id}",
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


@router.post("/orders/{order_id}/tracking", status_code=status.HTTP_201_CREATED)
def add_seller_order_tracking(
    order_id: str,
    payload: TrackingUpdatePayload,
    current_user: User = Depends(require_roles(UserRole.PENJUAL)),
):
    rows = supabase_request(
        "GET",
        "rest/v1/orders",
        access_token=current_user.access_token,
        params={
            "select": "id,status,buyer_id,product_name",
            "id": f"eq.{order_id}",
            "seller_id": f"eq.{current_user.id}",
            "limit": "1",
        },
    )
    if not isinstance(rows, list) or not rows:
        raise HTTPException(status_code=404, detail="Pesanan tidak ditemukan.")

    event = add_tracking_event(
        order_id=order_id,
        status_title=payload.status_title,
        location=payload.location,
        note=payload.note,
        is_safe=payload.is_safe,
        updated_by=current_user.name or "Penjual",
    )
    buyer_id = str(rows[0].get("buyer_id") or "").strip()
    if buyer_id:
        create_notification(
            user_id=buyer_id,
            recipient_role="buyer",
            notif_type="order_tracking",
            title=f"Update Pengiriman: {payload.status_title}",
            body=(payload.note or f"Lokasi: {payload.location}").strip(),
            entity_type="order",
            entity_id=order_id,
        )
    return {"ok": True, "event": event, "events": get_order_tracking(order_id)}
