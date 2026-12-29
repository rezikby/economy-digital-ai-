import json
from datetime import datetime, timezone
from pathlib import Path
from typing import Any


from app.core.storage import get_data_file


_TRACKING_FILE = get_data_file("shipment_tracking.json")


def _load_all() -> dict[str, list[dict[str, Any]]]:
    if not _TRACKING_FILE.exists():
        return {}
    try:
        raw = json.loads(_TRACKING_FILE.read_text(encoding="utf-8"))
        if isinstance(raw, dict):
            return {
                str(k): v for k, v in raw.items() if isinstance(v, list)
            }
    except (OSError, json.JSONDecodeError):
        pass
    return {}


def _save_all(data: dict[str, list[dict[str, Any]]]) -> None:
    _TRACKING_FILE.parent.mkdir(parents=True, exist_ok=True)
    _TRACKING_FILE.write_text(
        json.dumps(data, ensure_ascii=False, indent=2),
        encoding="utf-8",
    )


def get_order_tracking(order_id: str) -> list[dict[str, Any]]:
    store = _load_all()
    events = store.get(order_id.strip(), [])
    # Terbaru di paling atas (seperti timeline Shopee)
    return list(reversed(events))


def add_tracking_event(
    *,
    order_id: str,
    status_title: str,
    location: str,
    note: str = "",
    is_safe: bool = True,
    updated_by: str = "Penjual",
) -> dict[str, Any]:
    oid = order_id.strip()
    event = {
        "timestamp": datetime.now(timezone.utc).isoformat(),
        "status_title": status_title.strip() or "Update Pengiriman",
        "location": location.strip() or "-",
        "note": note.strip(),
        "is_safe": bool(is_safe),
        "updated_by": updated_by.strip() or "Penjual",
    }
    store = _load_all()
    events = store.get(oid, [])
    events.append(event)
    store[oid] = events
    _save_all(store)
    return event
