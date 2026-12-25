import 'package:aplikasi_economy_digital_ai/auth/auth_service.dart';
import 'package:aplikasi_economy_digital_ai/presentation/auth/app_start_screen.dart';
import 'package:aplikasi_economy_digital_ai/presentation/superadmin/components/superadmin_ai_chat_popup.dart';
import 'package:aplikasi_economy_digital_ai/presentation/superadmin/screens/superadmin_dashboard_screen.dart';
import 'package:aplikasi_economy_digital_ai/presentation/superadmin/screens/superadmin_users_screen.dart';
import 'package:aplikasi_economy_digital_ai/presentation/superadmin/models/admin_user.dart';
import 'package:aplikasi_economy_digital_ai/presentation/superadmin/repositories/admin_dashboard_repository.dart';
import 'package:aplikasi_economy_digital_ai/presentation/superadmin/repositories/admin_users_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('restores a saved Super Admin session without login', (
    WidgetTester tester,
  ) async {
    final authService = _TestAuthService(
      identity: const AuthIdentity(
        id: 'admin-id',
        email: 'admin@example.com',
        displayName: 'Admin',
        isAdmin: true,
      ),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: AppStartScreen(
          authService: authService,
          backendApiUrl: 'http://localhost:8000',
          dashboardRepository: _StaticDashboardRepository(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Dashboard'), findsOneWidget);
    expect(authService.verifyCalls, 1);
    expect(authService.signOutCalls, 0);
  });

  testWidgets('keeps saved session if backend verification is unavailable', (
    WidgetTester tester,
  ) async {
    final authService = _TestAuthService(
      identity: const AuthIdentity(
        id: 'admin-id',
        email: 'admin@example.com',
        displayName: 'Admin',
        isAdmin: true,
      ),
      verificationError: const AuthServiceException('Backend unavailable'),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: AppStartScreen(
          authService: authService,
          backendApiUrl: 'http://localhost:8000',
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('Sesi tersimpan'), findsOneWidget);
    expect(authService.signOutCalls, 0);
    await tester.tap(find.text('Coba lagi'));
    await tester.pumpAndSettle();
    expect(authService.verifyCalls, 2);
  });

  testWidgets(
    'automatically refreshes dashboard without a manual refresh button',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1400, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final repository = _StaticDashboardRepository();

      await tester.pumpWidget(
        MaterialApp(
          home: AdminDashboardPage(
            identity: const AuthIdentity(
              id: 'admin-id',
              email: 'admin@example.com',
              displayName: 'Admin',
              isAdmin: true,
            ),
            authService: _TestAuthService(),
            backendApiUrl: 'http://localhost:8000',
            repository: repository,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(repository.fetchCalls, 1);
      expect(find.byTooltip('Muat ulang dashboard'), findsNothing);
      expect(find.byIcon(Icons.refresh), findsNothing);
      expect(find.byType(LinearProgressIndicator), findsNothing);

      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();

      expect(repository.fetchCalls, 2);
      expect(find.byType(LinearProgressIndicator), findsNothing);
    },
  );

  testWidgets('opens AI chat popup from dashboard and users pages', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1000, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        home: AdminDashboardPage(
          identity: const AuthIdentity(
            id: 'admin-id',
            email: 'admin@example.com',
            displayName: 'Admin',
            isAdmin: true,
          ),
          authService: _TestAuthService(),
          backendApiUrl: 'http://localhost:8000',
          repository: _StaticDashboardRepository(),
          usersRepository: _StaticUsersRepository(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byTooltip('Buka AI Assistant'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('superadmin_ai_button_logo')),
      findsOneWidget,
    );
    await tester.tap(find.byTooltip('Buka AI Assistant'));
    await tester.pumpAndSettle();
    expect(find.text('AI Assistant'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('superadmin_ai_chat_logo')),
      findsOneWidget,
    );

    final chatFinder = find.byType(SuperAdminAiChatPopup);
    final initialChatPosition = tester.getTopLeft(chatFinder);
    await tester.dragFrom(
      initialChatPosition + const Offset(120, 24),
      const Offset(-100, 40),
    );
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(chatFinder).dx, lessThan(initialChatPosition.dx));

    final resizeHandle = find.byTooltip('Ubah ukuran chat');
    final initialChatSize = tester.getSize(chatFinder);
    await tester.drag(resizeHandle, const Offset(-80, 0));
    await tester.pumpAndSettle();
    final expandedChatSize = tester.getSize(chatFinder);
    expect(expandedChatSize.width, greaterThan(initialChatSize.width));

    await tester.drag(resizeHandle, const Offset(50, 0));
    await tester.pumpAndSettle();
    expect(tester.getSize(chatFinder).width, lessThan(expandedChatSize.width));

    final sizeBeforeHeightChange = tester.getSize(chatFinder);
    await tester.drag(resizeHandle, const Offset(0, 60));
    await tester.pumpAndSettle();
    expect(
      tester.getSize(chatFinder).height,
      lessThan(sizeBeforeHeightChange.height),
    );

    final chatInput = find.descendant(
      of: chatFinder,
      matching: find.byType(TextField),
    );
    await tester.enterText(chatInput, '/help');
    await tester.tap(find.byTooltip('Kirim pesan'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Perintah Super Admin'), findsOneWidget);

    await tester.tap(find.byTooltip('Tutup chat AI'));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.menu));
    await tester.pumpAndSettle();
    expect(find.text('AI Assistant'), findsNothing);
    await tester.tap(
      find.descendant(of: find.byType(Drawer), matching: find.text('Pengguna')),
    );
    await tester.pumpAndSettle();

    expect(find.byType(SuperAdminUsersScreen), findsOneWidget);
    expect(find.byTooltip('Buka AI Assistant'), findsOneWidget);
    await tester.tap(find.byTooltip('Buka AI Assistant'));
    await tester.pumpAndSettle();
    expect(find.text('AI Assistant'), findsOneWidget);
    expect(find.textContaining('Perintah Super Admin'), findsOneWidget);

    await tester.enterText(chatInput, '/clear');
    await tester.tap(find.byTooltip('Kirim pesan'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Perintah Super Admin'), findsNothing);
  });

  testWidgets('desktop sidebar can collapse and expand', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        home: AdminDashboardPage(
          identity: const AuthIdentity(
            id: 'admin-id',
            email: 'admin@example.com',
            displayName: 'Admin',
            isAdmin: true,
          ),
          authService: _TestAuthService(),
          backendApiUrl: 'http://localhost:8000',
          repository: _StaticDashboardRepository(),
          usersRepository: _StaticUsersRepository(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey('superadmin_sidebar_logo')),
      findsOneWidget,
    );
    expect(find.byIcon(Icons.account_balance), findsNothing);
    final logoutButton = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, 'Keluar'),
    );
    expect(
      logoutButton.style!.backgroundColor!.resolve({}),
      const Color(0xFFB42318),
    );
    final selectedDashboardItem = find
        .ancestor(
          of: find.text('Dashboard'),
          matching: find.byWidgetPredicate(
            (widget) => widget is Material && widget.color == Colors.white,
          ),
        )
        .first;
    expect(tester.getRect(selectedDashboardItem).left, 0);
    expect(tester.getRect(selectedDashboardItem).right, 259);
    await tester.tap(find.byTooltip('Ciutkan sidebar'));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('superadmin_sidebar_logo')), findsNothing);
    expect(find.byTooltip('Perluas sidebar'), findsOneWidget);
    expect(find.byTooltip('Pengguna'), findsOneWidget);
    final compactLogoutButton = tester.widget<IconButton>(
      find
          .ancestor(
            of: find.byIcon(Icons.logout),
            matching: find.byType(IconButton),
          )
          .first,
    );
    expect(
      compactLogoutButton.style!.backgroundColor!.resolve({}),
      const Color(0xFFB42318),
    );
    await tester.tap(find.byTooltip('Perluas sidebar'));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('superadmin_sidebar_logo')),
      findsOneWidget,
    );
  });

  testWidgets('Super Admin modules are selectable instead of locked', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: AdminDashboardPage(
          identity: const AuthIdentity(
            id: 'admin-id',
            email: 'admin@example.com',
            displayName: 'Admin',
            isAdmin: true,
          ),
          authService: _TestAuthService(),
          backendApiUrl: 'http://localhost:8000',
          repository: _StaticDashboardRepository(),
          usersRepository: _StaticUsersRepository(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byIcon(Icons.lock_outline), findsNothing);
    await tester.tap(find.byIcon(Icons.menu));
    await tester.pumpAndSettle();
    expect(
      find.descendant(of: find.byType(Drawer), matching: find.text('Produk')),
      findsNothing,
    );
    await tester.tap(
      find.descendant(of: find.byType(Drawer), matching: find.text('Pengguna')),
    );
    await tester.pumpAndSettle();

    expect(find.byType(SuperAdminUsersScreen), findsOneWidget);
    expect(
      find.text('Daftar akun Buyer dan Seller dari Supabase.'),
      findsOneWidget,
    );
    expect(find.byIcon(Icons.lock_outline), findsNothing);
  });
}

class _StaticUsersRepository extends AdminUsersRepository {
  _StaticUsersRepository()
    : super(
        backendApiUrl: 'http://localhost:8000',
        accessTokenProvider: () => 'test-token',
      );

  @override
  Future<AdminUsersPageData> fetch({
    required String role,
    required int offset,
    int limit = 15,
    String search = '',
    DateTime? createdAfter,
  }) async {
    return AdminUsersPageData(
      items: const [],
      total: 0,
      limit: limit,
      offset: offset,
    );
  }
}

class _StaticDashboardRepository extends DashboardRepository {
  _StaticDashboardRepository()
    : super(
        backendApiUrl: 'http://localhost:8000',
        accessTokenProvider: () => 'test-token',
      );

  int fetchCalls = 0;

  @override
  Future<AdminDashboardData> fetch() async {
    fetchCalls++;
    return const AdminDashboardData(
      metrics: {
        'users_total': 1,
        'buyers_total': 1,
        'sellers_total': 0,
        'products_total': 0,
        'orders_total': 0,
        'orders_today': 0,
        'orders_pending': 0,
        'orders_completed': 0,
        'orders_cancelled': 0,
      },
      trend: [],
      system: DashboardSystemStatus(
        api: 'healthy',
        supabaseAuth: 'healthy',
        databaseStatus: 'healthy',
        databaseEngine: 'postgresql',
        ollama: 'not_configured',
      ),
      unavailable: [],
    );
  }
}

class _TestAuthService implements AuthService {
  _TestAuthService({this.identity, this.verificationError});

  final AuthIdentity? identity;
  final AuthServiceException? verificationError;
  int verifyCalls = 0;
  int signOutCalls = 0;

  @override
  AuthIdentity? get currentIdentity => identity;

  @override
  String? get currentAccessToken => 'test-token';

  @override
  Stream<AuthServiceEvent> get authEvents => const Stream.empty();

  @override
  Future<AuthIdentity> signIn({
    required String email,
    required String password,
    required bool asAdmin,
  }) => throw UnimplementedError();

  @override
  Future<RegistrationResult> register({
    required String name,
    required String email,
    required String password,
  }) => throw UnimplementedError();

  @override
  Future<void> requestPasswordReset(String email) => throw UnimplementedError();

  @override
  Future<void> updatePassword(String password) => throw UnimplementedError();

  @override
  Future<void> verifyAdminSession() async {
    verifyCalls++;
    if (verificationError != null) throw verificationError!;
  }

  @override
  Future<void> signOut() async {
    signOutCalls++;
  }
}
