import 'package:aplikasi_economy_digital_ai/presentation/superadmin/repositories/admin_ai_policy_repository.dart';
import 'package:aplikasi_economy_digital_ai/presentation/superadmin/screens/superadmin_ai_policies_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('admin edits a business policy using the existing schema', (
    WidgetTester tester,
  ) async {
    final repository = _MemoryAiPolicyRepository();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SuperAdminAiPoliciesScreen(
            backendApiUrl: 'http://localhost:8000',
            accessTokenProvider: () => 'admin-token',
            repository: repository,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Muat ulang'), findsNothing);
    expect(find.byTooltip('Muat ulang kebijakan'), findsNothing);
    expect(find.text('Batas diskon toko'), findsOneWidget);
    await tester.tap(find.byTooltip('Edit kebijakan'));
    await tester.pumpAndSettle();

    expect(find.text('Cakupan dan nama'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('Akses AI'),
      ),
      findsOneWidget,
    );
    expect(find.text('Aturan penawaran'), findsOneWidget);
    expect(find.text('Status dan keamanan'), findsOneWidget);
    expect(find.text('Panduan tambahan untuk jawaban AI.'), findsOneWidget);

    final aiSwitch = find.ancestor(
      of: find.text('AI diizinkan untuk bisnis ini'),
      matching: find.byType(SwitchListTile),
    );
    await tester.tap(aiSwitch);
    await tester.enterText(
      find.byKey(const ValueKey('ai_policy_discount')),
      '12',
    );
    await tester.enterText(
      find.byKey(const ValueKey('ai_policy_regions')),
      'Jakarta, Depok',
    );
    await tester.enterText(
      find.byKey(const ValueKey('ai_policy_timeout')),
      '3',
    );
    await tester.enterText(
      find.byKey(const ValueKey('ai_policy_custom_instructions')),
      'Jawab secara ringkas.',
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Simpan'));
    await tester.pumpAndSettle();

    final saved = repository.policies.single;
    expect(saved.scope, 'BUSINESS');
    expect(saved.businessId, _MemoryAiPolicyRepository._businessId);
    expect(saved.aiEnabled, isFalse);
    expect(saved.maxDiscountPercent, 12);
    expect(saved.salesRegions, ['Jakarta', 'Depok']);
    expect(saved.offerTimeoutSeconds, 180);
    expect(saved.rules, {
      'language': 'id',
      'custom_instructions': 'Jawab secara ringkas.',
    });
    expect(saved.autoApproveTransactions, isFalse);
  });

  testWidgets('policy cards fit a narrow screen without refresh control', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SuperAdminAiPoliciesScreen(
            backendApiUrl: 'http://localhost:8000',
            accessTokenProvider: () => 'admin-token',
            repository: _MemoryAiPolicyRepository(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Kebijakan AI'), findsOneWidget);
    expect(find.text('Batas diskon toko'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(find.byTooltip('Edit kebijakan'));
    await tester.pumpAndSettle();
    expect(find.text('Edit kebijakan AI'), findsOneWidget);
    expect(find.text('Panduan tambahan untuk jawaban AI.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('global policy keeps AI access toggles and custom instructions', (
    WidgetTester tester,
  ) async {
    final repository = _MemoryAiPolicyRepository(
      initialPolicies: [
        const AdminAiPolicy(
          id: 'global-policy',
          scope: 'GLOBAL',
          businessId: null,
          agentId: null,
          name: 'Kebijakan global',
          aiEnabled: true,
          maxDiscountPercent: null,
          salesRegions: [],
          offerTimeoutSeconds: 300,
          autoApproveTransactions: false,
          rules: {
            'buyer_enabled': true,
            'seller_enabled': true,
            'superadmin_enabled': true,
          },
          isActive: true,
        ),
      ],
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SuperAdminAiPoliciesScreen(
            backendApiUrl: 'http://localhost:8000',
            accessTokenProvider: () => 'admin-token',
            repository: repository,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Edit kebijakan'));
    await tester.pumpAndSettle();

    await tester.tap(
      find.ancestor(
        of: find.text('AI diizinkan secara global'),
        matching: find.byType(SwitchListTile),
      ),
    );
    await tester.tap(
      find.ancestor(
        of: find.text('AI untuk Pembeli'),
        matching: find.byType(SwitchListTile),
      ),
    );
    await tester.enterText(
      find.byKey(const ValueKey('ai_policy_custom_instructions')),
      'Utamakan jawaban singkat.',
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Simpan'));
    await tester.pumpAndSettle();

    final saved = repository.policies.single;
    expect(saved.aiEnabled, isFalse);
    expect(saved.rules['buyer_enabled'], isFalse);
    expect(saved.rules['seller_enabled'], isTrue);
    expect(saved.rules['custom_instructions'], 'Utamakan jawaban singkat.');
  });

  testWidgets('policy deletion requires confirmation and refreshes the list', (
    WidgetTester tester,
  ) async {
    final repository = _MemoryAiPolicyRepository();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SuperAdminAiPoliciesScreen(
            backendApiUrl: 'http://localhost:8000',
            accessTokenProvider: () => 'admin-token',
            repository: repository,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Hapus kebijakan'));
    await tester.pumpAndSettle();
    expect(find.text('Hapus kebijakan?'), findsOneWidget);
    await tester.tap(find.text('Batal'));
    await tester.pumpAndSettle();
    expect(repository.policies, hasLength(1));
    expect(repository.deleteCalls, 0);

    await tester.tap(find.byTooltip('Hapus kebijakan'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Hapus permanen'));
    await tester.pumpAndSettle();

    expect(repository.policies, isEmpty);
    expect(repository.deleteCalls, 1);
    expect(find.text('Belum ada kebijakan AI'), findsOneWidget);
  });

  testWidgets('create validates a business selection and saves that business', (
    WidgetTester tester,
  ) async {
    final repository = _MemoryAiPolicyRepository(initialPolicies: []);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SuperAdminAiPoliciesScreen(
            backendApiUrl: 'http://localhost:8000',
            accessTokenProvider: () => 'admin-token',
            repository: repository,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Buat kebijakan').last);
    await tester.pumpAndSettle();

    await tester.tap(find.byType(DropdownButtonFormField<String>).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Bisnis').last);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Simpan'));
    await tester.pumpAndSettle();
    expect(
      find.text('Pilih toko yang akan memakai kebijakan ini.'),
      findsOneWidget,
    );

    await tester.tap(find.byType(DropdownButtonFormField<String>).last);
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Toko Uji').last);
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('ai_policy_name')),
      'Kebijakan baru',
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Simpan'));
    await tester.pumpAndSettle();

    expect(repository.policies.single.scope, 'BUSINESS');
    expect(
      repository.policies.single.businessId,
      _MemoryAiPolicyRepository._businessId,
    );
    expect(repository.policies.single.name, 'Kebijakan baru');
  });

  testWidgets('load errors are shown and can be retried', (
    WidgetTester tester,
  ) async {
    final repository = _MemoryAiPolicyRepository()..failFetch = true;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SuperAdminAiPoliciesScreen(
            backendApiUrl: 'http://localhost:8000',
            accessTokenProvider: () => 'admin-token',
            repository: repository,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Gagal memuat kebijakan.'), findsOneWidget);

    repository.failFetch = false;
    await tester.tap(find.text('Coba lagi'));
    await tester.pumpAndSettle();

    expect(find.text('Batas diskon toko'), findsOneWidget);
    expect(find.text('Gagal memuat kebijakan.'), findsNothing);
  });
}

class _MemoryAiPolicyRepository extends AdminAiPolicyRepository {
  _MemoryAiPolicyRepository({List<AdminAiPolicy>? initialPolicies})
    : policies = initialPolicies ?? [_businessPolicy],
      super(
        backendApiUrl: 'http://localhost:8000',
        accessTokenProvider: _token,
      );

  static const _businessId = '11111111-1111-4111-8111-111111111111';

  static String? _token() => 'admin-token';

  static const _businessPolicy = AdminAiPolicy(
    id: 'policy-1',
    scope: 'BUSINESS',
    businessId: _businessId,
    agentId: null,
    name: 'Batas diskon toko',
    aiEnabled: true,
    maxDiscountPercent: 10,
    salesRegions: ['Bandung'],
    offerTimeoutSeconds: 90,
    autoApproveTransactions: false,
    rules: {'language': 'id'},
    isActive: true,
  );
  final List<AdminAiPolicy> policies;
  int deleteCalls = 0;
  bool failFetch = false;

  @override
  Future<List<AdminAiPolicy>> fetchPolicies() async {
    if (failFetch) {
      throw const AdminAiPolicyApiException('Gagal memuat kebijakan.');
    }
    return policies;
  }

  @override
  Future<List<AdminAiPolicyBusiness>> fetchBusinesses() async => const [
    AdminAiPolicyBusiness(id: _businessId, name: 'Toko Uji'),
  ];

  @override
  Future<AdminAiPolicy> update(
    String policyId,
    AdminAiPolicyInput input,
  ) async {
    final index = policies.indexWhere((policy) => policy.id == policyId);
    final current = policies[index];
    final updated = AdminAiPolicy(
      id: current.id,
      scope: input.scope,
      businessId: input.businessId,
      agentId: input.agentId,
      name: input.name,
      aiEnabled: input.aiEnabled,
      maxDiscountPercent: input.maxDiscountPercent,
      salesRegions: input.salesRegions,
      offerTimeoutSeconds: input.offerTimeoutSeconds,
      autoApproveTransactions: false,
      rules: input.rules,
      isActive: input.isActive,
    );
    policies[index] = updated;
    return updated;
  }

  @override
  Future<AdminAiPolicy> create(AdminAiPolicyInput input) async {
    final created = AdminAiPolicy(
      id: 'new-policy',
      scope: input.scope,
      businessId: input.businessId,
      agentId: input.agentId,
      name: input.name,
      aiEnabled: input.aiEnabled,
      maxDiscountPercent: input.maxDiscountPercent,
      salesRegions: input.salesRegions,
      offerTimeoutSeconds: input.offerTimeoutSeconds,
      autoApproveTransactions: false,
      rules: input.rules,
      isActive: input.isActive,
    );
    policies.add(created);
    return created;
  }

  @override
  Future<void> delete(String policyId) async {
    deleteCalls++;
    policies.removeWhere((policy) => policy.id == policyId);
  }
}
