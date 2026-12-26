import 'package:aplikasi_economy_digital_ai/auth/auth_service.dart';
import 'package:aplikasi_economy_digital_ai/presentation/auth/app_start_screen.dart';
import 'package:aplikasi_economy_digital_ai/presentation/superadmin/components/superadmin_ai_chat_popup.dart';
import 'package:aplikasi_economy_digital_ai/presentation/superadmin/screens/superadmin_dashboard_screen.dart';
import 'package:aplikasi_economy_digital_ai/presentation/superadmin/screens/superadmin_seller_applications_screen.dart';
import 'package:aplikasi_economy_digital_ai/presentation/superadmin/screens/superadmin_users_screen.dart';
import 'package:aplikasi_economy_digital_ai/presentation/superadmin/models/admin_user.dart';
import 'package:aplikasi_economy_digital_ai/presentation/superadmin/repositories/admin_dashboard_repository.dart';
import 'package:aplikasi_economy_digital_ai/presentation/superadmin/repositories/admin_users_repository.dart';
import 'package:aplikasi_economy_digital_ai/presentation/superadmin/repositories/seller_applications_repository.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_svg/flutter_svg.dart';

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
          usersRepository: _StaticUsersRepository(),
          sellerApplicationsRepository: _StaticSellerApplicationsRepository(),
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
      final usersRepository = _RecentUsersRepository();
      final applicationsRepository = _StaticSellerApplicationsRepository();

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
            usersRepository: usersRepository,
            sellerApplicationsRepository: applicationsRepository,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(repository.fetchCalls, 1);
      expect(usersRepository.fetchCalls, 3);
      expect(usersRepository.limitHistory, [5, 1, 1]);
      expect(applicationsRepository.fetchCalls, 1);
      expect(applicationsRepository.lastLimit, 5);
      expect(find.text('Status Sistem'), findsNothing);
      expect(find.text('5 Pengguna Terbaru'), findsOneWidget);
      expect(find.text('5 Pengajuan Terbaru'), findsOneWidget);
      expect(find.text('Pengguna 5'), findsOneWidget);
      expect(find.text('Toko 5'), findsOneWidget);
      final buyerSellerCard = find.byKey(
        const ValueKey('dashboard_metric_Total Pengguna'),
      );
      expect(
        find.descendant(of: buyerSellerCard, matching: find.text('5')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: buyerSellerCard, matching: find.text('+2')),
        findsOneWidget,
      );
      final buyerSellerChangeBadge = find.byKey(
        const ValueKey('dashboard_metric_change_Total Pengguna'),
      );
      expect(
        find.descendant(
          of: buyerSellerChangeBadge,
          matching: find.byType(Container),
        ),
        findsNothing,
      );
      expect(
        tester.getRect(buyerSellerChangeBadge).center.dy,
        lessThan(
          tester
              .getRect(
                find.descendant(of: buyerSellerCard, matching: find.text('5')),
              )
              .center
              .dy,
        ),
      );
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('dashboard_metric_Total Produk')),
          matching: find.byKey(
            const ValueKey('dashboard_metric_change_Total Produk'),
          ),
        ),
        findsNothing,
      );
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('dashboard_metric_Total Transaksi')),
          matching: find.text('+2'),
        ),
        findsOneWidget,
      );
      final usersPanel = tester.getRect(
        find.byKey(const ValueKey('recent_users_panel')),
      );
      final applicationsPanel = tester.getRect(
        find.byKey(const ValueKey('recent_applications_panel')),
      );
      expect(usersPanel.right, lessThan(applicationsPanel.left));
      expect(find.textContaining('Selamat datang'), findsNothing);
      expect(find.text('Data tren belum tersedia dari backend.'), findsNothing);
      expect(
        find.byKey(const ValueKey('dashboard_trend_chart')),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('dashboard_trend_chart')),
          matching: find.byType(CustomPaint),
        ),
        findsOneWidget,
      );
      final trendChart = tester.widget<Container>(
        find.byKey(const ValueKey('dashboard_trend_chart')),
      );
      expect(
        (trendChart.decoration! as BoxDecoration).borderRadius,
        const BorderRadius.all(Radius.circular(5)),
      );
      expect(
        find.byKey(const ValueKey('dashboard_trend_legend')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('dashboard_trend_calendar')),
        findsNothing,
      );
      expect(
        find.text('Jumlah pengguna, produk, dan transaksi baru per hari'),
        findsNothing,
      );
      expect(find.text('Aktivitas 7 Hari Terakhir'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('dashboard_trend_filter')),
        findsOneWidget,
      );
      expect(find.byTooltip('Muat ulang dashboard'), findsNothing);
      expect(find.byIcon(Icons.refresh), findsNothing);
      expect(find.byType(LinearProgressIndicator), findsNothing);

      final trendLegend = find.byKey(const ValueKey('dashboard_trend_legend'));
      final trendPanel = find
          .ancestor(of: trendLegend, matching: find.byType(Container))
          .first;
      expect(
        (tester.widget<Container>(trendPanel).decoration! as BoxDecoration)
            .borderRadius,
        const BorderRadius.all(Radius.circular(5)),
      );
      expect(
        tester.getRect(trendLegend).right,
        closeTo(tester.getRect(trendPanel).right - 18, 1),
      );

      await tester.tap(find.byKey(const ValueKey('dashboard_trend_period')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Kemarin'));
      await tester.pumpAndSettle();
      expect(find.text('Aktivitas Kemarin'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('dashboard_trend_chart')),
          matching: find.byType(CustomPaint),
        ),
        findsOneWidget,
      );
      expect(find.text('24/12'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('dashboard_trend_period')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('7 hari terakhir'));
      await tester.pumpAndSettle();

      final metricCard = find.byKey(
        const ValueKey('dashboard_metric_Total Pengguna'),
      );
      final metricDecoration =
          tester.widget<Container>(metricCard).decoration! as BoxDecoration;
      expect(metricDecoration.color, Colors.white);
      expect(
        metricDecoration.borderRadius,
        const BorderRadius.all(Radius.circular(5)),
      );
      final metricLink = find
          .ancestor(of: metricCard, matching: find.byType(InkWell))
          .first;
      expect(tester.widget<InkWell>(metricLink).hoverColor, Colors.transparent);
      expect(
        tester.getRect(metricCard).left,
        lessThan(
          tester
              .getRect(
                find.byKey(const ValueKey('dashboard_metric_Total Produk')),
              )
              .left,
        ),
      );

      final metricGrid = find.byKey(const ValueKey('dashboard_metric_grid'));
      expect(
        tester.widget<SingleChildScrollView>(metricGrid).scrollDirection,
        Axis.horizontal,
      );
      expect(
        find.descendant(of: metricGrid, matching: find.byType(SvgPicture)),
        findsNWidgets(6),
      );

      final trendScrollable = find
          .descendant(
            of: find.byKey(const ValueKey('dashboard_metric_scroll_area')),
            matching: find.byType(Scrollable),
          )
          .first;
      final scrollableState = tester.state<ScrollableState>(trendScrollable);
      final initialTrendOffset = scrollableState.position.pixels;
      final metricScrollArea = find.byKey(
        const ValueKey('dashboard_metric_scroll_area'),
      );
      expect(
        find.descendant(of: metricScrollArea, matching: find.byType(Scrollbar)),
        findsNothing,
      );
      await tester.drag(
        metricScrollArea,
        const Offset(-300, 0),
        kind: PointerDeviceKind.mouse,
      );
      await tester.pumpAndSettle();
      expect(scrollableState.position.pixels, greaterThan(initialTrendOffset));

      var previousOffset = scrollableState.position.pixels;
      tester.binding.handlePointerEvent(
        PointerScrollEvent(
          position: tester.getCenter(metricScrollArea),
          scrollDelta: const Offset(0, 60),
          kind: PointerDeviceKind.mouse,
        ),
      );
      await tester.pumpAndSettle();
      expect(scrollableState.position.pixels, greaterThan(previousOffset));

      previousOffset = scrollableState.position.pixels;
      tester.binding.handlePointerEvent(
        PointerScrollEvent(
          position: tester.getCenter(metricScrollArea),
          scrollDelta: const Offset(60, 0),
          kind: PointerDeviceKind.trackpad,
        ),
      );
      await tester.pumpAndSettle();
      expect(scrollableState.position.pixels, greaterThan(previousOffset));

      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();

      expect(repository.fetchCalls, 2);
      expect(find.byType(LinearProgressIndicator), findsNothing);

      tester.view.physicalSize = const Size(390, 844);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('dashboard_trend_filter')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('searches loaded dashboard data and removes search history', (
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
          sellerApplicationsRepository: _StaticSellerApplicationsRepository(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('admin_profile_avatar')), findsOneWidget);
    expect(
      find.byKey(const ValueKey('admin_language_selector')),
      findsOneWidget,
    );
    final languageToggle = find.byKey(
      const ValueKey('admin_language_selector'),
    );
    final indonesianFlag = find.byKey(
      const ValueKey('admin_language_current_ID'),
    );
    expect(indonesianFlag, findsOneWidget);
    expect(
      find.descendant(of: indonesianFlag, matching: find.byType(Container)),
      findsNothing,
    );
    expect(find.text('Ketik untuk mencari'), findsOneWidget);
    await tester.tap(languageToggle);
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('admin_language_current_EN')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('admin_language_option_EN')),
      findsNothing,
    );
    await tester.tap(languageToggle);
    await tester.pumpAndSettle();
    expect(indonesianFlag, findsOneWidget);
    expect(find.text('Dashboard'), findsOneWidget);

    await tester.tap(find.byTooltip('Buka pencarian admin'));
    await tester.pumpAndSettle();

    final searchInput = find.byKey(const ValueKey('admin_global_search_input'));
    final searchPanel = find.byKey(const ValueKey('admin_global_search_panel'));
    expect(tester.getRect(searchInput).width, lessThan(400));
    expect(
      tester.getRect(searchPanel).left,
      closeTo(tester.getRect(searchInput).left, 0.1),
    );
    final searchDecoration = tester.widget<TextField>(searchInput).decoration!;
    expect(searchDecoration.hintText, 'Ketik untuk mencari');
    expect(searchDecoration.filled, isFalse);
    expect(searchDecoration.border, InputBorder.none);
    final searchIcon = find.descendant(
      of: searchInput,
      matching: find.byIcon(Icons.search),
    );
    final editableText = find.descendant(
      of: searchInput,
      matching: find.byType(EditableText),
    );
    expect(
      tester.getRect(searchIcon).center.dy,
      closeTo(tester.getRect(editableText).center.dy, 1),
    );
    await tester.enterText(searchInput, 'pengguna');
    await tester.pumpAndSettle();
    expect(
      tester.getRect(searchIcon).center.dy,
      closeTo(tester.getRect(editableText).center.dy, 1),
    );

    final searchTiles = tester.widgetList<InkWell>(
      find.descendant(of: searchPanel, matching: find.byType(InkWell)),
    );
    expect(
      searchTiles.every(
        (tile) =>
            tile.hoverColor == Colors.transparent &&
            tile.splashColor == Colors.transparent,
      ),
      isTrue,
    );
    expect(
      find.descendant(of: searchPanel, matching: find.text('Pengguna')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: searchPanel, matching: find.text('Total Pengguna')),
      findsOneWidget,
    );
    final navigationSearchResult = find.descendant(
      of: searchPanel,
      matching: find.text('Pengguna'),
    );
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: tester.getCenter(navigationSearchResult));
    await mouse.moveTo(tester.getCenter(navigationSearchResult));
    await tester.pumpAndSettle();
    expect(
      tester.widget<Text>(navigationSearchResult).style?.color,
      const Color(0xFF2563EB),
    );
    await mouse.removePointer();

    await tester.tap(
      find.descendant(of: searchPanel, matching: find.text('Total Pengguna')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Buka pencarian admin'));
    await tester.pumpAndSettle();

    final historyEntry = find.descendant(
      of: find.byKey(const ValueKey('admin_global_search_panel')),
      matching: find.text('pengguna'),
    );
    expect(historyEntry, findsOneWidget);
    await tester.tap(
      find.descendant(
        of: find.byKey(const ValueKey('admin_global_search_panel')),
        matching: find.byTooltip('Hapus dari riwayat'),
      ),
    );
    await tester.pumpAndSettle();
    expect(historyEntry, findsNothing);

    await tester.enterText(searchInput, 'Pengguna');
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(of: searchPanel, matching: find.text('Pengguna')).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Buka pencarian admin'));
    await tester.pumpAndSettle();

    tester.view.physicalSize = const Size(390, 844);
    await tester.pumpAndSettle();
    final mobileInputRect = tester.getRect(searchInput);
    final mobilePanelRect = tester.getRect(searchPanel);
    expect(mobileInputRect.right, lessThanOrEqualTo(390));
    expect(mobilePanelRect.left, closeTo(mobileInputRect.left, 0.1));
    expect(mobilePanelRect.right, lessThanOrEqualTo(390));
  });

  testWidgets('dashboard cards open their matching pages when clicked', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    Widget buildDashboard() => MaterialApp(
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
        sellerApplicationsRepository: _StaticSellerApplicationsRepository(),
      ),
    );

    await tester.pumpWidget(buildDashboard());
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const ValueKey('dashboard_metric_Total Pengguna')),
    );
    await tester.pumpAndSettle();
    expect(find.byType(SuperAdminUsersScreen), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
    await tester.pumpWidget(buildDashboard());
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('recent_users_panel')));
    await tester.pumpAndSettle();
    expect(find.byType(SuperAdminUsersScreen), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
    await tester.pumpWidget(buildDashboard());
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('recent_applications_panel')));
    await tester.pumpAndSettle();
    expect(find.byType(SuperAdminSellerApplicationsScreen), findsOneWidget);
  });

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
          sellerApplicationsRepository: _StaticSellerApplicationsRepository(),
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
    tester.view.physicalSize = const Size(1920, 945);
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
          sellerApplicationsRepository: _StaticSellerApplicationsRepository(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey('superadmin_sidebar_wordmark')),
      findsOneWidget,
    );
    expect(find.text('NUSA NIAGA'), findsOneWidget);
    expect(find.text('admin@example.com'), findsOneWidget);
    expect(find.byIcon(Icons.account_balance), findsNothing);
    final logoutButton = tester.widget<OutlinedButton>(
      find.widgetWithText(OutlinedButton, 'Keluar'),
    );
    expect(
      logoutButton.style!.foregroundColor!.resolve({}),
      const Color(0xFFF87171),
    );
    final selectedDashboardItem = find
        .ancestor(
          of: find.text('Dashboard'),
          matching: find.byWidgetPredicate(
            (widget) =>
                widget is Material && widget.color == Colors.transparent,
          ),
        )
        .first;
    expect(tester.getRect(selectedDashboardItem).left, 0);
    expect(tester.getRect(selectedDashboardItem).right, 239);
    expect(
      tester
          .widget<Icon>(
            find.descendant(
              of: selectedDashboardItem,
              matching: find.byType(Icon),
            ),
          )
          .color,
      const Color(0xFF2563EB),
    );
    expect(
      tester.widget<Material>(selectedDashboardItem).borderRadius,
      BorderRadius.zero,
    );
    expect(
      tester
          .widget<InkWell>(
            find.descendant(
              of: selectedDashboardItem,
              matching: find.byType(InkWell),
            ),
          )
          .borderRadius,
      BorderRadius.zero,
    );
    await tester.tap(find.byTooltip('Ciutkan sidebar'));
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey('superadmin_sidebar_wordmark')),
      findsNothing,
    );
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
    expect(compactLogoutButton.color, const Color(0xFFF87171));
    await tester.tap(find.byTooltip('Perluas sidebar'));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('superadmin_sidebar_wordmark')),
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
          sellerApplicationsRepository: _StaticSellerApplicationsRepository(),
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
    expect(
      find.descendant(
        of: find.byType(Drawer),
        matching: find.text('Transaksi'),
      ),
      findsNothing,
    );
    await tester.tap(
      find.descendant(of: find.byType(Drawer), matching: find.text('Pengguna')),
    );
    await tester.pumpAndSettle();

    expect(find.byType(SuperAdminUsersScreen), findsOneWidget);
    expect(find.text('Kelola akun Buyer dan Seller.'), findsOneWidget);
    expect(find.byIcon(Icons.lock_outline), findsNothing);
  });
}

class _StaticUsersRepository extends AdminUsersRepository {
  _StaticUsersRepository()
    : super(
        backendApiUrl: 'http://localhost:8000',
        accessTokenProvider: () => 'test-token',
      );

  int fetchCalls = 0;
  int lastLimit = 0;
  final limitHistory = <int>[];

  @override
  Future<AdminUsersPageData> fetch({
    required String role,
    required int offset,
    int limit = 15,
    String search = '',
    DateTime? createdAfter,
  }) async {
    fetchCalls++;
    lastLimit = limit;
    limitHistory.add(limit);
    return AdminUsersPageData(
      items: const [],
      total: 0,
      limit: limit,
      offset: offset,
    );
  }
}

class _RecentUsersRepository extends _StaticUsersRepository {
  @override
  Future<AdminUsersPageData> fetch({
    required String role,
    required int offset,
    int limit = 15,
    String search = '',
    DateTime? createdAfter,
  }) async {
    fetchCalls++;
    lastLimit = limit;
    limitHistory.add(limit);
    final now = DateTime.now().toUtc();
    final today = DateTime.utc(now.year, now.month, now.day);
    final total = createdAfter == null
        ? 5
        : createdAfter.isAtSameMomentAs(today)
        ? 5
        : 8;
    return AdminUsersPageData(
      items: [
        for (var index = 1; index <= 5; index++)
          AdminUser(
            id: 'user-$index',
            fullName: 'Pengguna $index',
            email: 'pengguna$index@example.com',
            phone: null,
            accountStatus: 'ACTIVE',
            isBuyer: true,
            isSeller: false,
            createdAt: DateTime(2026, 12, 27 - index),
          ),
      ],
      total: total,
      limit: limit,
      offset: offset,
    );
  }
}

class _StaticSellerApplicationsRepository extends SellerApplicationsRepository {
  _StaticSellerApplicationsRepository()
    : super(
        backendApiUrl: 'http://localhost:8000',
        accessTokenProvider: () => 'test-token',
      );

  int fetchCalls = 0;
  int lastLimit = 0;

  @override
  Future<SellerApplicationsPage> fetch({
    required int offset,
    int limit = 15,
  }) async {
    fetchCalls++;
    lastLimit = limit;
    return SellerApplicationsPage(
      items: [
        for (var index = 1; index <= 5; index++)
          SellerApplication(
            id: 'application-$index',
            userId: 'user-$index',
            applicantName: 'Pemohon $index',
            businessName: 'Toko $index',
            businessCategory: 'Makanan',
            address: 'Alamat $index',
            status: index == 1 ? 'PENDING' : 'APPROVED',
            fields: const {},
          ),
      ],
      total: 5,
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
    return AdminDashboardData(
      metrics: {
        'users_total': 99,
        'buyers_total': 3,
        'sellers_total': 2,
        'products_total': 0,
        'products_in_stock': 0,
        'products_out_of_stock': 0,
        'orders_total': 0,
        'orders_today': 0,
        'orders_pending': 0,
        'orders_completed': 0,
        'orders_cancelled': 0,
      },
      trend: List.generate(
        7,
        (index) => DashboardTrendPoint(
          date: DateTime(2026, 12, 19 + index),
          users: 10 + index,
          products: 20 - index,
          orders: index * 2,
        ),
      ),
      system: DashboardSystemStatus(
        api: 'healthy',
        supabaseAuth: 'healthy',
        databaseStatus: 'healthy',
        databaseEngine: 'postgresql',
        aiProvider: 'Gemini',
        aiStatus: 'configured',
        aiModel: 'gemini-3.5-flash-lite',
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
