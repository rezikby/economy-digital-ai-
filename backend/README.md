# Economy Digital Backend

Backend FastAPI untuk aplikasi Economy Digital dengan Supabase Auth dan pembatasan akses berbasis peran.

## Struktur

```text
backend/
├── venv/
├── .env.example
├── requirements.txt
└── app/
    ├── main.py
    ├── core/
    │   ├── config.py
    │   └── security.py
    ├── db/
    │   └── supabase.py
    ├── models/
    │   └── user.py
    ├── schemas/
    │   ├── user_schema.py
    │   └── product_schema.py
    └── api/
        ├── deps.py
        └── v1/
            ├── auth.py
            ├── pembeli.py
            ├── penjual.py
            └── admin.py
```

## Penjelasan folder

- `app/main.py`: Entry point FastAPI dan tempat semua router API digabungkan.
- `app/core/config.py`: Membaca konfigurasi dari environment atau file `.env`.
- `app/core/security.py`: Enum peran pengguna.
- `app/db/supabase.py`: Penghubung Supabase Auth dan Data API.
- `app/models/`: Model data pengguna.
- `app/schemas/`: Schema Pydantic untuk validasi request dan respons API.
- `app/api/deps.py`: Dependency autentikasi JWT dan pemeriksaan hak akses RBAC.
- `app/api/v1/auth.py`: Endpoint register, login, dan pembuatan token.
- `app/api/v1/pembeli.py`: Endpoint khusus peran pembeli.
- `app/api/v1/penjual.py`: Endpoint pengelolaan produk milik penjual.
- `app/api/v1/admin.py`: Endpoint pengelolaan data khusus superadmin.

## Menjalankan

```bash
cd backend
cp .env.example .env
python3 -m venv .venv  # jalankan sekali jika virtual environment belum ada
source .venv/bin/activate
python -m pip install -r requirements.txt
python -m uvicorn app.main:app --reload
```

Dokumentasi Swagger tersedia di `http://127.0.0.1:8000/docs`.

Untuk Flutter Web, backend mengizinkan `http://localhost:5173` dan
`http://127.0.0.1:5173` secara default. Jika memakai origin lain, atur
`CORS_ORIGINS` sebagai JSON array di `.env`, misalnya:

```env
CORS_ORIGINS=["http://localhost:5173","http://127.0.0.1:5173"]
```

## Supabase Auth dan Data API

Backend memakai Supabase Auth untuk register/login dan Supabase Data API untuk
profil, produk, serta pesanan. Salin `.env.example` menjadi `.env`. Operasi
Super Admin untuk membaca, mengubah, dan menghapus akun membutuhkan
`SUPABASE_SERVICE_ROLE_KEY` di environment backend. Key ini hanya boleh disimpan
di server backend, tidak boleh dimasukkan ke Flutter, repository, atau dibagikan
melalui chat. Route manajemen akun tetap memverifikasi access token Super Admin
sebelum menggunakan key tersebut.
Halaman Pengguna juga dapat mengganti role Buyer dan Seller; pergantian role
memperbarui kolom `role` dan flag `is_buyer`/`is_seller` sekaligus tanpa
menghapus data produk atau pesanan.
Dashboard Super Admin mengambil metrik stok, jumlah akun/transaksi, dan tren
aktivitas tujuh hari melalui satu RPC agregat Supabase. Backend tetap dapat
menampilkan metrik dasar dari RPC versi lama; tren dan rincian stok akan
ditandai belum tersedia sampai migration berikut dijalankan:
[`supabase/admin_dashboard_metrics_migration.sql`](./supabase/admin_dashboard_metrics_migration.sql)
di Supabase SQL Editor agar fungsi RPC menyediakan field tren dan stok yang
dibutuhkan UI. Status Gemini menunjukkan ketersediaan konfigurasi API key,
bukan hasil ping ke layanan Gemini.
Dashboard, daftar Pengguna, dan Pengajuan Seller diperbarui diam-diam setiap
lima detik saat halamannya aktif.
Halaman Audit Log memakai `GET /api/v1/admin/audit-logs` untuk membaca semua
kolom dan seluruh rekaman dari tabel `seller_audit_logs`. Endpoint memerlukan
access token Super Admin, menggunakan paginasi, dan membaca data melalui
service role backend. Buka satu aktivitas untuk melihat nilai lengkap tiap
kolom, termasuk metadata.

Ekspor daftar pengguna tersedia melalui `GET /api/v1/admin/users/export` dengan
`format=pdf`, `format=docx`, atau `format=csv`. Filter tipe akun, pencarian, dan
tanggal bergabung yang aktif pada tabel diterapkan juga pada file ekspor. PDF
dan DOCX memakai template laporan landscape dengan ringkasan akun, header tabel
berulang, dan nomor halaman; CSV mempertahankan format tabel yang mudah dibuka
di Excel. Waktu pembuatan akun pada semua format menggunakan UTC.

Daftar pengajuan toko dimuat oleh halaman Super Admin melalui
`GET /api/v1/admin/seller-applications`. Endpoint ini memerlukan access token
Super Admin dan `SUPABASE_SERVICE_ROLE_KEY` backend; endpoint mengirim semua
kolom tabel untuk ditampilkan pada detail, sementara tabel utama hanya
menampilkan nama pemohon, usaha, foto, URL dokumen, kategori, dan status.
Tombol Terima mengubah status menjadi `APPROVED`, mengganti
`profiles.role` menjadi `penjual`, menonaktifkan `profiles.is_buyer`, dan
mengaktifkan `profiles.is_seller`;
tombol Tolak mengubah status menjadi `REJECTED`.
Key tidak boleh disimpan di aplikasi Flutter. Jalankan
[`supabase/review_seller_application.sql`](./supabase/review_seller_application.sql)
di Supabase SQL Editor setelah schema dan migration Seller. File tersebut
memberi izin ke `service_role` dan membuat fungsi review atomik yang menetapkan
role serta flag Seller sekaligus. Fungsi hanya dapat dipanggil melalui backend
dan hanya memproses pengajuan berstatus `PENDING`.

AI Super Admin juga dapat menyiapkan penonaktifan/pengaktifan kembali atau
penghapusan permanen akun Buyer/Seller. Setiap perubahan memerlukan persetujuan
terpisah dari Super Admin; akun Super Admin tidak dapat menjadi target.
AI juga dapat menyiapkan undangan akun Buyer melalui email dengan
`/tambah-buyer <nama> <email/username Gmail>`; jika hanya username yang
diberikan, backend otomatis menambahkan `@gmail.com` dan menampilkan alamat
lengkapnya di kartu persetujuan. Username Gmail harus minimal 6 karakter agar
sesuai validasi Supabase Auth. Email harus aktif dan dapat menerima undangan;
undangan baru dikirim setelah disetujui dan pengguna membuat password sendiri.
AI tidak membuat akun Seller langsung;
Seller tetap melalui pendaftaran dan persetujuan pengajuan Seller. Pastikan
email/SMTP Supabase sudah dikonfigurasi untuk pengiriman undangan.
Perintah `/produk <kata kunci|semua>` untuk Super Admin membaca semua kolom
yang dikembalikan tabel `products`. Hasil default 20 baris (maksimal 50) per
halaman; AI melanjutkan halaman berikutnya saat diminta mengambil seluruh data.
Penghapusan permanen menghapus akun Auth dan profil beserta bisnis/produk
Seller, penawaran, pesanan, pembayaran, dan detail transaksi terkait. Ini
permanen dan tidak dapat dibatalkan. Penonaktifan hanya mengubah
`profiles.account_status` menjadi `SUSPENDED` dan dapat dipulihkan kembali ke
`ACTIVE`. Perintah massal yang tersedia:

- Aktifkan kembali semua akun Buyer/Seller yang `SUSPENDED`.
- Hapus permanen semua akun Buyer/Seller yang `SUSPENDED`.
- Hapus permanen semua akun Buyer/Seller, baik `ACTIVE` maupun `SUSPENDED`.

Perintah massal menampilkan jumlah dan pratinjau hingga 25 target pertama
sebelum satu persetujuan eksplisit; jika lebih banyak, jumlah sisanya juga
ditampilkan dan ikut dalam aksi. Super Admin selalu dikecualikan. RPC
`admin_manage_accounts_bulk` memeriksa ulang cakupan target dan menjalankan
pengaktifan atau penghapusan dalam satu transaksi.

Sebelum menjalankan backend, buka **Supabase Dashboard > SQL Editor**, lalu
jalankan isi [`supabase/schema.sql`](./supabase/schema.sql). Script membuat
tabel profil/produk/pesanan/pengajuan seller, grant akses, RLS, dan trigger
profil saat akun Auth didaftarkan. Pastikan schema `public` tersedia di
pengaturan Data API.
Setelah itu, jalankan
[`supabase/seller_dashboard_migration.sql`](./supabase/seller_dashboard_migration.sql)
kemudian
[`supabase/review_seller_application.sql`](./supabase/review_seller_application.sql),
dan terakhir
[`supabase/admin_account_lifecycle_migration.sql`](./supabase/admin_account_lifecycle_migration.sql).
Migration ini membatasi akses RLS untuk akun `SUSPENDED` (termasuk sesi JWT
yang masih aktif), memastikan kolom profil yang dibutuhkan trigger signup
(`name`) tersedia, menyiapkan tabel audit aksi AI, dan membuat RPC
`admin_delete_user_cascade` dan `admin_manage_accounts_bulk` untuk menghapus
data terkait atau memproses aksi massal dalam satu transaksi. Migration juga
menormalkan profil Buyer/Seller/Super Admin lama dan memastikan role serta
flag role selalu konsisten, serta menyediakan RPC ringkasan dashboard
`admin_dashboard_summary` yang hanya dapat dipanggil service role.
Jika migration ini sebelumnya sudah dijalankan, jalankan ulang file yang telah
diperbarui agar fungsi RPC tersedia. Jangan berikan akses `service_role` kepada
Flutter atau pengguna akhir.

Menu **Kebijakan AI** memakai tabel `public.ai_policies` yang sudah ada, tanpa
migrasi tambahan. Chat aplikasi menerapkan kebijakan aktif `GLOBAL` dan
kebijakan `BUSINESS` tanpa `agent_id`; `auto_approve_transactions` tidak
menonaktifkan konfirmasi manual. Super Admin dapat menghapus kebijakan dari
layar Kebijakan AI setelah menyetujui dialog konfirmasi; penghapusan bersifat
permanen.

Halaman **Persetujuan AI** membaca antrean dari `public.ai_approvals` dan
konteksnya dari `public.ai_tasks` serta `public.ai_agents`. Sebelum memakai
fitur keputusan, jalankan `supabase/ai_approval_decision_migration.sql` di
Supabase SQL Editor. Persetujuan mengubah task menjadi `QUEUED`; hal ini hanya
mengantrekannya dan tidak menjamin eksekusi karena pemroses task harus tersedia
terpisah.

Halaman **Monitoring AI** membaca ringkasan status agent/task dan aktivitas
terbaru dari `public.ai_agents`, `public.ai_tasks`, `public.ai_tool_logs`, dan
`public.ai_audit_logs`. Halaman ini hanya untuk pemantauan dan tidak mengubah
atau mengeksekusi task.

Halaman **Komplain** membaca laporan, percakapan, riwayat, lampiran, dan data
pesanan terkait dari tabel `public.complaints`, `public.complaint_messages`,
`public.complaint_events`, `public.complaint_attachments`, `public.orders`, dan
`public.profiles`. Untuk mengaktifkan tombol peninjauan, balasan/catatan,
keputusan, dan penutupan kasus, jalankan
[`supabase/admin_complaints_workflow.sql`](./supabase/admin_complaints_workflow.sql)
di Supabase SQL Editor. Mutasi dilakukan atomik dan setiap tindakan dicatat di
`complaint_events`. Keputusan Refund, kirim ulang, voucher, atau pembatalan
hanya direkam; fitur ini tidak mengubah pembayaran atau pesanan secara
otomatis. Bukti diunduh melalui tautan sementara yang dibuat backend; jangan
memberikan `SUPABASE_SERVICE_ROLE_KEY` ke aplikasi Flutter.

Pendaftaran publik hanya dapat membuat peran pembeli atau penjual. Untuk
menjadikan akun Super Admin, atur role dan status akun di **App Metadata**
Supabase Auth menjadi `{"role":"superadmin","status":"active"}`. Endpoint
verifikasi login admin memeriksa metadata ini di backend; perubahan role dari
frontend atau `user_metadata` tidak memberikan akses Super Admin. Migration
account lifecycle menyinkronkan `profiles.role` dan semua flag role dengan App
Metadata. Untuk admin baru, setelah mengatur App Metadata, sinkronkan profil
agar kebijakan RLS Supabase memberikan akses:

```sql
update public.profiles
set role = 'superadmin',
    is_buyer = false,
    is_seller = false,
    is_superadmin = true
where email = 'email-admin-anda@example.com';
```

Login Super Admin tersedia dari tombol **Login Super Admin** pada onboarding.
Form memvalidasi email dan password, lalu backend memverifikasi role dan status
akun sebelum dashboard dibuka.

Jika konfirmasi email diaktifkan pada Supabase Auth, user perlu mengonfirmasi
email sebelum login. Password dikelola oleh Supabase Auth dan tidak disimpan
di tabel profil.
