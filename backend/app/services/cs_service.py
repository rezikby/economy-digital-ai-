import json
import uuid
from datetime import datetime, timezone
from pathlib import Path
from typing import Any


from app.core.storage import get_data_file


_CS_FILE = get_data_file("cs_tickets.json")

VALID_CS_STATUSES = {"OPEN", "IN_PROGRESS", "RESOLVED", "CLOSED"}


def _load_tickets() -> list[dict[str, Any]]:
    if not _CS_FILE.exists():
        return []
    try:
        raw = json.loads(_CS_FILE.read_text(encoding="utf-8"))
        if isinstance(raw, list):
            return [t for t in raw if isinstance(t, dict)]
    except (OSError, json.JSONDecodeError):
        pass
    return []


def _save_tickets(tickets: list[dict[str, Any]]) -> None:
    _CS_FILE.parent.mkdir(parents=True, exist_ok=True)
    _CS_FILE.write_text(
        json.dumps(tickets, ensure_ascii=False, indent=2),
        encoding="utf-8",
    )


def create_cs_ticket(
    *,
    user_id: str,
    user_name: str,
    user_email: str,
    user_role: str,
    category: str,
    subject: str,
    message: str,
    order_id: str | None = None,
    order_summary: str | None = None,
    seller_id: str | None = None,
    seller_name: str | None = None,
    seller_phone: str | None = None,
    store_name: str | None = None,
) -> dict[str, Any]:
    now = datetime.now(timezone.utc)
    tickets = _load_tickets()
    ticket_id = str(uuid.uuid4())
    ticket_number = f"CS-{now.strftime('%Y%m%d')}-{ticket_id[:6].upper()}"
    ticket = {
        "id": ticket_id,
        "ticket_number": ticket_number,
        "user_id": user_id,
        "user_name": user_name or user_email or "Pengguna",
        "user_email": user_email,
        "user_role": user_role,
        "category": category.strip() or "Lainnya",
        "subject": subject.strip(),
        "order_id": (order_id or "").strip() or None,
        "order_summary": (order_summary or "").strip() or None,
        "seller_id": (seller_id or "").strip() or None,
        "seller_name": (seller_name or "").strip() or None,
        "seller_phone": (seller_phone or "").strip() or None,
        "store_name": (store_name or "").strip() or None,
        "status": "OPEN",
        "created_at": now.isoformat(),
        "updated_at": now.isoformat(),
        "messages": [
            {
                "id": str(uuid.uuid4()),
                "sender_id": user_id,
                "sender_name": user_name or user_email or "Pengguna",
                "sender_role": user_role,
                "body": message.strip(),
                "created_at": now.isoformat(),
            }
        ],
    }
    tickets.insert(0, ticket)
    _save_tickets(tickets)
    return ticket


def list_cs_tickets(
    *,
    user_id: str | None = None,
    status_filter: str | None = None,
) -> list[dict[str, Any]]:
    tickets = _load_tickets()
    result: list[dict[str, Any]] = []
    st = (status_filter or "").strip().upper()
    for t in tickets:
        if user_id is not None and str(t.get("user_id") or "") != user_id:
            continue
        if st and st != "ALL" and str(t.get("status") or "").upper() != st:
            continue
        result.append(t)
    result.sort(key=lambda x: str(x.get("updated_at") or ""), reverse=True)
    return result


def get_cs_ticket(ticket_id: str) -> dict[str, Any] | None:
    for t in _load_tickets():
        if str(t.get("id") or "") == ticket_id:
            return t
    return None


def add_cs_message(
    *,
    ticket_id: str,
    sender_id: str,
    sender_name: str,
    sender_role: str,
    body: str,
) -> dict[str, Any] | None:
    tickets = _load_tickets()
    now = datetime.now(timezone.utc).isoformat()
    for t in tickets:
        if str(t.get("id") or "") == ticket_id:
            msgs = t.setdefault("messages", [])
            msgs.append(
                {
                    "id": str(uuid.uuid4()),
                    "sender_id": sender_id,
                    "sender_name": sender_name or sender_role,
                    "sender_role": sender_role,
                    "body": body.strip(),
                    "created_at": now,
                }
            )
            if sender_role == "superadmin" and str(t.get("status")) == "OPEN":
                t["status"] = "IN_PROGRESS"
            t["updated_at"] = now
            _save_tickets(tickets)
            return t
    return None


def update_cs_status(
    *,
    ticket_id: str,
    new_status: str,
) -> dict[str, Any] | None:
    st = new_status.strip().upper()
    if st not in VALID_CS_STATUSES:
        raise ValueError(f"Status CS tidak valid: {st}")
    tickets = _load_tickets()
    now = datetime.now(timezone.utc).isoformat()
    for t in tickets:
        if str(t.get("id") or "") == ticket_id:
            t["status"] = st
            t["updated_at"] = now
            _save_tickets(tickets)
            return t
    return None
