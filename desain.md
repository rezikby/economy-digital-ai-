# desain.md: Nusaniaga Super Admin

Acuan visual: dashboard eMart. Konten: aplikasi Nusaniaga.
Semua ukuran dalam logical px untuk layar 1920 × 945 (area browser).

## 0. Aturan untuk implementasi

1. Pakai token di dokumen ini. Jangan menulis warna atau ukuran langsung di widget.
2. Ubah tampilan saja. Query Supabase, autentikasi, dan logika bisnis tetap.
3. Kerjakan berurutan: theme, shell (sidebar + topbar), komponen, Dashboard, Pengguna, halaman lain.
4. Jangan menampilkan angka palsu. Jika data belum ada, tampilkan state kosong.

## 1. Yang harus diperbaiki dari tampilan sekarang

| Masalah | Perbaikan |
|---|---|
| Tulisan logo biru tua tenggelam di sidebar gelap | Pakai logo versi putih, ikon 32px + teks "Nusaniaga" |
| Tombol ciutkan jauh dari tepi dan tidak sejajar logo | Satu baris dengan logo, rata kanan, tinggi 72 |
| Tombol Keluar merah penuh terlalu dominan | Tombol outline tipis, teks `#F87171` |
| Email admin tampil dua kali | Hapus dari sidebar, sisakan di topbar |
| Topbar kosong, hanya "Super Admin" | Tambah pencarian, notifikasi, profil dengan peran |
| Kolom tabel renggang | Atur lebar kolom (bagian 8), tambah avatar |
| Tipe dan status berupa teks lepas | Jadikan dua kolom dengan badge |
| Jumlah akun dan pencarian tidak sebaris dengan tombol | Satu baris toolbar, tinggi 40 |
| "Sebelumnya" tampak aktif di halaman pertama | Nonaktifkan |
| Tombol mengambang menutupi "Berikutnya" | Beri padding bawah 96 pada konten |
| Tab "All" berbahasa Inggris | "Semua", "Pembeli", "Penjual" |
| URL masih `/admin/login` setelah masuk | Arahkan ke `/admin/dashboard` atau `/admin/users` |

## 2. Warna

| Token | Hex | Pemakaian |
|---|---|---|
| sidebar | `#191B28` | Latar sidebar |
| page | `#F1F5FB` | Latar konten |
| surface | `#FFFFFF` | Topbar, panel, kartu |
| border | `#E8ECF2` | Garis, outline |
| textPrimary | `#16181D` | Judul, angka, isi |
| textSecondary | `#5F6675` | Label, header tabel |
| sidebarText | `#E5E7EB` | Menu |
| sidebarMuted | `#8B8FA3` | Judul grup |
| green | `#3BC45A` | Menu aktif |
| success | `#137A49` | Teks status aktif |
| successBg | `#E7F8EF` | Badge aktif |
| primary | `#2563EB` | Tab aktif, fokus, aksi utama |
| danger | `#C62828` | Hapus |
| dangerBg | `#FDECEC` | Badge diblokir |
| chartBase | `#518AE8` | Batang utama |
| chartTop | `#1D5BBF` | Batang atas |

Tint kartu KPI, dipakai bergiliran:
`#EEFFEE` `#FDFEF5` `#FFF5EB` `#EDFFF0` `#F7ECE9` `#FFF2EA` `#EBF7FF` `#FCFDEA` `#E6FBFF` `#FCFBF0`

## 3. Tipografi

Font **Poppins** (perkiraan dari referensi), lewat paket `google_fonts`.

| Gaya | Ukuran / tinggi | Bobot |
|---|---|---|
| pageTitle | 22 / 32 | 600 |
| panelTitle | 18 / 28 | 600 |
| kpiValue | 24 / 32 | 600 |
| body | 14 / 20 | 400 |
| bodyStrong | 14 / 20 | 500 |
| menu | 14 / 20 | 400 |
| caption | 12 / 16 | 400 |
| menuGroup | 11 / 16 | 500, kapital, spasi huruf 0.5 |

## 4. Spasi, radius, bayangan

- Spasi: 4, 8, 12, 16, 20, 24, 32.
- Radius: kontrol 6, kartu dan panel 8, badge 999.
- Bayangan panel: offset (0, 1), blur 3, `#101828` 6%.
- Ikon: ikuti bagian 4A.

## 4A. Ikon (WAJIB)

**Dilarang memakai ikon bawaan `Icons.*` atau `CupertinoIcons.*`**, termasuk di halaman lain, dialog, dan state kosong.

Ada dua jenis, seperti pada contoh:
1. **Ikon garis tipis** untuk sidebar, topbar, tombol, dan aksi: paket `iconsax_flutter`.
2. **Ikon ilustrasi berwarna** untuk kartu KPI: SVG di `assets/icons/`, ditampilkan dengan `flutter_svg`. Jangan diberi filter warna.

```yaml
dependencies:
  iconsax_flutter: any
  flutter_svg: any
flutter:
  assets:
    - assets/icons/
```

```dart
Icon(Iconsax.element_4, size: 18)
SvgPicture.asset('assets/icons/kpi_sales.svg', width: 36, height: 36)
```

### Sidebar (18px)
| Menu | Ikon |
|---|---|
| Dashboard | `Iconsax.element_4` |
| Pengguna | `Iconsax.profile_2user` |
| Pengajuan Seller | `Iconsax.shop` |
| Komplain | `Iconsax.message_question` |
| Monitoring AI | `Iconsax.cpu` |
| Persetujuan AI | `Iconsax.task_square` |
| Kebijakan AI | `Iconsax.setting_4` |
| Audit Log | `Iconsax.clock` |
| Kesehatan Sistem | `Iconsax.monitor` |
| Keluar | `Iconsax.logout` |

### Topbar, tombol, aksi (18px)
| Fungsi | Ikon |
|---|---|
| Cari | `Iconsax.search_normal_1` |
| Notifikasi | `Iconsax.notification` |
| Dropdown | `Iconsax.arrow_down_1` |
| Ciutkan sidebar | `Iconsax.arrow_left_2` |
| Tanggal | `Iconsax.calendar_1` |
| Ekspor CSV / PDF / DOCX | `Iconsax.document_download` |
| Lihat / Ubah / Hapus | `Iconsax.eye` / `Iconsax.edit_2` / `Iconsax.trash` |

### Kartu KPI (36px)
| Kartu | File |
|---|---|
| Total Penjualan | `kpi_sales.svg` |
| Komisi Platform | `kpi_commission.svg` |
| Total Produk | `kpi_products.svg` |
| Total Seller / Penjual | `kpi_sellers.svg` |
| Total Pembeli | `kpi_buyers.svg` |
| Menunggu Konfirmasi | `kpi_waiting.svg` |
| Pesanan Diproses | `kpi_processing.svg` |
| Siap Dikirim | `kpi_shipping.svg` |
| Pesanan Selesai, Aktif | `kpi_done.svg` |
| Refund | `kpi_refund.svg` |
| Total Akun | `kpi_buyers.svg` |

## 5. Layout utama (shell)

```
┌────────────┬────────────────────────────────────────────────┐
│ Logo    «  │ [🔍 Cari...]                  🔔  (R) Nama ▾   │ 72
│            ├────────────────────────────────────────────────┤
│ MENU       │  padding 24                                    │
│  item 44   │  Judul + breadcrumb            filter kanan    │
│  item 44   │  jarak 20                                      │
│            │  Konten                                        │
│ Keluar     │  padding bawah 96                              │
└────────────┴────────────────────────────────────────────────┘
    240                        sisa lebar (1680)
```

- Sidebar tetap, hanya daftar menunya yang bisa digulir.
- Topbar tetap, konten digulir.
- Lebar konten di 1920: 1632 (1680 dikurangi padding 2 × 24).

## 6. Komponen shell

### Sidebar (240)
| Bagian | Spesifikasi |
|---|---|
| Header | Tinggi 72, padding horizontal 20, logo kiri, `«` kanan |
| Judul grup | Padding 20 kiri, 16 atas, 6 bawah |
| Item | Tinggi 44, padding horizontal 20, ikon 18, jarak ke teks 12 |
| Aktif | Ikon dan teks green, tanpa latar |
| Hover | Latar putih 6% |
| Footer | Garis atas putih 8%, padding 16, tombol Keluar tinggi 40 |
| Ciut | Lebar 72, ikon saja, dengan tooltip |

Grup menu:
- **Menu Utama:** Dashboard
- **Akun & Seller:** Pengguna, Pengajuan Seller
- **Layanan:** Komplain
- **AI:** Monitoring AI, Persetujuan AI, Kebijakan AI
- **Sistem:** Audit Log, Kesehatan Sistem

Chevron `⌄` pada referensi hanya dipakai jika menu punya submenu.

### Topbar (72)
- Padding horizontal 24, latar surface.
- Kiri: pencarian tanpa border, lebar 320, "Ketik untuk mencari...".
- Kanan: notifikasi (lingkaran 36), jarak 16, lalu nama dan "Super Admin" rata kanan, avatar 40, chevron.

### Header halaman
- Kiri: pageTitle, di bawahnya breadcrumb caption `Dashboard / Pengguna`.
- Kanan: filter tanggal dan periode, tinggi 40, hanya di halaman yang datanya bisa difilter.

## 7. Halaman Dashboard (mengikuti referensi)

```
[ KPI ] [ KPI ] [ KPI ] [ KPI ] [ KPI ]      tinggi 132
[ KPI ] [ KPI ] [ KPI ] [ KPI ] [ KPI ]      jarak 20
[ Grafik Penjualan & Komisi ............ ]   tinggi 340
[ Produk Terlaris ]   [ Rating Tertinggi ]   2 kolom
```

### Kartu KPI
Lebar (1632 − 4 × 20) / 5 = **310**. Padding 16.
Baris atas: ikon 36 (kiri), tren `↑ 18%` (kanan). Lalu jarak 12, angka, label.

| Baris 1 | Baris 2 |
|---|---|
| Total Penjualan | Menunggu Konfirmasi |
| Komisi Platform | Pesanan Diproses |
| Total Produk | Siap Dikirim |
| Total Seller | Pesanan Selesai |
| Total Pembeli | Refund |

Daftar metrik ini usulan. Sesuaikan dengan tabel yang ada di Supabase. Tren hanya tampil jika ada data periode sebelumnya.

### Grafik
- Panel padding 20. Judul kiri, legenda beserta total di kanan.
- Batang bertumpuk per hari, lebar 12, radius atas 2.
- Sumbu Y lima tingkat, gridline putus-putus, satuan Rupiah (`Rp 100 rb`).
- Paket: `fl_chart`. Tooltip menampilkan tanggal, penjualan, komisi.

### Tabel bawah
- Dua panel sama lebar (806), jarak 20, 5 baris.
- Terlaris: Foto, Nama Produk, Kategori, Harga, Terjual, Komisi.
- Rating: Foto, Nama Produk, Kategori, Harga, Rating, Komisi.
- Header 44, baris 64, foto 44 radius 6.

## 8. Halaman Pengguna

```
Pengguna
Dashboard / Pengguna

[Total Akun] [Pembeli] [Penjual] [Aktif]           tinggi 120
┌──────────────────────────────────────────────────────────┐
│ Semua   Pembeli   Penjual                             48 │
│ ──────────────────────────────────────────────────────── │
│ [CSV] [PDF] [DOCX] [Hapus]       5 akun  [Cari...]    72 │
│ ☐ Pengguna     Kontak     Tipe   Status  Bergabung  Aksi │
│ ☐ (R) Rayhan   email      Badge  Badge   tanggal    👁✎🗑 │
│ Menampilkan 1–5 dari 5        ‹ Sebelumnya  Berikutnya › │
└──────────────────────────────────────────────────────────┘
```

- Empat kartu ringkasan memakai gaya KPI, lebar (1632 − 3 × 20) / 4 = **393**.
- Subjudul "dari Supabase" dihapus karena pengguna tidak perlu tahu sumber data.
- Panel mengikuti tinggi isi, tidak dipaksa setinggi layar.

### Kolom tabel

| Kolom | Lebar |
|---|---|
| Checkbox | 56 |
| Pengguna (avatar 36 + nama) | flex 3 |
| Kontak | flex 3 |
| Tipe | 140 |
| Status | 140 |
| Bergabung | 160 |
| Aksi (rata kanan) | 140 |

Header tinggi 48, latar `#F8FAFD`. Baris 64, garis bawah border, hover `#F8FAFD`.

### Kontrol
- Tab: tinggi 48, aktif primary dengan garis bawah 2.
- Tombol ekspor: outline, tinggi 40, padding horizontal 14, jarak 8.
- Hapus: nonaktif sampai ada baris dipilih, lalu outline danger.
- Pencarian: 280 × 40.
- Badge: tinggi 24, padding horizontal 10, caption 500. Pembeli biru (`#EAF1FE` / `#1D4ED8`), Penjual oranye (`#FFF2E5` / `#9A4D00`), Aktif hijau.
- Aksi: area klik 36, lihat (primary), ubah (textSecondary), hapus (danger), semuanya bertooltip.
- Hapus selalu lewat dialog konfirmasi yang menyebut nama akun.

## 9. Halaman lain

Semua memakai shell dan header yang sama.

| Halaman | Susunan |
|---|---|
| Pengajuan Seller | Tab status + tabel + panel detail |
| Komplain | KPI + tab status + tabel |
| Monitoring AI | KPI + grafik + tabel |
| Persetujuan AI | Tabel dengan aksi Setujui / Tolak |
| Kebijakan AI | Form dalam panel, lebar maks. 800 |
| Audit Log | Filter tanggal + tabel baca saja |
| Kesehatan Sistem | Kartu status + grafik |

## 10. State

| State | Tampilan |
|---|---|
| Loading | Skeleton seukuran konten |
| Kosong | Ikon, satu kalimat, satu tombol jika relevan |
| Gagal | Penyebab singkat dan tombol "Coba lagi" |
| Fokus | Outline 2 primary |
| Nonaktif | Opasitas 40% |

## 11. Responsif

| Lebar | Sidebar | KPI | Tabel bawah |
|---|---|---|---|
| ≥ 1440 | 240 | 5 | 2 kolom |
| 1024–1439 | 72 | 3 | 1 kolom |
| < 1024 | Drawer | 2 | 1 kolom, geser horizontal |

## 12. Token Flutter

```dart
class AppColors {
  static const sidebar = Color(0xFF191B28);
  static const page = Color(0xFFF1F5FB);
  static const surface = Color(0xFFFFFFFF);
  static const border = Color(0xFFE8ECF2);
  static const textPrimary = Color(0xFF16181D);
  static const textSecondary = Color(0xFF5F6675);
  static const green = Color(0xFF3BC45A);
  static const success = Color(0xFF137A49);
  static const primary = Color(0xFF2563EB);
  static const danger = Color(0xFFC62828);
  static const chartBase = Color(0xFF518AE8);
  static const chartTop = Color(0xFF1D5BBF);
}

class AppSize {
  static const sidebar = 240.0;
  static const sidebarMini = 72.0;
  static const topbar = 72.0;
  static const pagePadding = 24.0;
  static const gap = 20.0;
  static const menuItem = 44.0;
  static const tableRow = 64.0;
  static const radius = 8.0;
}
```

## 13. Checklist selesai

- [ ] Sidebar, topbar, dan header sama di semua halaman
- [ ] Tidak ada lagi `Icons.` atau `CupertinoIcons.` di kode
- [ ] Dashboard: 10 KPI, 1 grafik, 2 tabel
- [ ] Tidak ada elemen tertutup tombol mengambang
- [ ] Semua state loading, kosong, dan gagal ada
- [ ] Dicek di lebar 1920, 1366, dan 390