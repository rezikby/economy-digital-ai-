import json
import logging
import math
import time
import uuid
from concurrent.futures import ThreadPoolExecutor
from datetime import datetime, timedelta, timezone
from pathlib import Path
from typing import Any

from google import genai
from google.genai import types
from pydantic import ValidationError

from app.core.config import settings
from app.core.security import UserRole
from app.db.supabase import (
    SupabaseAPIError,
    supabase_service_count,
    supabase_service_page,
    supabase_service_request,
)
from app.schemas.user_schema import UserInvite
from app.services.ai_policy import (
    custom_ai_instructions,
    ensure_ai_policy_enabled,
    format_policy_rules,
    get_ai_policy_for_user,
)
from app.core.storage import get_data_file
from app.services.notification_service import create_notification
from app.services.seller_bank import get_seller_bank_account


_PENDING_ACTIONS_FILE = get_data_file("ai_pending_actions.json")
_ACTION_TTL_MINUTES = 15
_BULK_ACCOUNT_PAGE_SIZE = 500
_BULK_ACCOUNT_PREVIEW_LIMIT = 25
_ADMIN_PRODUCT_PAGE_SIZE = 100
_ADMIN_PRODUCT_RESULT_LIMIT = 50
_BULK_ACCOUNT_ACTIONS = {
    "aktifkan_semua_akun_suspend": {
        "operation": "activate_suspended",
        "status": "SUSPENDED",
        "title": "Konfirmasi Aktifkan Semua Akun Suspend",
        "scope": "Semua akun Buyer/Seller berstatus SUSPENDED",
    },
    "hapus_semua_akun_suspend": {
        "operation": "delete_suspended",
        "status": "SUSPENDED",
        "title": "Konfirmasi Hapus Semua Akun Suspend",
        "scope": "Semua akun Buyer/Seller berstatus SUSPENDED",
    },
    "hapus_semua_akun": {
        "operation": "delete_all",
        "status": None,
        "title": "Konfirmasi Hapus Semua Akun Buyer/Seller",
        "scope": "Semua akun Buyer/Seller, baik ACTIVE maupun SUSPENDED",
    },
}
_logger = logging.getLogger(__name__)


def _safe_service_get(resource: str, params: dict[str, str]) -> list[dict[str, Any]]:
    try:
        rows = supabase_service_request("GET", resource, params=params)
        return rows if isinstance(rows, list) else []
    except SupabaseAPIError:
        return []


def _format_rupiah(amount: int | float) -> str:
    value = int(round(float(amount)))
    return f"Rp {value:,}".replace(",", ".")


def _seller_offer_price_error(
    *,
    policy: dict[str, Any],
    offer_price: int,
    product: dict[str, Any] | None,
) -> str | None:
    max_discount = policy.get("max_discount_percent")
    if max_discount is not None and product is None:
        return (
            "Pilih product_id milik toko Anda agar batas diskon kebijakan "
            "dapat divalidasi."
        )
    if product is None:
        return None

    if max_discount is not None:
        base_price = int(float(product.get("price") or 0))
        if base_price <= 0:
            return (
                "Harga produk tidak tersedia untuk memvalidasi batas diskon "
                "kebijakan AI."
            )
        minimum_policy_price = math.ceil(
            base_price * (100 - float(max_discount)) / 100
        )
        if offer_price < minimum_policy_price:
            return (
                f"Harga penawaran melampaui batas diskon kebijakan "
                f"{float(max_discount):g}%. Harga minimal yang diizinkan "
                f"Rp{minimum_policy_price}."
            )

    min_price = product.get("min_price")
    if min_price is not None and offer_price < int(float(min_price)):
        return (
            f"Harga penawaran Rp{offer_price} di bawah harga minimum produk "
            f"(Rp{int(float(min_price))})."
        )
    return None


def _seller_offer_region_error(
    *,
    policy: dict[str, Any],
    location: str,
) -> str | None:
    allowed_regions = policy.get("sales_regions") or []
    normalized_location = location.strip().casefold()
    if allowed_regions and not any(
        region.casefold() in normalized_location for region in allowed_regions
    ):
        return "Lokasi permintaan tidak termasuk wilayah yang diizinkan oleh kebijakan AI."
    return None


def _record_ai_audit(
    *,
    user_id: str,
    role: UserRole,
    tool_name: str,
    summary: str,
    requires_approval: bool = False,
    approval_status: str | None = None,
) -> None:
    details: dict[str, Any] = {"summary": summary}
    if approval_status:
        details["approval_status"] = approval_status
    payload: dict[str, Any] = {
        "actor_id": user_id,
        "actor_type": role.value,
        "action": tool_name,
        "entity_type": "AI_ACTION",
        "details": details,
        "result": summary,
    }
    if requires_approval:
        payload["requires_approval"] = True
    try:
        supabase_service_request(
            "POST",
            "rest/v1/ai_audit_logs",
            payload=payload,
        )
    except SupabaseAPIError as exc:
        if exc.code in {"PGRST204", "42703"} and "actor_type" in str(exc):
            legacy_payload = {
                key: value
                for key, value in payload.items()
                if key not in {"actor_type", "entity_type", "result"}
            }
            legacy_payload["actor_role"] = role.value
            try:
                supabase_service_request(
                    "POST",
                    "rest/v1/ai_audit_logs",
                    payload=legacy_payload,
                )
                return
            except SupabaseAPIError as legacy_exc:
                if (
                    requires_approval
                    and legacy_exc.code in {"PGRST204", "42703"}
                    and "requires_approval" in str(legacy_exc)
                ):
                    legacy_payload.pop("requires_approval", None)
                    try:
                        supabase_service_request(
                            "POST",
                            "rest/v1/ai_audit_logs",
                            payload=legacy_payload,
                        )
                        return
                    except SupabaseAPIError as retry_exc:
                        legacy_exc = retry_exc
                _logger.warning("Gagal mencatat audit AI: %s", legacy_exc)
                return
        if (
            requires_approval
            and exc.code in {"PGRST204", "42703"}
            and "requires_approval" in str(exc)
        ):
            payload.pop("requires_approval", None)
            try:
                supabase_service_request(
                    "POST",
                    "rest/v1/ai_audit_logs",
                    payload=payload,
                )
                return
            except SupabaseAPIError as retry_exc:
                exc = retry_exc
        _logger.warning("Gagal mencatat audit AI: %s", exc)


def _load_pending_actions() -> dict[str, dict[str, Any]]:
    if not _PENDING_ACTIONS_FILE.exists():
        return {}
    try:
        raw = json.loads(_PENDING_ACTIONS_FILE.read_text(encoding="utf-8"))
        if isinstance(raw, dict):
            return raw
    except (OSError, json.JSONDecodeError):
        pass
    return {}


def _save_pending_actions(data: dict[str, dict[str, Any]]) -> None:
    _PENDING_ACTIONS_FILE.parent.mkdir(parents=True, exist_ok=True)
    # Bersihkan aksi lama (> 2 jam) agar file tetap ringan
    cutoff = datetime.now(timezone.utc) - timedelta(hours=2)
    cleaned: dict[str, dict[str, Any]] = {}
    for action_id, entry in data.items():
        created_raw = str(entry.get("created_at") or "")
        try:
            created_dt = datetime.fromisoformat(created_raw)
            if created_dt >= cutoff:
                cleaned[action_id] = entry
        except ValueError:
            cleaned[action_id] = entry
    _PENDING_ACTIONS_FILE.write_text(
        json.dumps(cleaned, ensure_ascii=False, indent=2),
        encoding="utf-8",
    )


def _stage_pending_action(
    *,
    user_id: str,
    user_name: str,
    user_email: str,
    role: UserRole,
    tool_name: str,
    title: str,
    summary: str,
    details: list[dict[str, str]],
    payload: dict[str, Any],
) -> dict[str, Any]:
    now = datetime.now(timezone.utc)
    expires_at = now + timedelta(minutes=_ACTION_TTL_MINUTES)
    action_id = str(uuid.uuid4())

    record = {
        "id": action_id,
        "user_id": user_id,
        "user_name": user_name,
        "user_email": user_email,
        "role": role.value,
        "tool_name": tool_name,
        "title": title,
        "summary": summary,
        "details": details,
        "payload": payload,
        "status": "PENDING",
        "created_at": now.isoformat(),
        "expires_at": expires_at.isoformat(),
    }

    store = _load_pending_actions()
    store[action_id] = record
    _save_pending_actions(store)

    _record_ai_audit(
        user_id=user_id,
        role=role,
        tool_name=tool_name,
        summary=f"[AWAITING_APPROVAL] {summary}",
        requires_approval=True,
        approval_status="PENDING",
    )

    return {
        "id": action_id,
        "tool_name": tool_name,
        "title": title,
        "summary": summary,
        "details": details,
        "status": "PENDING",
        "expires_at": expires_at.isoformat(),
    }


def _validate_buyer_invite(name: str, email: str) -> UserInvite:
    if not isinstance(name, str) or not isinstance(email, str):
        raise ValueError("Nama dan email wajib diisi.")
    normalized_email = email.strip().lower()
    if normalized_email and "@" not in normalized_email:
        normalized_email = f"{normalized_email}@gmail.com"
    try:
        invite = UserInvite(name=name.strip(), email=normalized_email)
    except ValidationError as exc:
        raise ValueError(
            "Nama wajib 2–100 karakter. Masukkan username Gmail saja atau "
            "alamat email lengkap yang aktif dan dapat menerima undangan."
        ) from exc

    local_part, _, domain = str(invite.email).rpartition("@")
    # Match the Gmail username rule enforced by the current Supabase Auth validator.
    if domain.lower() == "gmail.com" and len(local_part) < 6:
        raise ValueError(
            "Username Gmail sebelum @ harus minimal 6 karakter menurut "
            "validasi Supabase Auth. Gunakan username Gmail 6 karakter atau "
            "lebih, atau masukkan alamat email lain yang aktif."
        )
    return invite


def _ensure_buyer_email_available(email: str) -> None:
    existing_profiles = supabase_service_request(
        "GET",
        "rest/v1/profiles",
        params={
            "select": "id",
            "email": f"eq.{email}",
            "limit": "1",
        },
    )
    if not isinstance(existing_profiles, list):
        raise RuntimeError("Data profil untuk validasi email tidak valid.")
    if existing_profiles:
        raise ValueError("Email ini sudah digunakan. Gunakan alamat email lain.")


def _find_managed_users(identifier: str) -> list[dict[str, Any]]:
    identifier = identifier.strip()
    if not identifier:
        raise ValueError("Masukkan nama lengkap, email, atau ID akun.")

    try:
        user_id = str(uuid.UUID(identifier))
    except ValueError:
        user_id = ""

    params = {
        "select": (
            "id,full_name,email,account_status,is_buyer,is_seller,is_superadmin"
        ),
        "is_superadmin": "eq.false",
        "or": "(is_buyer.eq.true,is_seller.eq.true)",
        "limit": "20",
    }
    if user_id:
        params["id"] = f"eq.{user_id}"
    else:
        if len(identifier) < 3 or len(identifier) > 120 or not all(
            char.isalnum() or char in " @._+-" for char in identifier
        ):
            raise ValueError(
                "Gunakan nama lengkap, email, atau ID akun yang valid."
            )
        field = "email" if "@" in identifier else "full_name"
        params[field] = f"eq.{identifier}"

    profiles = supabase_service_request(
        "GET",
        "rest/v1/profiles",
        params=params,
    )
    if not isinstance(profiles, list):
        raise RuntimeError("Data akun dari database tidak valid.")
    return [
        profile
        for profile in profiles
        if profile.get("is_superadmin") is False
        and (profile.get("is_buyer") is True or profile.get("is_seller") is True)
    ]


def _get_managed_user_businesses(user_id: str) -> list[dict[str, Any]]:
    businesses = supabase_service_request(
        "GET",
        "rest/v1/businesses",
        params={
            "select": "id,name,business_category,address,phone",
            "owner_id": f"eq.{user_id}",
            "limit": "100",
        },
    )
    if not isinstance(businesses, list):
        raise RuntimeError("Data bisnis dari database tidak valid.")
    return businesses


def _list_bulk_managed_users(
    *,
    status: str | None,
) -> list[dict[str, Any]]:
    params = {
        "select": (
            "id,full_name,email,account_status,is_buyer,is_seller,"
            "is_superadmin,role"
        ),
        "is_superadmin": "eq.false",
        "or": "(is_buyer.eq.true,is_seller.eq.true)",
        "order": "id.asc",
    }
    if status:
        params["account_status"] = f"eq.{status}"

    users: list[dict[str, Any]] = []
    expected_total: int | None = None
    while expected_total is None or len(users) < expected_total:
        page, total = supabase_service_page(
            "rest/v1/profiles",
            params=params,
            offset=len(users),
            limit=_BULK_ACCOUNT_PAGE_SIZE,
        )
        if not isinstance(page, list):
            raise RuntimeError("Data akun untuk aksi massal tidak valid.")
        if expected_total is not None and total != expected_total:
            raise RuntimeError(
                "Daftar akun berubah saat disiapkan. Ulangi perintah agar "
                "pratinjau tetap akurat."
            )
        expected_total = total
        if not page and len(users) < expected_total:
            raise RuntimeError(
                "Daftar akun dari database tidak lengkap. Aksi massal "
                "dibatalkan."
            )
        users.extend(page)

    for profile in users:
        if (
            not isinstance(profile, dict)
            or not str(profile.get("id") or "").strip()
            or profile.get("is_superadmin") is not False
            or profile.get("role") == UserRole.SUPERADMIN.value
            or (
                profile.get("is_buyer") is not True
                and profile.get("is_seller") is not True
            )
        ):
            raise RuntimeError(
                "Data target memuat akun yang tidak memenuhi cakupan Buyer/"
                "Seller. Aksi massal dibatalkan."
            )
        if status and str(profile.get("account_status") or "").upper() != status:
            raise RuntimeError(
                "Status akun berubah saat disiapkan. Ulangi perintah agar "
                "pratinjau tetap akurat."
            )
    return users


def _list_admin_products() -> list[dict[str, Any]]:
    params = {
        "select": "*",
        "order": "created_at.desc",
    }
    products: list[dict[str, Any]] = []
    expected_total: int | None = None

    while expected_total is None or len(products) < expected_total:
        page, total = supabase_service_page(
            "rest/v1/products",
            params=params,
            offset=len(products),
            limit=_ADMIN_PRODUCT_PAGE_SIZE,
        )
        if not isinstance(page, list) or not all(
            isinstance(product, dict) for product in page
        ):
            raise RuntimeError("Data produk dari database tidak valid.")
        if expected_total is not None and total != expected_total:
            raise RuntimeError(
                "Daftar produk berubah saat dibaca. Ulangi perintah agar "
                "hasilnya akurat."
            )
        expected_total = total
        if not page and len(products) < expected_total:
            raise RuntimeError(
                "Data produk dari database tidak lengkap. Pengambilan "
                "dibatalkan."
            )
        products.extend(page)

    return products


def _get_platform_summary() -> dict[str, int]:
    queries = (
        ("total_users", "rest/v1/profiles", {"select": "id"}),
        (
            "total_sellers",
            "rest/v1/profiles",
            {"select": "id", "is_seller": "eq.true"},
        ),
        ("total_products", "rest/v1/products", {"select": "id"}),
        (
            "low_stock_products",
            "rest/v1/products",
            {"select": "id", "stock": "lte.5"},
        ),
        ("total_orders", "rest/v1/orders", {"select": "id"}),
        (
            "pending_seller_applications",
            "rest/v1/seller_applications",
            {"select": "id", "status": "eq.PENDING"},
        ),
    )
    with ThreadPoolExecutor(max_workers=len(queries)) as executor:
        requests = [
            (
                name,
                executor.submit(
                    supabase_service_count,
                    resource,
                    params=params,
                ),
            )
            for name, resource, params in queries
        ]
        return {name: request.result() for name, request in requests}


def _search_admin_products(
    *,
    kata_kunci: str,
    kategori: str,
    lokasi: str,
    maks_harga: int,
    mulai_dari: int,
    jumlah: int,
) -> dict[str, Any]:
    offset = max(0, mulai_dari)
    page_size = min(max(1, jumlah), _ADMIN_PRODUCT_RESULT_LIMIT)
    if not kata_kunci.strip() and not kategori.strip() and not lokasi.strip() and maks_harga <= 0:
        page, total = supabase_service_page(
            "rest/v1/products",
            params={"select": "*", "order": "created_at.desc"},
            offset=offset,
            limit=page_size,
        )
        if not isinstance(page, list) or not all(
            isinstance(product, dict) for product in page
        ):
            raise RuntimeError("Data produk dari database tidak valid.")
        products = page
        columns = list(dict.fromkeys(column for row in page for column in row))
        return {
            "total": total,
            "columns": columns,
            "offset": offset,
            "returned": len(products),
            "has_more": offset + len(products) < total,
            "products": products,
        }

    rows = _list_admin_products()
    kw = kata_kunci.strip().lower()
    cat = kategori.strip().lower()
    loc = lokasi.strip().lower()
    matched: list[dict[str, Any]] = []

    for product in rows:
        searchable = " ".join(
            str(value) for value in product.values() if value is not None
        ).lower()
        categories = " ".join(
            str(product.get(column) or "")
            for column in ("category", "category_id")
        ).lower()
        if kw and kw not in searchable:
            continue
        if cat and cat not in categories:
            continue
        if loc and loc not in str(product.get("location") or "").lower():
            continue
        if maks_harga > 0:
            try:
                price = float(product.get("price") or 0)
            except (TypeError, ValueError):
                continue
            if price > maks_harga:
                continue
        matched.append(product)

    columns = list(dict.fromkeys(column for row in rows for column in row))
    products = matched[offset : offset + page_size]
    return {
        "total": len(matched),
        "columns": columns,
        "offset": offset,
        "returned": len(products),
        "has_more": offset + len(products) < len(matched),
        "products": products,
    }


def _get_bulk_preview_businesses(
    users: list[dict[str, Any]],
) -> dict[str, list[dict[str, Any]]]:
    seller_ids = [
        str(user.get("id") or "")
        for user in users[:_BULK_ACCOUNT_PREVIEW_LIMIT]
        if user.get("is_seller") is True
    ]
    if not seller_ids:
        return {}

    for seller_id in seller_ids:
        try:
            uuid.UUID(seller_id)
        except ValueError as exc:
            raise RuntimeError(
                "ID Seller tidak valid pada pratinjau aksi massal."
            ) from exc

    params = {
        "select": "owner_id,name,business_category,address,phone",
        "owner_id": f"in.({','.join(seller_ids)})",
        "order": "owner_id.asc",
    }
    businesses: list[dict[str, Any]] = []
    expected_total: int | None = None
    while expected_total is None or len(businesses) < expected_total:
        page, total = supabase_service_page(
            "rest/v1/businesses",
            params=params,
            offset=len(businesses),
            limit=_BULK_ACCOUNT_PAGE_SIZE,
        )
        if not isinstance(page, list):
            raise RuntimeError("Data bisnis untuk pratinjau tidak valid.")
        if expected_total is not None and total != expected_total:
            raise RuntimeError(
                "Daftar bisnis berubah saat pratinjau aksi massal dibuat."
            )
        expected_total = total
        if not page and len(businesses) < expected_total:
            raise RuntimeError("Daftar bisnis dari database tidak lengkap.")
        businesses.extend(page)

    by_owner: dict[str, list[dict[str, Any]]] = {}
    for business in businesses:
        if not isinstance(business, dict):
            raise RuntimeError("Data bisnis untuk pratinjau tidak valid.")
        owner_id = str(business.get("owner_id") or "")
        by_owner.setdefault(owner_id, []).append(business)
    return by_owner


def _stage_bulk_managed_user_action(
    *,
    action: str,
    user_id: str,
    user_name: str,
    user_email: str,
    role: UserRole,
    pending_actions: list[dict[str, Any]],
) -> dict[str, Any]:
    if role != UserRole.SUPERADMIN:
        raise PermissionError("Hanya Super Admin yang dapat mengelola akun.")

    action_config = _BULK_ACCOUNT_ACTIONS.get(action)
    if action_config is None:
        raise ValueError("Jenis aksi massal tidak dikenal.")

    operation = str(action_config["operation"])
    status = action_config["status"]
    users = _list_bulk_managed_users(status=status)
    if not users:
        return {
            "ok": False,
            "error": f"Tidak ada akun dalam cakupan: {action_config['scope']}.",
        }

    target_ids = [str(profile["id"]) for profile in users]
    for target_id in target_ids:
        try:
            uuid.UUID(target_id)
        except ValueError as exc:
            raise RuntimeError(
                "ID akun tidak valid pada pratinjau aksi massal."
            ) from exc

    details = [
        {"label": "Cakupan", "value": str(action_config["scope"])},
        {"label": "Jumlah akun", "value": str(len(users))},
    ]
    preview_users = users[:_BULK_ACCOUNT_PREVIEW_LIMIT]
    businesses_by_owner = (
        _get_bulk_preview_businesses(preview_users)
        if operation.startswith("delete")
        else {}
    )
    for index, profile in enumerate(preview_users, start=1):
        account_type = (
            "Buyer + Seller"
            if profile.get("is_buyer") is True and profile.get("is_seller") is True
            else "Seller"
            if profile.get("is_seller") is True
            else "Buyer"
        )
        details.append(
            {
                "label": f"Target {index}",
                "value": (
                    f"{profile.get('full_name') or 'Tanpa nama'} "
                    f"({profile.get('email') or 'tanpa email'}) — "
                    f"{account_type}, "
                    f"{str(profile.get('account_status') or 'ACTIVE').upper()}"
                ),
            }
        )
        for business_index, business in enumerate(
            businesses_by_owner.get(str(profile["id"]), []),
            start=1,
        ):
            details.append(
                {
                    "label": f"Bisnis {index}.{business_index}",
                    "value": (
                        f"{business.get('name') or 'Tanpa nama'}; "
                        f"{business.get('business_category') or '-'}; "
                        f"{business.get('address') or '-'}; "
                        f"{business.get('phone') or '-'}"
                    ),
                }
            )
    if len(users) > len(preview_users):
        details.append(
            {
                "label": "Target lainnya",
                "value": (
                    f"{len(users) - len(preview_users)} akun lainnya termasuk "
                    "dalam aksi yang sama."
                ),
            }
        )

    if operation.startswith("delete"):
        details.extend(
            [
                {
                    "label": "Dampak",
                    "value": (
                        "Akun Auth, profil, bisnis/produk Seller, penawaran, "
                        "pesanan, pembayaran, dan detail transaksi terkait "
                        "akan dihapus permanen."
                    ),
                },
                {
                    "label": "Persetujuan",
                    "value": (
                        f"Satu persetujuan ini menghapus seluruh {len(users)} "
                        "akun dalam cakupan. Tidak dapat dibatalkan."
                    ),
                },
            ]
        )
    else:
        details.append(
            {
                "label": "Dampak",
                "value": (
                    f"Status {len(users)} akun diubah menjadi ACTIVE. "
                    "Akun Auth dan data akun tidak dihapus."
                ),
            }
        )

    summary = (
        f"{action_config['title']}: {len(users)} akun. "
        f"Cakupan: {action_config['scope']}."
    )
    staged = _stage_pending_action(
        user_id=user_id,
        user_name=user_name,
        user_email=user_email,
        role=role,
        tool_name=action,
        title=str(action_config["title"]),
        summary=summary,
        details=details,
        payload={
            "target_user_ids": target_ids,
            "bulk_operation": operation,
        },
    )
    pending_actions.append(staged)
    return {
        "ok": True,
        "requires_approval": True,
        "action_id": staged["id"],
        "affected_count": len(users),
        "message": (
            f"Aksi massal untuk {len(users)} akun sudah disiapkan. "
            "Periksa pratinjau lalu pilih Setujui atau Tolak."
        ),
    }


def _stage_buyer_invite(
    *,
    name: str,
    email: str,
    user_id: str,
    user_name: str,
    user_email: str,
    role: UserRole,
    pending_actions: list[dict[str, Any]],
) -> dict[str, Any]:
    if role != UserRole.SUPERADMIN:
        raise PermissionError("Hanya Super Admin yang dapat menambahkan akun.")
    email_is_gmail_alias = isinstance(email, str) and "@" not in email.strip()
    try:
        invite = _validate_buyer_invite(name, email)
        _ensure_buyer_email_available(str(invite.email))
    except ValueError as exc:
        return {"ok": False, "error": str(exc)}

    invite_name = invite.name
    invite_email = str(invite.email)
    details = [
        {"label": "Jenis akun", "value": "Buyer"},
        {"label": "Nama", "value": invite_name},
        {"label": "Email", "value": invite_email},
        {
            "label": "Cara aktivasi",
            "value": (
                "Undangan email dikirim setelah disetujui; pengguna "
                "membuat password sendiri."
            ),
        },
        {
            "label": "Password",
            "value": "Tidak dibuat atau ditampilkan oleh AI.",
        },
    ]
    if email_is_gmail_alias:
        details.append(
            {
                "label": "Catatan email",
                "value": (
                    "Domain @gmail.com ditambahkan otomatis karena email "
                    "dimasukkan sebagai username saja."
                ),
            }
        )
    staged = _stage_pending_action(
        user_id=user_id,
        user_name=user_name,
        user_email=user_email,
        role=role,
        tool_name="buat_pengguna_buyer",
        title="Konfirmasi Undangan Akun Buyer",
        summary=f"Kirim undangan akun Buyer kepada {invite_name} ({invite_email}).",
        details=details,
        payload={"name": invite_name, "email": invite_email},
    )
    pending_actions.append(staged)
    return {
        "ok": True,
        "requires_approval": True,
        "action_id": staged["id"],
        "target_user": {"name": invite_name, "email": invite_email},
        "message": (
            (
                f"Username email otomatis dilengkapi menjadi {invite_email}. "
                if email_is_gmail_alias
                else ""
            )
            + "Undangan akun Buyer disiapkan dan menunggu persetujuan Super Admin."
        ),
    }


def _stage_managed_user_action(
    *,
    identifier: str,
    action: str,
    new_status: str | None,
    user_id: str,
    user_name: str,
    user_email: str,
    role: UserRole,
    pending_actions: list[dict[str, Any]],
) -> dict[str, Any]:
    if role != UserRole.SUPERADMIN:
        raise PermissionError("Hanya Super Admin yang dapat mengelola akun.")
    if action not in {"atur_status_pengguna", "hapus_pengguna"}:
        raise ValueError("Jenis pengelolaan akun tidak valid.")

    try:
        matches = _find_managed_users(identifier)
    except ValueError as exc:
        return {"ok": False, "error": str(exc)}
    if not matches:
        return {
            "ok": False,
            "error": "Akun Buyer/Seller tidak ditemukan atau tidak dapat dikelola.",
        }
    if len(matches) > 1:
        return {
            "ok": False,
            "error": "Nama cocok dengan beberapa akun. Gunakan email atau ID akun.",
            "matches": [
                {
                    "id": str(profile.get("id") or ""),
                    "name": str(profile.get("full_name") or ""),
                    "email": str(profile.get("email") or ""),
                    "status": str(profile.get("account_status") or "ACTIVE"),
                }
                for profile in matches
            ],
        }

    profile = matches[0]
    target_id = str(profile.get("id") or "")
    target_name = str(profile.get("full_name") or "Tanpa nama")
    target_email = str(profile.get("email") or "")
    current_status = str(profile.get("account_status") or "ACTIVE").upper()
    if action == "atur_status_pengguna":
        if new_status not in {"ACTIVE", "SUSPENDED"}:
            return {
                "ok": False,
                "error": "Status harus ACTIVE atau SUSPENDED.",
            }
        if new_status == current_status:
            return {
                "ok": False,
                "error": f"Akun {target_email} sudah berstatus {current_status}.",
            }
        title = (
            "Konfirmasi Nonaktifkan Akun"
            if new_status == "SUSPENDED"
            else "Konfirmasi Aktifkan Kembali Akun"
        )
        summary = (
            f"Ubah status akun {target_name} ({target_email}) "
            f"dari {current_status} menjadi {new_status}."
        )
        details = [
            {"label": "Nama", "value": target_name},
            {"label": "Email", "value": target_email},
            {"label": "Status saat ini", "value": current_status},
            {"label": "Status baru", "value": new_status},
        ]
        payload = {"target_user_id": target_id, "new_status": new_status}
    else:
        is_buyer = profile.get("is_buyer") is True
        is_seller = profile.get("is_seller") is True
        businesses = (
            _get_managed_user_businesses(target_id) if is_seller else []
        )
        title = "Konfirmasi Hapus Permanen Pengguna"
        summary = f"Hapus permanen akun {target_name} ({target_email})."
        details = [
            {
                "label": "Jenis akun",
                "value": "Seller" if is_seller else "Buyer",
            },
            {"label": "Nama", "value": target_name},
            {"label": "Email", "value": target_email},
            {"label": "ID akun", "value": target_id},
        ]
        if is_seller:
            if businesses:
                for index, business in enumerate(businesses, start=1):
                    details.extend(
                        [
                            {
                                "label": f"Bisnis {index}",
                                "value": str(
                                    business.get("name") or "Tanpa nama"
                                ),
                            },
                            {
                                "label": f"Kategori {index}",
                                "value": str(
                                    business.get("business_category") or "-"
                                ),
                            },
                            {
                                "label": f"Alamat {index}",
                                "value": str(business.get("address") or "-"),
                            },
                            {
                                "label": f"Telepon {index}",
                                "value": str(business.get("phone") or "-"),
                            },
                        ]
                    )
            else:
                details.append(
                    {"label": "Bisnis", "value": "Tidak ada data bisnis"}
                )
        details.extend(
            [
                {
                    "label": "Dampak",
                    "value": (
                        "Bisnis, akun, produk, penawaran, pesanan, pembayaran, "
                        "dan detail transaksi terkait akan dihapus permanen"
                        if is_seller
                        else "Akun, penawaran, pesanan, pembayaran, dan "
                        "detail transaksi terkait akan dihapus permanen"
                    ),
                },
                {"label": "Tindakan", "value": "Tidak dapat dibatalkan"},
            ]
        )
        payload = {"target_user_id": target_id}

    staged = _stage_pending_action(
        user_id=user_id,
        user_name=user_name,
        user_email=user_email,
        role=role,
        tool_name=action,
        title=title,
        summary=summary,
        details=details,
        payload=payload,
    )
    pending_actions.append(staged)
    return {
        "ok": True,
        "requires_approval": True,
        "action_id": staged["id"],
        "target_user": {
            "id": target_id,
            "name": target_name,
            "email": target_email,
        },
        "new_status": new_status,
        "message": (
            "Aksi akun sudah disiapkan dan menunggu persetujuan eksplisit "
            "Super Admin."
        ),
    }


def _execute_staged_action(record: dict[str, Any]) -> tuple[dict[str, Any], str]:
    """Menjalankan mutasi database nyata setelah pengguna menekan tombol Setujui."""
    tool_name = str(record.get("tool_name") or "")
    payload = record.get("payload") or {}
    user_id = str(record.get("user_id") or "")
    user_name = str(record.get("user_name") or "")
    user_email = str(record.get("user_email") or "")
    role = UserRole(str(record.get("role") or UserRole.PEMBELI.value))

    if tool_name == "buat_pengguna_buyer":
        if role != UserRole.SUPERADMIN:
            raise PermissionError("Hanya Super Admin yang dapat menambahkan akun.")
        invite = _validate_buyer_invite(
            str(payload.get("name") or ""),
            str(payload.get("email") or ""),
        )
        invite_email = str(invite.email)
        _ensure_buyer_email_available(invite_email)
        try:
            created = supabase_service_request(
                "POST",
                "auth/v1/invite",
                payload={
                    "email": invite_email,
                    "data": {
                        "name": invite.name,
                        "full_name": invite.name,
                        "role": UserRole.PEMBELI.value,
                    },
                },
            )
        except SupabaseAPIError as exc:
            message = str(exc).lower()
            if exc.status_code in {400, 409, 422} and (
                exc.code in {"user_already_exists", "email_exists"}
                or "already registered" in message
                or "already exists" in message
            ):
                raise ValueError(
                    f"Email {invite_email} sudah terdaftar."
                ) from exc
            if (
                exc.code == "email_address_not_authorized"
                or "email address not authorized" in message
            ):
                raise ValueError(
                    "Supabase masih memakai SMTP bawaan yang hanya mengizinkan "
                    "pengiriman ke email anggota organisasi. Tambahkan penerima "
                    "sebagai anggota organisasi untuk pengujian, atau konfigurasi "
                    "SMTP khusus di Supabase agar undangan dapat dikirim ke email lain."
                ) from exc
            if (
                exc.code == "email_address_invalid"
                or ("email address" in message and "invalid" in message)
            ):
                auth_error = (
                    f"{exc.code} (HTTP {exc.status_code})"
                    if exc.code
                    else f"kode tidak diberikan (HTTP {exc.status_code})"
                )
                local_part, _, domain = invite_email.rpartition("@")
                if domain.lower() == "gmail.com" and len(local_part) < 6:
                    raise ValueError(
                        f"Supabase Auth menolak undangan ({auth_error}). Nama "
                        "Gmail sebelum @ kurang dari 6 karakter; validasi email "
                        "Auth Supabase menolak pola ini. Gunakan email lain yang "
                        "dapat menerima undangan, atau ubah pengaturan validasi "
                        "email Auth proyek jika alamat Gmail pendek itu memang aktif."
                    ) from exc
                raise ValueError(
                    f"Supabase Auth menolak undangan ({auth_error}). Periksa "
                    "alamat dan kode tersebut di Logs > Auth pada Supabase. "
                    "Error ini bukan masalah migration database."
                ) from exc
            if (
                exc.status_code >= 500
                and "database error saving new user" in message
            ):
                raise SupabaseAPIError(
                    exc.status_code,
                    {
                        "message": (
                            "Supabase Auth gagal menyimpan user undangan. "
                            "Periksa Supabase Database Logs untuk trigger "
                            "public.handle_new_auth_user dan constraints "
                            "tabel public.profiles."
                        ),
                        "code": exc.code,
                    },
                ) from exc
            raise

        invited_user = (
            created.get("user")
            if isinstance(created, dict) and isinstance(created.get("user"), dict)
            else created
        )
        if (
            not isinstance(invited_user, dict)
            or not invited_user.get("id")
            or not invited_user.get("email")
        ):
            raise RuntimeError(
                "Supabase tidak mengembalikan data undangan akun yang valid."
            )

        invited_user_id = str(invited_user["id"])
        _record_ai_audit(
            user_id=user_id,
            role=role,
            tool_name=tool_name,
            summary=(
                f"Disetujui: Undangan Buyer untuk {invite.name} "
                f"({invite_email}), id={invited_user_id}"
            ),
            requires_approval=True,
            approval_status="APPROVED",
        )
        return {
            "ok": True,
            "created_user_id": invited_user_id,
            "email": invite_email,
            "role": UserRole.PEMBELI.value,
        }, (
            f"Undangan akun Buyer untuk {invite.name} ({invite_email}) "
            "berhasil dikirim. Pengguna dapat membuat password melalui email."
        )

    bulk_action = _BULK_ACCOUNT_ACTIONS.get(tool_name)
    if bulk_action is not None:
        if role != UserRole.SUPERADMIN:
            raise PermissionError("Hanya Super Admin yang dapat mengelola akun.")

        operation = str(payload.get("bulk_operation") or "")
        if operation != bulk_action["operation"]:
            raise ValueError("Jenis aksi massal pada persetujuan tidak valid.")
        raw_target_ids = payload.get("target_user_ids")
        if not isinstance(raw_target_ids, list) or not raw_target_ids:
            raise ValueError("Daftar target aksi massal kosong atau tidak valid.")

        target_ids: list[str] = []
        for raw_target_id in raw_target_ids:
            try:
                target_ids.append(str(uuid.UUID(str(raw_target_id))))
            except (TypeError, ValueError) as exc:
                raise ValueError(
                    "ID akun pada aksi massal tidak valid."
                ) from exc
        if len(set(target_ids)) != len(target_ids):
            raise ValueError("Daftar target aksi massal berisi ID duplikat.")

        affected_count = supabase_service_request(
            "POST",
            "rest/v1/rpc/admin_manage_accounts_bulk",
            payload={
                "p_user_ids": target_ids,
                "p_operation": operation,
            },
        )
        if type(affected_count) is not int or affected_count != len(target_ids):
            raise RuntimeError(
                "Database tidak mengonfirmasi jumlah akun yang diharapkan. "
                "Periksa status akun sebelum mencoba lagi."
            )

        is_deletion = operation.startswith("delete")
        summary = (
            f"Disetujui: {tool_name} untuk {affected_count} akun "
            f"oleh {user_name or user_email}."
        )
        _record_ai_audit(
            user_id=user_id,
            role=role,
            tool_name=tool_name,
            summary=summary,
            requires_approval=True,
            approval_status="APPROVED",
        )
        action_message = (
            "dihapus permanen"
            if is_deletion
            else "diaktifkan kembali"
        )
        return {
            "ok": True,
            "affected_count": affected_count,
            "operation": operation,
        }, (
            f"Berhasil: {affected_count} akun Buyer/Seller "
            f"{action_message}."
        )

    if tool_name in {"hapus_pengguna", "atur_status_pengguna"}:
        if role != UserRole.SUPERADMIN:
            raise PermissionError("Hanya Super Admin yang dapat mengelola akun.")

        target_id = str(payload.get("target_user_id") or "")
        try:
            target_uuid = str(uuid.UUID(target_id))
        except ValueError as exc:
            raise ValueError("ID akun target tidak valid.") from exc

        profiles = supabase_service_request(
            "GET",
            "rest/v1/profiles",
            params={
                "select": (
                    "id,full_name,email,account_status,is_buyer,is_seller,"
                    "is_superadmin"
                ),
                "id": f"eq.{target_uuid}",
                "is_superadmin": "eq.false",
                "or": "(is_buyer.eq.true,is_seller.eq.true)",
                "limit": "1",
            },
        )
        if not isinstance(profiles, list) or not profiles:
            raise ValueError(
                "Akun target tidak ditemukan atau bukan akun Buyer/Seller."
            )
        target = profiles[0]
        if (
            target.get("is_superadmin") is not False
            or not target.get("is_buyer") and not target.get("is_seller")
        ):
            raise ValueError("Akun Super Admin tidak dapat dikelola melalui AI.")

        target_name = str(target.get("full_name") or "Tanpa nama")
        target_email = str(target.get("email") or "")
        if tool_name == "atur_status_pengguna":
            new_status = str(payload.get("new_status") or "").upper()
            if new_status not in {"ACTIVE", "SUSPENDED"}:
                raise ValueError("Status akun yang diminta tidak valid.")
            current_status = str(target.get("account_status") or "ACTIVE").upper()
            if current_status == new_status:
                raise ValueError(f"Akun sudah berstatus {new_status}.")
            updated = supabase_service_request(
                "PATCH",
                "rest/v1/profiles",
                params={
                    "id": f"eq.{target_uuid}",
                    "is_superadmin": "eq.false",
                    "or": "(is_buyer.eq.true,is_seller.eq.true)",
                },
                payload={"account_status": new_status},
                prefer="return=representation",
            )
            if not isinstance(updated, list) or not updated:
                raise ValueError("Status akun tidak berhasil diperbarui.")
            summary = (
                f"Disetujui: Status {target_name} ({target_email}) "
                f"{current_status} -> {new_status}"
            )
            _record_ai_audit(
                user_id=user_id,
                role=role,
                tool_name=tool_name,
                summary=summary,
                requires_approval=True,
                approval_status="APPROVED",
            )
            message = (
                f"Akun {target_name} ({target_email}) sekarang berstatus "
                f"{new_status}."
            )
            return {
                "ok": True,
                "target_user_id": target_uuid,
                "account_status": new_status,
            }, message

        supabase_service_request(
            "POST",
            "rest/v1/rpc/admin_delete_user_cascade",
            payload={"p_user_id": target_uuid},
        )
        _record_ai_audit(
            user_id=user_id,
            role=role,
            tool_name=tool_name,
            summary=(
                f"Disetujui: Hapus permanen {target_name} ({target_email}), "
                f"id={target_uuid}"
            ),
            requires_approval=True,
            approval_status="APPROVED",
        )
        return {
            "ok": True,
            "deleted_user_id": target_uuid,
        }, f"Akun {target_name} ({target_email}) berhasil dihapus permanen."

    if tool_name == "buat_permintaan_produk":
        nama_produk = str(payload.get("nama_produk") or "").strip()
        kategori = str(payload.get("kategori") or "Lainnya").strip() or "Lainnya"
        jumlah = int(payload.get("jumlah") or 1)
        lokasi = str(payload.get("lokasi") or "-").strip() or "-"
        anggaran = max(0, int(payload.get("anggaran_maksimal") or 0))

        created = supabase_service_request(
            "POST",
            "rest/v1/buyer_requests",
            payload={
                "buyer_id": user_id,
                "product_name": nama_produk,
                "category": kategori,
                "quantity": jumlah,
                "location": lokasi,
                "budget": anggaran,
                "status": "OPEN",
            },
            prefer="return=representation",
        )
        row = created[0] if isinstance(created, list) and created else {}
        request_id = str(row.get("id", ""))
        _record_ai_audit(
            user_id=user_id,
            role=role,
            tool_name=tool_name,
            summary=f"Disetujui: Buat permintaan {nama_produk} ({jumlah})",
            requires_approval=True,
            approval_status="APPROVED",
        )
        msg = (
            f"Permintaan produk '{nama_produk}' ({jumlah} unit) berhasil dibuat "
            f"dan sekarang terbuka untuk penawaran penjual."
        )
        return {"ok": True, "request_id": request_id, "status": "OPEN"}, msg

    if tool_name == "buat_pesanan_langsung":
        product_id = str(payload.get("product_id") or "").strip()
        jumlah = int(payload.get("jumlah") or 1)
        alamat_pengiriman = str(payload.get("alamat_pengiriman") or "").strip()
        nomor_hp = str(payload.get("nomor_hp") or "").strip()
        catatan = str(payload.get("catatan") or "").strip()

        prods = _safe_service_get(
            "rest/v1/products",
            {"select": "*", "id": f"eq.{product_id}", "limit": "1"},
        )
        if not prods:
            raise ValueError("Produk tidak lagi ditemukan di katalog.")
        product = prods[0]
        stock = int(float(product.get("stock") or 0))
        if stock < jumlah:
            raise ValueError(f"Stok tidak mencukupi. Stok tersedia saat ini hanya {stock}.")

        unit_price = int(float(product.get("price") or 0))
        total_price = unit_price * jumlah
        seller_id = str(product.get("seller_id") or "")
        business_id = product.get("business_id")
        if business_id is None and seller_id:
            biz = _safe_service_get(
                "rest/v1/businesses",
                {"select": "id", "owner_id": f"eq.{seller_id}", "limit": "1"},
            )
            if biz:
                business_id = biz[0].get("id")

        product_name = str(product.get("name") or "Produk")
        unit = str(product.get("unit") or "pcs").strip() or "pcs"
        shipping_address = f"{alamat_pengiriman} (HP: {nomor_hp})"

        offer_id: str | None = None
        if business_id is not None:
            created_offers = supabase_service_request(
                "POST",
                "rest/v1/offers",
                payload={
                    "product_id": product["id"],
                    "business_id": str(business_id),
                    "buyer_id": user_id,
                    "product_name": product_name,
                    "unit": unit,
                    "quantity": jumlah,
                    "unit_price": unit_price,
                    "shipping_cost": 0,
                    "total_price": total_price,
                    "status": "ACCEPTED",
                    "responded_at": datetime.now(timezone.utc).isoformat(),
                },
                prefer="return=representation",
            )
            if isinstance(created_offers, list) and created_offers:
                offer_id = str(created_offers[0]["id"])

        order_payload: dict[str, Any] = {
            "buyer_id": user_id,
            "seller_id": seller_id or None,
            "buyer_name": user_name or user_email,
            "status": "PENDING_PAYMENT",
            "product_id": product["id"],
            "product_name": product_name,
            "unit": unit,
            "quantity": jumlah,
            "unit_price": unit_price,
            "shipping_cost": 0,
            "total": total_price,
            "total_amount": total_price,
            "shipping_address": shipping_address,
            "notes": catatan,
        }
        if business_id is not None:
            order_payload["business_id"] = str(business_id)
        if offer_id is not None:
            order_payload["offer_id"] = offer_id

        created_orders = supabase_service_request(
            "POST",
            "rest/v1/orders",
            payload=order_payload,
            prefer="return=representation",
        )
        order_row = (
            created_orders[0]
            if isinstance(created_orders, list) and created_orders
            else {}
        )
        order_id = str(order_row.get("id", ""))
        if seller_id:
            create_notification(
                user_id=str(seller_id),
                recipient_role="seller",
                notif_type="order_created",
                title=f"Pesanan Baru: {product_name}",
                body=f"Pesanan baru {jumlah} {unit} total {_format_rupiah(total_price)} menunggu pembayaran.",
                entity_type="order",
                entity_id=order_id,
            )
        _record_ai_audit(
            user_id=user_id,
            role=role,
            tool_name=tool_name,
            summary=f"Disetujui: Buat pesanan {product_name} ({jumlah} {unit}) total Rp{total_price}",
            requires_approval=True,
            approval_status="APPROVED",
        )
        bank = get_seller_bank_account(seller_id) if seller_id else {}
        bank_info = ""
        if bank and bank.get("account_number"):
            bank_info = (
                f"\nRekening Penjual: {bank.get('bank_name', '-')} "
                f"{bank.get('account_number')} a.n. {bank.get('account_holder', '-')}"
            )
        msg = (
            f"Pesanan '{product_name}' ({jumlah} {unit}) berhasil dibuat!\n"
            f"Total: {_format_rupiah(total_price)}{bank_info}\n"
            "Silakan buka menu Pesanan Saya untuk upload bukti transfer."
        )
        return {
            "ok": True,
            "order_id": order_id,
            "product_name": product_name,
            "quantity": jumlah,
            "unit": unit,
            "total": total_price,
            "status": "PENDING_PAYMENT",
            "rekening_penjual": bank,
        }, msg

    if tool_name == "kirim_penawaran_ke_pembeli":
        request_id = str(payload.get("request_id") or "").strip()
        harga_satuan = int(payload.get("harga_satuan") or 0)
        jumlah = int(payload.get("jumlah") or 1)
        pesan = str(payload.get("pesan") or "").strip()
        resolved_product_id = payload.get("product_id") or None

        offer_timeout_seconds = int(payload.get("offer_timeout_seconds") or 300)
        expires_at = (
            datetime.now(timezone.utc) + timedelta(seconds=offer_timeout_seconds)
        ).isoformat()
        created = supabase_service_request(
            "POST",
            "rest/v1/seller_offers",
            payload={
                "request_id": request_id,
                "seller_id": user_id,
                "product_id": resolved_product_id,
                "offered_price": harga_satuan,
                "offered_quantity": jumlah,
                "message": pesan,
                "status": "PENDING",
                "expires_at": expires_at,
            },
            prefer="return=representation",
        )
        row = created[0] if isinstance(created, list) and created else {}
        offer_id = str(row.get("id", ""))
        try:
            req_rows = supabase_service_request(
                "GET",
                "rest/v1/buyer_requests",
                params={"select": "buyer_id,product_name", "id": f"eq.{request_id}", "limit": "1"},
            )
            if isinstance(req_rows, list) and req_rows:
                b_id = str(req_rows[0].get("buyer_id") or "").strip()
                p_name = str(req_rows[0].get("product_name") or "produk").strip()
                if b_id:
                    create_notification(
                        user_id=b_id,
                        recipient_role="buyer",
                        notif_type="offer_received",
                        title=f"Penawaran Masuk: {p_name}",
                        body=f"Penjual menawarkan {_format_rupiah(harga_satuan)} x {jumlah} (berlaku {offer_timeout_seconds // 60} menit).",
                        entity_type="offer",
                        entity_id=offer_id,
                    )
        except (SupabaseAPIError, RuntimeError):
            pass
        _record_ai_audit(
            user_id=user_id,
            role=role,
            tool_name=tool_name,
            summary=f"Disetujui: Kirim penawaran Rp{harga_satuan} x {jumlah} untuk request {request_id}",
            requires_approval=True,
            approval_status="APPROVED",
        )
        msg = (
            f"Penawaran sebesar {_format_rupiah(harga_satuan)} x {jumlah} berhasil dikirim ke pembeli "
            f"(berlaku {offer_timeout_seconds} detik)."
        )
        return {
            "ok": True,
            "offer_id": offer_id,
            "status": "PENDING",
            "expires_in_seconds": offer_timeout_seconds,
        }, msg

    if tool_name == "kirim_penawaran_langsung_ke_pembeli":
        buyer_id = str(payload.get("buyer_id") or "").strip()
        buyer_name = str(payload.get("buyer_name") or "Pembeli").strip()
        product_id = str(payload.get("product_id") or "").strip()
        product_name = str(payload.get("product_name") or "Produk").strip()
        category = str(payload.get("category") or "Lainnya").strip() or "Lainnya"
        location = str(payload.get("location") or "-").strip() or "-"
        unit = str(payload.get("unit") or "pcs").strip() or "pcs"
        harga_satuan = int(payload.get("harga_satuan") or 0)
        jumlah = int(payload.get("jumlah") or 1)
        pesan = str(payload.get("pesan") or "").strip()

        created_req = supabase_service_request(
            "POST",
            "rest/v1/buyer_requests",
            payload={
                "buyer_id": buyer_id,
                "product_name": product_name,
                "category": category,
                "quantity": jumlah,
                "location": location,
                "budget": harga_satuan * jumlah,
                "status": "MATCHED",
            },
            prefer="return=representation",
        )
        req_row = (
            created_req[0] if isinstance(created_req, list) and created_req else {}
        )
        request_id = str(req_row.get("id") or "")
        if not request_id:
            raise ValueError("Gagal membuat tautan penawaran untuk pembeli.")

        expires_at = (datetime.now(timezone.utc) + timedelta(minutes=5)).isoformat()
        created_offer = supabase_service_request(
            "POST",
            "rest/v1/seller_offers",
            payload={
                "request_id": request_id,
                "seller_id": user_id,
                "product_id": product_id,
                "offered_price": harga_satuan,
                "offered_quantity": jumlah,
                "message": pesan or f"Penawaran langsung dari toko untuk produk {product_name}.",
                "status": "PENDING",
                "expires_at": expires_at,
            },
            prefer="return=representation",
        )
        offer_row = (
            created_offer[0]
            if isinstance(created_offer, list) and created_offer
            else {}
        )
        offer_id = str(offer_row.get("id") or "")
        if buyer_id:
            create_notification(
                user_id=buyer_id,
                recipient_role="buyer",
                notif_type="offer_received",
                title=f"Penawaran Masuk: {product_name}",
                body=f"Penjual menawarkan {_format_rupiah(harga_satuan)} x {jumlah} (berlaku 5 menit).",
                entity_type="offer",
                entity_id=offer_id,
            )
        _record_ai_audit(
            user_id=user_id,
            role=role,
            tool_name=tool_name,
            summary=(
                f"Disetujui: Kirim penawaran langsung {product_name} "
                f"({_format_rupiah(harga_satuan)} x {jumlah} {unit}) ke {buyer_name}"
            ),
            requires_approval=True,
            approval_status="APPROVED",
        )
        msg = (
            f"Penawaran langsung '{product_name}' ({jumlah} {unit} x "
            f"{_format_rupiah(harga_satuan)}) berhasil dikirim ke {buyer_name}! "
            "Penawaran ini langsung muncul di menu Penawaran Masuk pembeli (berlaku 5 menit)."
        )
        return {
            "ok": True,
            "offer_id": offer_id,
            "request_id": request_id,
            "buyer_name": buyer_name,
            "status": "PENDING",
            "expires_in_minutes": 5,
        }, msg

    if tool_name == "ubah_stok_produk":
        product_id = str(payload.get("product_id") or "").strip()
        stok_baru = int(payload.get("stok_baru") or 0)
        product_name = str(payload.get("product_name") or "Produk")
        unit = str(payload.get("unit") or "pcs")

        supabase_service_request(
            "PATCH",
            "rest/v1/products",
            params={"id": f"eq.{product_id}", "seller_id": f"eq.{user_id}"},
            payload={"stock": stok_baru},
        )
        _record_ai_audit(
            user_id=user_id,
            role=role,
            tool_name=tool_name,
            summary=f"Disetujui: Ubah stok {product_name} menjadi {stok_baru}",
            requires_approval=True,
            approval_status="APPROVED",
        )
        msg = f"Stok produk '{product_name}' berhasil diperbarui menjadi {stok_baru} {unit}."
        return {"ok": True, "product_name": product_name, "stock": stok_baru}, msg

    if tool_name == "ubah_harga_produk":
        product_id = str(payload.get("product_id") or "").strip()
        product_name = str(payload.get("product_name") or "Produk")
        unit = str(payload.get("unit") or "pcs")
        patch_payload: dict[str, Any] = {}
        if payload.get("harga_baru") is not None:
            patch_payload["price"] = int(payload["harga_baru"])
        if payload.get("harga_minimum_baru") is not None:
            patch_payload["min_price"] = int(payload["harga_minimum_baru"])
        if not patch_payload:
            raise ValueError("Tidak ada perubahan harga untuk disimpan.")

        supabase_service_request(
            "PATCH",
            "rest/v1/products",
            params={"id": f"eq.{product_id}", "seller_id": f"eq.{user_id}"},
            payload=patch_payload,
        )
        parts: list[str] = []
        if "price" in patch_payload:
            parts.append(f"harga jual {_format_rupiah(patch_payload['price'])}/{unit}")
        if "min_price" in patch_payload:
            parts.append(
                f"harga minimum {_format_rupiah(patch_payload['min_price'])}/{unit}"
            )
        summary_text = ", ".join(parts)
        _record_ai_audit(
            user_id=user_id,
            role=role,
            tool_name=tool_name,
            summary=f"Disetujui: Ubah harga {product_name} ({summary_text})",
            requires_approval=True,
            approval_status="APPROVED",
        )
        msg = f"Harga produk '{product_name}' berhasil diperbarui ({summary_text})."
        return {
            "ok": True,
            "product_name": product_name,
            **patch_payload,
        }, msg

    if tool_name == "proses_pengajuan_seller":
        application_id = str(payload.get("application_id") or "").strip()
        new_status = str(payload.get("new_status") or "").strip().upper()

        updated = supabase_service_request(
            "PATCH",
            "rest/v1/seller_applications",
            params={"id": f"eq.{application_id}"},
            payload={"status": new_status},
            prefer="return=representation",
        )
        if not isinstance(updated, list) or not updated:
            raise ValueError("Pengajuan seller tidak ditemukan.")
        applicant_id = updated[0].get("user_id")
        business_name = str(updated[0].get("business_name") or "Usaha")
        if new_status == "APPROVED" and applicant_id:
            supabase_service_request(
                "PATCH",
                "rest/v1/profiles",
                params={"id": f"eq.{applicant_id}"},
                payload={"is_seller": True},
            )
        _record_ai_audit(
            user_id=user_id,
            role=role,
            tool_name=tool_name,
            summary=f"Disetujui: Pengajuan {application_id} ({business_name}) -> {new_status}",
            requires_approval=True,
            approval_status="APPROVED",
        )
        status_label = "DISETUJUI (APPROVED)" if new_status == "APPROVED" else "DITOLAK (REJECTED)"
        msg = f"Pengajuan penjual '{business_name}' berhasil diproses menjadi {status_label}."
        return {
            "ok": True,
            "application_id": application_id,
            "status": new_status,
            "business_name": business_name,
        }, msg

    raise ValueError(f"Jenis aksi '{tool_name}' tidak dikenali.")


def resolve_ai_action(
    *,
    action_id: str,
    decision: str,
    user_id: str,
    role: UserRole,
) -> dict[str, Any]:
    store = _load_pending_actions()
    record = store.get(action_id)
    if not record:
        raise LookupError("Aksi persetujuan tidak ditemukan atau sudah kedaluwarsa.")

    if str(record.get("user_id")) != user_id or str(record.get("role")) != role.value:
        raise PermissionError("Anda tidak berhak memproses aksi milik pengguna lain.")

    current_status = str(record.get("status") or "PENDING").upper()
    if current_status != "PENDING":
        raise ValueError(f"Aksi ini sudah diproses sebelumnya (status: {current_status}).")

    expires_raw = str(record.get("expires_at") or "")
    try:
        if datetime.now(timezone.utc) > datetime.fromisoformat(expires_raw):
            record["status"] = "EXPIRED"
            store[action_id] = record
            _save_pending_actions(store)
            raise ValueError("Batas waktu persetujuan aksi ini sudah habis. Silakan minta AI menyiapkan ulang.")
    except ValueError as exc:
        if "Batas waktu" in str(exc):
            raise

    dec = decision.strip().lower()
    if dec == "reject":
        record["status"] = "REJECTED"
        record["resolved_at"] = datetime.now(timezone.utc).isoformat()
        store[action_id] = record
        _save_pending_actions(store)
        _record_ai_audit(
            user_id=user_id,
            role=role,
            tool_name=str(record.get("tool_name") or "unknown"),
            summary=f"[REJECTED_BY_USER] {record.get('summary')}",
            requires_approval=True,
            approval_status="REJECTED",
        )
        return {
            "ok": True,
            "action_id": action_id,
            "status": "REJECTED",
            "message": "Aksi dibatalkan oleh pengguna. Tidak ada perubahan pada database.",
        }

    if dec != "approve":
        raise ValueError("Keputusan harus 'approve' atau 'reject'.")

    result, message = _execute_staged_action(record)
    record["status"] = "APPROVED"
    record["resolved_at"] = datetime.now(timezone.utc).isoformat()
    store[action_id] = record
    _save_pending_actions(store)

    return {
        "ok": True,
        "action_id": action_id,
        "status": "APPROVED",
        "message": message,
        "result": result,
    }


def run_ai_chat(
    *,
    message: str,
    history: list[dict[str, str]],
    user_id: str,
    user_name: str,
    user_email: str,
    role: UserRole,
) -> dict[str, Any]:
    policy = get_ai_policy_for_user(user_id=user_id, role=role)
    ensure_ai_policy_enabled(policy, role)
    if not settings.gemini_api_key.strip():
        raise RuntimeError(
            "GEMINI_API_KEY belum dikonfigurasi di backend/.env."
        )

    tools_used: list[str] = []
    pending_actions: list[dict[str, Any]] = []
    chat_targets: list[dict[str, Any]] = []
    seen_chat_keys: set[tuple[str, str]] = set()

    def _add_chat_target(
        *,
        label: str,
        role_target: str,
        seller_id: str = "",
        buyer_id: str = "",
        product_id: str = "",
        product_name: str = "",
        product_price: int = 0,
        store_name: str = "",
        buyer_name: str = "",
    ) -> None:
        if len(chat_targets) >= 5:
            return
        peer = seller_id if role_target == "penjual" else buyer_id
        if not peer or peer == user_id:
            return
        key = (peer, product_id or product_name)
        if key in seen_chat_keys:
            return
        seen_chat_keys.add(key)
        chat_targets.append(
            {
                "label": label,
                "role_target": role_target,
                "seller_id": seller_id,
                "buyer_id": buyer_id,
                "product_id": product_id,
                "product_name": product_name,
                "product_price": int(product_price or 0),
                "store_name": store_name,
                "buyer_name": buyer_name,
            }
        )

    # ------------------------------------------------------------------
    # Tools khusus PEMBELI (user_id dikunci dari token login)
    # ------------------------------------------------------------------
    def cari_produk(
        kata_kunci: str = "",
        kategori: str = "",
        lokasi: str = "",
        maks_harga: int = 0,
        mulai_dari: int = 0,
        jumlah: int = 20,
    ) -> dict[str, Any]:
        """Cari produk; Super Admin dapat membaca semua kolom dan menelusuri hasil per halaman."""
        tools_used.append("cari_produk")

        if role == UserRole.SUPERADMIN:
            return _search_admin_products(
                kata_kunci=kata_kunci,
                kategori=kategori,
                lokasi=lokasi,
                maks_harga=maks_harga,
                mulai_dari=mulai_dari,
                jumlah=jumlah,
            )

        rows = _safe_service_get(
            "rest/v1/products",
            {"select": "*", "order": "created_at.desc", "limit": "50"},
        )
        kw = kata_kunci.strip().lower()
        cat = kategori.strip().lower()
        loc = lokasi.strip().lower()

        seller_ids = sorted(
            {
                str(p.get("seller_id")).strip()
                for p in rows
                if p.get("seller_id")
            }
        )
        seller_names: dict[str, str] = {}
        business_names: dict[str, str] = {}
        if seller_ids:
            in_clause = f"in.({','.join(seller_ids)})"
            for prof in _safe_service_get(
                "rest/v1/profiles",
                {"select": "id,full_name,email", "id": in_clause},
            ):
                pid = str(prof.get("id") or "")
                if pid:
                    seller_names[pid] = str(
                        prof.get("full_name") or prof.get("email") or ""
                    ).strip()
            for biz in _safe_service_get(
                "rest/v1/businesses",
                {"select": "owner_id,name", "owner_id": in_clause},
            ):
                oid = str(biz.get("owner_id") or "")
                if oid and biz.get("name"):
                    business_names[oid] = str(biz.get("name")).strip()

        matched: list[dict[str, Any]] = []
        for p in rows:
            if p.get("is_active") is False or str(p.get("status", "")).upper() == "INACTIVE":
                continue
            name = str(p.get("name") or "")
            p_cat = str(p.get("category") or "")
            p_loc = str(p.get("location") or "")
            desc = str(p.get("description") or "")
            price = int(float(p.get("price") or 0))
            sid = str(p.get("seller_id") or "")
            seller_name = seller_names.get(sid) or ""
            business_name = business_names.get(sid) or ""

            if kw and kw not in f"{name} {p_cat} {p_loc} {desc} {seller_name} {business_name}".lower():
                continue
            if cat and cat not in p_cat.lower():
                continue
            if loc and loc not in p_loc.lower():
                continue
            if maks_harga > 0 and price > maks_harga:
                continue

            matched.append(
                {
                    "id": str(p.get("id")),
                    "name": name,
                    "price": price,
                    "unit": p.get("unit") or "pcs",
                    "stock": int(float(p.get("stock") or 0)),
                    "category": p_cat,
                    "location": p_loc,
                    "quality": p.get("quality"),
                    "seller_id": sid or None,
                    "seller_name": seller_name or None,
                    "business_name": business_name or None,
                }
            )
            if sid and sid != user_id:
                toko = business_name or seller_name or "Penjual"
                _add_chat_target(
                    label=f"Chat {toko} • {name}" if name else f"Chat {toko}",
                    role_target="penjual",
                    seller_id=sid,
                    product_id=str(p.get("id")),
                    product_name=name,
                    product_price=price,
                    store_name=toko,
                )
        return {"total": len(matched), "products": matched[:15]}

    def lihat_pesanan_saya(status: str = "") -> dict[str, Any]:
        """Melihat daftar pesanan milik pembeli yang sedang login."""
        tools_used.append("lihat_pesanan_saya")
        rows = _safe_service_get(
            "rest/v1/orders",
            {
                "select": "*",
                "buyer_id": f"eq.{user_id}",
                "order": "created_at.desc",
                "limit": "20",
            },
        )
        st = status.strip().lower()
        items = []
        for o in rows:
            raw_status = str(o.get("status") or "")
            if st and st not in raw_status.lower():
                continue
            items.append(
                {
                    "id": str(o.get("id")),
                    "product_name": o.get("product_name") or "-",
                    "quantity": o.get("quantity") or 1,
                    "total": int(float(o.get("total") or o.get("total_amount") or 0)),
                    "status": raw_status,
                    "courier": o.get("courier"),
                    "tracking_number": o.get("tracking_number"),
                }
            )
        return {"total": len(items), "orders": items}

    def lihat_permintaan_saya() -> dict[str, Any]:
        """Melihat daftar permintaan produk (buyer_requests) milik pembeli yang sedang login."""
        tools_used.append("lihat_permintaan_saya")
        rows = _safe_service_get(
            "rest/v1/buyer_requests",
            {
                "select": "id,product_name,category,quantity,location,budget,status,created_at",
                "buyer_id": f"eq.{user_id}",
                "order": "created_at.desc",
                "limit": "15",
            },
        )
        return {"total": len(rows), "requests": rows}

    def buat_permintaan_produk(
        nama_produk: str,
        kategori: str = "Lainnya",
        jumlah: int = 1,
        lokasi: str = "",
        anggaran_maksimal: int = 0,
    ) -> dict[str, Any]:
        """Menyiapkan draft permintaan produk baru di tabel buyer_requests yang memerlukan persetujuan pengguna (Human-in-the-Loop) sebelum disimpan."""
        tools_used.append("buat_permintaan_produk")
        if not nama_produk.strip():
            return {"ok": False, "error": "Nama produk wajib diisi."}
        if jumlah < 1:
            return {"ok": False, "error": "Jumlah minimal 1."}

        staged = _stage_pending_action(
            user_id=user_id,
            user_name=user_name,
            user_email=user_email,
            role=role,
            tool_name="buat_permintaan_produk",
            title="Konfirmasi Permintaan Produk",
            summary=f"Buat permintaan '{nama_produk.strip()}' sebanyak {jumlah} unit.",
            details=[
                {"label": "Produk", "value": nama_produk.strip()},
                {"label": "Kategori", "value": kategori.strip() or "Lainnya"},
                {"label": "Jumlah", "value": str(jumlah)},
                {"label": "Lokasi", "value": lokasi.strip() or "-"},
                {
                    "label": "Anggaran Maksimal",
                    "value": _format_rupiah(max(0, anggaran_maksimal))
                    if anggaran_maksimal > 0
                    else "Fleksibel",
                },
            ],
            payload={
                "nama_produk": nama_produk.strip(),
                "kategori": kategori.strip() or "Lainnya",
                "jumlah": jumlah,
                "lokasi": lokasi.strip() or "-",
                "anggaran_maksimal": max(0, anggaran_maksimal),
            },
        )
        pending_actions.append(staged)
        return {
            "ok": True,
            "requires_approval": True,
            "action_id": staged["id"],
            "message": "Draft permintaan produk sudah disiapkan dan menunggu persetujuan pengguna lewat tombol Setujui / Tolak.",
        }

    def buat_pesanan_langsung(
        product_id: str,
        jumlah: int,
        alamat_pengiriman: str,
        nomor_hp: str,
        catatan: str = "",
    ) -> dict[str, Any]:
        """Menyiapkan draft pesanan baru di tabel orders setelah memvalidasi stok produk. Memerlukan persetujuan pengguna (Human-in-the-Loop) sebelum dieksekusi permanen. Wajib minta alamat_pengiriman dan nomor_hp dulu jika pembeli belum menyebutkannya."""
        tools_used.append("buat_pesanan_langsung")
        if jumlah < 1:
            return {"ok": False, "error": "Jumlah pembelian minimal 1."}
        if not alamat_pengiriman.strip() or not nomor_hp.strip():
            return {
                "ok": False,
                "error": "Alamat pengiriman dan nomor HP wajib diisi sebelum membuat pesanan.",
            }

        prods = _safe_service_get(
            "rest/v1/products",
            {"select": "*", "id": f"eq.{product_id.strip()}", "limit": "1"},
        )
        if not prods:
            return {"ok": False, "error": "Produk tidak ditemukan."}

        product = prods[0]
        stock = int(float(product.get("stock") or 0))
        if stock < jumlah:
            return {
                "ok": False,
                "error": f"Stok tidak mencukupi. Stok tersedia hanya {stock}.",
            }

        unit_price = int(float(product.get("price") or 0))
        total_price = unit_price * jumlah
        product_name = str(product.get("name") or "Produk")
        unit = str(product.get("unit") or "pcs").strip() or "pcs"

        details = [
            {"label": "Produk", "value": product_name},
            {"label": "Jumlah", "value": f"{jumlah} {unit}"},
            {"label": "Harga Satuan", "value": _format_rupiah(unit_price)},
            {"label": "Total Bayar", "value": _format_rupiah(total_price)},
            {"label": "Alamat", "value": alamat_pengiriman.strip()},
            {"label": "No. HP", "value": nomor_hp.strip()},
        ]
        if catatan.strip():
            details.append({"label": "Catatan", "value": catatan.strip()})

        staged = _stage_pending_action(
            user_id=user_id,
            user_name=user_name,
            user_email=user_email,
            role=role,
            tool_name="buat_pesanan_langsung",
            title="Konfirmasi Pembuatan Pesanan",
            summary=f"Buat pesanan {product_name} ({jumlah} {unit}) senilai {_format_rupiah(total_price)}.",
            details=details,
            payload={
                "product_id": str(product["id"]),
                "jumlah": jumlah,
                "alamat_pengiriman": alamat_pengiriman.strip(),
                "nomor_hp": nomor_hp.strip(),
                "catatan": catatan.strip(),
            },
        )
        pending_actions.append(staged)
        return {
            "ok": True,
            "requires_approval": True,
            "action_id": staged["id"],
            "product_name": product_name,
            "quantity": jumlah,
            "unit": unit,
            "total": total_price,
            "message": "Draft pesanan sudah disiapkan dan menunggu persetujuan pengguna lewat tombol Setujui / Tolak.",
        }

    # ------------------------------------------------------------------
    # Tools khusus PENJUAL (dibatasi ke produk & pesanan milik seller ini)
    # ------------------------------------------------------------------
    def lihat_produk_toko_saya() -> dict[str, Any]:
        """Melihat daftar produk dan stok milik toko penjual yang sedang login."""
        tools_used.append("lihat_produk_toko_saya")
        rows = _safe_service_get(
            "rest/v1/products",
            {
                "select": "*",
                "seller_id": f"eq.{user_id}",
                "order": "created_at.desc",
                "limit": "30",
            },
        )
        items = [
            {
                "id": str(p.get("id")),
                "name": p.get("name"),
                "price": int(float(p.get("price") or 0)),
                "min_price": p.get("min_price"),
                "stock": int(float(p.get("stock") or 0)),
                "unit": p.get("unit") or "pcs",
                "category": p.get("category"),
                "location": p.get("location"),
                "status": p.get("status"),
            }
            for p in rows
        ]
        return {"total": len(items), "products": items}

    def lihat_pesanan_masuk_toko(status: str = "") -> dict[str, Any]:
        """Melihat daftar pesanan masuk untuk toko penjual yang sedang login."""
        tools_used.append("lihat_pesanan_masuk_toko")
        rows = _safe_service_get(
            "rest/v1/orders",
            {
                "select": "*",
                "seller_id": f"eq.{user_id}",
                "order": "created_at.desc",
                "limit": "20",
            },
        )
        st = status.strip().lower()
        items = []
        for o in rows:
            raw_status = str(o.get("status") or "")
            if st and st not in raw_status.lower():
                continue
            items.append(
                {
                    "id": str(o.get("id")),
                    "buyer_name": o.get("buyer_name") or "-",
                    "product_name": o.get("product_name") or "-",
                    "quantity": o.get("quantity") or 1,
                    "total": int(float(o.get("total") or o.get("total_amount") or 0)),
                    "status": raw_status,
                    "shipping_address": o.get("shipping_address"),
                    "tracking_number": o.get("tracking_number"),
                }
            )
        return {"total": len(items), "orders": items}

    def lihat_permintaan_pembeli_terbuka() -> dict[str, Any]:
        """Melihat daftar permintaan pembeli yang masih terbuka (OPEN) untuk dicarikan kecocokan."""
        tools_used.append("lihat_permintaan_pembeli_terbuka")
        rows = _safe_service_get(
            "rest/v1/buyer_requests",
            {
                "select": "id,product_name,category,quantity,location,budget,status,created_at",
                "status": "in.(OPEN,MATCHED,NEGOTIATING)",
                "order": "created_at.desc",
                "limit": "20",
            },
        )
        return {"total": len(rows), "buyer_requests": rows}

    def cari_calon_pembeli(kata_kunci_produk: str = "") -> dict[str, Any]:
        """Mencari daftar calon pembeli potensial dari 3 sumber: permintaan pembeli terbuka (buyer_requests), riwayat pelanggan yang pernah belanja (orders), dan daftar pembeli aktif terdaftar (profiles). Gunakan tool ini saat penjual ingin mencari pembeli untuk produknya."""
        tools_used.append("cari_calon_pembeli")
        kw = kata_kunci_produk.strip().lower()

        # 1. Permintaan pembeli terbuka
        open_reqs = _safe_service_get(
            "rest/v1/buyer_requests",
            {
                "select": "id,buyer_id,product_name,category,quantity,location,budget,status,created_at",
                "status": "in.(OPEN,MATCHED,NEGOTIATING)",
                "order": "created_at.desc",
                "limit": "20",
            },
        )
        matched_reqs = [
            r
            for r in open_reqs
            if not kw
            or kw
            in f"{r.get('product_name') or ''} {r.get('category') or ''} {r.get('location') or ''}".lower()
        ]

        # 2. Riwayat pembeli yang pernah bertransaksi (repeat customers / leads)
        order_rows = _safe_service_get(
            "rest/v1/orders",
            {
                "select": "buyer_id,buyer_name,product_name,quantity,total,total_amount,shipping_address,status,created_at",
                "order": "created_at.desc",
                "limit": "60",
            },
        )
        buyers_from_orders: dict[str, dict[str, Any]] = {}
        for o in order_rows:
            bid = str(o.get("buyer_id") or "").strip()
            if not bid:
                continue
            pname = str(o.get("product_name") or "").strip()
            entry = buyers_from_orders.setdefault(
                bid,
                {
                    "buyer_id": bid,
                    "nama_pembeli": str(o.get("buyer_name") or "Pembeli").strip(),
                    "jumlah_transaksi": 0,
                    "produk_pernah_dibeli": [],
                    "lokasi_terakhir": str(o.get("shipping_address") or "-").strip(),
                },
            )
            entry["jumlah_transaksi"] += 1
            if pname and pname not in entry["produk_pernah_dibeli"]:
                entry["produk_pernah_dibeli"].append(pname)

        past_buyers = list(buyers_from_orders.values())
        if kw:
            prioritized = [
                b
                for b in past_buyers
                if kw in " ".join(b["produk_pernah_dibeli"]).lower()
            ]
            others = [b for b in past_buyers if b not in prioritized]
            past_buyers = prioritized + others

        # 3. Daftar pembeli aktif terdaftar di platform
        profile_rows = _safe_service_get(
            "rest/v1/profiles",
            {
                "select": "id,full_name,phone,account_status",
                "is_buyer": "eq.true",
                "is_superadmin": "eq.false",
                "account_status": "eq.ACTIVE",
                "order": "created_at.desc",
                "limit": "25",
            },
        )
        active_buyers = []
        for prof in profile_rows:
            pid = str(prof.get("id") or "")
            if not pid or pid == user_id:
                continue
            active_buyers.append(
                {
                    "buyer_id": pid,
                    "nama": str(prof.get("full_name") or "Pembeli").strip(),
                    "phone": str(prof.get("phone") or "-").strip() or "-",
                    "pernah_transaksi": pid in buyers_from_orders,
                }
            )
        for req in matched_reqs[:3]:
            bid = str(req.get("buyer_id") or "").strip()
            bname = str(req.get("buyer_name") or "Pembeli").strip()
            pname = str(req.get("product_name") or "").strip()
            if bid:
                _add_chat_target(
                    label=f"Chat {bname}" + (f" • {pname}" if pname else ""),
                    role_target="pembeli",
                    buyer_id=bid,
                    buyer_name=bname,
                    product_name=pname,
                )
        for b in past_buyers[:3]:
            bid = str(b.get("buyer_id") or "").strip()
            bname = str(b.get("nama_pembeli") or "Pembeli").strip()
            if bid:
                _add_chat_target(
                    label=f"Chat {bname}",
                    role_target="pembeli",
                    buyer_id=bid,
                    buyer_name=bname,
                )
        for ab in active_buyers[:3]:
            bid = str(ab.get("buyer_id") or "").strip()
            bname = str(ab.get("nama") or "Pembeli").strip()
            if bid:
                _add_chat_target(
                    label=f"Chat {bname}",
                    role_target="pembeli",
                    buyer_id=bid,
                    buyer_name=bname,
                )

        return {
            "permintaan_terbuka": matched_reqs[:10],
            "total_permintaan_terbuka": len(matched_reqs),
            "pembeli_dari_riwayat_pesanan": past_buyers[:10],
            "total_pembeli_riwayat": len(past_buyers),
            "pembeli_aktif_terdaftar": active_buyers[:15],
            "total_pembeli_aktif": len(active_buyers),
        }

    def kirim_penawaran_ke_pembeli(
        request_id: str,
        harga_satuan: int,
        jumlah: int,
        pesan: str = "",
        product_id: str = "",
    ) -> dict[str, Any]:
        """Menyiapkan draft penawaran harga sesuai batas waktu kebijakan ke permintaan pembeli. Memvalidasi kebijakan penjualan dan harga minimum, serta memerlukan persetujuan penjual sebelum dikirim."""
        tools_used.append("kirim_penawaran_ke_pembeli")
        if harga_satuan <= 0 or jumlah < 1:
            return {"ok": False, "error": "Harga satuan harus > 0 dan jumlah minimal 1."}

        reqs = _safe_service_get(
            "rest/v1/buyer_requests",
            {
                "select": "id,product_name,status,location",
                "id": f"eq.{request_id.strip()}",
                "limit": "1",
            },
        )
        if not reqs:
            return {"ok": False, "error": "Permintaan pembeli tidak ditemukan."}
        if str(reqs[0].get("status") or "").upper() not in {"OPEN", "MATCHED", "NEGOTIATING"}:
            return {"ok": False, "error": "Permintaan pembeli sudah ditutup."}
        region_error = _seller_offer_region_error(
            policy=policy,
            location=str(reqs[0].get("location") or ""),
        )
        if region_error:
            return {"ok": False, "error": region_error}

        resolved_product_id: str | None = None
        product: dict[str, Any] | None = None
        if product_id.strip():
            prods = _safe_service_get(
                "rest/v1/products",
                {
                    "select": "id,name,min_price,price,stock,seller_id,business_id",
                    "id": f"eq.{product_id.strip()}",
                    "seller_id": f"eq.{user_id}",
                    "limit": "1",
                },
            )
            if not prods:
                return {"ok": False, "error": "Produk bukan milik toko Anda."}
            product = prods[0]
            resolved_product_id = str(product["id"])
        price_error = _seller_offer_price_error(
            policy=policy,
            offer_price=harga_satuan,
            product=product,
        )
        if price_error:
            return {"ok": False, "error": price_error}

        req_name = str(reqs[0].get("product_name") or "Permintaan Pembeli")
        offer_timeout_seconds = int(policy.get("offer_timeout_seconds") or 300)
        total_offer = harga_satuan * jumlah
        details = [
            {"label": "Permintaan", "value": req_name},
            {"label": "Harga Satuan", "value": _format_rupiah(harga_satuan)},
            {"label": "Jumlah", "value": str(jumlah)},
            {"label": "Total Penawaran", "value": _format_rupiah(total_offer)},
            {"label": "Masa Berlaku", "value": f"{offer_timeout_seconds} detik"},
        ]
        if pesan.strip():
            details.append({"label": "Pesan", "value": pesan.strip()})

        staged = _stage_pending_action(
            user_id=user_id,
            user_name=user_name,
            user_email=user_email,
            role=role,
            tool_name="kirim_penawaran_ke_pembeli",
            title="Konfirmasi Kirim Penawaran",
            summary=f"Kirim penawaran {_format_rupiah(harga_satuan)} x {jumlah} untuk '{req_name}'.",
            details=details,
            payload={
                "request_id": request_id.strip(),
                "harga_satuan": harga_satuan,
                "jumlah": jumlah,
                "pesan": pesan.strip(),
                "product_id": resolved_product_id,
                "offer_timeout_seconds": offer_timeout_seconds,
            },
        )
        pending_actions.append(staged)
        return {
            "ok": True,
            "requires_approval": True,
            "action_id": staged["id"],
            "message": "Draft penawaran sudah disiapkan dan menunggu persetujuan penjual lewat tombol Setujui / Tolak.",
        }

    def kirim_penawaran_langsung_ke_pembeli(
        buyer_id: str,
        product_id: str,
        harga_satuan: int,
        jumlah: int,
        pesan: str = "",
    ) -> dict[str, Any]:
        """Menyiapkan draft penawaran langsung dari penjual ke pembeli tertentu (tanpa menunggu pembeli membuat permintaan terlebih dahulu). Penawaran akan langsung masuk ke menu Penawaran Masuk pembeli (timer 5 menit). Memvalidasi stok & harga minimum, dan memerlukan persetujuan penjual (Human-in-the-Loop) sebelum dikirim."""
        tools_used.append("kirim_penawaran_langsung_ke_pembeli")
        if harga_satuan <= 0 or jumlah < 1:
            return {"ok": False, "error": "Harga satuan harus > 0 dan jumlah minimal 1."}

        buyers = _safe_service_get(
            "rest/v1/profiles",
            {
                "select": "id,full_name,email,is_buyer",
                "id": f"eq.{buyer_id.strip()}",
                "limit": "1",
            },
        )
        if not buyers:
            return {"ok": False, "error": "Akun pembeli tidak ditemukan."}
        buyer_name = str(
            buyers[0].get("full_name") or buyers[0].get("email") or "Pembeli"
        ).strip()

        prods = _safe_service_get(
            "rest/v1/products",
            {
                "select": "id,name,category,location,unit,price,min_price,stock,seller_id",
                "id": f"eq.{product_id.strip()}",
                "seller_id": f"eq.{user_id}",
                "limit": "1",
            },
        )
        if not prods:
            return {"ok": False, "error": "Produk tidak ditemukan atau bukan milik toko Anda."}

        prod = prods[0]
        stock = int(float(prod.get("stock") or 0))
        if stock < jumlah:
            return {
                "ok": False,
                "error": f"Stok tidak mencukupi. Stok tersedia hanya {stock}.",
            }
        min_price = prod.get("min_price")
        if min_price is not None and harga_satuan < int(float(min_price)):
            return {
                "ok": False,
                "error": (
                    f"Harga penawaran {_format_rupiah(harga_satuan)} di bawah "
                    f"harga minimum produk ({_format_rupiah(int(float(min_price)))})."
                ),
            }

        product_name = str(prod.get("name") or "Produk").strip()
        unit = str(prod.get("unit") or "pcs").strip() or "pcs"
        total_offer = harga_satuan * jumlah
        details = [
            {"label": "Pembeli Tujuan", "value": buyer_name},
            {"label": "Produk", "value": product_name},
            {"label": "Harga Penawaran", "value": f"{_format_rupiah(harga_satuan)}/{unit}"},
            {"label": "Jumlah", "value": f"{jumlah} {unit}"},
            {"label": "Total", "value": _format_rupiah(total_offer)},
            {"label": "Masa Berlaku", "value": "5 menit (Penawaran Masuk)"},
        ]
        if pesan.strip():
            details.append({"label": "Pesan", "value": pesan.strip()})

        staged = _stage_pending_action(
            user_id=user_id,
            user_name=user_name,
            user_email=user_email,
            role=role,
            tool_name="kirim_penawaran_langsung_ke_pembeli",
            title="Konfirmasi Kirim Penawaran Langsung",
            summary=(
                f"Tawarkan '{product_name}' ({jumlah} {unit} @ "
                f"{_format_rupiah(harga_satuan)}) ke {buyer_name}."
            ),
            details=details,
            payload={
                "buyer_id": str(buyers[0]["id"]),
                "buyer_name": buyer_name,
                "product_id": str(prod["id"]),
                "product_name": product_name,
                "category": str(prod.get("category") or "Lainnya"),
                "location": str(prod.get("location") or "-"),
                "unit": unit,
                "harga_satuan": harga_satuan,
                "jumlah": jumlah,
                "pesan": pesan.strip(),
            },
        )
        pending_actions.append(staged)
        return {
            "ok": True,
            "requires_approval": True,
            "action_id": staged["id"],
            "buyer_name": buyer_name,
            "product_name": product_name,
            "message": "Draft penawaran langsung sudah disiapkan dan menunggu persetujuan penjual lewat tombol Setujui / Tolak.",
        }

    def ubah_stok_produk(product_id: str, stok_baru: int) -> dict[str, Any]:
        """Menyiapkan draft perubahan jumlah stok produk milik toko penjual. Memerlukan persetujuan penjual (Human-in-the-Loop) sebelum disimpan."""
        tools_used.append("ubah_stok_produk")
        if stok_baru < 0:
            return {"ok": False, "error": "Stok tidak boleh negatif."}
        prods = _safe_service_get(
            "rest/v1/products",
            {
                "select": "id,name,stock,unit,seller_id",
                "id": f"eq.{product_id.strip()}",
                "seller_id": f"eq.{user_id}",
                "limit": "1",
            },
        )
        if not prods:
            return {"ok": False, "error": "Produk tidak ditemukan atau bukan milik toko Anda."}

        prod = prods[0]
        product_name = str(prod.get("name") or "Produk")
        old_stock = int(float(prod.get("stock") or 0))
        unit = str(prod.get("unit") or "pcs")

        staged = _stage_pending_action(
            user_id=user_id,
            user_name=user_name,
            user_email=user_email,
            role=role,
            tool_name="ubah_stok_produk",
            title="Konfirmasi Perubahan Stok",
            summary=f"Ubah stok '{product_name}' dari {old_stock} menjadi {stok_baru} {unit}.",
            details=[
                {"label": "Produk", "value": product_name},
                {"label": "Stok Saat Ini", "value": f"{old_stock} {unit}"},
                {"label": "Stok Baru", "value": f"{stok_baru} {unit}"},
            ],
            payload={
                "product_id": str(prod["id"]),
                "product_name": product_name,
                "unit": unit,
                "stok_baru": stok_baru,
            },
        )
        pending_actions.append(staged)
        return {
            "ok": True,
            "requires_approval": True,
            "action_id": staged["id"],
            "product_name": product_name,
            "old_stock": old_stock,
            "new_stock": stok_baru,
            "message": "Draft perubahan stok sudah disiapkan dan menunggu persetujuan penjual lewat tombol Setujui / Tolak.",
        }

    def ubah_harga_produk(
        product_id: str,
        harga_baru: int = 0,
        harga_minimum_baru: int = 0,
    ) -> dict[str, Any]:
        """Menyiapkan draft perubahan harga jual dan/atau batas harga minimum produk milik toko penjual. Isi 0 pada parameter yang tidak ingin diubah. Memerlukan persetujuan penjual (Human-in-the-Loop) sebelum disimpan."""
        tools_used.append("ubah_harga_produk")
        if harga_baru <= 0 and harga_minimum_baru <= 0:
            return {
                "ok": False,
                "error": "Isi minimal salah satu: harga_baru atau harga_minimum_baru (harus > 0).",
            }
        prods = _safe_service_get(
            "rest/v1/products",
            {
                "select": "id,name,price,min_price,unit,seller_id",
                "id": f"eq.{product_id.strip()}",
                "seller_id": f"eq.{user_id}",
                "limit": "1",
            },
        )
        if not prods:
            return {
                "ok": False,
                "error": "Produk tidak ditemukan atau bukan milik toko Anda.",
            }

        prod = prods[0]
        product_name = str(prod.get("name") or "Produk")
        old_price = int(float(prod.get("price") or 0))
        old_min_raw = prod.get("min_price")
        old_min = int(float(old_min_raw)) if old_min_raw is not None else None
        unit = str(prod.get("unit") or "pcs")

        effective_price = harga_baru if harga_baru > 0 else old_price
        effective_min = harga_minimum_baru if harga_minimum_baru > 0 else old_min

        if effective_min is not None and effective_min > effective_price:
            return {
                "ok": False,
                "error": (
                    f"Harga minimum ({_format_rupiah(effective_min)}) tidak boleh "
                    f"lebih tinggi dari harga jual ({_format_rupiah(effective_price)})."
                ),
            }

        details: list[dict[str, str]] = [
            {"label": "Produk", "value": product_name},
        ]
        summary_parts: list[str] = []
        action_payload: dict[str, Any] = {
            "product_id": str(prod["id"]),
            "product_name": product_name,
            "unit": unit,
        }
        if harga_baru > 0:
            details.append(
                {
                    "label": "Harga Jual",
                    "value": f"{_format_rupiah(old_price)} → {_format_rupiah(harga_baru)}/{unit}",
                }
            )
            summary_parts.append(f"harga jual jadi {_format_rupiah(harga_baru)}")
            action_payload["harga_baru"] = harga_baru
        if harga_minimum_baru > 0:
            old_min_label = _format_rupiah(old_min) if old_min is not None else "-"
            details.append(
                {
                    "label": "Harga Minimum",
                    "value": f"{old_min_label} → {_format_rupiah(harga_minimum_baru)}/{unit}",
                }
            )
            summary_parts.append(
                f"harga minimum jadi {_format_rupiah(harga_minimum_baru)}"
            )
            action_payload["harga_minimum_baru"] = harga_minimum_baru

        staged = _stage_pending_action(
            user_id=user_id,
            user_name=user_name,
            user_email=user_email,
            role=role,
            tool_name="ubah_harga_produk",
            title="Konfirmasi Perubahan Harga",
            summary=f"Ubah '{product_name}': {', '.join(summary_parts)}.",
            details=details,
            payload=action_payload,
        )
        pending_actions.append(staged)
        return {
            "ok": True,
            "requires_approval": True,
            "action_id": staged["id"],
            "product_name": product_name,
            "new_price": effective_price,
            "new_min_price": effective_min,
            "message": "Draft perubahan harga sudah disiapkan dan menunggu persetujuan penjual lewat tombol Setujui / Tolak.",
        }

    # ------------------------------------------------------------------
    # Tools khusus SUPER ADMIN
    # ------------------------------------------------------------------
    def ringkasan_platform() -> dict[str, Any]:
        """Melihat ringkasan statistik keseluruhan platform (pengguna, produk, pesanan, pengajuan seller)."""
        tools_used.append("ringkasan_platform")
        return _get_platform_summary()

    def lihat_pengajuan_seller_pending() -> dict[str, Any]:
        """Melihat daftar pengajuan aktivasi penjual yang masih berstatus PENDING."""
        tools_used.append("lihat_pengajuan_seller_pending")
        rows = _safe_service_get(
            "rest/v1/seller_applications",
            {
                "select": "id,user_id,business_name,business_category,address,status,created_at",
                "status": "eq.PENDING",
                "order": "created_at.desc",
                "limit": "20",
            },
        )
        return {"total": len(rows), "applications": rows}

    def proses_pengajuan_seller(application_id: str, keputusan: str) -> dict[str, Any]:
        """Menyiapkan draft persetujuan (APPROVED) atau penolakan (REJECTED) pengajuan penjual. Memerlukan konfirmasi eksplisit Super Admin (Human-in-the-Loop) sebelum dieksekusi."""
        tools_used.append("proses_pengajuan_seller")
        dec = keputusan.strip().upper()
        if dec in {"APPROVE", "APPROVED", "SETUJUI", "TERIMA"}:
            new_status = "APPROVED"
        elif dec in {"REJECT", "REJECTED", "TOLAK"}:
            new_status = "REJECTED"
        else:
            return {"ok": False, "error": "Keputusan harus APPROVED atau REJECTED."}

        apps = _safe_service_get(
            "rest/v1/seller_applications",
            {
                "select": "id,business_name,business_category,address,status",
                "id": f"eq.{application_id.strip()}",
                "limit": "1",
            },
        )
        if not apps:
            return {"ok": False, "error": "Pengajuan seller tidak ditemukan."}

        app_row = apps[0]
        business_name = str(app_row.get("business_name") or "Usaha")
        action_label = "Setujui Pengajuan (APPROVED)" if new_status == "APPROVED" else "Tolak Pengajuan (REJECTED)"

        staged = _stage_pending_action(
            user_id=user_id,
            user_name=user_name,
            user_email=user_email,
            role=role,
            tool_name="proses_pengajuan_seller",
            title="Konfirmasi Verifikasi Penjual",
            summary=f"{action_label} untuk '{business_name}'.",
            details=[
                {"label": "Nama Usaha", "value": business_name},
                {"label": "Kategori", "value": str(app_row.get("business_category") or "-")},
                {"label": "Alamat", "value": str(app_row.get("address") or "-")},
                {"label": "Keputusan", "value": new_status},
            ],
            payload={
                "application_id": str(app_row["id"]),
                "new_status": new_status,
            },
        )
        pending_actions.append(staged)
        return {
            "ok": True,
            "requires_approval": True,
            "action_id": staged["id"],
            "business_name": business_name,
            "status": new_status,
            "message": "Draft verifikasi penjual sudah disiapkan dan menunggu persetujuan Super Admin lewat tombol Setujui / Tolak.",
        }

    def buat_pengguna_buyer(
        nama_pengguna: str,
        email_pengguna: str,
    ) -> dict[str, Any]:
        """Menyiapkan undangan Buyer setelah persetujuan. Jika email hanya username tanpa @, tambahkan @gmail.com; jelaskan alamat lengkapnya. Jangan pernah meminta atau membuat password."""
        tools_used.append("buat_pengguna_buyer")
        return _stage_buyer_invite(
            name=nama_pengguna,
            email=email_pengguna,
            user_id=user_id,
            user_name=user_name,
            user_email=user_email,
            role=role,
            pending_actions=pending_actions,
        )

    def atur_status_pengguna(identitas_pengguna: str, status: str) -> dict[str, Any]:
        """Menyiapkan aktivasi atau penonaktifan akun Buyer/Seller. Selalu memerlukan persetujuan eksplisit Super Admin."""
        tools_used.append("atur_status_pengguna")
        requested_status = status.strip().upper()
        if requested_status not in {"ACTIVE", "SUSPENDED"}:
            return {"ok": False, "error": "Status harus ACTIVE atau SUSPENDED."}
        return _stage_managed_user_action(
            identifier=identitas_pengguna,
            action="atur_status_pengguna",
            new_status=requested_status,
            user_id=user_id,
            user_name=user_name,
            user_email=user_email,
            role=role,
            pending_actions=pending_actions,
        )

    def hapus_pengguna(identitas_pengguna: str) -> dict[str, Any]:
        """Menyiapkan penghapusan permanen akun Buyer/Seller berdasarkan nama, email, atau ID. Tidak dapat dibatalkan dan wajib disetujui Super Admin."""
        tools_used.append("hapus_pengguna")
        return _stage_managed_user_action(
            identifier=identitas_pengguna,
            action="hapus_pengguna",
            new_status=None,
            user_id=user_id,
            user_name=user_name,
            user_email=user_email,
            role=role,
            pending_actions=pending_actions,
        )

    def aktifkan_semua_akun_suspend() -> dict[str, Any]:
        """Menyiapkan aktivasi massal semua akun Buyer/Seller berstatus SUSPENDED. Selalu tampilkan pratinjau dan minta persetujuan eksplisit Super Admin."""
        tools_used.append("aktifkan_semua_akun_suspend")
        return _stage_bulk_managed_user_action(
            action="aktifkan_semua_akun_suspend",
            user_id=user_id,
            user_name=user_name,
            user_email=user_email,
            role=role,
            pending_actions=pending_actions,
        )

    def hapus_semua_akun_suspend() -> dict[str, Any]:
        """Menyiapkan penghapusan permanen semua akun Buyer/Seller berstatus SUSPENDED beserta data terkait. Super Admin dikecualikan dan persetujuan eksplisit wajib."""
        tools_used.append("hapus_semua_akun_suspend")
        return _stage_bulk_managed_user_action(
            action="hapus_semua_akun_suspend",
            user_id=user_id,
            user_name=user_name,
            user_email=user_email,
            role=role,
            pending_actions=pending_actions,
        )

    def hapus_semua_akun() -> dict[str, Any]:
        """Menyiapkan penghapusan permanen semua akun Buyer/Seller, aktif maupun suspend, beserta data terkait. Super Admin dikecualikan dan persetujuan eksplisit wajib."""
        tools_used.append("hapus_semua_akun")
        return _stage_bulk_managed_user_action(
            action="hapus_semua_akun",
            user_id=user_id,
            user_name=user_name,
            user_email=user_email,
            role=role,
            pending_actions=pending_actions,
        )

    # Pilih tools & instruksi sesuai role
    if role == UserRole.SUPERADMIN:
        tools = [
            ringkasan_platform,
            lihat_pengajuan_seller_pending,
            proses_pengajuan_seller,
            buat_pengguna_buyer,
            atur_status_pengguna,
            hapus_pengguna,
            aktifkan_semua_akun_suspend,
            hapus_semua_akun_suspend,
            hapus_semua_akun,
            cari_produk,
        ]
        role_label = "Super Admin"
        role_hint = (
            "Kamu membantu Super Admin memantau statistik platform, memeriksa pengajuan seller pending, "
            "menyiapkan keputusan verifikasi seller, mencari akun Buyer/Seller berdasarkan nama lengkap, "
            "email atau ID persis, menyiapkan undangan akun Buyer melalui email, menonaktifkan/mengaktifkan "
            "kembali akun, serta menyiapkan penghapusan permanen satu akun. Untuk undangan Buyer, minta "
            "nama dan email terlebih dahulu. Jika email hanya berupa username tanpa @, anggap @gmail.com, "
            "tampilkan alamat lengkap hasilnya, dan jelaskan validasi bila gagal; jangan pernah meminta "
            "atau membuat password. Akun Seller hanya "
            "dapat dibuat melalui pendaftaran dan pengajuan Seller yang disetujui. Ada juga aksi massal "
            "untuk mengaktifkan semua akun suspend, menghapus semua "
            "akun suspend, atau menghapus semua akun Buyer/Seller aktif dan suspend. Aksi massal wajib "
            "menampilkan jumlah dan pratinjau target sebelum meminta persetujuan. Jangan pernah mengelola "
            "akun Super Admin. Jika permintaan massal ambigu antara mengaktifkan dan menghapus, tanyakan "
            "pilihan yang dimaksud dan jangan siapkan aksi dulu. Untuk nama yang cocok dengan beberapa akun, "
            "minta email atau ID agar targetnya tidak ambigu. Sebelum menghapus Seller, tampilkan detail "
            "bisnis pada konfirmasi; untuk Buyer jangan tampilkan bisnis. Untuk membaca data produk, "
            "cari_produk mengembalikan semua kolom tabel products; jangan menyembunyikan kolom yang diminta. "
            "Jika diminta semua produk/data, panggil cari_produk tanpa filter, lalu teruskan halaman selama "
            "has_more bernilai true dengan mulai_dari sebesar offset + returned. Jika total nol, jelaskan "
            "bahwa belum ada baris produk."
        )
    elif role == UserRole.PENJUAL:
        tools = [
            lihat_produk_toko_saya,
            ubah_stok_produk,
            ubah_harga_produk,
            lihat_pesanan_masuk_toko,
            lihat_permintaan_pembeli_terbuka,
            cari_calon_pembeli,
            kirim_penawaran_ke_pembeli,
            kirim_penawaran_langsung_ke_pembeli,
            cari_produk,
        ]
        role_label = "Penjual"
        role_hint = (
            "Kamu adalah AI Business Agent untuk Penjual. Kamu bisa mengecek & menyiapkan perubahan stok maupun "
            "harga jual/harga minimum produk toko, melihat pesanan masuk, mencari calon pembeli potensial "
            "(gunakan cari_calon_pembeli agar selain permintaan pembeli terbuka, kamu juga bisa menampilkan "
            "daftar pelanggan dari riwayat pesanan dan daftar pembeli aktif terdaftar meski permintaan terbuka kosong), "
            "menyiapkan penawaran untuk permintaan terbuka (kirim_penawaran_ke_pembeli), MAUPUN langsung mengirimkan "
            "penawaran produk ke pembeli tertentu (kirim_penawaran_langsung_ke_pembeli) yang akan masuk ke menu "
            f"Penawaran Masuk pembeli dengan masa berlaku {policy['offer_timeout_seconds']} detik, "
            "selama sesuai batas diskon kebijakan dan harga minimum penjual."
        )
    else:
        tools = [
            cari_produk,
            buat_pesanan_langsung,
            buat_permintaan_produk,
            lihat_pesanan_saya,
            lihat_permintaan_saya,
        ]
        role_label = "Pembeli"
        role_hint = (
            "Kamu adalah AI Assistant untuk Pembeli. Kamu bisa mencarikan produk lokal, "
            "menyiapkan permintaan produk terbuka (termasuk pengajuan anggaran/harga tawar), "
            "mengecek pesanan, DAN menyiapkan pesanan (checkout). "
            "Sebelum memanggil buat_pesanan_langsung, pastikan kamu sudah tahu produk, jumlah, "
            "alamat pengiriman, dan nomor HP pembeli (tanyakan dulu jika ada yang belum disebutkan)."
        )

    policy_instructions = custom_ai_instructions(policy)
    policy_rules = format_policy_rules(policy)
    system_instruction = (
        f"Kamu adalah AI Assistant resmi untuk platform Nusaniaga (Economy Digital lokal Indonesia). "
        f"Pengguna saat ini adalah {user_name or user_email} dengan role {role_label}. "
        f"{role_hint} "
    )
    if policy_instructions:
        system_instruction += (
            "\nInstruksi khusus dari Super Admin:\n"
            f"{policy_instructions}\n"
        )
    if policy_rules:
        system_instruction += (
            "\nKebijakan tambahan yang harus diikuti:\n"
            f"{policy_rules}\n"
        )
    system_instruction += (
        "\nFitur yang SUDAH TERSEDIA di aplikasi Nusaniaga (jangan pernah bilang belum tersedia): "
        "(1) Tawar Harga Langsung di halaman Detail Produk: tekan tombol 'Tawar', isi jumlah & harga tawar, "
        "lalu tekan 'Kirim Tawaran Harga'; penjual melihat di menu 'Penawaran Aktif' dan balasan muncul di "
        "'Penawaran Masuk' pembeli dengan batas waktu 5 menit. "
        "(2) Permintaan Terbuka & Penawaran: pembeli bisa membuat permintaan produk beserta anggaran lewat "
        "menu 'Buat Permintaan' atau lewat AI (tool buat_permintaan_produk), lalu penjual mengajukan penawaran "
        "(timer 5 menit, dicek terhadap harga minimum penjual). "
        "(3) Chat Langsung per Produk: tekan ikon Chat di halaman Detail Produk atau ikon pesan di Beranda "
        "untuk mengobrol dan bernegosiasi langsung dengan penjual/pembeli. "
        "PENTING: Jika Pembeli meminta ingin chat/menghubungi penjual produk atau toko tertentu "
        "(misal 'mau chat penjual cabe' atau 'hubungi toko X'), WAJIB langsung panggil tool `cari_produk` "
        "dengan kata kunci produk/toko tersebut — aplikasi akan OTOMATIS menampilkan tombol **Chat Penjual** "
        "di bawah jawabanmu! JANGAN hanya memberi tutorial cara klik menu. "
        "Demikian juga jika Penjual meminta menghubungi pembeli, WAJIB panggil `cari_calon_pembeli` "
        "agar tombol **Chat Pembeli** langsung muncul di bawah jawabanmu. "
        "(4) Checkout, unggah bukti bayar, pelacakan kurir/resi, serta Pusat Komplain (SLA 24/48 jam) & CS.\n"
        "Selalu gunakan tools yang tersedia untuk mengambil data nyata dari database sebelum menjawab "
        "pertanyaan tentang produk, stok, pesanan, atau statistik. "
        "Untuk pengelolaan akun, gunakan hanya tools yang tersedia. Jangan pernah menyatakan perubahan "
        "akun selesai sebelum Super Admin menekan tombol persetujuan yang sesuai. Penghapusan permanen "
        "tidak dapat dipulihkan; jelaskan dengan jelas bahwa akun dan akses login akan dihapus. "
        "PENTING (Human-in-the-Loop): Semua aksi yang mengubah database hanya menyiapkan draft dan "
        "mengembalikan `requires_approval: true`. Jika tool mengembalikan `requires_approval: true`, "
        "JANGAN bilang aksi sudah selesai disimpan; jelaskan ringkas draft yang disiapkan lalu minta "
        "pengguna menekan tombol 'Setujui & Eksekusi' atau 'Tolak' pada kartu konfirmasi di bawah pesanmu. "
        "Jawab dalam bahasa Indonesia yang ramah, ringkas, dan rapi. "
        "Jangan pernah mengarang data yang tidak ada di hasil tool."
    )

    # Susun riwayat percakapan singkat (maks 8 pesan terakhir)
    contents: list[types.Content] = []
    for item in history[-8:]:
        item_role = "model" if item.get("role") == "assistant" else "user"
        text = str(item.get("text") or "").strip()
        if text:
            contents.append(
                types.Content(role=item_role, parts=[types.Part.from_text(text=text)])
            )
    contents.append(
        types.Content(role="user", parts=[types.Part.from_text(text=message.strip())])
    )

    client = genai.Client(api_key=settings.gemini_api_key.strip())
    primary_model = settings.gemini_model.strip() or "gemini-3.5-flash-lite"
    if primary_model == "gemini-2.5-flash":
        primary_model = "gemini-3.5-flash-lite"

    candidate_models = list(
        dict.fromkeys(
            [
                primary_model,
                "gemini-3.5-flash-lite",
                "gemini-2.5-flash-lite",
                "gemini-2.0-flash",
            ]
        )
    )

    response = None
    last_exc: Exception | None = None
    for idx, model_name in enumerate(candidate_models):
        try:
            response = client.models.generate_content(
                model=model_name,
                contents=contents,
                config=types.GenerateContentConfig(
                    system_instruction=system_instruction,
                    tools=tools,
                    temperature=0.3,
                ),
            )
            last_exc = None
            break
        except Exception as exc:
            last_exc = exc
            err_text = str(exc)
            is_transient = (
                "503" in err_text
                or "UNAVAILABLE" in err_text
                or "404" in err_text
                or "NOT_FOUND" in err_text
                or "429" in err_text
                or "RESOURCE_EXHAUSTED" in err_text
            )
            if is_transient and idx < len(candidate_models) - 1:
                time.sleep(0.8)
                continue
            raise

    if last_exc is not None or response is None:
        raise last_exc or RuntimeError("AI tidak memberikan respons.")

    reply = (response.text or "").strip()
    if not reply:
        if pending_actions:
            reply = (
                "Saya sudah menyiapkan draft aksi di bawah ini. "
                "Silakan periksa detailnya lalu klik Setujui & Eksekusi atau Tolak."
            )
        else:
            reply = "Maaf, saya belum bisa menyusun jawaban. Coba ulangi pertanyaanmu ya."

    return {
        "reply": reply,
        "role": role.value,
        "tools_used": list(dict.fromkeys(tools_used)),
        "pending_actions": pending_actions,
        "chat_targets": chat_targets[:5],
    }
