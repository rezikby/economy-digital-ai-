import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'auth/auth_service.dart';
import 'auth/supabase_auth_service.dart';
import 'presentation/auth/login_screen.dart';
import 'presentation/auth/onboarding_screen.dart';
import 'presentation/auth/register_screen.dart';
import 'presentation/auth/splash_screen.dart';
import 'presentation/pembeli/screens/dashboard_pembeli_screen.dart';
import 'presentation/penjual/penjual_routes.dart';
import 'presentation/penjual/repositories/penjual_repository.dart';
import 'presentation/penjual/screens/dashboard_penjual_screen.dart';
import 'presentation/auth/app_start_screen.dart';
import 'presentation/superadmin/screens/superadmin_login_screen.dart';

const _backendApiUrl = String.fromEnvironment(
  'BACKEND_API_URL',
  defaultValue: 'http://127.0.0.1:8000',
);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await Supabase.initialize(
    url: 'https://dzbphbhgbaguajgiuzpi.supabase.co',
    publishableKey: 'sb_publishable_9a99pPU5W0veu1J480UFJg_3lbIEG9u',
  );

  runApp(
    EconomyDigitalApp(
      authService: SupabaseAuthService(
        client: Supabase.instance.client,
        backendApiUrl: _backendApiUrl,
      ),
      backendApiUrl: _backendApiUrl,
    ),
  );
}

class EconomyDigitalApp extends StatelessWidget {
  const EconomyDigitalApp({
    super.key,
    this.authService,
    this.backendApiUrl = _backendApiUrl,
  });

  final AuthService? authService;
  final String backendApiUrl;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Nusaniaga',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF111827),
          primary: const Color(0xFF111827),
          onPrimary: Colors.white,
          surface: Colors.white,
          onSurface: const Color(0xFF111827),
        ),
        scaffoldBackgroundColor: const Color(0xFFF5F5F7),
        appBarTheme: const AppBarTheme(
          backgroundColor: Colors.white,
          foregroundColor: Color(0xFF111827),
          elevation: 0,
          scrolledUnderElevation: 0.5,
          surfaceTintColor: Colors.transparent,
          titleTextStyle: TextStyle(
            color: Color(0xFF111827),
            fontSize: 18,
            fontWeight: FontWeight.w700,
            fontFamily: 'Akatab',
          ),
        ),
        fontFamily: 'Akatab',
      ),
      home: authService == null
          ? const OnboardingScreen()
          : SplashScreen(
              nextScreen: AppStartScreen(
                authService: authService!,
                backendApiUrl: backendApiUrl,
              ),
            ),
      routes: {
        '/login': (_) => const LoginScreen(),
        '/register': (_) => const RegisterScreen(),
        '/dashboard-pembeli': (_) => const DashboardPembeliScreen(),
        '/dashboard-penjual': (_) => const DashboardPenjualScreen(),
        ...PenjualRoutes.buildRoutes(
          repository: authService == null
              ? null
              : PenjualRepository(
                  backendApiUrl: backendApiUrl,
                  accessTokenProvider: () => authService!.currentAccessToken,
                ),
        ),
        '/admin/login': (_) {
          final loginScreen = SuperAdminLoginScreen(
            authService: authService,
            backendApiUrl: backendApiUrl,
          );
          if (authService == null) return loginScreen;
          return AppStartScreen(
            authService: authService!,
            backendApiUrl: backendApiUrl,
            unauthenticatedBuilder: (_) => loginScreen,
          );
        },
      },
    );
  }
}
