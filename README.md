# Nusaniaga — Platform Ekonomi Digital Lokal & Agentic AI

> **GDGoC IPB Tech League 2026 — Software Development**
> Tema: *"Agentic Era: Human-AI Collaboration in the Digital Economy"*
> Tim: **NusaNiaga** — Rezi, M. Iqbal Patih, Rayhan Ikram *(Politeknik Manufaktur Negeri Bangka Belitung)*

**Nusaniaga** adalah aplikasi *e-commerce* lokal berbasis **Flutter + FastAPI + Supabase + Google Gemini** yang berfokus pada komoditas dan produk lokal (pertanian, perikanan, UMKM, kerajinan, perdagangan). Aplikasi ini menghubungkan **Pembeli, Penjual, dan Super Admin** dengan fitur **tawar-menawar langsung**, **chat per produk**, **komplain SLA 24/48 jam**, serta **Agen AI multi-peran** yang terhubung ke basis data nyata dengan kendali penuh manusia (*Human-in-the-Loop*).

### Tautan Cepat
- **Backend Live (Vercel, 24/7):** https://nusaniaga-api.vercel.app
- **Cek Status Server:** https://nusaniaga-api.vercel.app/health
- **Dokumentasi API (Swagger UI):** https://nusaniaga-api.vercel.app/docs
- **Halaman Reset Kata Sandi:** https://nusaniaga-api.vercel.app/reset-password
- **Repositori Kode:** https://github.com/rezikby/economy-digital-ai-
- **APK Android (GitHub Release):** `https://github.com/rezikby/economy-digital-ai-/releases/tag/v1.0.0`
- **Video Demo (*One Take*):** `[Isi tautan YouTube Unlisted / Google Drive]`

---

## 1. Fitur Utama (*Key Features*)

### Pemenuhan 4 Kriteria Teknis Agentic AI
| # | Kriteria | Implementasi di Nusaniaga |
|---|---|---|
| 1 | **Beyond Text Generation** | Agen melakukan kueri basis data nyata, menyusun draf aksi (pesanan, penawaran, perubahan stok/harga, moderasi admin), mencatat `ai_audit_logs`, dan menampilkan kartu interaktif di UI. |
| 2 | **Tool Calling / Action Execution** | Menggunakan native **Gemini Function Calling** (`backend/app/services/ai_agent.py`) dengan **22 *tool* unik** (24 deklarasi per peran) yang dibatasi RBAC serta validasi kebijakan bisnis (`ai_policy.py`: batas diskon, harga minimum, wilayah jual). |
| 3 | **Reasoning & Task Decomposition** | Mendukung *multi-step tool loop* adaptif (cek data & paginasi → validasi kebijakan → susun draf). UI menampilkan kartu **`Alur Kerja Agen`** bernomor secara langsung hingga *checkpoint* HITL. |
| 4 | **Human-in-the-Loop (HITL)** | Seluruh aksi yang mengubah basis data wajib melewati *approval gate* (`requires_approval: true`, TTL 15 menit). Pengguna menekan **`Setujui & Eksekusi` / `Setujui & Hapus`** atau **`Tolak`** sebelum perubahan dijalankan ke Supabase. |

### Daftar *Tool* AI per Peran
- **Pembeli (5):** `cari_produk`, `lihat_pesanan_saya`, `lihat_permintaan_saya`, `buat_permintaan_produk`, `buat_pesanan_langsung`
- **Penjual (9):** `lihat_produk_toko_saya`, `lihat_pesanan_masuk_toko`, `lihat_permintaan_pembeli_terbuka`, `cari_calon_pembeli`, `kirim_penawaran_ke_pembeli`, `kirim_penawaran_langsung_ke_pembeli`, `ubah_stok_produk`, `ubah_harga_produk`, `cari_produk`
- **Super Admin (10):** `ringkasan_platform`, `lihat_pengajuan_seller_pending`, `proses_pengajuan_seller`, `buat_pengguna_buyer`, `atur_status_pengguna`, `hapus_pengguna`, `aktifkan_semua_akun_suspend`, `hapus_semua_akun_suspend`, `hapus_semua_akun`, `cari_produk`

### Fitur per Peran Pengguna
- **Pembeli:** Beranda produk lokal dengan foto profil bulat & GPS otomatis, katalog & filter 5 kategori, **Tawar Harga** langsung di halaman produk, **Chat Langsung per produk** (foto profil asli penjual, **edit/hapus/geser-balas pesan**, & tanggal chatting), tombol **Chat Penjual** langsung dari **Penawaran Masuk** maupun **jawaban AI**, permintaan khusus (*Request AI*), penawaran masuk (batas waktu 5 menit), alur pesanan seragam (**Menunggu → Diproses → Dikirim → Selesai**), checkout transfer rekening toko, pelacakan resi, komplain SLA 24/48 jam (kirim ulang / pengembalian dana dengan **preview & zoom bukti refund**), tiket CS, **Lupa Kata Sandi**, auto-login, **push notification Android (FCM)**, dan pengajuan menjadi penjual.
- **Penjual:** Kelola produk/stok/harga minimum, pesanan masuk & konfirmasi pembayaran sebelum memproses + input kurir/resi, penawaran aktif & tombol **Chat Pembeli** (termasuk dari jawaban AI), statistik toko, dialog rekening pembayaran toko, **Chat Langsung** dengan pembeli (**edit/hapus/geser-balas pesan** & tanggal chatting), komplain toko (dengan **upload foto bukti transfer refund**), tiket CS, **push notification Android (FCM)**, **Lupa Kata Sandi**, dan **AI Bisnis Agent**.
- **Super Admin:** Dasbor metrik platform & tren aktivitas, manajemen akun pengguna (aktifkan/suspend/hapus + ekspor **PDF / DOCX / CSV**), verifikasi pengajuan penjual (*preview & zoom* foto usaha), mediasi komplain, tiket CS (termasuk peringatan ke penjual), kebijakan AI, antrean persetujuan AI, monitoring AI, dan *audit log*.

### Arsitektur Sistem
```text
┌───────────────────────────┐
│   Flutter Frontend        │
│   (Android / Web)         │
│  Pembeli | Penjual | Admin│
└─────────────┬─────────────┘
              │ REST API (JWT) + Supabase Auth / Storage / RPC
              ▼
┌───────────────────────────┐        ┌──────────────────────────┐
│   FastAPI Backend (Vercel)│───────▶│   Google Gemini API      │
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

## 2. Teknologi yang Digunakan (*Tech Stack*)

| Lapisan | Teknologi & Pustaka Utama | Versi |
|---|---|---|
| **Frontend** | Flutter SDK / Dart SDK | `3.50.0` / `^3.12.2` |
| **UI & Utilitas Klien** | `supabase_flutter`, `http`, `geolocator`, `geocoding`, `image_picker`, `file_saver`, `flutter_markdown_plus`, `flutter_svg`, `iconsax_flutter`, `flutter_local_notifications`, `shared_preferences`, `firebase_core`, `firebase_messaging` | `2.18.5`, `1.7.0`, `14.2.0`, `5.1.0`, `1.2.4`, `0.4.0`, `1.1.0`, `2.6.0`, `1.0.1`, `23.2.0`, `2.5.6`, `5.3.0`, `17.2.0` |
| **Backend API** | Python, FastAPI, Uvicorn, Pydantic Settings, HTTPX | `3.12–3.14`, `>=0.115`, `>=0.34`, `>=2.7`, `>=0.27` |
| **Agen AI** | Google Gen AI SDK (`google-genai`), model `gemini-3.5-flash-lite` *(fallback 2.5 / 2.0 Flash)* | `>=1.0,<2.0` |
| **Ekspor & Dokumen** | `reportlab` (PDF), `python-docx` (DOCX), `python-multipart`, `email-validator` | `>=4.2`, `>=1.1`, `>=0.0.20`, `>=2.2` |
| **Basis Data & Cloud** | Supabase (PostgreSQL, GoTrue Auth, RLS, RPC, Storage), Firebase Cloud Messaging (FCM), & Vercel (`@vercel/python`) | Cloud Managed |

---

## 3. Prasyarat Sistem (*System Prerequisites*)

- **Flutter SDK** `>= 3.47` (diuji pada `3.50.0`) & **Dart** `>= 3.12.2`
- **Python** `>= 3.11` (diuji pada `3.12` / `3.14`)
- **Android SDK** `compileSdk 37` + **Java JDK 17** *(jika ingin melakukan build APK Android)*
- Akun **Supabase** (untuk PostgreSQL, Auth, & Storage)
- **Google Gemini API Key** (dari Google AI Studio)
- Koneksi internet aktif

---

## 4. Variabel Lingkungan (*Environment Variables*)

Salin `backend/.env.example` menjadi `backend/.env`. **Jangan pernah meng-commit file `.env` atau kunci rahasia ke repositori.**

### Backend (`backend/.env` / Vercel Environment Variables)
| Nama Variabel | Wajib | Keterangan |
|---|---|---|
| `APP_NAME` | Tidak | Nama layanan API (contoh: `Nusaniaga API`) |
| `DEBUG` | Tidak | `true` untuk lokal, **`false`** untuk produksi/Vercel |
| `SUPABASE_URL` | Ya | URL proyek Supabase (contoh: `https://<project-id>.supabase.co`) |
| `SUPABASE_PUBLISHABLE_KEY` | Ya | Kunci publik (*publishable/anon key*) Supabase |
| `SUPABASE_SERVICE_ROLE_KEY` | Ya | Kunci *service role* Supabase (**hanya di server, jangan di klien!**) |
| `GEMINI_API_KEY` | Ya | API key Google Gemini untuk fitur *Agentic AI* |
| `GEMINI_MODEL` | Tidak | Model utama (bawaan: `gemini-3.5-flash-lite`) |
| `CORS_ORIGINS` | Tidak | Daftar origin JSON yang diizinkan (contoh: `["http://localhost:5173"]`) |
| `FIREBASE_SERVICE_ACCOUNT_JSON` | Opsional | JSON *service account* Firebase (mentah atau base64) untuk mengirim *push notification* FCM ke Android |

### Frontend (`frontend/` — Opsional via `--dart-define`)
Secara bawaan aplikasi sudah mengarah ke backend produksi **`https://nusaniaga-api.vercel.app`**. Override hanya jika ingin menguji ke backend lokal:

| Flag `--dart-define` | Nilai Bawaan | Keterangan |
|---|---|---|
| `BACKEND_API_URL` | `https://nusaniaga-api.vercel.app` | Alamat server FastAPI |

---

## 5. Cara Menjalankan (*Getting Started*)

### A. Install Langsung APK Android (Paling Cepat)
1. Unduh file **`app-release.apk`** (`~46,9 MB`, mendukung `arm64-v8a` & `armeabi-v7a`) dari halaman **GitHub Releases** pada repositori ini.
2. Buka file APK di perangkat Android; jika muncul peringatan *Play Protect / Sumber tidak dikenal*, pilih **Detail lainnya → Tetap instal**.
3. Aplikasi langsung terhubung ke Supabase & backend produksi `https://nusaniaga-api.vercel.app` tanpa perlu menjalankan server lokal.
4. Izinkan akses **Notifikasi** & **Lokasi** saat diminta agar *push notification* & deteksi koordinat otomatis berjalan.

### B. Menjalankan Secara Lokal (Backend + Frontend)

#### 1. Migrasi Basis Data (Supabase SQL Editor)
Jalankan 12 skrip SQL di folder `backend/supabase/` secara berurutan:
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
11. `direct_chat_migration.sql` *(chat langsung pembeli–penjual per produk, edit/hapus/balas pesan, RPC profil aman, & trigger nama toko)*
12. `fcm_tokens_migration.sql` *(penyimpanan token perangkat Android untuk push notification FCM)*

#### 2. Backend (FastAPI)
```bash
cd backend
cp .env.example .env
# Isi SUPABASE_URL, SUPABASE_PUBLISHABLE_KEY, SUPABASE_SERVICE_ROLE_KEY, GEMINI_API_KEY
python -m venv venv
# Windows PowerShell:
.\venv\Scripts\Activate.ps1
# macOS/Linux:
# source venv/bin/activate
pip install -r requirements.txt
uvicorn app.main:app --reload
```
Dokumentasi API lokal tersedia di `http://127.0.0.1:8000/docs`.

#### 3. Frontend (Flutter)
```bash
cd frontend
flutter pub get
# Langsung pakai backend produksi Vercel:
flutter run
# Atau arahkan ke backend lokal:
flutter run --dart-define=BACKEND_API_URL=http://127.0.0.1:8000
```

#### 4. Build APK Android Rilis
```bash
cd frontend
flutter build apk --release
# Hasil build: frontend/build/app/outputs/flutter-apk/app-release.apk
```

---

## 6. Contoh Penggunaan (*Usage Example*)

### Cek Kesehatan Backend
```bash
curl https://nusaniaga-api.vercel.app/health
# Respons: {"status":"ok"}
```

### Contoh Perintah Agen AI (di Panel **AI Assistant**)
- **Pembeli:**
  - *Read-only:* `Produk apa saja yang tersedia di bawah Rp50.000?`
  - *HITL (menunggu persetujuan):* `Buatkan pesanan 2 kg cabe ke alamat Jl. Contoh No. 10, HP 081234567890` → periksa kartu **Alur Kerja Agen** & draf konfirmasi → tekan **`Setujui & Eksekusi`** atau **`Tolak`**.
- **Penjual:**
  - *Read-only:* `Tampilkan daftar produk toko saya dan pesanan masuk`
  - *Read-only:* `Carikan calon pembeli yang cocok untuk produk cabe saya`
  - *HITL (menunggu persetujuan):* `Ubah harga produk cabe menjadi Rp85.000` → tinjau validasi harga minimum & klik **`Setujui & Eksekusi`**.
- **Super Admin:**
  - *Read-only:* `Tampilkan ringkasan platform dan pengajuan penjual pending`
  - *HITL (menunggu persetujuan):* `Setujui pengajuan penjual yang sedang pending`

---

## 7. Akun Demo (*Demo Credentials*)

> **Penting:** Gunakan akun sintetis/khusus penjurian (jangan cantumkan kata sandi email pribadi di repositori publik).

| Peran | Email Demo | Password Demo | Halaman / Akses |
|---|---|---|---|
| **Super Admin** | `rezikobay75@gmail.com` | `230107Rezi` | Dasbor Metrik, Verifikasi Toko, Komplain, CS, AI Admin |

> *Untuk peran **Pembeli** & **Penjual**, juri dapat langsung membuat akun dengan email sendiri melalui menu **Daftar** di dalam aplikasi (pengajuan menjadi Penjual dapat disetujui melalui akun Super Admin).*

---

## 8. Catatan Teknis & Batasan Saat Ini

- Pada *hosting* serverless gratis **Vercel**, beberapa berkas JSON lokal pendukung (`ai_pending_actions.json`, `cs_tickets.json`, `complaint_refunds.json`, `seller_bank_accounts.json`, `shipment_tracking.json`) otomatis ditulis ke `/tmp/nusaniaga_data` sehingga bersifat sementara saat *cold start*. Seluruh data transaksi utama (pengguna, produk, permintaan, penawaran, pesanan, komplain, chat langsung, & audit log) tersimpan permanen di **Supabase PostgreSQL**.
- Notifikasi Android menggabungkan **Firebase Cloud Messaging (FCM)** untuk *push notification* saat aplikasi ditutup (*swipe close*) / layar terkunci dan **`flutter_local_notifications`** saat aplikasi sedang dibuka. Pengiriman FCM aktif selama `FIREBASE_SERVICE_ACCOUNT_JSON` terkonfigurasi di Vercel.
- Rencana pengembangan berikutnya: migrasi 5 state JSON ke PostgreSQL/Redis, integrasi pembayaran otomatis (QRIS/VA), serta pelacakan ekspedisi *real-time*.

---

## 9. Lisensi & Ucapan Terima Kasih (*License & Acknowledgments*)

### Lisensi
Proyek ini dikembangkan untuk kompetisi **GDGoC IPB Tech League 2026** dan dilisensikan di bawah ketentuan **MIT License** (kecuali aset merek/logo **Nusaniaga**).

### Atribusi Pustaka & Sumber Daya Pihak Ketiga
- **Framework & SDK:** [Flutter](https://flutter.dev/) (BSD-3-Clause), [FastAPI](https://fastapi.tiangolo.com/) (MIT), [Supabase](https://supabase.com/) (Apache-2.0), [Google Gen AI SDK](https://github.com/googleapis/python-genai) (Apache-2.0), [Firebase Cloud Messaging](https://firebase.google.com/docs/cloud-messaging).
- **Pustaka Utama Flutter:** `supabase_flutter`, `http`, `geolocator`, `geocoding`, `image_picker`, `file_saver`, `flutter_markdown_plus`, `flutter_svg`, `iconsax_flutter`, `flutter_local_notifications`, `shared_preferences`, `firebase_core`, `firebase_messaging`.
- **Pustaka Utama Python:** `uvicorn`, `pydantic-settings`, `httpx`, `python-multipart`, `email-validator`, `reportlab`, `python-docx`.
- **Tipografi & Ikon:** Font **Akatab** (SIL Open Font License) & ikon **Material Symbols / Iconsax**.
- **Alat Bantu Pengembangan:** Tim memanfaatkan alat bantu AI dalam proses *brainstorming*, dokumentasi, peninjauan kode, dan *debugging* sebagaimana dideklarasikan secara resmi pada Surat Pernyataan Orisinalitas.
