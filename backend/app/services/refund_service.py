import json
from datetime import datetime, timezone
from pathlib import Path
from typing import Any


from app.core.storage import get_data_file


_REFUND_FILE = get_data_file("complaint_refunds.json")


def _load_all() -> dict[str, dict[str, Any]]:
    if not _REFUND_FILE.exists():
        return {}
    try:
        raw = json.loads(_REFUND_FILE.read_text(encoding="utf-8"))
        if isinstance(raw, dict):
            return {
                str(k): v for k, v in raw.items() if isinstance(v, dict)
            }
    except (OSError, json.JSONDecodeError):
        pass
    return {}


def _save_all(data: dict[str, dict[str, Any]]) -> None:
    _REFUND_FILE.parent.mkdir(parents=True, exist_ok=True)
    _REFUND_FILE.write_text(
        json.dumps(data, ensure_ascii=False, indent=2),
        encoding="utf-8",
    )


def get_complaint_refund(complaint_id: str) -> dict[str, Any]:
    return _load_all().get(complaint_id.strip(), {})


def save_buyer_refund_account(
    *,
    complaint_id: str,
    bank_name: str,
    account_number: str,
    account_holder: str,
) -> dict[str, Any]:
    cid = complaint_id.strip()
    store = _load_all()
    entry = store.get(cid, {})
    entry.update(
        {
            "complaint_id": cid,
            "bank_name": bank_name.strip(),
            "account_number": account_number.strip(),
            "account_holder": account_holder.strip(),
            "status": entry.get("status") or "WAITING_TRANSFER",
            "updated_at": datetime.now(timezone.utc).isoformat(),
        }
    )
    store[cid] = entry
    _save_all(store)
    return entry


def save_seller_refund_proof(
    *,
    complaint_id: str,
    amount: int,
    proof_url: str,
    note: str = "",
) -> dict[str, Any]:
    cid = complaint_id.strip()
    store = _load_all()
    entry = store.get(cid, {})
    entry.update(
        {
            "complaint_id": cid,
            "refund_amount": max(0, int(amount)),
            "proof_url": proof_url.strip(),
            "note": note.strip(),
            "status": "REFUNDED",
            "refunded_at": datetime.now(timezone.utc).isoformat(),
            "updated_at": datetime.now(timezone.utc).isoformat(),
        }
    )
    store[cid] = entry
    _save_all(store)
    return entry
