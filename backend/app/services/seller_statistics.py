from collections import defaultdict
from datetime import datetime, timedelta, timezone
from typing import Any


def normalize_order_status(raw_status: Any) -> str:
    value = str(raw_status or "").strip().lower()
    if value in {"pending", "pending_payment", "paid"}:
        return "pending"
    if value in {"processing", "preparing", "ready_to_ship"}:
        return "processing"
    if value in {"shipped", "delivered"}:
        return "shipped"
    if value == "completed":
        return "completed"
    if value == "cancelled":
        return "cancelled"
    return value or "pending"


def _parse_iso_datetime(value: Any) -> datetime | None:
    if not isinstance(value, str) or not value:
        return None
    normalized = value.replace("Z", "+00:00")
    try:
        parsed = datetime.fromisoformat(normalized)
    except ValueError:
        return None
    if parsed.tzinfo is None:
        return parsed.replace(tzinfo=timezone.utc)
    return parsed.astimezone(timezone.utc)


def aggregate_store_statistics(
    *,
    products: list[dict[str, Any]],
    orders: list[dict[str, Any]],
    order_items: list[dict[str, Any]],
    active_offers_count: int,
    period_days: int = 30,
    now: datetime | None = None,
) -> dict[str, Any]:
    """Compute seller store metrics from products, orders, order_items, and offers."""
    reference_now = now or datetime.now(timezone.utc)
    cutoff = reference_now - timedelta(days=period_days)

    total_products = len(products)
    active_products = sum(
        1
        for item in products
        if item.get("is_active", str(item.get("status") or "ACTIVE").upper() == "ACTIVE")
    )
    out_of_stock_products = sum(
        1 for item in products if int(item.get("stock") or 0) == 0
    )
    low_stock_products = sum(
        1 for item in products if int(item.get("stock") or 0) <= 5
    )

    status_counts = {
        "pending": 0,
        "processing": 0,
        "shipped": 0,
        "completed": 0,
        "cancelled": 0,
    }
    total_revenue = 0
    pending_revenue = 0
    period_revenue = 0
    cancelled_order_ids: set[str] = set()
    orders_with_items: set[str] = set()
    daily_buckets: dict[str, dict[str, int]] = defaultdict(
        lambda: {"orders_count": 0, "revenue": 0}
    )

    for order in orders:
        status_value = normalize_order_status(order.get("status"))
        if status_value in status_counts:
            status_counts[status_value] += 1

        raw_total = order.get("total")
        if raw_total is None:
            raw_total = order.get("total_amount")
        order_total = int(float(raw_total or 0))
        order_id = order.get("id")
        order_id_str = str(order_id) if order_id is not None else None
        if status_value == "cancelled" and order_id_str is not None:
            cancelled_order_ids.add(order_id_str)

        if status_value == "completed":
            total_revenue += order_total
            created_at = _parse_iso_datetime(order.get("created_at"))
            if created_at is not None and created_at >= cutoff:
                period_revenue += order_total
                date_key = created_at.date().isoformat()
                daily_buckets[date_key]["orders_count"] += 1
                daily_buckets[date_key]["revenue"] += order_total
        elif status_value in {"pending", "processing", "shipped"}:
            pending_revenue += order_total

    total_orders = len(orders)
    completion_rate = (
        round((status_counts["completed"] / total_orders) * 100, 1)
        if total_orders > 0
        else 0.0
    )

    product_totals: dict[tuple[str | None, str], dict[str, Any]] = {}
    for item in order_items:
        order_id = item.get("order_id")
        order_id_str = str(order_id) if order_id is not None else None
        if order_id_str is not None:
            orders_with_items.add(order_id_str)
        if order_id_str is not None and order_id_str in cancelled_order_ids:
            continue
        raw_product_id = item.get("product_id")
        product_id = str(raw_product_id) if raw_product_id is not None else None
        product_name = str(item.get("product_name") or "Produk")
        key = (product_id, product_name)
        entry = product_totals.setdefault(
            key,
            {
                "product_id": product_id,
                "product_name": product_name,
                "units_sold": 0,
                "revenue": 0,
            },
        )
        entry["units_sold"] += int(float(item.get("quantity") or 0))
        entry["revenue"] += int(float(item.get("subtotal") or 0))

    # Fallback for single-item orders stored directly on orders without order_items rows
    for order in orders:
        order_id = order.get("id")
        order_id_str = str(order_id) if order_id is not None else None
        if (
            order_id_str in orders_with_items
            or order_id_str in cancelled_order_ids
            or not order.get("product_name")
        ):
            continue
        raw_product_id = order.get("product_id")
        product_id = str(raw_product_id) if raw_product_id is not None else None
        product_name = str(order.get("product_name") or "Produk")
        key = (product_id, product_name)
        entry = product_totals.setdefault(
            key,
            {
                "product_id": product_id,
                "product_name": product_name,
                "units_sold": 0,
                "revenue": 0,
            },
        )
        entry["units_sold"] += int(float(order.get("quantity") or 1))
        raw_total = order.get("total")
        if raw_total is None:
            raw_total = order.get("total_amount")
        entry["revenue"] += int(float(raw_total or 0))

    top_products = sorted(
        product_totals.values(),
        key=lambda row: (row["units_sold"], row["revenue"]),
        reverse=True,
    )[:5]

    daily_sales = [
        {"date": day, **values}
        for day, values in sorted(daily_buckets.items())
    ]

    return {
        "period_days": period_days,
        "total_products": total_products,
        "active_products": active_products,
        "out_of_stock_products": out_of_stock_products,
        "low_stock_products": low_stock_products,
        "total_orders": total_orders,
        "orders_pending": status_counts["pending"],
        "orders_processing": status_counts["processing"],
        "orders_shipped": status_counts["shipped"],
        "orders_completed": status_counts["completed"],
        "orders_cancelled": status_counts["cancelled"],
        "total_revenue": total_revenue,
        "pending_revenue": pending_revenue,
        "period_revenue": period_revenue,
        "completion_rate": completion_rate,
        "active_offers_count": active_offers_count,
        "top_products": top_products,
        "daily_sales": daily_sales,
    }
