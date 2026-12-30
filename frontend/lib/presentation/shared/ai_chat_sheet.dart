import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

import 'direct_chat_screen.dart';

class AiAssistantChatPanel extends StatefulWidget {
  const AiAssistantChatPanel({
    super.key,
    required this.onClose,
    required this.subtitle,
    required this.welcomeMessage,
    required this.quickPrompts,
    this.headerColor = const Color(0xFF003399),
    this.backendApiUrl = _defaultBackendUrl,
    this.accessTokenProvider,
    this.onDragUpdate,
    this.onResizeUpdate,
    this.assistantLogoAsset,
    this.enableSuperAdminCommands = false,
  });

  static const _defaultBackendUrl = String.fromEnvironment(
    'BACKEND_API_URL',
    defaultValue: 'https://nusaniaga-api.vercel.app',
  );

  final VoidCallback onClose;
  final String subtitle;
  final String welcomeMessage;
  final List<String> quickPrompts;
  final Color headerColor;
  final String backendApiUrl;
  final String? Function()? accessTokenProvider;
  final GestureDragUpdateCallback? onDragUpdate;
  final GestureDragUpdateCallback? onResizeUpdate;
  final String? assistantLogoAsset;
  final bool enableSuperAdminCommands;

  @override
  State<AiAssistantChatPanel> createState() => _AiAssistantChatPanelState();
}

enum _ApprovalState { pending, processing, approved, rejected, failed }

class _PendingAiAction {
  _PendingAiAction({
    required this.id,
    required this.toolName,
    required this.title,
    required this.summary,
    required this.details,
  });

  final String id;
  final String toolName;
  final String title;
  final String summary;
  final List<MapEntry<String, String>> details;
  _ApprovalState state = _ApprovalState.pending;
  String? statusNote;
  Map<String, dynamic> resultData = const {};

  factory _PendingAiAction.fromJson(Map<String, dynamic> json) {
    final rawDetails = json['details'];
    final parsedDetails = <MapEntry<String, String>>[];
    if (rawDetails is List<dynamic>) {
      for (final item in rawDetails) {
        if (item is Map<String, dynamic>) {
          final label = (item['label'] ?? '').toString().trim();
          final value = (item['value'] ?? '').toString().trim();
          if (label.isNotEmpty) {
            parsedDetails.add(MapEntry(label, value));
          }
        }
      }
    }
    return _PendingAiAction(
      id: (json['id'] ?? '').toString(),
      toolName: (json['tool_name'] ?? '').toString(),
      title: (json['title'] ?? 'Konfirmasi Aksi AI').toString(),
      summary: (json['summary'] ?? '').toString(),
      details: parsedDetails,
    );
  }
}

class _AiChatTarget {
  const _AiChatTarget({
    required this.label,
    required this.roleTarget,
    this.sellerId = '',
    this.buyerId = '',
    this.productId = '',
    this.productName = '',
    this.productPrice = 0,
    this.storeName = '',
    this.buyerName = '',
  });

  final String label;
  final String roleTarget;
  final String sellerId;
  final String buyerId;
  final String productId;
  final String productName;
  final int productPrice;
  final String storeName;
  final String buyerName;

  factory _AiChatTarget.fromJson(Map<String, dynamic> json) {
    return _AiChatTarget(
      label: (json['label'] ?? 'Chat').toString().trim(),
      roleTarget: (json['role_target'] ?? 'penjual').toString().trim(),
      sellerId: (json['seller_id'] ?? '').toString().trim(),
      buyerId: (json['buyer_id'] ?? '').toString().trim(),
      productId: (json['product_id'] ?? '').toString().trim(),
      productName: (json['product_name'] ?? '').toString().trim(),
      productPrice: json['product_price'] is num
          ? (json['product_price'] as num).toInt()
          : int.tryParse('${json['product_price'] ?? 0}') ?? 0,
      storeName: (json['store_name'] ?? '').toString().trim(),
      buyerName: (json['buyer_name'] ?? '').toString().trim(),
    );
  }
}

class _ChatEntry {
  const _ChatEntry({
    required this.isUser,
    required this.text,
    this.toolsUsed = const [],
    this.pendingActions = const [],
    this.chatTargets = const [],
    this.isError = false,
    this.isSuccess = false,
  });

  final bool isUser;
  final String text;
  final List<String> toolsUsed;
  final List<_PendingAiAction> pendingActions;
  final List<_AiChatTarget> chatTargets;
  final bool isError;
  final bool isSuccess;
}

class _AiChatCommand {
  const _AiChatCommand({
    required this.name,
    required this.description,
    required this.inputText,
  });

  final String name;
  final String description;
  final String inputText;
}

class _AiAssistantChatPanelState extends State<AiAssistantChatPanel> {
  final _inputCtrl = TextEditingController();
  final _scrollCtrl = ScrollController();
  late final List<_ChatEntry> _messages;
  bool _isSending = false;

  List<_AiChatCommand> get _availableCommands => [
    const _AiChatCommand(
      name: '/clear',
      description: 'Bersihkan percakapan yang sedang terbuka.',
      inputText: '/clear',
    ),
    const _AiChatCommand(
      name: '/help',
      description: 'Tampilkan bantuan dan daftar perintah.',
      inputText: '/help',
    ),
    if (widget.enableSuperAdminCommands) ...[
      const _AiChatCommand(
        name: '/statistik',
        description: 'Lihat ringkasan statistik platform.',
        inputText: '/statistik',
      ),
      const _AiChatCommand(
        name: '/pengajuan',
        description: 'Lihat pengajuan seller yang menunggu.',
        inputText: '/pengajuan',
      ),
      const _AiChatCommand(
        name: '/produk <kata kunci|semua>',
        description:
            'Cari produk; Super Admin dapat membaca semua kolom tabel products.',
        inputText: '/produk ',
      ),
      const _AiChatCommand(
        name: '/nonaktifkan <email/nama/ID>',
        description: 'Siapkan penonaktifan akun; perlu persetujuan.',
        inputText: '/nonaktifkan ',
      ),
      const _AiChatCommand(
        name: '/aktifkan <email/nama/ID>',
        description: 'Siapkan aktivasi akun; perlu persetujuan.',
        inputText: '/aktifkan ',
      ),
      const _AiChatCommand(
        name: '/hapus <email/nama/ID>',
        description: 'Siapkan penghapusan permanen; perlu persetujuan.',
        inputText: '/hapus ',
      ),
      const _AiChatCommand(
        name: '/tambah-buyer <nama> <email/username Gmail>',
        description:
            'Username tanpa domain otomatis memakai @gmail.com; email harus aktif.',
        inputText: '/tambah-buyer ',
      ),
      const _AiChatCommand(
        name: '/aktifkan-semua-suspend',
        description: 'Aktifkan kembali semua akun Buyer/Seller yang suspend.',
        inputText: '/aktifkan-semua-suspend',
      ),
      const _AiChatCommand(
        name: '/hapus-semua-suspend',
        description: 'Hapus permanen semua akun Buyer/Seller yang suspend.',
        inputText: '/hapus-semua-suspend',
      ),
      const _AiChatCommand(
        name: '/hapus-semua-akun',
        description:
            'Hapus permanen semua akun Buyer/Seller aktif dan suspend.',
        inputText: '/hapus-semua-akun',
      ),
    ],
  ];

  List<_AiChatCommand> get _commandSuggestions {
    final input = _inputCtrl.text;
    if (_isSending || !input.startsWith('/')) return const [];

    final separator = input.indexOf(RegExp(r'\s'));
    if (separator != -1) return const [];

    final commandPrefix = input.toLowerCase();
    return _availableCommands
        .where((command) => command.name.startsWith(commandPrefix))
        .toList(growable: false);
  }

  @override
  void initState() {
    super.initState();
    _messages = [_ChatEntry(isUser: false, text: widget.welcomeMessage)];
  }

  @override
  void dispose() {
    _inputCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  String? _resolveAccessToken() {
    if (widget.accessTokenProvider != null) {
      return widget.accessTokenProvider!();
    }
    return Supabase.instance.client.auth.currentSession?.accessToken;
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollCtrl.hasClients) {
        _scrollCtrl.animateTo(
          _scrollCtrl.position.maxScrollExtent,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
        );
      }
    });
  }

  void _selectCommand(_AiChatCommand command) {
    _inputCtrl.value = TextEditingValue(
      text: command.inputText,
      selection: TextSelection.collapsed(offset: command.inputText.length),
    );
    setState(() {});
  }

  Widget _buildCommandSuggestions() {
    final suggestions = _commandSuggestions;
    if (suggestions.isEmpty) return const SizedBox.shrink();

    final listHeight = math.min(210.0, suggestions.length * 58.0);
    return Container(
      margin: const EdgeInsets.fromLTRB(10, 0, 10, 8),
      padding: const EdgeInsets.only(top: 6),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: const Color(0xFFD8E1EF)),
        borderRadius: BorderRadius.circular(10),
        boxShadow: const [
          BoxShadow(
            color: Color(0x140F172A),
            blurRadius: 8,
            offset: Offset(0, -2),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(12, 4, 12, 6),
            child: Text(
              'PERINTAH — pilih untuk mengisi kolom',
              style: TextStyle(
                color: Color(0xFF64748B),
                fontSize: 10,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.3,
              ),
            ),
          ),
          SizedBox(
            height: listHeight,
            child: ListView.separated(
              padding: EdgeInsets.zero,
              itemCount: suggestions.length,
              separatorBuilder: (_, _) => const Divider(
                height: 1,
                indent: 12,
                endIndent: 12,
                color: Color(0xFFE9EEF5),
              ),
              itemBuilder: (context, index) {
                final command = suggestions[index];
                return Material(
                  color: Colors.transparent,
                  child: ListTile(
                    dense: true,
                    visualDensity: const VisualDensity(vertical: -2),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 12),
                    leading: const Icon(
                      Icons.terminal_rounded,
                      color: Color(0xFF3157B7),
                      size: 18,
                    ),
                    title: Text(
                      command.name,
                      style: const TextStyle(
                        color: Color(0xFF172033),
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    subtitle: Text(
                      command.description,
                      style: const TextStyle(
                        color: Color(0xFF64748B),
                        fontSize: 11,
                      ),
                    ),
                    onTap: () => _selectCommand(command),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  bool _handleLocalCommand(String text) {
    final command = text.trim().toLowerCase();
    if (command == '/clear') {
      _inputCtrl.clear();
      setState(() {
        _messages
          ..clear()
          ..add(_ChatEntry(isUser: false, text: widget.welcomeMessage));
      });
      _scrollToBottom();
      return true;
    }

    if (command == '/help' || command == '/bantuan') {
      _inputCtrl.clear();
      final helpText = widget.enableSuperAdminCommands
          ? '### Perintah Super Admin\n\n'
                '- `/clear` — bersihkan percakapan ini.\n'
                '- `/statistik` — ringkasan platform.\n'
                '- `/pengajuan` — pengajuan seller yang menunggu.\n'
                '- `/produk <kata kunci|semua>` — cari produk; Super Admin dapat melihat semua kolom dan memakai `semua` untuk seluruh data.\n'
                '- `/nonaktifkan <email/nama/ID>` — siapkan penonaktifan akun.\n'
                '- `/aktifkan <email/nama/ID>` — siapkan aktivasi akun.\n'
                '- `/hapus <email/nama/ID>` — siapkan penghapusan permanen.\n\n'
                '- `/tambah-buyer <nama> <email/username Gmail>` — username tanpa domain otomatis memakai `@gmail.com`; email harus aktif.\n'
                '- `/aktifkan-semua-suspend` — aktifkan semua Buyer/Seller yang suspend.\n'
                '- `/hapus-semua-suspend` — hapus permanen semua Buyer/Seller yang suspend.\n'
                '- `/hapus-semua-akun` — hapus permanen semua akun Buyer/Seller, aktif maupun suspend.\n\n'
                'Super Admin selalu dikecualikan. Aksi massal menampilkan jumlah dan pratinjau target; '
                'penghapusan permanen beserta data terkait memerlukan persetujuan pada kartu konfirmasi. '
                'Undangan Buyer dikirim setelah disetujui; pengguna membuat password sendiri.'
          : 'Perintah tersedia: `/clear` untuk membersihkan percakapan dan '
                '`/help` untuk melihat bantuan.';
      setState(() {
        _messages.add(_ChatEntry(isUser: true, text: text));
        _messages.add(_ChatEntry(isUser: false, text: helpText));
      });
      _scrollToBottom();
      return true;
    }
    return false;
  }

  String? _expandSuperAdminCommand(String text) {
    if (!text.startsWith('/')) return text;

    if (!widget.enableSuperAdminCommands) return null;

    final commandEnd = text.indexOf(RegExp(r'\s'));
    final command = (commandEnd == -1 ? text : text.substring(0, commandEnd))
        .toLowerCase();
    final argument = commandEnd == -1 ? '' : text.substring(commandEnd).trim();
    switch (command) {
      case '/statistik':
      case '/stats':
        return 'Tampilkan ringkasan statistik platform.';
      case '/pengajuan':
      case '/pending':
        return 'Tampilkan pengajuan seller yang masih menunggu.';
      case '/produk':
        return argument.isEmpty || argument.toLowerCase() == 'semua'
            ? 'Ambil seluruh data produk dari tabel products untuk Super Admin, sertakan semua kolom yang tersedia, dan lanjutkan setiap halaman sampai semua data didapat.'
            : 'Cari produk dengan kata kunci "$argument" dan tampilkan semua kolom datanya untuk Super Admin.';
      case '/nonaktifkan':
      case '/suspend':
        return argument.isEmpty
            ? null
            : 'Siapkan penonaktifan akun $argument. Tampilkan kartu konfirmasi dan jangan lakukan perubahan sebelum disetujui.';
      case '/aktifkan':
      case '/activate':
        return argument.isEmpty
            ? null
            : 'Siapkan pengaktifan kembali akun $argument. Tampilkan kartu konfirmasi dan jangan lakukan perubahan sebelum disetujui.';
      case '/hapus':
      case '/delete':
        return argument.isEmpty
            ? null
            : 'Siapkan penghapusan permanen akun $argument. Tampilkan kartu konfirmasi dan jangan lakukan penghapusan sebelum disetujui.';
      case '/tambah-buyer':
        return argument.isEmpty
            ? null
            : 'Siapkan undangan akun Buyer untuk $argument. Jika email hanya username tanpa @, tambahkan @gmail.com dan jelaskan alamat lengkapnya. Pastikan nama dan email jelas; jelaskan validasi dengan spesifik bila gagal. Tampilkan kartu konfirmasi dan jangan kirim undangan sebelum disetujui.';
      case '/aktifkan-semua-suspend':
        return 'Siapkan aktivasi kembali semua akun Buyer/Seller berstatus SUSPENDED. Tampilkan jumlah dan pratinjau target, lalu tunggu persetujuan.';
      case '/hapus-semua-suspend':
        return 'Siapkan penghapusan permanen semua akun Buyer/Seller berstatus SUSPENDED beserta data terkait. Super Admin harus dikecualikan. Tampilkan jumlah dan pratinjau target, lalu tunggu persetujuan.';
      case '/hapus-semua-akun':
        return 'Siapkan penghapusan permanen semua akun Buyer/Seller berstatus ACTIVE atau SUSPENDED beserta data terkait. Super Admin harus dikecualikan. Tampilkan jumlah dan pratinjau target, lalu tunggu persetujuan.';
      default:
        return null;
    }
  }

  Future<void> _sendMessage([String? preset]) async {
    final text = (preset ?? _inputCtrl.text).trim();
    if (text.isEmpty || _isSending) return;

    if (_handleLocalCommand(text)) return;
    final requestText = _expandSuperAdminCommand(text);
    if (requestText == null) {
      _inputCtrl.clear();
      setState(() {
        _messages.add(_ChatEntry(isUser: true, text: text));
        _messages.add(
          const _ChatEntry(
            isUser: false,
            text:
                'Perintah tidak dikenal atau argumennya belum diisi. '
                'Ketik `/help` untuk melihat daftar perintah.',
          ),
        );
      });
      _scrollToBottom();
      return;
    }

    final token = _resolveAccessToken();
    if (token == null || token.isEmpty) {
      setState(() {
        _messages.add(
          const _ChatEntry(
            isUser: false,
            text: 'Sesi login tidak ditemukan. Silakan login ulang.',
            isError: true,
          ),
        );
      });
      _scrollToBottom();
      return;
    }

    final historyPayload = _messages
        .skip(1) // lewati pesan sapaan awal
        .where((m) => !m.isError)
        .map((m) => {'role': m.isUser ? 'user' : 'assistant', 'text': m.text})
        .toList(growable: false);

    if (preset == null) _inputCtrl.clear();
    setState(() {
      _messages.add(_ChatEntry(isUser: true, text: text));
      _isSending = true;
    });
    _scrollToBottom();

    try {
      final uri = Uri.parse(widget.backendApiUrl).resolve('/api/v1/ai/chat');
      final response = await http
          .post(
            uri,
            headers: {
              'Authorization': 'Bearer $token',
              'Content-Type': 'application/json',
            },
            body: jsonEncode({
              'message': requestText,
              'history': historyPayload,
            }),
          )
          .timeout(const Duration(seconds: 30));

      if (!mounted) return;
      final decoded = jsonDecode(response.body);
      if (response.statusCode >= 200 &&
          response.statusCode < 300 &&
          decoded is Map<String, dynamic>) {
        final reply = (decoded['reply'] ?? '').toString().trim();
        final rawTools = decoded['tools_used'];
        final tools = rawTools is List<dynamic>
            ? rawTools.map((e) => e.toString()).toList(growable: false)
            : const <String>[];
        final rawPending = decoded['pending_actions'];
        final pending = rawPending is List<dynamic>
            ? rawPending
                  .whereType<Map<String, dynamic>>()
                  .map(_PendingAiAction.fromJson)
                  .where((a) => a.id.isNotEmpty)
                  .toList(growable: false)
            : const <_PendingAiAction>[];
        final rawChatTargets = decoded['chat_targets'];
        final chatTargets = rawChatTargets is List<dynamic>
            ? rawChatTargets
                .whereType<Map<String, dynamic>>()
                .map(_AiChatTarget.fromJson)
                .where(
                  (t) => t.sellerId.isNotEmpty || t.buyerId.isNotEmpty,
                )
                .toList(growable: false)
            : const <_AiChatTarget>[];
        setState(() {
          _messages.add(
            _ChatEntry(
              isUser: false,
              text: reply.isEmpty ? 'Tidak ada respons dari AI.' : reply,
              toolsUsed: tools,
              pendingActions: pending,
              chatTargets: chatTargets,
            ),
          );
        });
      } else {
        final detail =
            decoded is Map<String, dynamic> && decoded['detail'] is String
            ? decoded['detail'] as String
            : 'Gagal menghubungi AI (HTTP ${response.statusCode}).';
        setState(() {
          _messages.add(_ChatEntry(isUser: false, text: detail, isError: true));
        });
      }
    } on TimeoutException {
      if (!mounted) return;
      setState(() {
        _messages.add(
          const _ChatEntry(
            isUser: false,
            text: 'AI melewati batas waktu respons. Silakan coba lagi.',
            isError: true,
          ),
        );
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _messages.add(
          _ChatEntry(
            isUser: false,
            text: 'Gagal terhubung ke backend AI: $e',
            isError: true,
          ),
        );
      });
    } finally {
      if (mounted) {
        setState(() => _isSending = false);
        _scrollToBottom();
      }
    }
  }

  Future<void> _decideAction(_PendingAiAction action, String decision) async {
    if (action.state != _ApprovalState.pending) return;

    final token = _resolveAccessToken();
    if (token == null || token.isEmpty) {
      setState(() {
        action.state = _ApprovalState.failed;
        action.statusNote = 'Sesi login tidak ditemukan. Silakan login ulang.';
      });
      return;
    }

    setState(() {
      action.state = _ApprovalState.processing;
      action.statusNote = null;
    });

    try {
      final uri = Uri.parse(
        widget.backendApiUrl,
      ).resolve('/api/v1/ai/actions/${action.id}/decision');
      final response = await http
          .post(
            uri,
            headers: {
              'Authorization': 'Bearer $token',
              'Content-Type': 'application/json',
            },
            body: jsonEncode({'decision': decision}),
          )
          .timeout(const Duration(seconds: 25));

      if (!mounted) return;
      final decoded = jsonDecode(response.body);
      if (response.statusCode >= 200 &&
          response.statusCode < 300 &&
          decoded is Map<String, dynamic>) {
        final msg = (decoded['message'] ?? '').toString().trim();
        final approved = decision == 'approve';
        setState(() {
          action.state = approved
              ? _ApprovalState.approved
              : _ApprovalState.rejected;
          action.statusNote = msg;
          final rawResult = decoded['result'];
          if (approved && rawResult is Map<String, dynamic>) {
            action.resultData = rawResult;
          }
          _messages.add(
            _ChatEntry(
              isUser: false,
              text: msg.isNotEmpty
                  ? msg
                  : approved
                  ? 'Aksi disetujui dan berhasil dieksekusi.'
                  : 'Aksi ditolak. Database tidak diubah.',
              toolsUsed: approved ? [action.toolName] : const [],
              isSuccess: approved,
            ),
          );
        });
        _scrollToBottom();
      } else {
        final detail =
            decoded is Map<String, dynamic> && decoded['detail'] is String
            ? decoded['detail'] as String
            : 'Gagal memproses keputusan (HTTP ${response.statusCode}).';
        setState(() {
          action.state = _ApprovalState.failed;
          action.statusNote = detail;
        });
      }
    } on TimeoutException {
      if (!mounted) return;
      setState(() {
        action.state = _ApprovalState.failed;
        action.statusNote = 'Waktu proses habis. Coba ulangi.';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        action.state = _ApprovalState.failed;
        action.statusNote = 'Gagal terhubung ke backend: $e';
      });
    }
  }

  String _describeAgentTool(String toolName) {
    const labels = <String, String>{
      'cari_produk': 'Cari & periksa katalog produk',
      'lihat_pesanan_saya': 'Ambil riwayat pesanan pembeli',
      'lihat_permintaan_saya': 'Periksa daftar permintaan pembeli',
      'buat_permintaan_produk': 'Susun draft permintaan produk',
      'buat_pesanan_langsung': 'Siapkan draft pesanan & validasi stok',
      'lihat_produk_toko_saya': 'Cek katalog, stok & harga toko',
      'lihat_pesanan_masuk_toko': 'Ambil daftar pesanan masuk toko',
      'lihat_permintaan_pembeli_terbuka': 'Pindai permintaan pembeli terbuka',
      'cari_calon_pembeli': 'Cari calon pembeli & pelanggan relevan',
      'kirim_penawaran_ke_pembeli': 'Validasi kebijakan & susun penawaran',
      'kirim_penawaran_langsung_ke_pembeli':
          'Validasi harga & susun penawaran langsung',
      'ubah_stok_produk': 'Susun draft perubahan stok produk',
      'ubah_harga_produk': 'Validasi aturan & susun draft harga',
      'ringkasan_platform': 'Kumpulkan statistik ringkasan platform',
      'lihat_pengajuan_seller_pending': 'Periksa pengajuan penjual pending',
      'proses_pengajuan_seller': 'Susun draft verifikasi penjual',
      'buat_pengguna_buyer': 'Validasi email & susun undangan Buyer',
      'atur_status_pengguna': 'Susun draft perubahan status akun',
      'hapus_pengguna': 'Siapkan konfirmasi hapus permanen akun',
      'aktifkan_semua_akun_suspend': 'Pindai & siapkan aktivasi massal akun',
      'hapus_semua_akun_suspend': 'Pindai & siapkan hapus massal suspend',
      'hapus_semua_akun': 'Pindai & siapkan hapus massal seluruh akun',
    };
    return labels[toolName] ?? toolName.replaceAll('_', ' ');
  }

  Widget _buildAgentWorkflowTrace(_ChatEntry entry) {
    final hasHitl = entry.pendingActions.isNotEmpty;
    final totalSteps = entry.toolsUsed.length + (hasHitl ? 1 : 0);

    String hitlLabel = 'Menunggu persetujuan pengguna (HITL)';
    Color hitlColor = const Color(0xFFD97706);
    IconData hitlIcon = Icons.pause_circle_outline_rounded;
    if (hasHitl) {
      final states = entry.pendingActions.map((a) => a.state).toSet();
      if (states.every((s) => s == _ApprovalState.approved)) {
        hitlLabel = 'Disetujui & dieksekusi ke database';
        hitlColor = const Color(0xFF16A34A);
        hitlIcon = Icons.check_circle_rounded;
      } else if (states.every((s) => s == _ApprovalState.rejected)) {
        hitlLabel = 'Ditolak pengguna — data tidak diubah';
        hitlColor = const Color(0xFF64748B);
        hitlIcon = Icons.cancel_rounded;
      } else if (states.contains(_ApprovalState.failed)) {
        hitlLabel = 'Eksekusi gagal setelah persetujuan';
        hitlColor = const Color(0xFFDC2626);
        hitlIcon = Icons.error_rounded;
      } else if (states.contains(_ApprovalState.processing)) {
        hitlLabel = 'Mengeksekusi aksi yang disetujui...';
        hitlColor = const Color(0xFF2563EB);
        hitlIcon = Icons.sync_rounded;
      }
    }

    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.account_tree_rounded,
                size: 13,
                color: Color(0xFF2563EB),
              ),
              const SizedBox(width: 5),
              Text(
                'Alur Kerja Agen ($totalSteps langkah)',
                style: const TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF1E293B),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          ...entry.toolsUsed.asMap().entries.map((item) {
            final stepNum = item.key + 1;
            final toolName = item.value;
            return Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 15,
                    height: 15,
                    margin: const EdgeInsets.only(top: 1),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: const Color(0xFFDBEAFE),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      '$stepNum',
                      style: const TextStyle(
                        fontSize: 9,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF1D4ED8),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: RichText(
                      text: TextSpan(
                        style: const TextStyle(
                          fontSize: 10.5,
                          color: Color(0xFF334155),
                          height: 1.3,
                        ),
                        children: [
                          TextSpan(text: _describeAgentTool(toolName)),
                          TextSpan(
                            text: '  ($toolName)',
                            style: const TextStyle(
                              fontSize: 9.5,
                              color: Color(0xFF94A3B8),
                              fontFamily: 'monospace',
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const Icon(
                    Icons.check_rounded,
                    size: 13,
                    color: Color(0xFF16A34A),
                  ),
                ],
              ),
            );
          }),
          if (hasHitl)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(hitlIcon, size: 15, color: hitlColor),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    hitlLabel,
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w600,
                      color: hitlColor,
                      height: 1.3,
                    ),
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _buildApprovalCard(_PendingAiAction action) {
    final bool isPending = action.state == _ApprovalState.pending;
    final bool isProcessing = action.state == _ApprovalState.processing;
    final bool isApproved = action.state == _ApprovalState.approved;
    final bool isRejected = action.state == _ApprovalState.rejected;
    final bool isFailed = action.state == _ApprovalState.failed;
    final bool hasSolidStatusColor = isApproved || isFailed;
    final bool isPermanentDelete = {
      'hapus_pengguna',
      'hapus_semua_akun_suspend',
      'hapus_semua_akun',
    }.contains(action.toolName);

    Color borderColor = const Color(0xFF9CA3AF);
    Color badgeBg = const Color(0xFFD1D5DB);
    Color badgeFg = const Color(0xFF475569);
    IconData badgeIcon = Icons.hourglass_empty;
    String badgeText = isProcessing
        ? 'Sedang diproses'
        : 'Menunggu persetujuan';

    if (isApproved) {
      borderColor = const Color(0xFF16A34A);
    } else if (isRejected) {
      borderColor = const Color(0xFF94A3B8);
      badgeIcon = Icons.cancel_outlined;
      badgeText = 'Ditolak';
    } else if (isFailed) {
      borderColor = const Color(0xFFDC2626);
      badgeBg = const Color(0xFFB91C1C);
      badgeFg = Colors.white;
      badgeIcon = Icons.error_outline;
      badgeText = 'Gagal dieksekusi';
    }
    final cardTextColor = hasSolidStatusColor
        ? Colors.white
        : const Color(0xFF0F172A);
    final cardBackground = isApproved
        ? const Color(0xFF16A34A)
        : isFailed
        ? const Color(0xFFDC2626)
        : isPending
        ? const Color(0xFFE5E7EB)
        : const Color(0xFFF8FAFC);

    return Container(
      key: ValueKey('ai-approval-card-${action.id}'),
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: cardBackground,
        borderRadius: BorderRadius.circular(10),
        border: hasSolidStatusColor
            ? null
            : Border.all(color: borderColor, width: 1.2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!isApproved) ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: badgeBg,
                borderRadius: BorderRadius.circular(6),
                border: isPending
                    ? Border.all(color: const Color(0xFF6B7280))
                    : null,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(badgeIcon, size: 13, color: badgeFg),
                  const SizedBox(width: 5),
                  Flexible(
                    child: Text(
                      badgeText,
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        color: badgeFg,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
          ],
          Text(
            action.title,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: cardTextColor,
            ),
          ),
          if (action.details.isNotEmpty) ...[
            const SizedBox(height: 6),
            ...action.details.map(
              (d) => Padding(
                padding: const EdgeInsets.only(bottom: 3),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: 96,
                      child: Text(
                        '${d.key}:',
                        style: TextStyle(fontSize: 11.5, color: cardTextColor),
                      ),
                    ),
                    Expanded(
                      child: Text(
                        d.value,
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: cardTextColor,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
          if (isProcessing) ...[
            const SizedBox(height: 10),
            const Row(
              children: [
                SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
                SizedBox(width: 8),
                Text(
                  'Mengeksekusi keputusan...',
                  style: TextStyle(fontSize: 11.5, color: Colors.black54),
                ),
              ],
            ),
          ] else if (isPending) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: const Color(0xFFB91C1C),
                      side: const BorderSide(color: Color(0xFFFCA5A5)),
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      minimumSize: const Size(0, 34),
                    ),
                    onPressed: () => _decideAction(action, 'reject'),
                    child: const Text(
                      'Tolak',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  flex: 2,
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: isPermanentDelete
                          ? const Color(0xFFB91C1C)
                          : const Color(0xFF16A34A),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      minimumSize: const Size(0, 34),
                    ),
                    onPressed: () => _decideAction(action, 'approve'),
                    child: Text(
                      isPermanentDelete
                          ? 'Setujui & Hapus'
                          : 'Setujui & Eksekusi',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ] else if (isApproved &&
              (action.toolName == 'kirim_penawaran_ke_pembeli' ||
                  action.toolName == 'kirim_penawaran_langsung_ke_pembeli' ||
                  action.toolName == 'buat_pesanan_langsung')) ...[
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: Colors.white,
                  foregroundColor: const Color(0xFF15803D),
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  minimumSize: const Size(0, 34),
                ),
                onPressed: () {
                  final res = action.resultData;
                  final offerId = (res['offer_id'] ?? '').toString().trim();
                  final orderId = (res['order_id'] ?? '').toString().trim();
                  final prodName =
                      (res['product_name'] ?? '').toString().trim();
                  DirectChatHelper.openDirectChat(
                    context,
                    offerId: offerId.isEmpty ? null : offerId,
                    orderId: orderId.isEmpty ? null : orderId,
                    productName: prodName.isEmpty ? null : prodName,
                  );
                },
                icon: const Icon(Icons.chat_bubble_outline_rounded, size: 15),
                label: Text(
                  action.toolName == 'buat_pesanan_langsung'
                      ? 'Chat Penjual'
                      : 'Chat Pembeli',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ] else if (isFailed && action.statusNote != null) ...[
            const SizedBox(height: 6),
            Text(
              action.statusNote!,
              style: TextStyle(fontSize: 11.5, color: cardTextColor),
            ),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      elevation: 18,
      borderRadius: BorderRadius.circular(12),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          Container(
            color: widget.headerColor,
            padding: EdgeInsets.fromLTRB(
              widget.onResizeUpdate == null ? 16 : 8,
              12,
              8,
              12,
            ),
            child: Row(
              children: [
                if (widget.onResizeUpdate != null)
                  Tooltip(
                    message: 'Ubah ukuran chat',
                    child: GestureDetector(
                      onPanUpdate: widget.onResizeUpdate,
                      behavior: HitTestBehavior.opaque,
                      child: MouseRegion(
                        cursor: SystemMouseCursors.resizeUpLeft,
                        child: const Padding(
                          padding: EdgeInsets.all(8),
                          child: Icon(
                            Icons.open_in_full,
                            color: Colors.white,
                            size: 15,
                          ),
                        ),
                      ),
                    ),
                  ),
                Expanded(
                  child: GestureDetector(
                    onPanUpdate: widget.onDragUpdate,
                    behavior: HitTestBehavior.opaque,
                    child: MouseRegion(
                      cursor: widget.onDragUpdate == null
                          ? MouseCursor.defer
                          : SystemMouseCursors.move,
                      child: Row(
                        children: [
                          CircleAvatar(
                            key: widget.assistantLogoAsset == null
                                ? null
                                : const ValueKey('superadmin_ai_chat_logo'),
                            radius: 18,
                            backgroundColor: Colors.white,
                            child: Padding(
                              padding: const EdgeInsets.all(4),
                              child: Image.asset(
                                widget.assistantLogoAsset ??
                                    'assets/images/logo_nusaniaga.png',
                                fit: BoxFit.contain,
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'AI Assistant',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 14,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  widget.subtitle,
                                  style: const TextStyle(
                                    color: Color(0xFFDCE7FF),
                                    fontSize: 11,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            tooltip: 'Tutup chat AI',
                            onPressed: widget.onClose,
                            color: Colors.white,
                            icon: const Icon(Icons.close),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: ColoredBox(
              color: const Color(0xFFF7F9FC),
              child: ListView.builder(
                controller: _scrollCtrl,
                padding: const EdgeInsets.all(14),
                itemCount: _messages.length + (_isSending ? 1 : 0),
                itemBuilder: (context, index) {
                  if (index == _messages.length) {
                    return const Align(
                      alignment: Alignment.centerLeft,
                      child: Padding(
                        padding: EdgeInsets.symmetric(vertical: 8),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            ),
                            SizedBox(width: 8),
                            Text(
                              'AI sedang memeriksa data...',
                              style: TextStyle(
                                fontSize: 12,
                                color: Colors.black54,
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  }
                  final entry = _messages[index];
                  return LayoutBuilder(
                    builder: (context, constraints) {
                      final maxBubbleWidth =
                          constraints.maxWidth * (entry.isUser ? 0.78 : 0.94);
                      final messageColor = entry.isUser
                          ? Colors.white
                          : entry.isError
                          ? Colors.white
                          : entry.isSuccess
                          ? const Color(0xFF15803D)
                          : const Color(0xFF172033);

                      return Align(
                        alignment: entry.isUser
                            ? Alignment.centerRight
                            : Alignment.centerLeft,
                        child: Container(
                          key: entry.isSuccess
                              ? ValueKey('ai-success-message-$index')
                              : null,
                          margin: const EdgeInsets.only(bottom: 10),
                          padding: const EdgeInsets.all(12),
                          constraints: BoxConstraints(maxWidth: maxBubbleWidth),
                          decoration: BoxDecoration(
                            color: entry.isUser
                                ? widget.headerColor
                                : entry.isError
                                ? const Color(0xFFDC2626)
                                : entry.isSuccess
                                ? null
                                : Colors.white,
                            border:
                                entry.isUser || entry.isError || entry.isSuccess
                                ? null
                                : Border.all(color: const Color(0xFFE5EAF3)),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (entry.isUser || entry.isError)
                                Text(
                                  entry.text,
                                  style: TextStyle(
                                    color: messageColor,
                                    fontSize: 13,
                                    height: 1.45,
                                  ),
                                )
                              else
                                MarkdownBody(
                                  data: entry.text,
                                  selectable: true,
                                  styleSheet:
                                      MarkdownStyleSheet.fromTheme(
                                        Theme.of(context),
                                      ).copyWith(
                                        p: TextStyle(
                                          color: messageColor,
                                          fontSize: 13,
                                          height: 1.45,
                                        ),
                                        h1: const TextStyle(
                                          color: Color(0xFF172033),
                                          fontSize: 18,
                                          fontWeight: FontWeight.w700,
                                        ),
                                        h2: const TextStyle(
                                          color: Color(0xFF172033),
                                          fontSize: 16,
                                          fontWeight: FontWeight.w700,
                                        ),
                                        h3: const TextStyle(
                                          color: Color(0xFF172033),
                                          fontSize: 14,
                                          fontWeight: FontWeight.w700,
                                        ),
                                        listBullet: TextStyle(
                                          color: messageColor,
                                          fontSize: 13,
                                        ),
                                        code: const TextStyle(
                                          color: Color(0xFF334155),
                                          fontFamily: 'monospace',
                                          fontSize: 12,
                                          backgroundColor: Color(0xFFF1F5F9),
                                        ),
                                        codeblockDecoration: BoxDecoration(
                                          color: const Color(0xFFF1F5F9),
                                          borderRadius: BorderRadius.circular(
                                            6,
                                          ),
                                        ),
                                        blockSpacing: 8,
                                      ),
                                ),
                              if (entry.chatTargets.isNotEmpty) ...[
                                const SizedBox(height: 8),
                                Wrap(
                                  spacing: 6,
                                  runSpacing: 6,
                                  children: entry.chatTargets
                                      .map(
                                        (t) => OutlinedButton.icon(
                                          style: OutlinedButton.styleFrom(
                                            foregroundColor:
                                                const Color(0xFF2563EB),
                                            backgroundColor:
                                                const Color(0xFFEFF6FF),
                                            side: const BorderSide(
                                              color: Color(0xFFBFDBFE),
                                            ),
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 10,
                                              vertical: 6,
                                            ),
                                            minimumSize: const Size(0, 32),
                                            tapTargetSize: MaterialTapTargetSize
                                                .shrinkWrap,
                                          ),
                                          onPressed: () =>
                                              DirectChatHelper.openDirectChat(
                                            context,
                                            sellerId: t.sellerId.isEmpty
                                                ? null
                                                : t.sellerId,
                                            buyerId: t.buyerId.isEmpty
                                                ? null
                                                : t.buyerId,
                                            productId: t.productId.isEmpty
                                                ? null
                                                : t.productId,
                                            productName: t.productName.isEmpty
                                                ? null
                                                : t.productName,
                                            productPrice: t.productPrice,
                                            storeName: t.storeName.isEmpty
                                                ? null
                                                : t.storeName,
                                            buyerName: t.buyerName.isEmpty
                                                ? null
                                                : t.buyerName,
                                          ),
                                          icon: const Icon(
                                            Icons.chat_bubble_outline_rounded,
                                            size: 14,
                                          ),
                                          label: Text(
                                            t.label,
                                            style: const TextStyle(
                                              fontSize: 11.5,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                        ),
                                      )
                                      .toList(),
                                ),
                              ],
                              if (entry.pendingActions.isNotEmpty)
                                ...entry.pendingActions.map(_buildApprovalCard),
                              if (entry.toolsUsed.isNotEmpty)
                                _buildAgentWorkflowTrace(entry),
                            ],
                          ),
                        ),
                      );
                    },
                  );
                },
              ),
            ),
          ),
          if (widget.quickPrompts.isNotEmpty && _messages.length <= 1)
            Container(
              width: double.infinity,
              color: const Color(0xFFF7F9FC),
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
              child: Wrap(
                spacing: 6,
                runSpacing: 6,
                children: widget.quickPrompts
                    .map(
                      (q) => ActionChip(
                        label: Text(q, style: const TextStyle(fontSize: 11)),
                        onPressed: _isSending ? null : () => _sendMessage(q),
                      ),
                    )
                    .toList(),
              ),
            ),
          _buildCommandSuggestions(),
          const Divider(height: 1, color: Color(0xFFE5EAF3)),
          Padding(
            padding: const EdgeInsets.all(10),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _inputCtrl,
                    enabled: !_isSending,
                    textInputAction: TextInputAction.send,
                    onChanged: (_) => setState(() {}),
                    onSubmitted: (_) => _sendMessage(),
                    decoration: const InputDecoration(
                      hintText:
                          'Tanya AI tentang produk, stok, atau pesanan...',
                      isDense: true,
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.filled(
                  style: IconButton.styleFrom(
                    backgroundColor: widget.headerColor,
                    foregroundColor: Colors.white,
                  ),
                  tooltip: 'Kirim pesan',
                  onPressed: _isSending ? null : () => _sendMessage(),
                  icon: const Icon(Icons.send_outlined, size: 18),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

Future<void> showAiAssistantBottomSheet(
  BuildContext context, {
  required String subtitle,
  required String welcomeMessage,
  required List<String> quickPrompts,
  Color headerColor = const Color(0xFF456BE8),
  String assistantLogoAsset = 'assets/images/logo_nusaniaga.png',
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (sheetContext) {
      final height = MediaQuery.sizeOf(sheetContext).height * 0.78;
      return Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(sheetContext).bottom,
        ),
        child: SizedBox(
          height: height,
          child: AiAssistantChatPanel(
            onClose: () => Navigator.pop(sheetContext),
            subtitle: subtitle,
            welcomeMessage: welcomeMessage,
            quickPrompts: quickPrompts,
            headerColor: headerColor,
            assistantLogoAsset: assistantLogoAsset,
          ),
        ),
      );
    },
  );
}
