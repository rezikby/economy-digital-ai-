# Nusaniaga — Local Marketplace & Agentic AI Platform

> **GDGoC IPB Tech League 2026**
> Tema: *"Agentic Era: Human-AI Collaboration in the Digital Economy"*

**Nusaniaga** adalah platform perdagangan lokal Indonesia berbasis **Flutter + FastAPI + Supabase + Google Gemini** yang menghubungkan petani, nelayan, pelaku UMKM, dan pembeli secara langsung — dilengkapi mekanisme **tawar-menawar**, **AI Agent dengan Tool Calling & Human-in-the-Loop**, serta sistem **verifikasi penjual, komplain, dan Customer Service** yang diawasi Super Admin.

---

## Masalah & Solusi

- **Masalah:** Pelaku usaha lokal (hasil panen, perikanan, UMKM) sering bergantung pada rantai distribusi panjang dan kurang memiliki akses langsung ke pembeli serta alat negosiasi yang rapi.
- **Solusi Nusaniaga:** Marketplace 3-peran (**Pembeli, Penjual, Super Admin**) yang menggabungkan katalog lokal, **request produk / tawar harga langsung**, dan **AI Agent per role** untuk membantu riset produk, penawaran harga, manajemen toko, hingga pengawasan admin — semuanya aman dengan gerbang persetujuan manusia (*Human-in-the-Loop*).

---

## Pemenuhan 4 Kriteria Teknis Agentic AI

| # | Kriteria | Implementasi di Nusaniaga |
|---|----------|---------------------------|
| 1 | **Beyond Text Generation** | AI tidak hanya membalas teks, tetapi melakukan kueri database nyata, menyusun draft transaksi/penawaran/perubahan stok & harga, mencatat `ai_audit_logs`, dan menampilkan kartu aksi interaktif di UI. |
| 2 | **Tool Calling / Action Execution** | Menggunakan native **Gemini Function/Tool Calling** (`backend/app/services/ai_agent.py`) dengan **22 tool nyata yang dibatasi RBAC** (Pembeli 5 tool, Penjual 9 tool, Super Admin 10 tool) serta validasi kebijakan bisnis (`ai_policy.py`: batas diskon, harga minimum, wilayah penjualan). |
| 3 | **Reasoning & Task Decomposition** | Mendukung *multi-step tool calling* adaptif (mis. cek data & pagination `has_more` → validasi kebijakan → susun draft). UI (`ai_chat_sheet.dart`) menampilkan kartu **Alur Kerja Agen** bernomor secara real-time untuk setiap langkah tool yang dijalankan hingga checkpoint HITL. |
| 4 | **Human-in-the-Loop (HITL)** | Seluruh aksi yang mengubah database **wajib melalui *approval gate*** (`requires_approval: true`, TTL 15 menit). Pengguna harus menekan **`Setujui & Eksekusi` / `Setujui & Hapus`** atau **`Tolak`** sebelum perubahan benar-benar dieksekusi ke Supabase. |

### Daftar Tool AI per Role

- **Pembeli (5):** `cari_produk`, `lihat_pesanan_saya`, `lihat_permintaan_saya`, `buat_permintaan_produk`, `buat_pesanan_langsung`
- **Penjual (9):** `lihat_produk_toko_saya`, `lihat_pesanan_masuk_toko`, `lihat_permintaan_pembeli_terbuka`, `cari_calon_pembeli`, `kirim_penawaran_ke_pembeli`, `kirim_penawaran_langsung_ke_pembeli`, `ubah_stok_produk`, `ubah_harga_produk`, `cari_produk`
- **Super Admin (10):** `ringkasan_platform`, `lihat_pengajuan_seller_pending`, `proses_pengajuan_seller`, `buat_pengguna_buyer`, `atur_status_pengguna`, `hapus_pengguna`, `aktifkan_semua_akun_suspend`, `hapus_semua_akun_suspend`, `hapus_semua_akun`, `cari_produk`

---

## Arsitektur Sistem

```text
┌───────────────────────────┐
│   Flutter Frontend        │
│   (Web / Android / iOS)   │
│  Pembeli | Penjual | Admin│
└─────────────┬─────────────┘
              │ REST API (JWT) + Supabase Auth/Storage
              ▼
┌───────────────────────────┐        ┌──────────────────────────┐
│   FastAPI Backend         │───────▶│   Google Gemini API      │
│   (RBAC, AI Agent, HITL,  │◀───────│   (Native Tool Calling)  │
│   CS, Komplain, Export)   │        └──────────────────────────┘
└─────────────┬─────────────┘
              │ Supabase Data API & Service Role (server-only)
              ▼
┌───────────────────────────┐
│   Supabase (PostgreSQL)   │
│   Auth, RLS, RPC, Storage │
└───────────────────────────┘
```

---

## Fitur Utama

### Pembeli
- Beranda lokal dengan foto profil bulat, lokasi GPS, filter kategori (`Pertanian`, `Perikanan`, `UMKM`, `Kerajinan`, `Perdagangan`), dan banner auto-slide.
- Katalog & detail produk lengkap dengan **Tawar Harga** langsung (`buyer_requests`).
- Request AI, Penawaran Masuk (timer berlaku), checkout transfer ke rekening toko, dan **Pesanan Saya** dengan foto produk asli & salin resi.
- **Komplain pesanan** (kirim ulang barang / pengembalian dana) + **Tiket Customer Service**.
- **Pengajuan Penjual ketat** dengan validasi lengkap & upload foto usaha / dokumen pendukung.

### Penjual
- Beranda Penjual dengan foto profil bulat, status toko, banner auto-slide, dan notifikasi.
- **Kelola Produk**, **Pesanan Masuk** (foto produk asli & tracking resi), **Penawaran Aktif**, dan **Statistik Toko**.
- Dialog **Rekening Pembayaran Toko** (preview kartu live + pilihan cepat bank/e-wallet).
- **AI Bisnis Agent** untuk cek performa, cari calon pembeli, ubah stok/harga, dan kirim penawaran sesuai kebijakan.
- Manajemen **Komplain Toko** dan **Customer Service**.

### Super Admin
- Dashboard metrik platform & tren aktivitas, manajemen akun pengguna (ubah role, suspend/aktifkan, hapus), serta ekspor **PDF / DOCX / CSV**.
- Verifikasi pengajuan penjual dengan **preview & zoom foto usaha / dokumen**.
- Mediasi komplain, **Tiket CS** (termasuk peringatan langsung ke penjual), **AI Agent Super Admin** dengan konfirmasi HITL, dan **Audit Log**.

---

## Tech Stack

- **Frontend:** Flutter (Dart), `supabase_flutter`, `geolocator`, `image_picker`, `flutter_markdown`, `iconsax`
- **Backend:** Python, FastAPI, Pydantic, `google-genai`
- **Database & Auth:** Supabase (PostgreSQL, Auth, Storage, RLS, RPC)

---

## Cara Menjalankan secara Lokal

### 1. Migrasi Database (Supabase SQL Editor)
Jalankan file migrasi di folder `backend/supabase/`:
1. `schema.sql`
2. `seller_dashboard_migration.sql`
3. `review_seller_application.sql`
4. `admin_dashboard_metrics_migration.sql`
5. `admin_account_lifecycle_migration.sql`
6. `ai_approval_decision_migration.sql`
7. `complaints_migration.sql`
8. `admin_complaints_workflow.sql`
9. `profile_photo_and_location_migration.sql`
10. `seller_application_media_migration.sql`

### 2. Backend (FastAPI)
```bash
cd backend
cp .env.example .env
# Isi SUPABASE_URL, SUPABASE_ANON_KEY, SUPABASE_SERVICE_ROLE_KEY, GEMINI_API_KEY
python -m venv venv
# Windows PowerShell:
.\venv\Scripts\Activate.ps1
# macOS/Linux:
# source venv/bin/activate
pip install -r requirements.txt
.\venv\Scripts\Activate.ps1  
uvicorn app.main:app --reload
```
Dokumentasi API tersedia di `http://127.0.0.1:8000/docs`.

### 3. Frontend (Flutter)
```bash
cd frontend
cp .env.example .env
# Isi SUPABASE_URL, SUPABASE_ANON_KEY, dan URL backend bila berbeda
flutter pub get
flutter run --dart-define=BACKEND_API_URL=https://nusaniaga-api.vercel.app
```

> **Catatan Keamanan:** Jangan pernah meng-commit file `.env`, `SUPABASE_SERVICE_ROLE_KEY`, atau `GEMINI_API_KEY` ke repository.

---

## Catatan Teknis / Pengembangan Selanjutnya

- Saat ini beberapa state lokal demo (`ai_pending_actions.json`, `cs_tickets.json`, `shipment_tracking.json`) masih tersimpan sebagai file JSON di `backend/data/`. Untuk deployment multi-instance/production, direkomendasikan migrasi ke tabel Supabase.

---

## Pengumpulan Lomba (Lengkapi Sebelum Submit)

- **URL Deploy Web / APK:** `[Isi link di sini]`
- **Video Demo:** `[Isi link di sini]`
- **Pitch Deck / Proposal:** `[Isi link di sini]`
- **Akun Demo (Pembeli / Penjual / Super Admin):** `[Isi kredensial demo khusus juri — jangan gunakan password pribadi]`
