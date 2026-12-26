import 'package:flutter/material.dart';

import 'repositories/penjual_repository.dart';
import 'screens/kelola_produk_screen.dart';
import 'screens/komplain_toko_screen.dart';
import 'screens/penawaran_aktif_screen.dart';
import 'screens/pesanan_masuk_screen.dart';
import 'screens/statistik_toko_screen.dart';

class PenjualRoutes {
  static const produk = '/penjual/produk';
  static const pesanan = '/penjual/pesanan';
  static const penawaran = '/penjual/penawaran';
  static const statistik = '/penjual/statistik';
  static const komplain = '/penjual/komplain';

  static Map<String, WidgetBuilder> buildRoutes({
    PenjualRepository? repository,
  }) {
    return {
      produk: (_) => KelolaProdukScreen(repository: repository),
      pesanan: (_) => PesananMasukScreen(repository: repository),
      penawaran: (_) => PenawaranAktifScreen(repository: repository),
      statistik: (_) => StatistikTokoScreen(repository: repository),
      komplain: (_) => const KomplainTokoScreen(),
    };
  }
}
