import 'dart:convert';

import 'package:aplikasi_economy_digital_ai/presentation/shared/ai_chat_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  testWidgets('renders AI welcome message as formatted Markdown', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 600,
            height: 500,
            child: AiAssistantChatPanel(
              onClose: () {},
              subtitle: 'Asisten Super Admin',
              welcomeMessage:
                  '### Ringkasan\n\nTotal pengguna: **5**\n\n'
                  '1. Buyer\n2. Seller\n\n'
                  'Gunakan `ringkasan_platform` untuk melihat data.',
              quickPrompts: const [],
            ),
          ),
        ),
      ),
    );

    expect(find.byType(MarkdownBody), findsOneWidget);
    expect(find.textContaining('**'), findsNothing);
    expect(find.textContaining('ringkasan_platform'), findsOneWidget);
  });

  testWidgets('filters slash commands and fills selected command', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 600,
            height: 500,
            child: AiAssistantChatPanel(
              onClose: () {},
              subtitle: 'Asisten Super Admin',
              welcomeMessage: 'Halo Admin',
              quickPrompts: const [],
              enableSuperAdminCommands: true,
            ),
          ),
        ),
      ),
    );

    final input = find.byType(TextField);
    await tester.enterText(input, '/prod');
    await tester.pumpAndSettle();

    expect(find.text('/produk <kata kunci|semua>'), findsOneWidget);
    expect(
      find.text(
        'Cari produk; Super Admin dapat membaca semua kolom tabel products.',
      ),
      findsOneWidget,
    );
    expect(find.text('/hapus <email/nama/ID>'), findsNothing);

    await tester.tap(find.text('/produk <kata kunci|semua>'));
    await tester.pumpAndSettle();

    expect(tester.widget<TextField>(input).controller!.text, '/produk ');
    expect(
      find.text(
        'Cari produk; Super Admin dapat membaca semua kolom tabel products.',
      ),
      findsNothing,
    );

    await tester.enterText(input, '/aktifkan-semua');
    await tester.pumpAndSettle();
    expect(find.text('/aktifkan-semua-suspend'), findsOneWidget);

    await tester.tap(find.text('/aktifkan-semua-suspend'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<TextField>(input).controller!.text,
      '/aktifkan-semua-suspend',
    );

    await tester.enterText(input, '/tambah-bu');
    await tester.pumpAndSettle();
    expect(
      find.text('/tambah-buyer <nama> <email/username Gmail>'),
      findsOneWidget,
    );

    await tester.tap(find.text('/tambah-buyer <nama> <email/username Gmail>'));
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(input).controller!.text, '/tambah-buyer ');
  });

  testWidgets('successful approval uses an opaque green card without border', (
    WidgetTester tester,
  ) async {
    await http.runWithClient(
      () async {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SizedBox(
                width: 600,
                height: 600,
                child: AiAssistantChatPanel(
                  onClose: () {},
                  subtitle: 'Asisten Super Admin',
                  welcomeMessage: 'Halo Admin',
                  quickPrompts: const [],
                  backendApiUrl: 'https://backend.example',
                  accessTokenProvider: () => 'test-token',
                ),
              ),
            ),
          ),
        );

        final input = find.byType(TextField);
        await tester.enterText(input, 'hapus semua akun');
        await tester.tap(find.byTooltip('Kirim pesan'));
        await tester.pumpAndSettle();

        final cardFinder = find.byKey(
          const ValueKey('ai-approval-card-action-id'),
        );
        BoxDecoration cardDecoration() {
          final card = tester.widget<Container>(cardFinder);
          return card.decoration! as BoxDecoration;
        }

        expect(cardDecoration().color, const Color(0xFFE5E7EB));
        expect(cardDecoration().border, isNotNull);
        expect(find.text('Menunggu persetujuan'), findsOneWidget);
        final waitingBadge = find.ancestor(
          of: find.text('Menunggu persetujuan'),
          matching: find.byWidgetPredicate(
            (widget) =>
                widget is Container &&
                widget.decoration is BoxDecoration &&
                (widget.decoration! as BoxDecoration).color ==
                    const Color(0xFFD1D5DB),
          ),
        );
        expect(waitingBadge, findsOneWidget);
        final waitingDecoration =
            tester.widget<Container>(waitingBadge).decoration! as BoxDecoration;
        expect(waitingDecoration.border, isNotNull);

        final approveButton = find.text('Setujui & Hapus');
        await tester.ensureVisible(approveButton);
        await tester.tap(approveButton);
        await tester.pumpAndSettle();

        expect(cardDecoration().color, const Color(0xFF16A34A));
        expect(cardDecoration().border, isNull);
        expect(find.text('Disetujui & Dieksekusi'), findsNothing);
        expect(find.text('Menunggu persetujuan'), findsNothing);
        final successBubble = find.byKey(
          const ValueKey('ai-success-message-3'),
        );
        expect(successBubble, findsOneWidget);
        expect(
          (tester.widget<Container>(successBubble).decoration! as BoxDecoration)
              .color,
          isNull,
        );
        expect(
          (tester.widget<Container>(successBubble).decoration! as BoxDecoration)
              .border,
          isNull,
        );
      },
      () => MockClient((request) async {
        if (request.url.path == '/api/v1/ai/chat') {
          return http.Response(
            jsonEncode({
              'reply': 'Periksa target sebelum menyetujui.',
              'pending_actions': [
                {
                  'id': 'action-id',
                  'tool_name': 'hapus_semua_akun',
                  'title': 'Konfirmasi Hapus Semua Akun',
                  'summary': 'Hapus satu akun.',
                  'details': [
                    {'label': 'Jumlah akun', 'value': '1'},
                  ],
                },
              ],
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response(
          jsonEncode({
            'status': 'APPROVED',
            'message': 'Berhasil menghapus satu akun.',
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      }),
    );
  });

  testWidgets('failed approval uses an opaque red card without border', (
    WidgetTester tester,
  ) async {
    await http.runWithClient(
      () async {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SizedBox(
                width: 600,
                height: 600,
                child: AiAssistantChatPanel(
                  onClose: () {},
                  subtitle: 'Asisten Super Admin',
                  welcomeMessage: 'Halo Admin',
                  quickPrompts: const [],
                  backendApiUrl: 'https://backend.example',
                  accessTokenProvider: () => 'test-token',
                ),
              ),
            ),
          ),
        );

        final input = find.byType(TextField);
        await tester.enterText(input, 'hapus semua akun');
        await tester.tap(find.byTooltip('Kirim pesan'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Setujui & Hapus'));
        await tester.pumpAndSettle();

        final card = tester.widget<Container>(
          find.byKey(const ValueKey('ai-approval-card-action-id')),
        );
        final decoration = card.decoration! as BoxDecoration;
        expect(decoration.color, const Color(0xFFDC2626));
        expect(decoration.border, isNull);
        expect(find.text('Gagal dieksekusi'), findsOneWidget);
        expect(find.text('Permintaan gagal diproses.'), findsOneWidget);
      },
      () => MockClient((request) async {
        if (request.url.path == '/api/v1/ai/chat') {
          return http.Response(
            jsonEncode({
              'reply': 'Periksa target sebelum menyetujui.',
              'pending_actions': [
                {
                  'id': 'action-id',
                  'tool_name': 'hapus_semua_akun',
                  'title': 'Konfirmasi Hapus Semua Akun',
                  'summary': 'Hapus satu akun.',
                  'details': [
                    {'label': 'Jumlah akun', 'value': '1'},
                  ],
                },
              ],
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response(
          jsonEncode({'detail': 'Permintaan gagal diproses.'}),
          500,
          headers: {'content-type': 'application/json'},
        );
      }),
    );
  });

  testWidgets('chat request errors use an opaque red message without border', (
    WidgetTester tester,
  ) async {
    await http.runWithClient(
      () async {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SizedBox(
                width: 600,
                height: 500,
                child: AiAssistantChatPanel(
                  onClose: () {},
                  subtitle: 'Asisten Super Admin',
                  welcomeMessage: 'Halo Admin',
                  quickPrompts: const [],
                  backendApiUrl: 'https://backend.example',
                  accessTokenProvider: () => 'test-token',
                ),
              ),
            ),
          ),
        );

        await tester.enterText(find.byType(TextField), 'test');
        await tester.tap(find.byTooltip('Kirim pesan'));
        await tester.pumpAndSettle();

        final errorText = find.text('Simulasi gagal.');
        final errorBubble = find.ancestor(
          of: errorText,
          matching: find.byWidgetPredicate(
            (widget) =>
                widget is Container &&
                widget.decoration is BoxDecoration &&
                (widget.decoration! as BoxDecoration).color ==
                    const Color(0xFFDC2626),
          ),
        );
        expect(errorBubble, findsOneWidget);
        final decoration =
            tester.widget<Container>(errorBubble).decoration! as BoxDecoration;
        expect(decoration.border, isNull);
        expect(tester.widget<Text>(errorText).style!.color, Colors.white);
      },
      () => MockClient((_) async {
        return http.Response(
          jsonEncode({'detail': 'Simulasi gagal.'}),
          500,
          headers: {'content-type': 'application/json'},
        );
      }),
    );
  });
}
