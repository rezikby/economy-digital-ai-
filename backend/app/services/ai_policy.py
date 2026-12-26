import json
from datetime import datetime, timezone
from typing import Any

from app.core.security import UserRole
from app.db.supabase import supabase_service_request


_POLICY_RESOURCE = "rest/v1/ai_policies"
_POLICY_FIELDS = (
    "id,scope,business_id,agent_id,name,ai_enabled,max_discount_percent,"
    "sales_regions,offer_timeout_seconds,auto_approve_transactions,rules,"
    "is_active,created_by,created_at,updated_at"
)


def _default_policy() -> dict[str, Any]:
    return {
        "scope": "GLOBAL",
        "business_id": None,
        "agent_id": None,
        "name": "Kebijakan global default",
        "ai_enabled": True,
        "max_discount_percent": None,
        "sales_regions": [],
        "offer_timeout_seconds": 300,
        "auto_approve_transactions": False,
        "rules": {},
        "is_active": True,
        "global_enabled": True,
    }


def _get_active_policy(*, scope: str, business_id: str | None = None):
    params = {
        "select": _POLICY_FIELDS,
        "scope": f"eq.{scope}",
        "agent_id": "is.null",
        "is_active": "eq.true",
        "order": "updated_at.desc",
        "limit": "1",
    }
    if scope == "BUSINESS":
        if business_id is None:
            return None
        params["business_id"] = f"eq.{business_id}"
    else:
        params["business_id"] = "is.null"
    rows = supabase_service_request("GET", _POLICY_RESOURCE, params=params)
    if not isinstance(rows, list):
        raise RuntimeError("Supabase mengembalikan format kebijakan AI yang tidak valid.")
    if not rows:
        return None
    row = rows[0]
    if not isinstance(row, dict):
        raise RuntimeError("Supabase mengembalikan format kebijakan AI yang tidak valid.")
    if type(row.get("ai_enabled")) is not bool:
        raise RuntimeError("Status AI pada kebijakan tidak valid.")
    if type(row.get("is_active")) is not bool:
        raise RuntimeError("Status aktif kebijakan tidak valid.")
    if type(row.get("offer_timeout_seconds")) is not int:
        raise RuntimeError("Batas waktu penawaran pada kebijakan tidak valid.")
    if type(row.get("auto_approve_transactions")) is not bool:
        raise RuntimeError("Pengaturan persetujuan otomatis pada kebijakan tidak valid.")
    row["auto_approve_transactions"] = False
    regions = row.get("sales_regions")
    rules = row.get("rules")
    if not isinstance(regions, list) or not all(
        isinstance(region, str) for region in regions
    ):
        raise RuntimeError("Daftar wilayah kebijakan AI tidak valid.")
    if not isinstance(rules, dict):
        raise RuntimeError("Aturan tambahan kebijakan AI harus berbentuk objek JSON.")
    for role_field in ("buyer_enabled", "seller_enabled", "superadmin_enabled"):
        if role_field in rules and type(rules[role_field]) is not bool:
            raise RuntimeError(f"Pengaturan akses role '{role_field}' tidak valid.")
    instructions = rules.get("custom_instructions")
    if instructions is not None and (
        not isinstance(instructions, str) or len(instructions) > 3000
    ):
        raise RuntimeError("Instruksi khusus AI tidak valid.")
    return row


def get_ai_policy_for_user(*, user_id: str, role: UserRole) -> dict[str, Any]:
    global_policy = _get_active_policy(scope="GLOBAL")
    effective = dict(global_policy or _default_policy())
    global_enabled = effective["ai_enabled"]
    business_id: str | None = None

    if role == UserRole.PENJUAL:
        businesses = supabase_service_request(
            "GET",
            "rest/v1/businesses",
            params={
                "select": "id",
                "owner_id": f"eq.{user_id}",
                "limit": "1",
            },
        )
        if not isinstance(businesses, list):
            raise RuntimeError("Supabase mengembalikan daftar bisnis yang tidak valid.")
        if businesses:
            business_id = str(businesses[0].get("id") or "")
            business_policy = _get_active_policy(
                scope="BUSINESS",
                business_id=business_id,
            )
            if business_policy is not None:
                merged_rules = dict(effective.get("rules") or {})
                business_rules = dict(business_policy.get("rules") or {})
                global_instructions = str(
                    merged_rules.get("custom_instructions") or ""
                ).strip()
                business_instructions = str(
                    business_rules.get("custom_instructions") or ""
                ).strip()
                merged_rules.update(business_rules)
                instructions = [
                    item
                    for item in (global_instructions, business_instructions)
                    if item
                ]
                if instructions:
                    merged_rules["custom_instructions"] = "\n\n".join(instructions)
                effective = {
                    **effective,
                    **business_policy,
                    "max_discount_percent": (
                        business_policy.get("max_discount_percent")
                        if business_policy.get("max_discount_percent") is not None
                        else effective.get("max_discount_percent")
                    ),
                    "sales_regions": (
                        business_policy.get("sales_regions")
                        or effective.get("sales_regions")
                    ),
                    "rules": merged_rules,
                }

    effective["business_id"] = business_id
    effective["global_enabled"] = global_enabled
    return effective


def ensure_ai_policy_enabled(policy: dict[str, Any], role: UserRole) -> None:
    if not policy["global_enabled"]:
        raise PermissionError("AI sedang dinonaktifkan oleh kebijakan global.")
    if not policy["ai_enabled"]:
        raise PermissionError("AI untuk cakupan akun ini dinonaktifkan oleh kebijakan.")
    role_policy_field = {
        UserRole.PEMBELI: "buyer_enabled",
        UserRole.PENJUAL: "seller_enabled",
        UserRole.SUPERADMIN: "superadmin_enabled",
    }.get(role)
    if role_policy_field is None or policy.get("rules", {}).get(role_policy_field) is False:
        raise PermissionError("Akses AI untuk role akun ini dinonaktifkan oleh Super Admin.")


def list_ai_policies() -> list[dict[str, Any]]:
    rows = supabase_service_request(
        "GET",
        _POLICY_RESOURCE,
        params={
            "select": _POLICY_FIELDS,
            "order": "updated_at.desc",
            "limit": "500",
        },
    )
    if not isinstance(rows, list) or not all(isinstance(row, dict) for row in rows):
        raise RuntimeError("Supabase mengembalikan daftar kebijakan AI yang tidak valid.")
    return rows


def list_policy_businesses() -> list[dict[str, Any]]:
    rows = supabase_service_request(
        "GET",
        "rest/v1/businesses",
        params={
            "select": "id,name,owner_id",
            "order": "name.asc",
            "limit": "500",
        },
    )
    if not isinstance(rows, list) or not all(isinstance(row, dict) for row in rows):
        raise RuntimeError("Supabase mengembalikan daftar bisnis yang tidak valid.")
    return rows


def create_ai_policy(
    *,
    policy: dict[str, Any],
    admin_id: str,
) -> dict[str, Any]:
    if policy["auto_approve_transactions"]:
        raise ValueError("Persetujuan otomatis dinonaktifkan; konfirmasi manual wajib.")
    now = datetime.now(timezone.utc).isoformat()
    payload = {
        **policy,
        "created_by": admin_id,
        "updated_at": now,
    }
    rows = supabase_service_request(
        "POST",
        _POLICY_RESOURCE,
        payload=payload,
        prefer="return=representation",
    )
    if not isinstance(rows, list) or not rows or not isinstance(rows[0], dict):
        raise RuntimeError("Supabase tidak mengembalikan kebijakan AI yang dibuat.")
    return rows[0]


def update_ai_policy(
    *,
    policy_id: str,
    policy: dict[str, Any],
) -> dict[str, Any]:
    if policy["auto_approve_transactions"]:
        raise ValueError("Persetujuan otomatis dinonaktifkan; konfirmasi manual wajib.")
    rows = supabase_service_request(
        "PATCH",
        _POLICY_RESOURCE,
        params={"id": f"eq.{policy_id}"},
        payload={**policy, "updated_at": datetime.now(timezone.utc).isoformat()},
        prefer="return=representation",
    )
    if not isinstance(rows, list):
        raise RuntimeError("Supabase mengembalikan format kebijakan AI yang tidak valid.")
    if not rows:
        raise LookupError("Kebijakan AI tidak ditemukan.")
    if not isinstance(rows[0], dict):
        raise RuntimeError("Supabase mengembalikan format kebijakan AI yang tidak valid.")
    return rows[0]


def set_ai_policy_active(*, policy_id: str, is_active: bool) -> dict[str, Any]:
    rows = supabase_service_request(
        "PATCH",
        _POLICY_RESOURCE,
        params={"id": f"eq.{policy_id}"},
        payload={
            "is_active": is_active,
            "updated_at": datetime.now(timezone.utc).isoformat(),
        },
        prefer="return=representation",
    )
    if not isinstance(rows, list):
        raise RuntimeError("Supabase mengembalikan format kebijakan AI yang tidak valid.")
    if not rows:
        raise LookupError("Kebijakan AI tidak ditemukan.")
    if not isinstance(rows[0], dict):
        raise RuntimeError("Supabase mengembalikan format kebijakan AI yang tidak valid.")
    return rows[0]


def delete_ai_policy(*, policy_id: str) -> dict[str, Any]:
    rows = supabase_service_request(
        "DELETE",
        _POLICY_RESOURCE,
        params={"id": f"eq.{policy_id}"},
        prefer="return=representation",
    )
    if not isinstance(rows, list):
        raise RuntimeError("Supabase mengembalikan format kebijakan AI yang tidak valid.")
    if not rows:
        raise LookupError("Kebijakan AI tidak ditemukan.")
    if not isinstance(rows[0], dict):
        raise RuntimeError("Supabase mengembalikan format kebijakan AI yang tidak valid.")
    return rows[0]


def format_policy_rules(policy: dict[str, Any]) -> str:
    rules = policy.get("rules")
    if not isinstance(rules, dict) or not rules:
        return ""
    prompt_rules = {
        key: value
        for key, value in rules.items()
        if key
        not in {
            "buyer_enabled",
            "seller_enabled",
            "superadmin_enabled",
            "custom_instructions",
        }
    }
    if not prompt_rules:
        return ""
    return json.dumps(prompt_rules, ensure_ascii=False, indent=2)


def custom_ai_instructions(policy: dict[str, Any]) -> str:
    rules = policy.get("rules")
    if not isinstance(rules, dict):
        return ""
    instructions = rules.get("custom_instructions")
    return instructions.strip() if isinstance(instructions, str) else ""
