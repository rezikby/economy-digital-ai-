import time
from datetime import datetime, timedelta, timezone
from typing import Any

from google import genai
from google.genai import types

from app.core.config import settings
from app.core.security import UserRole
from app.db.supabase import SupabaseAPIError, supabase_service_request
from app.services.seller_bank import get_seller_bank_account


def _safe_service_get(resource: str, params: dict[str, str]) -> list[dict[str, Any]]:
    try:
        rows = supabase_service_request("GET", resource, params=params)
        return rows if isinstance(rows, list) else []
    except SupabaseAPIError:
        return []


def _record_ai_audit(
    *,
    user_id: str,
    role: UserRole,
    tool_name: str,
    summary: str,
) -> None:
    try:
        supabase_service_request(
            "POST",
            "rest/v1/ai_audit_logs",
            payload={
                "actor_id": user_id,
                "actor_role": role.value,
                "action": tool_name,
                "details": {"summary": summary},
            },
        )
    except SupabaseAPIError:
        pass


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

    # ------------------------------------------------------------------
    # Tools khusus PEMBELI (hanya baca, user_id dikunci dari token login)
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
        """Membuat permintaan produk baru di tabel buyer_requests untuk pembeli yang sedang login."""
        tools_used.append("buat_permintaan_produk")
        if not nama_produk.strip():
            return {"ok": False, "error": "Nama produk wajib diisi."}
        if jumlah < 1:
            return {"ok": False, "error": "Jumlah minimal 1."}
        try:
            created = supabase_service_request(
                "POST",
                "rest/v1/buyer_requests",
                payload={
                    "buyer_id": user_id,
                    "product_name": nama_produk.strip(),
                    "category": kategori.strip() or "Lainnya",
                    "quantity": jumlah,
                    "location": lokasi.strip() or "-",
                    "budget": max(0, anggaran_maksimal),
                    "status": "OPEN",
                },
                prefer="return=representation",
            )
            _record_ai_audit(
                user_id=user_id,
                role=role,
                tool_name="buat_permintaan_produk",
                summary=f"Buat permintaan {nama_produk} ({jumlah})",
            )
            row = created[0] if isinstance(created, list) and created else {}
            return {"ok": True, "request_id": str(row.get("id", "")), "status": "OPEN"}
        except SupabaseAPIError as exc:
            return {"ok": False, "error": str(exc)}

    def buat_pesanan_langsung(
        product_id: str,
        jumlah: int,
        alamat_pengiriman: str,
        nomor_hp: str,
        catatan: str = "",
    ) -> dict[str, Any]:
        """Membuat pesanan baru di tabel orders setelah memvalidasi stok produk. Wajib minta alamat_pengiriman dan nomor_hp dulu jika pembeli belum menyebutkannya."""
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
        shipping_address = f"{alamat_pengiriman.strip()} (HP: {nomor_hp.strip()})"

        offer_id: str | None = None
        if business_id is not None:
            try:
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
            except SupabaseAPIError as exc:
                return {"ok": False, "error": f"Gagal menyiapkan offer: {exc}"}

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
            "notes": catatan.strip(),
        }
        if business_id is not None:
            order_payload["business_id"] = str(business_id)
        if offer_id is not None:
            order_payload["offer_id"] = offer_id

        try:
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
            _record_ai_audit(
                user_id=user_id,
                role=role,
                tool_name="buat_pesanan_langsung",
                summary=f"Buat pesanan {product_name} ({jumlah} {unit}) total Rp{total_price}",
            )
            bank = get_seller_bank_account(seller_id) if seller_id else {}
            return {
                "ok": True,
                "order_id": str(order_row.get("id", "")),
                "product_name": product_name,
                "quantity": jumlah,
                "unit": unit,
                "total": total_price,
                "status": "PENDING_PAYMENT",
                "rekening_penjual": bank,
            }
        except SupabaseAPIError as exc:
            return {"ok": False, "error": f"Gagal membuat pesanan: {exc}"}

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
        """Mengirim penawaran harga (timer 5 menit) ke permintaan pembeli (seller_offers). Memvalidasi harga tidak di bawah harga minimum produk."""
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

        expires_at = (datetime.now(timezone.utc) + timedelta(minutes=5)).isoformat()
        try:
            created = supabase_service_request(
                "POST",
                "rest/v1/seller_offers",
                payload={
                    "request_id": request_id.strip(),
                    "seller_id": user_id,
                    "product_id": resolved_product_id,
                    "offered_price": harga_satuan,
                    "offered_quantity": jumlah,
                    "message": pesan.strip(),
                    "status": "PENDING",
                    "expires_at": expires_at,
                },
                prefer="return=representation",
            )
            row = created[0] if isinstance(created, list) and created else {}
            _record_ai_audit(
                user_id=user_id,
                role=role,
                tool_name="kirim_penawaran_ke_pembeli",
                summary=f"Kirim penawaran Rp{harga_satuan} x {jumlah} untuk request {request_id}",
            )
            return {
                "ok": True,
                "offer_id": str(row.get("id", "")),
                "status": "PENDING",
                "expires_in_minutes": 5,
            }
        except SupabaseAPIError as exc:
            return {"ok": False, "error": str(exc)}

    def ubah_stok_produk(product_id: str, stok_baru: int) -> dict[str, Any]:
        """Mengubah jumlah stok produk milik toko penjual yang sedang login."""
        tools_used.append("ubah_stok_produk")
        if stok_baru < 0:
            return {"ok": False, "error": "Stok tidak boleh negatif."}
        prods = _safe_service_get(
            "rest/v1/products",
            {
                "select": "id,name,seller_id",
                "id": f"eq.{product_id.strip()}",
                "seller_id": f"eq.{user_id}",
                "limit": "1",
            },
        )
        if not prods:
            return {"ok": False, "error": "Produk tidak ditemukan atau bukan milik toko Anda."}
        try:
            supabase_service_request(
                "PATCH",
                "rest/v1/products",
                params={"id": f"eq.{product_id.strip()}", "seller_id": f"eq.{user_id}"},
                payload={"stock": stok_baru},
            )
            _record_ai_audit(
                user_id=user_id,
                role=role,
                tool_name="ubah_stok_produk",
                summary=f"Ubah stok {prods[0].get('name')} menjadi {stok_baru}",
            )
            return {"ok": True, "product_name": prods[0].get("name"), "stock": stok_baru}
        except SupabaseAPIError as exc:
            return {"ok": False, "error": str(exc)}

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
        """Menyetujui (APPROVED) atau menolak (REJECTED) pengajuan penjual berdasarkan application_id. Khusus Super Admin."""
        tools_used.append("proses_pengajuan_seller")
        dec = keputusan.strip().upper()
        if dec in {"APPROVE", "APPROVED", "SETUJUI", "TERIMA"}:
            new_status = "APPROVED"
        elif dec in {"REJECT", "REJECTED", "TOLAK"}:
            new_status = "REJECTED"
        else:
            return {"ok": False, "error": "Keputusan harus APPROVED atau REJECTED."}

        try:
            updated = supabase_service_request(
                "PATCH",
                "rest/v1/seller_applications",
                params={"id": f"eq.{application_id.strip()}"},
                payload={"status": new_status},
                prefer="return=representation",
            )
            if not isinstance(updated, list) or not updated:
                return {"ok": False, "error": "Pengajuan seller tidak ditemukan."}
            applicant_id = updated[0].get("user_id")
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
                tool_name="proses_pengajuan_seller",
                summary=f"Pengajuan {application_id} -> {new_status}",
            )
            return {
                "ok": True,
                "application_id": application_id,
                "status": new_status,
                "business_name": updated[0].get("business_name"),
            }
        except SupabaseAPIError as exc:
            return {"ok": False, "error": str(exc)}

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
            "dan menyetujui/menolak pengajuan seller sesuai perintah Super Admin."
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
            "Kamu adalah AI Business Agent untuk Penjual. Kamu bisa mengecek & mengubah stok produk toko, "
            "melihat pesanan masuk, melihat permintaan pembeli terbuka, serta mengirim penawaran (timer 5 menit) "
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
            "membuat permintaan produk baru, mengecek pesanan, DAN langsung membuatkan pesanan (checkout) "
            "ke database! Sebelum memanggil buat_pesanan_langsung, pastikan kamu sudah tahu produk, jumlah, "
            "alamat pengiriman, dan nomor HP pembeli (tanyakan dulu jika ada yang belum disebutkan). "
            "Setelah pesanan berhasil dibuat, tampilkan total dan nomor rekening penjual lalu arahkan pembeli "
            "ke menu Pesanan Saya untuk upload bukti transfer."
        )

    system_instruction = (
        f"Kamu adalah AI Assistant resmi untuk platform Economy Digital lokal Indonesia. "
        f"Pengguna saat ini adalah {user_name or user_email} dengan role {role_label}. "
        f"{role_hint} "
        "Selalu gunakan tools yang tersedia untuk mengambil data nyata dari database sebelum menjawab "
        "pertanyaan tentang produk, stok, pesanan, atau statistik. "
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
        reply = "Maaf, saya belum bisa menyusun jawaban. Coba ulangi pertanyaanmu ya."

    return {
        "reply": reply,
        "role": role.value,
        "tools_used": list(dict.fromkeys(tools_used)),
    }
