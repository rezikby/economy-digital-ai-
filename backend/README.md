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
source venv/bin/activate
pip install -r requirements.txt
uvicorn app.main:app --reload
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
menukar flag `is_buyer`/`is_seller` tanpa menghapus data produk atau pesanan.

Ekspor daftar pengguna tersedia melalui `GET /api/v1/admin/users/export` dengan
`format=pdf`, `format=docx`, atau `format=csv`. Filter tipe akun, pencarian, dan
tanggal bergabung yang aktif pada tabel diterapkan juga pada file ekspor.

Daftar pengajuan toko dimuat oleh halaman Super Admin melalui
`GET /api/v1/admin/seller-applications`. Endpoint ini memerlukan access token
Super Admin dan `SUPABASE_SERVICE_ROLE_KEY` backend; endpoint mengirim semua
kolom tabel untuk ditampilkan pada detail, sementara tabel utama hanya
menampilkan nama pemohon, usaha, foto, URL dokumen, kategori, dan status.
Tombol Terima mengubah status menjadi `APPROVED`, mengganti
`profiles.is_buyer` menjadi `false`, dan mengaktifkan `profiles.is_seller`;
tombol Tolak mengubah status menjadi `REJECTED`.
Key tidak boleh disimpan di aplikasi Flutter. Jika tabel
`seller_applications` sudah dibuat sebelumnya, jalankan
[`supabase/review_seller_application.sql`](./supabase/review_seller_application.sql)
di Supabase SQL Editor. File tersebut memberi izin baca ke `service_role` dan
membuat fungsi review atomik. File tersebut juga memberi izin hapus pengajuan
ke `service_role`; endpoint hapus hanya menghapus baris pengajuan, bukan akun
pemohon atau file di Storage. Fungsi review hanya dapat dipanggil melalui
backend dan hanya memproses pengajuan berstatus `PENDING`.

Sebelum menjalankan backend, buka **Supabase Dashboard > SQL Editor**, lalu
jalankan isi [`supabase/schema.sql`](./supabase/schema.sql). Script membuat
tabel profil/produk/pesanan/pengajuan seller, grant akses, RLS, dan trigger
profil saat akun Auth didaftarkan. Pastikan schema `public` tersedia di
pengaturan Data API.

Pendaftaran publik hanya dapat membuat peran pembeli atau penjual. Untuk
menjadikan akun Super Admin, atur role dan status akun di **App Metadata**
Supabase Auth menjadi `{"role":"superadmin","status":"active"}`. Endpoint
verifikasi login admin memeriksa metadata ini di backend; perubahan role dari
frontend atau `user_metadata` tidak memberikan akses Super Admin. Profil juga
perlu memiliki role yang sama agar endpoint administrasi berbasis profil dapat
menerapkan RBAC:

```sql
update public.profiles
set role = 'superadmin'
where email = 'email-admin-anda@example.com';
```

Login Super Admin tersedia dari tombol **Login Super Admin** pada onboarding.
Form memvalidasi email dan password, lalu backend memverifikasi role dan status
akun sebelum dashboard dibuka.

Jika konfirmasi email diaktifkan pada Supabase Auth, user perlu mengonfirmasi
email sebelum login. Password dikelola oleh Supabase Auth dan tidak disimpan
di tabel profil.
