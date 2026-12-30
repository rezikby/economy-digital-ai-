import 'dart:async';
import 'dart:ui';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../data/models/complaint_models.dart';
import '../../data/repositories/notification_repository.dart';

/// Handler pesan FCM saat aplikasi ditutup (*swipe close*) / di latar belakang.
@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  try {
    await Firebase.initializeApp();
  } catch (_) {}
}

/// Layanan notifikasi Android (Firebase Cloud Messaging + Local Notifications).
/// - Saat aplikasi ditutup / layar terkunci: push notification FCM dikirim oleh
///   backend Vercel langsung ke HP melalui Google FCM.
/// - Saat aplikasi dibuka: pesan FCM foreground & polling lokal ditampilkan
///   sebagai heads-up banner di bilah atas HP (ikon monokrom NN + suara + getar).
class LocalNotificationService {
  LocalNotificationService._();

  static final LocalNotificationService instance = LocalNotificationService._();

  static const _channelId = 'nusaniaga_alerts_v2';
  static const _channelName = 'Notifikasi Nusaniaga';
  static const _channelDesc =
      'Pemberitahuan chat, pesanan, penawaran, dan komplain Nusaniaga';
  static const _smallIcon = 'ic_stat_nusaniaga';
  static const _maxStoredIds = 150;

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();

  bool _initialized = false;
  bool _fcmWired = false;
  bool _polling = false;
  String? _activeUserId;
  String? _currentFcmToken;
  Timer? _pollTimer;
  StreamSubscription<String>? _tokenRefreshSub;
  StreamSubscription<RemoteMessage>? _foregroundMsgSub;
  final Set<String> _seenMessageIds = <String>{};
  final Set<String> _seenNotifIds = <String>{};
  final Map<String, DateTime> _recentAlertKeys = <String, DateTime>{};
  final NotificationRepository _notifRepo = NotificationRepository();
  int _nextId = 1000;

  bool get _isSupported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  String _msgPrefsKey(String uid) => 'nn_seen_msgs_$uid';
  String _notifPrefsKey(String uid) => 'nn_seen_notifs_$uid';

  Future<void> ensureInitialized() async {
    if (!_isSupported || _initialized) return;
    try {
      const androidInit = AndroidInitializationSettings(_smallIcon);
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
          importance: Importance.max,
          playSound: true,
          enableVibration: true,
        ),
      );
      _initialized = true;
    } catch (e) {
      debugPrint('LocalNotificationService init error: $e');
    }
  }

  Future<void> _setupFcm(String uid) async {
    if (!_isSupported) return;
    try {
      final messaging = FirebaseMessaging.instance;
      await messaging.requestPermission(
        alert: true,
        badge: true,
        sound: true,
      );

      final token = await messaging.getToken();
      if (token != null && token.isNotEmpty) {
        _currentFcmToken = token;
        await _saveFcmToken(uid, token);
      }

      if (!_fcmWired) {
        _fcmWired = true;
        _tokenRefreshSub = messaging.onTokenRefresh.listen((newToken) async {
          _currentFcmToken = newToken;
          final currentUid = Supabase.instance.client.auth.currentUser?.id;
          if (currentUid != null && newToken.isNotEmpty) {
            await _saveFcmToken(currentUid, newToken);
          }
        });
        _foregroundMsgSub = FirebaseMessaging.onMessage.listen((msg) async {
          final title = msg.notification?.title ??
              (msg.data['title']?.toString() ?? 'Nusaniaga');
          final body = msg.notification?.body ??
              (msg.data['body']?.toString() ?? '');
          if (body.isNotEmpty) {
            await _showAlert(title: title, body: body);
          }
        });
      }
    } catch (e) {
      debugPrint('FCM setup error: $e');
    }
  }

  Future<void> _saveFcmToken(String uid, String token) async {
    try {
      await Supabase.instance.client.from('fcm_tokens').upsert({
        'token': token,
        'user_id': uid,
        'platform': 'android',
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      });
    } catch (e) {
      debugPrint('Save FCM token error: $e');
    }
  }

  Future<void> _deleteFcmToken() async {
    final token = _currentFcmToken;
    if (token == null || token.isEmpty) return;
    try {
      await Supabase.instance.client
          .from('fcm_tokens')
          .delete()
          .eq('token', token);
    } catch (_) {}
  }

  Future<void> _loadSeenIds(String uid) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _seenMessageIds
        ..clear()
        ..addAll(prefs.getStringList(_msgPrefsKey(uid)) ?? const <String>[]);
      _seenNotifIds
        ..clear()
        ..addAll(prefs.getStringList(_notifPrefsKey(uid)) ?? const <String>[]);
    } catch (_) {}
  }

  Future<void> _saveSeenIds(String uid) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final msgList = _seenMessageIds.toList();
      final notifList = _seenNotifIds.toList();
      await prefs.setStringList(
        _msgPrefsKey(uid),
        msgList.length > _maxStoredIds
            ? msgList.sublist(msgList.length - _maxStoredIds)
            : msgList,
      );
      await prefs.setStringList(
        _notifPrefsKey(uid),
        notifList.length > _maxStoredIds
            ? notifList.sublist(notifList.length - _maxStoredIds)
            : notifList,
      );
    } catch (_) {}
  }

  Future<void> start() async {
    if (!_isSupported) return;
    final uid = Supabase.instance.client.auth.currentUser?.id;
    if (uid == null) return;

    await ensureInitialized();

    if (_activeUserId != uid) {
      _activeUserId = uid;
      await _loadSeenIds(uid);
    }

    unawaited(_setupFcm(uid));

    _pollTimer?.cancel();
    // Saat aplikasi baru dibuka, sinkronkan diam-diam agar notifikasi yang sudah
    // dikirim FCM ketika aplikasi ditutup tidak muncul ganda lagi.
    await _pollOnce(suppressAlerts: true);
    _pollTimer = Timer.periodic(
      const Duration(seconds: 10),
      (_) => _pollOnce(suppressAlerts: false),
    );
  }

  void stop() {
    _pollTimer?.cancel();
    _pollTimer = null;
  }

  void reset() {
    stop();
    unawaited(_deleteFcmToken());
    _tokenRefreshSub?.cancel();
    _tokenRefreshSub = null;
    _foregroundMsgSub?.cancel();
    _foregroundMsgSub = null;
    _fcmWired = false;
    _activeUserId = null;
    _seenMessageIds.clear();
    _seenNotifIds.clear();
    _recentAlertKeys.clear();
  }

  Future<void> _showAlert({
    required String title,
    required String body,
  }) async {
    if (!_isSupported || !_initialized) return;
    final now = DateTime.now();
    _recentAlertKeys.removeWhere(
      (_, ts) => now.difference(ts) > const Duration(seconds: 25),
    );
    final dedupKey = '${title.trim().toLowerCase()}|${body.trim().toLowerCase()}';
    if (_recentAlertKeys.containsKey(dedupKey)) return;
    _recentAlertKeys[dedupKey] = now;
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
            importance: Importance.max,
            priority: Priority.max,
            playSound: true,
            enableVibration: true,
            icon: _smallIcon,
            color: Color(0xFF2563EB),
          ),
        ),
      );
    } catch (e) {
      debugPrint('LocalNotificationService show error: $e');
    }
  }

  Future<void> _pollOnce({bool suppressAlerts = false}) async {
    if (_polling) return;
    final client = Supabase.instance.client;
    final uid = client.auth.currentUser?.id;
    if (uid == null || uid != _activeUserId) return;

    _polling = true;
    var dirty = false;
    try {
      // 1. Cek pesan chat langsung baru yang belum dibaca & belum pernah dimunculkan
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
            dirty = true;
            newMsgs.add(m);
          }
        }

        if (newMsgs.isNotEmpty && !suppressAlerts) {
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

          for (final msg in newMsgs.take(3).toList().reversed) {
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
            dirty = true;
            newNotifs.add(n);
          }
        }
        if (newNotifs.isNotEmpty && !suppressAlerts) {
          for (final n in newNotifs.take(3).toList().reversed) {
            await _showAlert(
              title: n.title.isNotEmpty ? n.title : 'Nusaniaga',
              body: n.body,
            );
          }
        }
      } catch (_) {}

      if (dirty) {
        await _saveSeenIds(uid);
      }
    } finally {
      _polling = false;
    }
  }
}
