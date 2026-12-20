from typing import Literal
from uuid import UUID

from pydantic import BaseModel, ConfigDict, Field, field_validator, model_validator


class AdminUserUpdate(BaseModel):
    model_config = ConfigDict(extra="forbid")

    full_name: str | None = Field(default=None, max_length=120)
    phone: str | None = Field(default=None, max_length=40)
    role: Literal["buyer", "seller"] | None = None

    @field_validator("full_name")
    @classmethod
    def validate_full_name(cls, value: str | None) -> str | None:
        if value is None:
            raise ValueError("Nama pengguna tidak boleh kosong.")
        name = value.strip()
        if not name:
            raise ValueError("Nama pengguna tidak boleh kosong.")
        return name

    @field_validator("phone")
    @classmethod
    def normalize_phone(cls, value: str | None) -> str | None:
        if value is None:
            return None
        phone = value.strip()
        return phone or None

    @field_validator("role")
    @classmethod
    def validate_role(
        cls,
        value: Literal["buyer", "seller"] | None,
    ) -> Literal["buyer", "seller"]:
        if value is None:
            raise ValueError("Role pengguna harus buyer atau seller.")
        return value

    @model_validator(mode="after")
    def validate_update_fields(self) -> "AdminUserUpdate":
        if not self.model_fields_set:
            raise ValueError("Setidaknya satu field harus diubah.")
        return self


class AdminUsersBulkDelete(BaseModel):
    user_ids: list[UUID] = Field(min_length=1, max_length=100)

    @field_validator("user_ids")
    @classmethod
    def validate_unique_user_ids(cls, values: list[UUID]) -> list[UUID]:
        if len(values) != len(set(values)):
            raise ValueError("Daftar akun tidak boleh berisi ID duplikat.")
        return values


class AdminSellerApplicationReview(BaseModel):
    model_config = ConfigDict(extra="forbid")

    decision: Literal["approve", "reject"]


class AdminSellerApplicationsBulkDelete(BaseModel):
    model_config = ConfigDict(extra="forbid")

    application_ids: list[UUID] = Field(min_length=1, max_length=100)

    @field_validator("application_ids")
    @classmethod
    def validate_unique_application_ids(
        cls,
        values: list[UUID],
    ) -> list[UUID]:
        if len(values) != len(set(values)):
            raise ValueError("Daftar pengajuan tidak boleh berisi ID duplikat.")
        return values
