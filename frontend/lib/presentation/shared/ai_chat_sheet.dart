import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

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
  });

  static const _defaultBackendUrl = String.fromEnvironment(
    'BACKEND_API_URL',
    defaultValue: 'http://127.0.0.1:8000',
  );

  final VoidCallback onClose;
  final String subtitle;
  final String welcomeMessage;
  final List<String> quickPrompts;
  final Color headerColor;
  final String backendApiUrl;
  final String? Function()? accessTokenProvider;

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

class _ChatEntry {
  const _ChatEntry({
    required this.isUser,
    required this.text,
    this.toolsUsed = const [],
    this.pendingActions = const [],
    this.isError = false,
  });

  final bool isUser;
  final String text;
  final List<String> toolsUsed;
  final List<_PendingAiAction> pendingActions;
  final bool isError;
}

class _AiAssistantChatPanelState extends State<AiAssistantChatPanel> {
  final _inputCtrl = TextEditingController();
  final _scrollCtrl = ScrollController();
  late final List<_ChatEntry> _messages;
  bool _isSending = false;

  @override
  void initState() {
    super.initState();
    _messages = [
      _ChatEntry(isUser: false, text: widget.welcomeMessage),
    ];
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

  Future<void> _sendMessage([String? preset]) async {
    final text = (preset ?? _inputCtrl.text).trim();
    if (text.isEmpty || _isSending) return;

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
        .map(
          (m) => {
            'role': m.isUser ? 'user' : 'assistant',
            'text': m.text,
          },
        )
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
              'message': text,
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
        setState(() {
          _messages.add(
            _ChatEntry(
              isUser: false,
              text: reply.isEmpty ? 'Tidak ada respons dari AI.' : reply,
              toolsUsed: tools,
              pendingActions: pending,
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
      final uri = Uri.parse(widget.backendApiUrl)
          .resolve('/api/v1/ai/actions/${action.id}/decision');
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
          action.state =
              approved ? _ApprovalState.approved : _ApprovalState.rejected;
          action.statusNote = msg;
          _messages.add(
            _ChatEntry(
              isUser: false,
              text: msg.isNotEmpty
                  ? msg
                  : approved
                      ? 'Aksi disetujui dan berhasil dieksekusi.'
                      : 'Aksi ditolak. Database tidak diubah.',
              toolsUsed: approved ? [action.toolName] : const [],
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

  Widget _buildApprovalCard(_PendingAiAction action) {
    final bool isPending = action.state == _ApprovalState.pending;
    final bool isProcessing = action.state == _ApprovalState.processing;
    final bool isApproved = action.state == _ApprovalState.approved;
    final bool isRejected = action.state == _ApprovalState.rejected;
    final bool isFailed = action.state == _ApprovalState.failed;

    Color borderColor = const Color(0xFFF59E0B);
    Color badgeBg = const Color(0xFFFEF3C7);
    Color badgeFg = const Color(0xFF92400E);
    IconData badgeIcon = Icons.verified_user_outlined;
    String badgeText = 'Persetujuan Diperlukan (Human-in-the-Loop)';

    if (isApproved) {
      borderColor = const Color(0xFF16A34A);
      badgeBg = const Color(0xFFDCFCE7);
      badgeFg = const Color(0xFF166534);
      badgeIcon = Icons.check_circle_outline;
      badgeText = 'Disetujui & Dieksekusi';
    } else if (isRejected) {
      borderColor = const Color(0xFF94A3B8);
      badgeBg = const Color(0xFFF1F5F9);
      badgeFg = const Color(0xFF475569);
      badgeIcon = Icons.cancel_outlined;
      badgeText = 'Ditolak — Database Tidak Diubah';
    } else if (isFailed) {
      borderColor = const Color(0xFFDC2626);
      badgeBg = const Color(0xFFFEE2E2);
      badgeFg = const Color(0xFF991B1B);
      badgeIcon = Icons.error_outline;
      badgeText = 'Gagal Dieksekusi';
    }

    return Container(
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: borderColor, width: 1.2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: badgeBg,
              borderRadius: BorderRadius.circular(6),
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
          Text(
            action.title,
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: Color(0xFF0F172A),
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
                        style: const TextStyle(
                          fontSize: 11.5,
                          color: Color(0xFF64748B),
                        ),
                      ),
                    ),
                    Expanded(
                      child: Text(
                        d.value,
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF1E293B),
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
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  flex: 2,
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFF16A34A),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      minimumSize: const Size(0, 34),
                    ),
                    onPressed: () => _decideAction(action, 'approve'),
                    child: const Text(
                      'Setujui & Eksekusi',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
              ],
            ),
          ] else if (isFailed && action.statusNote != null) ...[
            const SizedBox(height: 6),
            Text(
              action.statusNote!,
              style: const TextStyle(
                fontSize: 11.5,
                color: Color(0xFFB91C1C),
              ),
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
            padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
            child: Row(
              children: [
                const CircleAvatar(
                  radius: 18,
                  backgroundColor: Color(0x33FFFFFF),
                  child: Icon(
                    Icons.auto_awesome_outlined,
                    color: Colors.white,
                    size: 19,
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
                  return Align(
                    alignment: entry.isUser
                        ? Alignment.centerRight
                        : Alignment.centerLeft,
                    child: Container(
                      margin: const EdgeInsets.only(bottom: 10),
                      padding: const EdgeInsets.all(12),
                      constraints: const BoxConstraints(maxWidth: 320),
                      decoration: BoxDecoration(
                        color: entry.isUser
                            ? widget.headerColor
                            : entry.isError
                                ? const Color(0xFFFEF2F2)
                                : Colors.white,
                        border: entry.isUser
                            ? null
                            : Border.all(
                                color: entry.isError
                                    ? const Color(0xFFFECACA)
                                    : const Color(0xFFE5EAF3),
                              ),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            entry.text,
                            style: TextStyle(
                              color: entry.isUser
                                  ? Colors.white
                                  : entry.isError
                                      ? const Color(0xFFB91C1C)
                                      : const Color(0xFF172033),
                              fontSize: 13,
                              height: 1.45,
                            ),
                          ),
                          if (entry.pendingActions.isNotEmpty)
                            ...entry.pendingActions.map(_buildApprovalCard),
                          if (entry.toolsUsed.isNotEmpty) ...[
                            const SizedBox(height: 6),
                            Text(
                              'Data diakses: ${entry.toolsUsed.join(', ')}',
                              style: const TextStyle(
                                fontSize: 10,
                                color: Colors.black45,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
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
                    onSubmitted: (_) => _sendMessage(),
                    decoration: const InputDecoration(
                      hintText: 'Tanya AI tentang produk, stok, atau pesanan...',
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
          ),
        ),
      );
    },
  );
}
