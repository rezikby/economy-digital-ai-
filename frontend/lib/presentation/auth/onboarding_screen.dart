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
    required this.stepLabel,
    required this.title,
    required this.description,
    required this.icon,
  });

  final String stepLabel;
  final String title;
  final String description;
  final IconData icon;
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  static const _black = Color(0xFF111827);
  static const _ink = Color(0xFF1F2937);
  static const _muted = Color(0xFF6B7280);
  static const _border = Color(0xFFE5E7EB);
  static const _soft = Color(0xFFF3F4F6);

  final _pageController = PageController();
  int _currentPage = 0;
  bool _agreed = true;

  static const _slides = [
    _IntroSlide(
      stepLabel: '01 / 03',
      title: 'Belanja Langsung dari Toko Lokal',
      description:
          'Temukan produk segar dan UMKM terdekat dengan harga jujur dan transparan.',
      icon: Icons.storefront_outlined,
    ),
    _IntroSlide(
      stepLabel: '02 / 03',
      title: 'Dibantu AI Assistant',
      description:
          'Cari barang, cocokkan permintaan, hingga kelola toko lebih cepat dengan AI.',
      icon: Icons.auto_awesome_outlined,
    ),
    _IntroSlide(
      stepLabel: '03 / 03',
      title: 'Kirim Cepat & Terpantau',
      description:
          'Pantau pembayaran, resi, dan posisi pengiriman hingga paket tiba di tujuan.',
      icon: Icons.local_shipping_outlined,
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
              maxWidth: isTablet ? 500 : double.infinity,
            ),
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: isTablet ? 36 : 24,
                vertical: 16,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'NUSA NIAGA',
                        style: TextStyle(
                          color: _black,
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 1.4,
                        ),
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
                        width: active ? 28 : 8,
                        height: 6,
                        decoration: BoxDecoration(
                          color: active ? _black : const Color(0xFFD1D5DB),
                          borderRadius: BorderRadius.circular(8),
                        ),
                      );
                    }),
                  ),
                  const SizedBox(height: 22),
                  if (!isLastPage) ...[
                    SizedBox(
                      height: 52,
                      child: FilledButton(
                        onPressed: _nextPage,
                        style: FilledButton.styleFrom(
                          backgroundColor: _black,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                          textStyle: const TextStyle(
                            fontSize: 15,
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
                          color: _soft,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: _border),
                        ),
                        child: Row(
                          children: [
                            Checkbox(
                              value: _agreed,
                              activeColor: _black,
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
                      child: FilledButton(
                        onPressed: _agreed ? _openLogin : null,
                        style: FilledButton.styleFrom(
                          backgroundColor: _black,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                          textStyle: const TextStyle(
                            fontSize: 15,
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
                          style: TextStyle(color: _muted, fontSize: 13),
                        ),
                        GestureDetector(
                          onTap: _agreed ? _openRegister : null,
                          child: Text(
                            'Daftar',
                            style: TextStyle(
                              color: _agreed ? _black : _muted,
                              fontSize: 13,
                              fontWeight: FontWeight.w800,
                              decoration: TextDecoration.underline,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    TextButton(
                      onPressed: () =>
                          Navigator.of(context).pushNamed('/admin/login'),
                      child: const Text(
                        'Masuk sebagai Super Admin',
                        style: TextStyle(
                          color: _muted,
                          fontSize: 12.5,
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
    return Center(
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 88,
              height: 88,
              decoration: BoxDecoration(
                color: _soft,
                borderRadius: BorderRadius.circular(24),
                border: Border.all(color: _border),
              ),
              child: Icon(slide.icon, size: 40, color: _black),
            ),
            const SizedBox(height: 20),
            Text(
              slide.stepLabel,
              style: const TextStyle(
                color: _muted,
                fontSize: 12,
                fontWeight: FontWeight.w700,
                letterSpacing: 1.5,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              slide.title,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: _black,
                fontSize: isTablet ? 26 : 23,
                fontWeight: FontWeight.w800,
                height: 1.2,
              ),
            ),
            const SizedBox(height: 12),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Text(
                slide.description,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: _muted,
                  fontSize: 14.5,
                  height: 1.55,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
