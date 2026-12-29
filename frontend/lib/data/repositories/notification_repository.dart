import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/complaint_models.dart';

class NotificationRepository {
  NotificationRepository({
    String backendApiUrl = _defaultBackendUrl,
    String? Function()? accessTokenProvider,
    http.Client? client,
  }) : _backendApiUrl = backendApiUrl,
       _accessTokenProvider = accessTokenProvider,
       _client = client ?? http.Client();

  static const _defaultBackendUrl = String.fromEnvironment(
    'BACKEND_API_URL',
    defaultValue: 'https://nusaniaga-api.vercel.app',
  );

  final String _backendApiUrl;
  final String? Function()? _accessTokenProvider;
  final http.Client _client;

  String? _resolveToken() {
    if (_accessTokenProvider != null) {
      return _accessTokenProvider();
    }
    try {
      return Supabase.instance.client.auth.currentSession?.accessToken;
    } catch (_) {
      return null;
    }
  }

  Future<NotificationsFeed> fetchNotifications({
    int limit = 30,
    int offset = 0,
    bool unreadOnly = false,
  }) async {
    final token = _resolveToken();
    if (token == null || token.isEmpty) {
      return const NotificationsFeed(items: [], unreadCount: 0);
    }
    final uri = Uri.parse(_backendApiUrl)
        .resolve('/api/v1/notifications')
        .replace(
          queryParameters: {
            'limit': '$limit',
            'offset': '$offset',
            if (unreadOnly) 'unread_only': 'true',
          },
        );
    final response = await _send('GET', uri, token);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception('Notifikasi gagal dimuat (HTTP ${response.statusCode}).');
    }
    return NotificationsFeed.fromJson(
      jsonDecode(response.body) as Map<String, dynamic>,
    );
  }

  Future<void> markRead(String notificationId) async {
    final token = _resolveToken();
    if (token == null || token.isEmpty) return;
    final uri = Uri.parse(
      _backendApiUrl,
    ).resolve('/api/v1/notifications/$notificationId/read');
    await _send('POST', uri, token);
  }

  Future<void> markAllRead() async {
    final token = _resolveToken();
    if (token == null || token.isEmpty) return;
    final uri = Uri.parse(
      _backendApiUrl,
    ).resolve('/api/v1/notifications/read-all');
    await _send('POST', uri, token);
  }

  Future<http.Response> _send(String method, Uri uri, String token) async {
    final request = http.Request(method, uri)
      ..headers['Authorization'] = 'Bearer $token';
    final streamed = await _client
        .send(request)
        .timeout(const Duration(seconds: 12));
    return http.Response.fromStream(streamed);
  }
}
