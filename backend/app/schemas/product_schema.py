from datetime import datetime
from typing import Any
from uuid import UUID

from pydantic import BaseModel, ConfigDict, Field, field_validator, model_validator


class ProductCreate(BaseModel):
    model_config = ConfigDict(extra="forbid")

    name: str = Field(min_length=2, max_length=150)
    description: str | None = Field(default=None, max_length=1000)
    price: int = Field(gt=0)
    stock: int = Field(ge=0)
    category: str | None = Field(default=None, max_length=80)
    location: str | None = Field(default=None, max_length=120)
    unit: str = Field(default="pcs", min_length=1, max_length=30)
    is_active: bool = True

    @field_validator("name")
    @classmethod
    def normalize_name(cls, value: str) -> str:
        cleaned = value.strip()
        if len(cleaned) < 2:
            raise ValueError("Nama produk minimal 2 karakter.")
        return cleaned


class ProductUpdate(BaseModel):
    model_config = ConfigDict(extra="forbid")

    name: str | None = Field(default=None, min_length=2, max_length=150)
    description: str | None = Field(default=None, max_length=1000)
    price: int | None = Field(default=None, gt=0)
    stock: int | None = Field(default=None, ge=0)
    category: str | None = Field(default=None, max_length=80)
    location: str | None = Field(default=None, max_length=120)
    unit: str | None = Field(default=None, min_length=1, max_length=30)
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
    stock: int = 0
    category: str | None = None
    location: str | None = None
    unit: str | None = None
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
