import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'auth/auth_service.dart';
import 'auth/supabase_auth_service.dart';
import 'core/services/local_notification_service.dart';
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
  defaultValue: 'https://nusaniaga-api.vercel.app',
);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
    try {
      await Firebase.initializeApp();
      FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);
    } catch (e) {
      debugPrint('Firebase init error: $e');
    }
  }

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
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF2563EB)),
        scaffoldBackgroundColor: const Color(0xFFF4F7FC),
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
