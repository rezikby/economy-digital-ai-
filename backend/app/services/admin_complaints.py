from typing import Any, Literal
from urllib.parse import quote
from uuid import UUID

from app.core.config import settings
from app.db.supabase import supabase_service_page, supabase_service_request

ComplaintStatus = Literal[
    "ALL",
    "OPEN",
    "WAITING_SELLER",
    "WAITING_BUYER",
    "UNDER_REVIEW",
    "RESOLVED",
    "REJECTED",
    "CLOSED",
]

_COMPLAINT_FIELDS = (
    "id,ticket_number,order_id,buyer_id,seller_id,category,title,description,"
    "status,estimated_response_at,sla_due_at,proposed_resolution_type,"
    "proposed_resolution_note,proposed_by,proposed_at,proposal_status,"
    "decision_resolution_type,decision_note,decided_by,decided_at,closed_by,"
    "closed_at,reopened_count,created_at,updated_at"
)


def _validated_rows(resource: str, response: Any) -> list[dict[str, Any]]:
    if not isinstance(response, list) or not all(
        isinstance(row, dict) for row in response
    ):
        raise RuntimeError(f"Data {resource} dari Supabase tidak valid.")
    return response


def _fetch_rows(resource: str, *, params: dict[str, str]) -> list[dict[str, Any]]:
    response = supabase_service_request(
        "GET",
        f"rest/v1/{resource}",
        params=params,
    )
    return _validated_rows(resource, response)


def _fetch_all_rows(
    resource: str,
    *,
    params: dict[str, str],
    page_size: int = 500,
) -> list[dict[str, Any]]:
    rows: list[dict[str, Any]] = []
    offset = 0
    while True:
        page, total = supabase_service_page(
            f"rest/v1/{resource}",
            params=params,
            offset=offset,
            limit=page_size,
        )
        page_rows = _validated_rows(resource, page)
        rows.extend(page_rows)
        offset += len(page_rows)
        if offset >= total:
            return rows
        if not page_rows:
            raise RuntimeError(f"Data {resource} tidak lengkap dari Supabase.")


def _fetch_profiles(profile_ids: set[str]) -> dict[str, dict[str, Any]]:
    if not profile_ids:
        return {}
    rows = _fetch_rows(
        "profiles",
        params={
            "select": "id,full_name,email",
            "id": f"in.({','.join(sorted(profile_ids))})",
        },
    )
    return {
        str(row["id"]): row
        for row in rows
        if isinstance(row.get("id"), str)
    }


def _fetch_orders(order_ids: set[str]) -> dict[str, dict[str, Any]]:
    if not order_ids:
        return {}
    rows = _fetch_rows(
        "orders",
        params={
            "select": "id,order_number,status,total,product_name,created_at",
            "id": f"in.({','.join(sorted(order_ids))})",
        },
    )
    return {
        str(row["id"]): row
        for row in rows
        if row.get("id") is not None
    }


def _enrich_complaints(
    complaints: list[dict[str, Any]],
) -> list[dict[str, Any]]:
    profile_ids = {
        str(row[field])
        for row in complaints
        for field in (
            "buyer_id",
            "seller_id",
            "proposed_by",
            "decided_by",
            "closed_by",
        )
        if isinstance(row.get(field), str)
    }
    order_ids = {
        str(row["order_id"])
        for row in complaints
        if isinstance(row.get("order_id"), str)
    }
    profiles = _fetch_profiles(profile_ids)
    orders = _fetch_orders(order_ids)
    return [
        {
            **complaint,
            "buyer": profiles.get(str(complaint.get("buyer_id") or "")),
            "seller": profiles.get(str(complaint.get("seller_id") or "")),
            "proposal_author": profiles.get(
                str(complaint.get("proposed_by") or "")
            ),
            "decision_maker": profiles.get(
                str(complaint.get("decided_by") or "")
            ),
            "closer": profiles.get(str(complaint.get("closed_by") or "")),
            "order": orders.get(str(complaint.get("order_id") or "")),
        }
        for complaint in complaints
    ]


def list_admin_complaints(
    *,
    status: ComplaintStatus,
    search: str | None,
    offset: int,
    limit: int,
) -> dict[str, Any]:
    params = {
        "select": _COMPLAINT_FIELDS,
        "order": "sla_due_at.asc.nullslast,created_at.desc",
    }
    if status != "ALL":
        params["status"] = f"eq.{status}"

    search_term = ""
    if search is not None:
        search_term = "".join(
            character
            for character in search.strip()
            if character.isalnum() or character in " _-#"
        )
        if search.strip() and not search_term:
            raise ValueError("Kata pencarian komplain tidak valid.")
    if search_term:
        params["or"] = (
            f"(ticket_number.ilike.*{search_term}*,"
            f"title.ilike.*{search_term}*,"
            f"description.ilike.*{search_term}*)"
        )

    rows, total = supabase_service_page(
        "rest/v1/complaints",
        params=params,
        offset=offset,
        limit=limit,
    )
    complaints = _validated_rows("complaints", rows)
    return {
        "items": _enrich_complaints(complaints),
        "total": total,
        "limit": limit,
        "offset": offset,
    }


def get_admin_complaint(*, complaint_id: str) -> dict[str, Any]:
    complaint_rows = _fetch_rows(
        "complaints",
        params={
            "select": _COMPLAINT_FIELDS,
            "id": f"eq.{complaint_id}",
            "limit": "1",
        },
    )
    if not complaint_rows:
        raise LookupError("Komplain tidak ditemukan.")
    complaint = _enrich_complaints(complaint_rows)[0]

    messages = _fetch_all_rows(
        "complaint_messages",
        params={
            "select": "*",
            "complaint_id": f"eq.{complaint_id}",
            "order": "created_at.asc,id.asc",
        },
    )
    events = _fetch_all_rows(
        "complaint_events",
        params={
            "select": "*",
            "complaint_id": f"eq.{complaint_id}",
            "order": "created_at.asc,id.asc",
        },
    )
    attachments = _fetch_all_rows(
        "complaint_attachments",
        params={
            "select": (
                "id,complaint_id,message_id,uploader_id,uploader_role,"
                "file_name,content_type,file_size_bytes,moderation_status,"
                "moderation_note,created_at"
            ),
            "complaint_id": f"eq.{complaint_id}",
            "order": "created_at.asc,id.asc",
        },
    )
    participant_ids = {
        str(row["sender_id"])
        for row in messages
        if isinstance(row.get("sender_id"), str)
    }
    participant_ids.update(
        str(row["actor_id"])
        for row in events
        if isinstance(row.get("actor_id"), str)
    )
    participant_ids.update(
        str(row["uploader_id"])
        for row in attachments
        if isinstance(row.get("uploader_id"), str)
    )
    participants = _fetch_profiles(participant_ids)

    return {
        **complaint,
        "messages": [
            {
                **message,
                "sender": participants.get(str(message.get("sender_id") or "")),
            }
            for message in messages
        ],
        "events": [
            {
                **event,
                "actor": participants.get(str(event.get("actor_id") or "")),
            }
            for event in events
        ],
        "attachments": [
            {
                **attachment,
                "uploader": participants.get(
                    str(attachment.get("uploader_id") or "")
                ),
            }
            for attachment in attachments
        ],
    }


def get_admin_complaint_attachment_url(
    *,
    complaint_id: UUID,
    attachment_id: UUID,
) -> str:
    rows = _fetch_rows(
        "complaint_attachments",
        params={
            "select": "storage_bucket,storage_path",
            "id": f"eq.{attachment_id}",
            "complaint_id": f"eq.{complaint_id}",
            "limit": "1",
        },
    )
    if not rows:
        raise LookupError("Bukti komplain tidak ditemukan.")
    bucket = rows[0].get("storage_bucket")
    path = rows[0].get("storage_path")
    if not isinstance(bucket, str) or not bucket or not isinstance(path, str) or not path:
        raise RuntimeError("Lokasi file bukti komplain tidak valid.")

    resource = (
        "storage/v1/object/sign/"
        f"{quote(bucket, safe='')}/{quote(path, safe='/')}"
    )
    response = supabase_service_request(
        "POST",
        resource,
        payload={"expiresIn": 300},
    )
    signed_url = response.get("signedURL") if isinstance(response, dict) else None
    if not isinstance(signed_url, str) or not signed_url:
        raise RuntimeError("Supabase tidak mengembalikan tautan sementara untuk bukti.")
    if signed_url.startswith(("http://", "https://")):
        return signed_url
    base_url = settings.supabase_url.rstrip("/")
    if signed_url.startswith("/storage/v1/"):
        return f"{base_url}{signed_url}"
    if signed_url.startswith("/"):
        return f"{base_url}/storage/v1{signed_url}"
    return f"{base_url}/storage/v1/{signed_url}"


def handle_admin_complaint(
    *,
    complaint_id: UUID,
    actor_id: UUID,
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
    result = supabase_service_request(
        "POST",
        "rest/v1/rpc/admin_handle_complaint",
        payload={
            "p_complaint_id": str(complaint_id),
            "p_actor_id": str(actor_id),
            "p_action": action,
            "p_body": body,
            "p_resolution_type": resolution_type,
            "p_target_status": target_status,
        },
    )
    if not isinstance(result, dict):
        raise RuntimeError("Supabase mengembalikan hasil penanganan komplain yang tidak valid.")
    return result
