# Audit Performa Halaman Super Admin

## Ringkasan arsitektur yang ditemukan

Aplikasi ini **tidak memakai Firebase**. Frontend menggunakan Flutter dan
`supabase_flutter`/HTTP; backend menggunakan FastAPI, Supabase Auth, Supabase
Data API, PostgreSQL, dan Supabase Storage. Tidak ditemukan Firebase SDK atau
konfigurasi Firebase dalam proyek. Karena itu Firebase Authentication,
Firestore, Realtime Database, Cloud Functions, Performance Monitoring,
Crashlytics, dan Firebase Security Rules tidak berlaku untuk implementasi ini.
Firebase tidak ditambahkan hanya untuk memenuhi daftar audit.

## Perubahan performa yang diterapkan

- Ringkasan dashboard Super Admin kini memanggil satu RPC agregat
  `admin_dashboard_summary`, bukan sembilan request hitung terpisah.
- Polling dashboard dan daftar pengguna diperjarang dari tiga menjadi lima
  detik; pembaruan berjalan tanpa tombol atau indikator refresh. Pengajuan
  Seller juga memakai polling senyap lima detik.
- Ukuran decode bitmap gambar pada thumbnail Produk dan Pengajuan Seller
  dibatasi sesuai ukuran tampil. Ini mengurangi pemakaian memori decode, bukan
  ukuran transfer gambar.
- Toolbar daftar Pengguna ditata ulang untuk layar sempit dan kolom Aksi
  diperlebar agar tiga tombol aksi tidak meluap.

## Hasil aktual dan status

| Layanan/komponen | Parameter | Target | Aktual | Status |
|---|---|---:|---|---|
| Firebase Auth | Login, pemulihan sesi, refresh token | Sesuai target Auth | Tidak digunakan | N/A |
| Supabase Auth | Login dan pemulihan sesi admin | Login ≤ 1,5 dtk; pemulihan ≤ 500 ms | Belum diukur pada Supabase/perangkat nyata | Belum diukur |
| Flutter | Validasi formulir lokal | ≤ 100 ms | Belum diukur dengan benchmark | Belum diukur |
| Dashboard Admin | Waktu pemuatan dashboard | ≤ 1,5 dtk | Belum diukur end-to-end dengan Supabase | Belum diukur |
| Supabase/PostgreSQL | Query sederhana | ≤ 500 ms | Belum diukur pada database proyek | Belum diukur |
| Dashboard Admin | Request agregasi metrik | Satu request backend ke Supabase | Satu pemanggilan RPC untuk sembilan metrik; waktu aktual belum diukur | Optimasi diterapkan; latensi belum diukur |
| Supabase Storage | Upload file 5 MB | ≤ 5 dtk | Belum diukur | Belum diukur |
| Firebase Cloud Functions | Latensi P95 | ≤ 2 dtk | Tidak digunakan | N/A |
| Firebase Performance Monitoring | Trace startup, layar, jaringan, CRUD | Tersedia untuk perangkat nyata | Tidak digunakan/terpasang | N/A |
| Firebase Crashlytics | Fatal/non-fatal crash reporting | Terintegrasi | Tidak digunakan/terpasang | N/A |
| Firebase Security Rules | Akses data | Tidak terbuka untuk production | Tidak digunakan; akses data memakai RLS Supabase dan pemeriksaan backend | N/A |
| Flutter UI | Rendering | 60 FPS | Belum diukur pada perangkat; widget test bukan pengukuran FPS | Belum diukur |

### Pengukuran lokal yang tersedia

`GET /health` backend lokal diuji sebanyak 30 request berurutan: median
**0,65 ms**, P95 **1,53 ms**, rentang **0,50–56,57 ms**. Ini hanya mengukur
endpoint health lokal; angka tersebut **bukan** latensi login, dashboard,
query Supabase, jaringan produksi, atau rendering Flutter, sehingga tidak
digunakan untuk menyatakan target layanan tersebut lulus.

## Validasi dan batasan

- 30 test backend `tests.test_supabase_auth` lulus.
- Flutter Analyze pada file Super Admin yang disentuh lulus tanpa diagnostic.
- Test Dashboard, Pengajuan Seller, dan Produk lulus. Test daftar Pengguna
  masih memiliki empat assertion yang tidak sesuai dengan UI saat ini:
  mengharapkan teks inisial `BS`, teks total persis `31` walaupun UI
  menampilkan `31 akun`, dan placeholder pencarian lama. Hasil test tidak lagi
  menunjukkan overflow toolbar/tombol aksi, tetapi keseluruhan suite UI belum
  hijau.
- Migration RPC belum diterapkan atau diuji terhadap database Supabase proyek.
  Jalankan ulang
  [`backend/supabase/admin_account_lifecycle_migration.sql`](./backend/supabase/admin_account_lifecycle_migration.sql)
  di Supabase SQL Editor setelah schema, migration Seller, dan
  `review_seller_application.sql`, sebelum deploy backend yang memakai RPC.
- Nilai latensi Supabase, performa perangkat nyata, upload 5 MB, offline, dan
  FPS belum tersedia; hasilnya sengaja ditandai belum diukur, bukan
  diperkirakan.
