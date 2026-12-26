# aplikasi_economy_digital_ai

Frontend aplikasi Economy Digital AI berbasis Flutter.

## Font aplikasi

Aplikasi menggunakan font Akatab untuk seluruh teks. Berkas font dan lisensi
SIL Open Font License tersedia di `assets/fonts/`.

## Struktur folder `lib`

```text
lib/
├── main.dart
├── core/
│   ├── constants/
│   ├── network/
│   ├── routing/
│   └── utils/
├── data/
│   ├── models/
│   └── repositories/
└── presentation/
    ├── auth/
    ├── shared/
    ├── pembeli/
    │   ├── screens/
    │   └── widgets/
    ├── penjual/
    │   ├── screens/
    │   └── widgets/
    └── superadmin/
        ├── screens/
        └── widgets/
```

### Penjelasan folder

- `main.dart`: Entry point aplikasi Flutter.
- `core/constants/`: Konstanta global, seperti base URL API, warna, ukuran, dan konfigurasi tetap lainnya.
- `core/network/`: Konfigurasi HTTP client serta interceptor untuk menyimpan dan mengirim token JWT.
- `core/routing/`: Konfigurasi navigasi dan pengalihan halaman berdasarkan status login serta peran pengguna.
- `core/utils/`: Fungsi bantu, misalnya format rupiah, tanggal, dan validasi.
- `data/models/`: Model data Dart untuk pengguna, produk, pesanan, dan data respons API.
- `data/repositories/`: Kelas untuk berkomunikasi dengan backend, termasuk autentikasi dan endpoint pembeli, penjual, serta superadmin.
- `presentation/auth/`: Halaman login, registrasi, splash screen, dan pemulihan akun.
- `presentation/shared/`: Komponen UI yang dapat digunakan oleh semua peran, seperti tombol, loading, dialog, dan profil.
- `presentation/pembeli/screens/`: Halaman khusus pembeli, seperti katalog, detail produk, keranjang, checkout, dan riwayat pesanan.
- `presentation/pembeli/widgets/`: Widget khusus dan reusable untuk tampilan pembeli.
- `presentation/penjual/screens/`: Halaman khusus penjual, seperti dashboard toko, kelola produk, dan daftar pesanan masuk.
- `presentation/penjual/widgets/`: Widget khusus dan reusable untuk tampilan penjual.
- `presentation/superadmin/screens/`: Halaman khusus superadmin, seperti dashboard analitik, manajemen pengguna, dan verifikasi toko.
- `presentation/superadmin/widgets/`: Widget khusus dan reusable untuk tampilan superadmin.

## Struktur halaman Super Admin

Agar perubahan style tidak tercampur dengan akses data dan state, halaman
Super Admin menggunakan pembagian tanggung jawab berikut:

- `screens/`: entry point halaman; membuat dan membuang controller, lalu
  menghubungkan controller ke view.
- `views/` dan `components/`: susunan widget, layout, warna, serta interaksi UI.
  Perubahan visual sebaiknya dimulai dari folder ini.
- `controllers/`: state halaman, pemuatan data, pagination, filter, dan aksi
  pengguna. Controller menggunakan repository dan tidak membangun widget.
- `repositories/`: komunikasi HTTP dengan backend serta parsing respons.
- `models/`: bentuk data yang dipakai bersama oleh controller, repository,
  dan view.

Alur data umumnya:

```text
Screen -> Controller -> Repository -> Backend API
   \          |
    \------> View
```

Halaman yang hanya berupa placeholder belum memiliki alur data atau logic
terpisah sampai endpoint backend untuk halaman tersebut tersedia.

## Getting Started

This project is a starting point for a Flutter application.

A few resources to get you started if this is your first Flutter project:

- [Learn Flutter](https://docs.flutter.dev/get-started/learn-flutter)
- [Write your first Flutter app](https://docs.flutter.dev/get-started/codelab)
- [Flutter learning resources](https://docs.flutter.dev/reference/learning-resources)

For help getting started with Flutter development, view the
[online documentation](https://docs.flutter.dev/), which offers tutorials,
samples, guidance on mobile development, and a full API reference.
# digital-economy-AI-agents


## Menjalankan aplikasi lokal (Linux)

Jalankan backend dan frontend di terminal terpisah dari root repository.

### Backend

```bash
cd backend
test -f .env || cp .env.example .env  # isi konfigurasi Supabase di .env
python3 -m venv .venv  # jalankan sekali jika virtual environment belum ada
source .venv/bin/activate
python -m pip install -r requirements.txt
python -m uvicorn app.main:app --reload

.\venv\Scripts\Activate.ps1
uvicorn app.main:app --reload
```


Pastikan server berjalan dengan membuka `http://127.0.0.1:8000/health`.
Jalankan perintah `pip install` di environment yang sama dengan Uvicorn; jika
perintah `uvicorn` tidak ditemukan, `python -m uvicorn` akan menggunakan
environment Python yang sedang aktif.

### Frontend

```bash
cd frontend
flutter pub get
flutter run -d chrome --web-port 5173
```
R