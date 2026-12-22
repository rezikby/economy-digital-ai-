from datetime import datetime
from typing import Any
from uuid import UUID

from pydantic import BaseModel, ConfigDict, Field, field_validator, model_validator


def _validate_image_url(value: str | None) -> str | None:
    if value is None:
        return None
    cleaned = value.strip()
    if not cleaned:
        return None
    if not cleaned.startswith(("https://", "http://")):
        raise ValueError("URL gambar harus diawali http:// atau https://")
    return cleaned


class ProductCreate(BaseModel):
    model_config = ConfigDict(extra="forbid")

    name: str = Field(min_length=2, max_length=150)
    description: str | None = Field(default=None, max_length=1000)
    price: int = Field(gt=0)
    min_price: int | None = Field(default=None, gt=0)
    stock: int = Field(ge=0)
    category: str | None = Field(default=None, max_length=80)
    location: str | None = Field(default=None, max_length=120)
    unit: str = Field(default="kg", min_length=1, max_length=30)
    quality: str | None = Field(default=None, max_length=80)
    distribution_area: str | None = Field(default=None, max_length=150)
    image_url: str | None = Field(default=None, max_length=500)
    is_active: bool = True

    @field_validator("name")
    @classmethod
    def normalize_name(cls, value: str) -> str:
        cleaned = value.strip()
        if len(cleaned) < 2:
            raise ValueError("Nama produk minimal 2 karakter.")
        return cleaned

    @field_validator("image_url")
    @classmethod
    def normalize_image_url(cls, value: str | None) -> str | None:
        return _validate_image_url(value)


class ProductUpdate(BaseModel):
    model_config = ConfigDict(extra="forbid")

    name: str | None = Field(default=None, min_length=2, max_length=150)
    description: str | None = Field(default=None, max_length=1000)
    price: int | None = Field(default=None, gt=0)
    min_price: int | None = Field(default=None, gt=0)
    stock: int | None = Field(default=None, ge=0)
    category: str | None = Field(default=None, max_length=80)
    location: str | None = Field(default=None, max_length=120)
    unit: str | None = Field(default=None, min_length=1, max_length=30)
    quality: str | None = Field(default=None, max_length=80)
    distribution_area: str | None = Field(default=None, max_length=150)
    image_url: str | None = Field(default=None, max_length=500)
    is_active: bool | None = None

    @field_validator("name")
    @classmethod
    def normalize_name(cls, value: str | None) -> str | None:
        if value is None:
            return None
        cleaned = value.strip()
        if len(cleaned) < 2:
            raise ValueError("Nama produk minimal 2 karakter.")
        return cleaned

    @field_validator("image_url")
    @classmethod
    def normalize_image_url(cls, value: str | None) -> str | None:
        return _validate_image_url(value)

    @model_validator(mode="after")
    def validate_any_field(self) -> "ProductUpdate":
        if not self.model_fields_set:
            raise ValueError("Setidaknya satu field produk harus diubah.")
        return self


class ProductResponse(BaseModel):
    id: str
    seller_id: UUID
    business_id: UUID | None = None
    name: str
    description: str | None = None
    price: int
    min_price: int | None = None
    stock: int = 0
    category: str | None = None
    location: str | None = None
    unit: str | None = None
    quality: str | None = None
    distribution_area: str | None = None
    image_url: str | None = None
    is_active: bool = True
    created_at: datetime | None = None
    updated_at: datetime | None = None

    @field_validator("id", mode="before")
    @classmethod
    def coerce_id_to_str(cls, value: Any) -> str:
        return str(value)

    @field_validator("price", "stock", mode="before")
    @classmethod
    def coerce_int(cls, value: Any) -> int:
        if value is None:
            return 0
        return int(float(value))

    @field_validator("min_price", mode="before")
    @classmethod
    def coerce_optional_int(cls, value: Any) -> int | None:
        if value is None or value == "":
            return None
        return int(float(value))

    @field_validator("distribution_area", mode="before")
    @classmethod
    def coerce_distribution_area(cls, value: Any) -> str | None:
        if value is None:
            return None
        if isinstance(value, list):
            parts = [str(item).strip() for item in value if str(item).strip()]
            return ", ".join(parts) if parts else None
        cleaned = str(value).strip()
        return cleaned or None