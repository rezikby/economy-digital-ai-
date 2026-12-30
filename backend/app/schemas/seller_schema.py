from datetime import datetime
from typing import Any, Literal
from uuid import UUID

from pydantic import BaseModel, ConfigDict, Field, field_validator, model_validator


class SellerOrderItemResponse(BaseModel):
    id: str
    order_id: str
    product_id: str | None = None
    product_name: str
    unit_price: int
    quantity: int
    subtotal: int

    @field_validator("id", "order_id", mode="before")
    @classmethod
    def coerce_required_id(cls, value: Any) -> str:
        return str(value)

    @field_validator("product_id", mode="before")
    @classmethod
    def coerce_optional_id(cls, value: Any) -> str | None:
        return None if value is None else str(value)

    @field_validator("unit_price", "quantity", "subtotal", mode="before")
    @classmethod
    def coerce_numeric_int(cls, value: Any) -> int:
        return int(float(value or 0))


class SellerOrderResponse(BaseModel):
    id: str
    buyer_id: UUID
    seller_id: UUID
    buyer_name: str | None = None
    status: str
    raw_status: str | None = None
    total: int
    shipping_address: str | None = None
    shipping_latitude: float | None = None
    shipping_longitude: float | None = None
    shipping_location_updated_at: datetime | None = None
    notes: str | None = None
    courier: str | None = None
    tracking_number: str | None = None
    cancel_reason: str | None = None
    created_at: datetime | None = None
    updated_at: datetime | None = None
    items: list[SellerOrderItemResponse] = Field(default_factory=list)

    @field_validator("id", mode="before")
    @classmethod
    def coerce_id_to_str(cls, value: Any) -> str:
        return str(value)

    @field_validator("total", mode="before")
    @classmethod
    def coerce_total(cls, value: Any) -> int:
        return int(float(value or 0))


class OrderStatusUpdate(BaseModel):
    model_config = ConfigDict(extra="forbid")

    status: Literal["processing", "shipped", "completed", "cancelled"]
    courier: str | None = Field(default=None, max_length=60)
    tracking_number: str | None = Field(default=None, max_length=100)
    cancel_reason: str | None = Field(default=None, max_length=500)

    @model_validator(mode="after")
    def validate_shipment_tracking(self) -> "OrderStatusUpdate":
        if self.status == "shipped":
            tracking = (self.tracking_number or "").strip()
            if len(tracking) < 4:
                raise ValueError(
                    "Nomor resi minimal 4 karakter wajib diisi saat mengirim pesanan."
                )
            self.tracking_number = tracking
            if self.courier is not None:
                self.courier = self.courier.strip() or None
        return self


class BuyerRequestResponse(BaseModel):
    id: str
    buyer_id: UUID
    buyer_name: str | None = None
    product_name: str
    category: str = "UMKM"
    quantity: int
    location: str = ""
    budget: int = 0
    notes: str | None = None
    status: str
    created_at: datetime | None = None

    @field_validator("id", mode="before")
    @classmethod
    def coerce_id_to_str(cls, value: Any) -> str:
        return str(value)

    @field_validator("quantity", "budget", mode="before")
    @classmethod
    def coerce_numeric_int(cls, value: Any) -> int:
        return int(float(value or 0))


class SellerOfferCreate(BaseModel):
    model_config = ConfigDict(extra="forbid")

    request_id: str = Field(min_length=1, max_length=100)
    product_id: str | None = Field(default=None, max_length=100)
    offered_price: int = Field(gt=0)
    offered_quantity: int = Field(gt=0)
    message: str = Field(default="", max_length=500)
    valid_minutes: int = Field(default=5, ge=1, le=10080)


class SellerOfferUpdate(BaseModel):
    model_config = ConfigDict(extra="forbid")

    offered_price: int | None = Field(default=None, gt=0)
    offered_quantity: int | None = Field(default=None, gt=0)
    message: str | None = Field(default=None, max_length=500)
    status: Literal["WITHDRAWN"] | None = None

    @model_validator(mode="after")
    def validate_any_field(self) -> "SellerOfferUpdate":
        if not self.model_fields_set:
            raise ValueError("Setidaknya satu field penawaran harus diubah.")
        return self


class SellerOfferResponse(BaseModel):
    id: str
    request_id: str
    seller_id: UUID
    product_id: str | None = None
    offered_price: int
    offered_quantity: int
    message: str = ""
    status: str
    product_name: str | None = None
    request_product_name: str | None = None
    request_budget: int | None = None
    request_location: str | None = None
    expires_at: datetime | None = None
    created_at: datetime | None = None

    @field_validator("id", "request_id", mode="before")
    @classmethod
    def coerce_ids_to_str(cls, value: Any) -> str:
        return str(value)

    @field_validator("product_id", mode="before")
    @classmethod
    def coerce_optional_product_id(cls, value: Any) -> str | None:
        return None if value is None else str(value)

    @field_validator("offered_price", "offered_quantity", mode="before")
    @classmethod
    def coerce_offer_ints(cls, value: Any) -> int:
        return int(float(value or 0))

    @field_validator("request_budget", mode="before")
    @classmethod
    def coerce_budget(cls, value: Any) -> int | None:
        return None if value is None else int(float(value))


class SellerOffersBundleResponse(BaseModel):
    requests: list[BuyerRequestResponse]
    offers: list[SellerOfferResponse]


class TopProductStatResponse(BaseModel):
    product_id: str | None = None
    product_name: str
    units_sold: int
    revenue: int

    @field_validator("product_id", mode="before")
    @classmethod
    def coerce_optional_product_id(cls, value: Any) -> str | None:
        return None if value is None else str(value)


class DailySalesPointResponse(BaseModel):
    date: str
    orders_count: int
    revenue: int


class SellerStatisticsResponse(BaseModel):
    period_days: int
    total_products: int
    active_products: int
    out_of_stock_products: int
    low_stock_products: int
    total_orders: int
    orders_pending: int
    orders_processing: int
    orders_shipped: int
    orders_completed: int
    orders_cancelled: int
    total_revenue: int
    pending_revenue: int
    period_revenue: int
    completion_rate: float
    active_offers_count: int
    top_products: list[TopProductStatResponse]
    daily_sales: list[DailySalesPointResponse]


class SellerAuditLogResponse(BaseModel):
    id: str
    seller_id: UUID
    actor_id: UUID
    action: str
    entity_type: str
    entity_id: str
    metadata: dict[str, Any] = Field(default_factory=dict)
    created_at: datetime | None = None

    @field_validator("id", "entity_id", mode="before")
    @classmethod
    def coerce_id_to_str(cls, value: Any) -> str:
        return str(value)
