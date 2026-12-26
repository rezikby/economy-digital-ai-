import 'dart:convert';

import 'package:http/http.dart' as http;

class AdminAiPolicyApiException implements Exception {
  const AdminAiPolicyApiException(this.message);

  final String message;

  @override
  String toString() => message;
}

class AdminAiPolicy {
  const AdminAiPolicy({
    required this.id,
    required this.scope,
    required this.businessId,
    required this.agentId,
    required this.name,
    required this.aiEnabled,
    required this.maxDiscountPercent,
    required this.salesRegions,
    required this.offerTimeoutSeconds,
    required this.autoApproveTransactions,
    required this.rules,
    required this.isActive,
    this.createdBy,
    this.createdAt,
    this.updatedAt,
  });

  final String id;
  final String scope;
  final String? businessId;
  final String? agentId;
  final String name;
  final bool aiEnabled;
  final num? maxDiscountPercent;
  final List<String> salesRegions;
  final int offerTimeoutSeconds;
  final bool autoApproveTransactions;
  final Map<String, dynamic> rules;
  final bool isActive;
  final String? createdBy;
  final String? createdAt;
  final String? updatedAt;

  factory AdminAiPolicy.fromJson(Map<String, dynamic> json) {
    final id = json['id'];
    final scope = json['scope'];
    final businessId = json['business_id'];
    final agentId = json['agent_id'];
    final name = json['name'];
    final aiEnabled = json['ai_enabled'];
    final maxDiscountPercent = json['max_discount_percent'];
    final salesRegions = json['sales_regions'];
    final offerTimeoutSeconds = json['offer_timeout_seconds'];
    final autoApproveTransactions = json['auto_approve_transactions'];
    final rules = json['rules'];
    final isActive = json['is_active'];
    final createdBy = json['created_by'];
    final createdAt = json['created_at'];
    final updatedAt = json['updated_at'];
    if (id is! String ||
        scope is! String ||
        (businessId != null && businessId is! String) ||
        (agentId != null && agentId is! String) ||
        name is! String ||
        aiEnabled is! bool ||
        (maxDiscountPercent != null && maxDiscountPercent is! num) ||
        salesRegions is! List<dynamic> ||
        !salesRegions.every((region) => region is String) ||
        offerTimeoutSeconds is! num ||
        autoApproveTransactions is! bool ||
        rules is! Map<String, dynamic> ||
        isActive is! bool ||
        (createdBy != null && createdBy is! String) ||
        (createdAt != null && createdAt is! String) ||
        (updatedAt != null && updatedAt is! String)) {
      throw const FormatException('Format kebijakan AI tidak valid.');
    }
    return AdminAiPolicy(
      id: id,
      scope: scope,
      businessId: businessId as String?,
      agentId: agentId as String?,
      name: name,
      aiEnabled: aiEnabled,
      maxDiscountPercent: maxDiscountPercent as num?,
      salesRegions: salesRegions.cast<String>(),
      offerTimeoutSeconds: offerTimeoutSeconds.toInt(),
      autoApproveTransactions: autoApproveTransactions,
      rules: rules,
      isActive: isActive,
      createdBy: createdBy as String?,
      createdAt: createdAt as String?,
      updatedAt: updatedAt as String?,
    );
  }
}

class AdminAiPolicyInput {
  const AdminAiPolicyInput({
    required this.scope,
    required this.businessId,
    required this.agentId,
    required this.name,
    required this.aiEnabled,
    required this.maxDiscountPercent,
    required this.salesRegions,
    required this.offerTimeoutSeconds,
    required this.rules,
    required this.isActive,
  });

  final String scope;
  final String? businessId;
  final String? agentId;
  final String name;
  final bool aiEnabled;
  final double? maxDiscountPercent;
  final List<String> salesRegions;
  final int offerTimeoutSeconds;
  final Map<String, dynamic> rules;
  final bool isActive;

  Map<String, dynamic> toJson() => {
    'scope': scope,
    'business_id': businessId,
    'agent_id': agentId,
    'name': name,
    'ai_enabled': aiEnabled,
    'max_discount_percent': maxDiscountPercent,
    'sales_regions': salesRegions,
    'offer_timeout_seconds': offerTimeoutSeconds,
    'auto_approve_transactions': false,
    'rules': rules,
    'is_active': isActive,
  };
}

class AdminAiPolicyBusiness {
  const AdminAiPolicyBusiness({required this.id, required this.name});

  final String id;
  final String name;

  factory AdminAiPolicyBusiness.fromJson(Map<String, dynamic> json) {
    final id = json['id'];
    final name = json['name'];
    if (id is! String || name is! String) {
      throw const FormatException('Format daftar bisnis tidak valid.');
    }
    return AdminAiPolicyBusiness(id: id, name: name);
  }
}

class AdminAiPolicyRepository {
  AdminAiPolicyRepository({
    required this.backendApiUrl,
    required this.accessTokenProvider,
    http.Client? client,
  }) : _client = client ?? http.Client();

  final String backendApiUrl;
  final String? Function() accessTokenProvider;
  final http.Client _client;

  Future<List<AdminAiPolicy>> fetchPolicies() async {
    final decoded = await _request('GET', '/api/v1/admin/ai-policies');
    if (decoded is! List<dynamic> ||
        !decoded.every((row) => row is Map<String, dynamic>)) {
      throw const FormatException('Respons daftar kebijakan AI tidak valid.');
    }
    return decoded
        .cast<Map<String, dynamic>>()
        .map(AdminAiPolicy.fromJson)
        .toList();
  }

  Future<List<AdminAiPolicyBusiness>> fetchBusinesses() async {
    final decoded = await _request(
      'GET',
      '/api/v1/admin/ai-policies/businesses',
    );
    if (decoded is! List<dynamic> ||
        !decoded.every((row) => row is Map<String, dynamic>)) {
      throw const FormatException('Respons daftar bisnis tidak valid.');
    }
    return decoded
        .cast<Map<String, dynamic>>()
        .map(AdminAiPolicyBusiness.fromJson)
        .toList();
  }

  Future<AdminAiPolicy> create(AdminAiPolicyInput input) async {
    final decoded = await _request(
      'POST',
      '/api/v1/admin/ai-policies',
      body: input.toJson(),
    );
    return _parsePolicy(decoded);
  }

  Future<AdminAiPolicy> update(
    String policyId,
    AdminAiPolicyInput input,
  ) async {
    final decoded = await _request(
      'PUT',
      '/api/v1/admin/ai-policies/$policyId',
      body: input.toJson(),
    );
    return _parsePolicy(decoded);
  }

  Future<AdminAiPolicy> setActive(String policyId, bool isActive) async {
    final decoded = await _request(
      'PATCH',
      '/api/v1/admin/ai-policies/$policyId/active',
      body: {'is_active': isActive},
    );
    return _parsePolicy(decoded);
  }

  Future<void> delete(String policyId) async {
    await _request('DELETE', '/api/v1/admin/ai-policies/$policyId');
  }

  Future<Object?> _request(
    String method,
    String path, {
    Map<String, dynamic>? body,
  }) async {
    final token = accessTokenProvider();
    if (token == null || token.isEmpty) {
      throw const AdminAiPolicyApiException('Sesi admin sudah berakhir.');
    }
    final uri = Uri.parse(backendApiUrl).resolve(path);
    final headers = <String, String>{'Authorization': 'Bearer $token'};
    if (body != null) headers['Content-Type'] = 'application/json';
    final response = switch (method) {
      'GET' => await _client.get(uri, headers: headers),
      'POST' => await _client.post(
        uri,
        headers: headers,
        body: jsonEncode(body),
      ),
      'PUT' => await _client.put(uri, headers: headers, body: jsonEncode(body)),
      'PATCH' => await _client.patch(
        uri,
        headers: headers,
        body: jsonEncode(body),
      ),
      'DELETE' => await _client.delete(uri, headers: headers),
      _ => throw ArgumentError.value(method, 'method'),
    };
    if (response.statusCode < 200 || response.statusCode >= 300) {
      var message = 'Kebijakan AI gagal dimuat (${response.statusCode}).';
      try {
        final payload = jsonDecode(response.body);
        if (payload is Map<String, dynamic> && payload['detail'] is String) {
          message = payload['detail'] as String;
        }
      } on FormatException {
        // Keep the explicit HTTP status message for a non-JSON error body.
      }
      throw AdminAiPolicyApiException(message);
    }
    return response.body.isEmpty ? null : jsonDecode(response.body);
  }

  AdminAiPolicy _parsePolicy(Object? decoded) {
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Respons kebijakan AI tidak valid.');
    }
    return AdminAiPolicy.fromJson(decoded);
  }
}
