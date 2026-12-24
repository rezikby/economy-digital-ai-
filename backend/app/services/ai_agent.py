import json
import time
import uuid
from datetime import datetime, timedelta, timezone
from pathlib import Path
from typing import Any

from google import genai
from google.genai import types

from app.core.config import settings
from app.core.security import UserRole
from app.db.supabase import SupabaseAPIError, supabase_service_request
from app.services.seller_bank import get_seller_bank_account


_PENDING_ACTIONS_FILE = (
    Path(__file__).resolve().parents[2] / "data" / "ai_pending_actions.json"
)
_ACTION_TTL_MINUTES = 15


def _safe_service_get(resource: str, params: dict[str, str]) -> list[dict[str, Any]]:
    try:
        rows = supabase_service_request("GET", resource, params=params)
        return rows if isinstance(rows, list) else []
    except SupabaseAPIError:
        return []


def _format_rupiah(amount: int | float) -> str:
    value = int(round(float(amount)))
    return f"Rp {value:,}".replace(",", ".")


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
        "actor_role": role.value,
        "action": tool_name,
        "details": details,
    }
    if requires_approval:
        payload["requires_approval"] = True
    try:
        supabase_service_request(
            "POST",
            "rest/v1/ai_audit_logs",
            payload=payload,
        )
    except SupabaseAPIError:
        # Fallback jika kolom requires_approval tidak ada di skema tabel
        if requires_approval:
            payload.pop("requires_approval", None)
            try:
                supabase_service_request(
                    "POST",
                    "rest/v1/ai_audit_logs",
                    payload=payload,
                )
            except SupabaseAPIError:
                pass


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


def _execute_staged_action(record: dict[str, Any]) -> tuple[dict[str, Any], str]:
    """Menjalankan mutasi database nyata setelah pengguna menekan tombol Setujui."""
    tool_name = str(record.get("tool_name") or "")
    payload = record.get("payload") or {}
    user_id = str(record.get("user_id") or "")
    user_name = str(record.get("user_name") or "")
    user_email = str(record.get("user_email") or "")
    role = UserRole(str(record.get("role") or UserRole.PEMBELI.value))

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

        expires_at = (datetime.now(timezone.utc) + timedelta(minutes=5)).isoformat()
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
            "(berlaku 5 menit)."
        )
        return {
            "ok": True,
            "offer_id": offer_id,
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
    if not settings.gemini_api_key.strip():
        raise RuntimeError(
            "GEMINI_API_KEY belum dikonfigurasi di backend/.env."
        )

    tools_used: list[str] = []
    pending_actions: list[dict[str, Any]] = []

    # ------------------------------------------------------------------
    # Tools khusus PEMBELI (user_id dikunci dari token login)
    # ------------------------------------------------------------------
    def cari_produk(
        kata_kunci: str = "",
        kategori: str = "",
        lokasi: str = "",
        maks_harga: int = 0,
    ) -> dict[str, Any]:
        """Mencari produk aktif di katalog berdasarkan kata kunci, kategori, lokasi, dan harga maksimal."""
        tools_used.append("cari_produk")
        rows = _safe_service_get(
            "rest/v1/products",
            {"select": "*", "order": "created_at.desc", "limit": "50"},
        )
        kw = kata_kunci.strip().lower()
        cat = kategori.strip().lower()
        loc = lokasi.strip().lower()

        matched: list[dict[str, Any]] = []
        for p in rows:
            if p.get("is_active") is False or str(p.get("status", "")).upper() == "INACTIVE":
                continue
            name = str(p.get("name") or "")
            p_cat = str(p.get("category") or "")
            p_loc = str(p.get("location") or "")
            desc = str(p.get("description") or "")
            price = int(float(p.get("price") or 0))

            if kw and kw not in f"{name} {p_cat} {p_loc} {desc}".lower():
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
                }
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

    def kirim_penawaran_ke_pembeli(
        request_id: str,
        harga_satuan: int,
        jumlah: int,
        pesan: str = "",
        product_id: str = "",
    ) -> dict[str, Any]:
        """Menyiapkan draft penawaran harga (timer 5 menit) ke permintaan pembeli. Memvalidasi harga minimum dan memerlukan persetujuan penjual (Human-in-the-Loop) sebelum dikirim."""
        tools_used.append("kirim_penawaran_ke_pembeli")
        if harga_satuan <= 0 or jumlah < 1:
            return {"ok": False, "error": "Harga satuan harus > 0 dan jumlah minimal 1."}

        reqs = _safe_service_get(
            "rest/v1/buyer_requests",
            {"select": "id,product_name,status", "id": f"eq.{request_id.strip()}", "limit": "1"},
        )
        if not reqs:
            return {"ok": False, "error": "Permintaan pembeli tidak ditemukan."}
        if str(reqs[0].get("status") or "").upper() not in {"OPEN", "MATCHED", "NEGOTIATING"}:
            return {"ok": False, "error": "Permintaan pembeli sudah ditutup."}

        resolved_product_id: str | None = None
        if product_id.strip():
            prods = _safe_service_get(
                "rest/v1/products",
                {
                    "select": "id,name,min_price,stock,seller_id",
                    "id": f"eq.{product_id.strip()}",
                    "seller_id": f"eq.{user_id}",
                    "limit": "1",
                },
            )
            if not prods:
                return {"ok": False, "error": "Produk bukan milik toko Anda."}
            min_price = prods[0].get("min_price")
            if min_price is not None and harga_satuan < int(float(min_price)):
                return {
                    "ok": False,
                    "error": f"Harga penawaran Rp{harga_satuan} di bawah harga minimum produk (Rp{int(float(min_price))}).",
                }
            resolved_product_id = str(prods[0]["id"])

        req_name = str(reqs[0].get("product_name") or "Permintaan Pembeli")
        total_offer = harga_satuan * jumlah
        details = [
            {"label": "Permintaan", "value": req_name},
            {"label": "Harga Satuan", "value": _format_rupiah(harga_satuan)},
            {"label": "Jumlah", "value": str(jumlah)},
            {"label": "Total Penawaran", "value": _format_rupiah(total_offer)},
            {"label": "Masa Berlaku", "value": "5 menit"},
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
            },
        )
        pending_actions.append(staged)
        return {
            "ok": True,
            "requires_approval": True,
            "action_id": staged["id"],
            "message": "Draft penawaran sudah disiapkan dan menunggu persetujuan penjual lewat tombol Setujui / Tolak.",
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

    # ------------------------------------------------------------------
    # Tools khusus SUPER ADMIN
    # ------------------------------------------------------------------
    def ringkasan_platform() -> dict[str, Any]:
        """Melihat ringkasan statistik keseluruhan platform (pengguna, produk, pesanan, pengajuan seller)."""
        tools_used.append("ringkasan_platform")
        profiles = _safe_service_get("rest/v1/profiles", {"select": "id,is_buyer,is_seller"})
        products = _safe_service_get("rest/v1/products", {"select": "id,stock"})
        orders = _safe_service_get("rest/v1/orders", {"select": "id,status,total,total_amount"})
        apps = _safe_service_get("rest/v1/seller_applications", {"select": "id,status"})
        pending_apps = sum(1 for a in apps if str(a.get("status", "")).upper() == "PENDING")
        low_stock = sum(1 for p in products if int(float(p.get("stock") or 0)) <= 5)
        return {
            "total_users": len(profiles),
            "total_sellers": sum(1 for p in profiles if p.get("is_seller") is True),
            "total_products": len(products),
            "low_stock_products": low_stock,
            "total_orders": len(orders),
            "pending_seller_applications": pending_apps,
        }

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

    # Pilih tools & instruksi sesuai role
    if role == UserRole.SUPERADMIN:
        tools = [
            ringkasan_platform,
            lihat_pengajuan_seller_pending,
            proses_pengajuan_seller,
            cari_produk,
        ]
        role_label = "Super Admin"
        role_hint = (
            "Kamu membantu Super Admin memantau statistik platform, memeriksa pengajuan seller pending, "
            "dan menyiapkan keputusan verifikasi seller."
        )
    elif role == UserRole.PENJUAL:
        tools = [
            lihat_produk_toko_saya,
            ubah_stok_produk,
            lihat_pesanan_masuk_toko,
            lihat_permintaan_pembeli_terbuka,
            kirim_penawaran_ke_pembeli,
            cari_produk,
        ]
        role_label = "Penjual"
        role_hint = (
            "Kamu adalah AI Business Agent untuk Penjual. Kamu bisa mengecek & menyiapkan perubahan stok produk toko, "
            "melihat pesanan masuk, melihat permintaan pembeli terbuka, serta menyiapkan penawaran (timer 5 menit) "
            "selama harga tidak di bawah batas harga minimum penjual."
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
            "menyiapkan permintaan produk baru, mengecek pesanan, DAN menyiapkan pesanan (checkout). "
            "Sebelum memanggil buat_pesanan_langsung, pastikan kamu sudah tahu produk, jumlah, "
            "alamat pengiriman, dan nomor HP pembeli (tanyakan dulu jika ada yang belum disebutkan)."
        )

    system_instruction = (
        f"Kamu adalah AI Assistant resmi untuk platform Nusaniaga (Economy Digital lokal Indonesia). "
        f"Pengguna saat ini adalah {user_name or user_email} dengan role {role_label}. "
        f"{role_hint} "
        "Selalu gunakan tools yang tersedia untuk mengambil data nyata dari database sebelum menjawab "
        "pertanyaan tentang produk, stok, pesanan, atau statistik. "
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
    }
