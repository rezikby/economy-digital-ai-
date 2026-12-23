import 'package:flutter/material.dart';

import 'login_screen.dart';
import 'register_screen.dart';

class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _IntroSlide {
  const _IntroSlide({
    required this.title,
    required this.description,
    required this.imageAsset,
    required this.blobColor,
  });

  final String title;
  final String description;
  final String imageAsset;
  final Color blobColor;
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  static const _primary = Color(0xFF2563EB);
  static const _navy = Color(0xFF0F2D6B);
  static const _ink = Color(0xFF1E293B);
  static const _muted = Color(0xFF64748B);

  final _pageController = PageController();
  int _currentPage = 0;
  bool _agreed = true;

  static const _slides = [
    _IntroSlide(
      title: 'Belanja dari Toko Lokal',
      description:
          'Temukan produk segar & UMKM terdekat dengan harga jujur dan transparan.',
      imageAsset: 'assets/images/intro_slide1.jpg',
      blobColor: Color(0xFFEFF6FF),
    ),
    _IntroSlide(
      title: 'Dibantu AI Pintar',
      description:
          'Cari barang, cocokkan permintaan, hingga pesan langsung lewat AI Assistant.',
      imageAsset: 'assets/images/intro_slide2.jpg',
      blobColor: Color(0xFFF0F9FF),
    ),
    _IntroSlide(
      title: 'Kirim Cepat & Aman',
      description:
          'Pantau pembayaran dan nomor resi hingga paket tiba di depan rumahmu.',
      imageAsset: 'assets/images/intro_slide3.jpg',
      blobColor: Color(0xFFEEF2FF),
    ),
  ];

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  void _goToLastPage() {
    _pageController.animateToPage(
      _slides.length - 1,
      duration: const Duration(milliseconds: 350),
      curve: Curves.easeOutCubic,
    );
  }

  void _nextPage() {
    if (_currentPage < _slides.length - 1) {
      _pageController.nextPage(
        duration: const Duration(milliseconds: 320),
        curve: Curves.easeOutCubic,
      );
    }
  }

  void _openRegister() {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const RegisterScreen()),
    );
  }

  void _openLogin() {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const LoginScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final isTablet = size.width >= 600;
    final isLastPage = _currentPage == _slides.length - 1;

    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: isTablet ? 520 : double.infinity,
            ),
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: isTablet ? 36 : 24,
                vertical: 14,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      // Logo Nusaniaga saja (diperbesar, tanpa teks tambahan)
                      Image.asset(
                        'assets/images/logo_nusaniaga.jpg',
                        height: isTablet ? 52 : 44,
                        fit: BoxFit.contain,
                      ),
                      if (!isLastPage)
                        TextButton(
                          onPressed: _goToLastPage,
                          child: const Text(
                            'Lewati',
                            style: TextStyle(
                              color: _muted,
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                    ],
                  ),
                  Expanded(
                    child: PageView.builder(
                      controller: _pageController,
                      itemCount: _slides.length,
                      onPageChanged: (idx) =>
                          setState(() => _currentPage = idx),
                      itemBuilder: (context, index) =>
                          _buildSlide(_slides[index], isTablet),
                    ),
                  ),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: List.generate(_slides.length, (index) {
                      final active = index == _currentPage;
                      return AnimatedContainer(
                        duration: const Duration(milliseconds: 240),
                        margin: const EdgeInsets.symmetric(horizontal: 4),
                        width: active ? 26 : 8,
                        height: 8,
                        decoration: BoxDecoration(
                          color: active ? _primary : const Color(0xFFDCE4F5),
                          borderRadius: BorderRadius.circular(8),
                        ),
                      );
                    }),
                  ),
                  const SizedBox(height: 18),
                  if (!isLastPage) ...[
                    SizedBox(
                      height: 52,
                      child: FilledButton(
                        onPressed: _nextPage,
                        style: FilledButton.styleFrom(
                          backgroundColor: _primary,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                          textStyle: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        child: const Text('Lanjut'),
                      ),
                    ),
                    const SizedBox(height: 10),
                  ] else ...[
                    InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () => setState(() => _agreed = !_agreed),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF4F7FC),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: const Color(0xFFE2E8F0)),
                        ),
                        child: Row(
                          children: [
                            Checkbox(
                              value: _agreed,
                              activeColor: _primary,
                              onChanged: (v) =>
                                  setState(() => _agreed = v ?? false),
                            ),
                            const Expanded(
                              child: Text(
                                'Saya siap mulai menggunakan Nusaniaga.',
                                style: TextStyle(fontSize: 12.5, color: _ink),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      height: 52,
                      child: ElevatedButton(
                        onPressed: _agreed ? _openLogin : null,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: _primary,
                          foregroundColor: Colors.white,
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                          textStyle: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        child: const Text('Masuk'),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Text(
                          'Belum punya akun? ',
                          style: TextStyle(color: _ink, fontSize: 13),
                        ),
                        GestureDetector(
                          onTap: _agreed ? _openRegister : null,
                          child: Text(
                            'Daftar',
                            style: TextStyle(
                              color: _agreed ? _primary : _muted,
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    TextButton(
                      onPressed: () =>
                          Navigator.of(context).pushNamed('/admin/login'),
                      child: const Text(
                        'Masuk sebagai Super Admin',
                        style: TextStyle(
                          color: _primary,
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSlide(_IntroSlide slide, bool isTablet) {
    final artSize = isTablet ? 270.0 : 235.0;

    return Center(
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Ilustrasi HD dengan bentuk organik / lingkaran lembut menyatu ke latar putih
            Stack(
              alignment: Alignment.center,
              children: [
                Container(
                  width: artSize + 24,
                  height: artSize + 24,
                  decoration: BoxDecoration(
                    color: slide.blobColor,
                    borderRadius: const BorderRadius.only(
                      topLeft: Radius.circular(130),
                      topRight: Radius.circular(96),
                      bottomLeft: Radius.circular(96),
                      bottomRight: Radius.circular(130),
                    ),
                  ),
                ),
                Container(
                  width: artSize,
                  height: artSize,
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: const BorderRadius.only(
                      topLeft: Radius.circular(110),
                      topRight: Radius.circular(72),
                      bottomLeft: Radius.circular(72),
                      bottomRight: Radius.circular(110),
                    ),
                    boxShadow: const [
                      BoxShadow(
                        color: Color(0x122563EB),
                        blurRadius: 24,
                        offset: Offset(0, 10),
                      ),
                    ],
                  ),
                  child: ClipRRect(
                    borderRadius: const BorderRadius.only(
                      topLeft: Radius.circular(96),
                      topRight: Radius.circular(58),
                      bottomLeft: Radius.circular(58),
                      bottomRight: Radius.circular(96),
                    ),
                    child: Image.asset(
                      slide.imageAsset,
                      fit: BoxFit.contain,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 28),
            Text(
              slide.title,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: _navy,
                fontSize: isTablet ? 26 : 23,
                fontWeight: FontWeight.w800,
                height: 1.2,
              ),
            ),
            const SizedBox(height: 10),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Text(
                slide.description,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: _muted,
                  fontSize: 14.5,
                  height: 1.5,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
