import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../data/models/complaint_models.dart';
import '../../data/repositories/notification_repository.dart';

/// Layanan notifikasi lokal Android (tanpa Firebase).
/// Menampilkan pop-up notifikasi di bilah atas HP saat ada chat baru atau
/// pemberitahuan pesanan/penawaran selama aplikasi masih berjalan/di-minimize.
class LocalNotificationService {
  LocalNotificationService._();

  static final LocalNotificationService instance = LocalNotificationService._();

  static const _channelId = 'nusaniaga_alerts';
  static const _channelName = 'Notifikasi Nusaniaga';
  static const _channelDesc =
      'Pemberitahuan chat, pesanan, penawaran, dan komplain Nusaniaga';

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();

  bool _initialized = false;
  bool _seeded = false;
  String? _activeUserId;
  Timer? _pollTimer;
  final Set<String> _seenMessageIds = <String>{};
  final Set<String> _seenNotifIds = <String>{};
  final NotificationRepository _notifRepo = NotificationRepository();
  int _nextId = 1000;

  bool get _isSupported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  Future<void> ensureInitialized() async {
    if (!_isSupported || _initialized) return;
    try {
      const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
      await _plugin.initialize(
        settings: const InitializationSettings(android: androidInit),
      );
      final androidPlugin = _plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      await androidPlugin?.requestNotificationsPermission();
      await androidPlugin?.createNotificationChannel(
        const AndroidNotificationChannel(
          _channelId,
          _channelName,
          description: _channelDesc,
          importance: Importance.high,
        ),
      );
      _initialized = true;
    } catch (_) {
      // Jangan sampai gagal inisialisasi notifikasi menghentikan aplikasi.
    }
  }

  Future<void> start() async {
    if (!_isSupported) return;
    final uid = Supabase.instance.client.auth.currentUser?.id;
    if (uid == null) return;

    await ensureInitialized();

    if (_activeUserId != uid) {
      _activeUserId = uid;
      _seeded = false;
      _seenMessageIds.clear();
      _seenNotifIds.clear();
    }

    _pollTimer?.cancel();
    await _pollOnce();
    _pollTimer = Timer.periodic(
      const Duration(seconds: 8),
      (_) => _pollOnce(),
    );
  }

  void stop() {
    _pollTimer?.cancel();
    _pollTimer = null;
  }

  void reset() {
    stop();
    _activeUserId = null;
    _seeded = false;
    _seenMessageIds.clear();
    _seenNotifIds.clear();
  }

  Future<void> _showAlert({
    required String title,
    required String body,
  }) async {
    if (!_isSupported || !_initialized) return;
    try {
      await _plugin.show(
        id: _nextId++,
        title: title,
        body: body,
        notificationDetails: const NotificationDetails(
          android: AndroidNotificationDetails(
            _channelId,
            _channelName,
            channelDescription: _channelDesc,
            importance: Importance.high,
            priority: Priority.high,
            icon: '@mipmap/ic_launcher',
          ),
        ),
      );
    } catch (_) {}
  }

  Future<void> _pollOnce() async {
    final client = Supabase.instance.client;
    final uid = client.auth.currentUser?.id;
    if (uid == null || uid != _activeUserId) return;

    // 1. Cek pesan chat langsung baru
    try {
      final rows = await client
          .from('direct_messages')
          .select('id,conversation_id,sender_id,body')
          .eq('is_read', false)
          .neq('sender_id', uid)
          .order('created_at', ascending: false)
          .limit(20);

      final list = List<Map<String, dynamic>>.from(
        (rows as List).map((e) => Map<String, dynamic>.from(e as Map)),
      );

      final newMsgs = <Map<String, dynamic>>[];
      for (final m in list) {
        final id = (m['id'] ?? '').toString();
        if (id.isEmpty) continue;
        if (_seenMessageIds.add(id)) {
          newMsgs.add(m);
        }
      }

      if (_seeded && newMsgs.isNotEmpty) {
        // Ambil nama pengirim dari RPC aman
        final peerNames = <String, String>{};
        try {
          final peers = await client.rpc('get_direct_chat_peers');
          if (peers is List) {
            for (final p in peers) {
              if (p is Map) {
                final pid = (p['user_id'] ?? '').toString();
                final name = (p['full_name'] ?? '').toString().trim();
                if (pid.isNotEmpty && name.isNotEmpty) {
                  peerNames[pid] = name;
                }
              }
            }
          }
        } catch (_) {}

        for (final msg in newMsgs.reversed.take(3)) {
          final senderId = (msg['sender_id'] ?? '').toString();
          final senderName = peerNames[senderId] ?? 'Pesan Baru';
          final text = (msg['body'] ?? '').toString().trim();
          if (text.isNotEmpty) {
            await _showAlert(
              title: 'Chat dari $senderName',
              body: text,
            );
          }
        }
      }
    } catch (_) {}

    // 2. Cek notifikasi sistem/backend (pesanan, penawaran, komplain, CS)
    try {
      final feed = await _notifRepo.fetchNotifications(limit: 15);
      final newNotifs = <InAppNotification>[];
      for (final n in feed.items) {
        if (n.isRead) continue;
        if (_seenNotifIds.add(n.id)) {
          newNotifs.add(n);
        }
      }
      if (_seeded && newNotifs.isNotEmpty) {
        for (final n in newNotifs.reversed.take(3)) {
          await _showAlert(
            title: n.title.isNotEmpty ? n.title : 'Nusaniaga',
            body: n.body,
          );
        }
      }
    } catch (_) {}

    _seeded = true;
  }
}
