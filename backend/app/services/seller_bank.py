import json
from pathlib import Path
from typing import Any


from app.core.storage import get_data_file


_STORE_PATH = get_data_file("seller_bank_accounts.json")


def _read_store() -> dict[str, dict[str, str]]:
    if not _STORE_PATH.exists():
        return {}
    try:
        data = json.loads(_STORE_PATH.read_text(encoding="utf-8"))
        if isinstance(data, dict):
            return {
                str(k): {
                    "bank_name": str(v.get("bank_name", "")),
                    "account_number": str(v.get("account_number", "")),
                    "account_holder": str(v.get("account_holder", "")),
                }
                for k, v in data.items()
                if isinstance(v, dict)
            }
    except (OSError, ValueError):
        return {}
    return {}


def _write_store(data: dict[str, dict[str, str]]) -> None:
    _STORE_PATH.parent.mkdir(parents=True, exist_ok=True)
    _STORE_PATH.write_text(
        json.dumps(data, ensure_ascii=False, indent=2),
        encoding="utf-8",
    )


def get_seller_bank_account(seller_id: str) -> dict[str, Any]:
    store = _read_store()
    entry = store.get(str(seller_id))
    if not entry:
        return {
            "bank_name": "",
            "account_number": "",
            "account_holder": "",
            "is_configured": False,
        }
    is_configured = bool(
        entry.get("bank_name", "").strip() and entry.get("account_number", "").strip()
    )
    return {
        "bank_name": entry.get("bank_name", ""),
        "account_number": entry.get("account_number", ""),
        "account_holder": entry.get("account_holder", ""),
        "is_configured": is_configured,
    }


def save_seller_bank_account(
    seller_id: str,
    *,
    bank_name: str,
    account_number: str,
    account_holder: str,
) -> dict[str, Any]:
    store = _read_store()
    store[str(seller_id)] = {
        "bank_name": bank_name.strip(),
        "account_number": account_number.strip(),
        "account_holder": account_holder.strip(),
    }
    _write_store(store)
    return get_seller_bank_account(seller_id)
