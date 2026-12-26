from typing import Literal

from pydantic import BaseModel, Field, field_validator


ComplaintCategory = Literal[
    "DAMAGED",
    "NOT_AS_DESCRIBED",
    "MISSING_ITEM",
    "WRONG_ITEM",
    "LATE_DELIVERY",
    "OTHER",
]

ComplaintStatus = Literal[
    "OPEN",
    "WAITING_SELLER",
    "WAITING_BUYER",
    "UNDER_REVIEW",
    "RESOLVED",
    "REJECTED",
    "CLOSED",
]

ResolutionType = Literal[
    "REFUND",
    "RESHIP",
    "VOUCHER",
    "CANCEL",
    "REJECT",
]

AttachmentModerationStatus = Literal[
    "PENDING",
    "APPROVED",
    "FLAGGED",
    "REMOVED",
]


def _clean_text(value: str) -> str:
    return value.strip()


class CreateComplaintRequest(BaseModel):
    order_id: str = Field(min_length=1, max_length=120)
    category: ComplaintCategory
    title: str = Field(min_length=3, max_length=180)
    description: str = Field(min_length=10, max_length=3000)

    @field_validator("order_id", "title", "description")
    @classmethod
    def strip_required(cls, value: str) -> str:
        cleaned = _clean_text(value)
        if not cleaned:
            raise ValueError("Kolom ini wajib diisi.")
        return cleaned


class ComplaintMessageCreate(BaseModel):
    body: str = Field(min_length=1, max_length=2500)
    is_internal: bool = False

    @field_validator("body")
    @classmethod
    def strip_body(cls, value: str) -> str:
        cleaned = _clean_text(value)
        if not cleaned:
            raise ValueError("Isi pesan tidak boleh kosong.")
        return cleaned


class SellerProposalCreate(BaseModel):
    resolution_type: ResolutionType
    note: str = Field(min_length=5, max_length=2000)

    @field_validator("note")
    @classmethod
    def strip_note(cls, value: str) -> str:
        cleaned = _clean_text(value)
        if len(cleaned) < 5:
            raise ValueError("Catatan penyelesaian minimal 5 karakter.")
        return cleaned


class BuyerProposalResponse(BaseModel):
    action: Literal["accept", "reject"]
    note: str = Field(default="", max_length=1500)
    escalate_to_admin: bool = False


class BuyerEscalateRequest(BaseModel):
    reason: str = Field(min_length=5, max_length=1500)

    @field_validator("reason")
    @classmethod
    def strip_reason(cls, value: str) -> str:
        cleaned = _clean_text(value)
        if len(cleaned) < 5:
            raise ValueError("Alasan eskalasi minimal 5 karakter.")
        return cleaned


class AdminComplaintStatusUpdate(BaseModel):
    status: ComplaintStatus
    note: str = Field(default="", max_length=1500)


class AdminComplaintDecisionRequest(BaseModel):
    decision_status: Literal["RESOLVED", "REJECTED", "CLOSED"]
    resolution_type: ResolutionType
    decision_note: str = Field(min_length=5, max_length=2500)
    close_immediately: bool = False

    @field_validator("decision_note")
    @classmethod
    def strip_decision_note(cls, value: str) -> str:
        cleaned = _clean_text(value)
        if len(cleaned) < 5:
            raise ValueError("Alasan keputusan minimal 5 karakter.")
        return cleaned


class AdminComplaintCloseRequest(BaseModel):
    note: str = Field(default="", max_length=1500)


class AdminComplaintReopenRequest(BaseModel):
    note: str = Field(min_length=5, max_length=1500)

    @field_validator("note")
    @classmethod
    def strip_reopen_note(cls, value: str) -> str:
        cleaned = _clean_text(value)
        if len(cleaned) < 5:
            raise ValueError("Alasan pembukaan kembali minimal 5 karakter.")
        return cleaned


class AdminAttachmentModerateRequest(BaseModel):
    moderation_status: AttachmentModerationStatus
    note: str = Field(default="", max_length=500)
