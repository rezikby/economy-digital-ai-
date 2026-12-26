import 'package:flutter/foundation.dart';

import '../repositories/admin_ai_policy_repository.dart';

class AdminAiPoliciesController extends ChangeNotifier {
  AdminAiPoliciesController({required this.repository});

  final AdminAiPolicyRepository repository;

  List<AdminAiPolicy>? policies;
  List<AdminAiPolicyBusiness> businesses = const [];
  Object? error;
  bool isLoading = true;
  String? busyPolicyId;
  bool _disposed = false;

  Future<void> initialize() => load();

  Future<void> load() async {
    isLoading = true;
    error = null;
    _notify();
    try {
      final results = await Future.wait([
        repository.fetchPolicies(),
        repository.fetchBusinesses(),
      ]);
      if (_disposed) return;
      policies = results[0] as List<AdminAiPolicy>;
      businesses = results[1] as List<AdminAiPolicyBusiness>;
    } on Object catch (exception) {
      if (_disposed) return;
      error = exception;
    } finally {
      if (!_disposed) {
        isLoading = false;
        _notify();
      }
    }
  }

  Future<bool> savePolicy({
    required AdminAiPolicy? policy,
    required AdminAiPolicyInput input,
  }) async {
    busyPolicyId = policy?.id ?? 'new';
    error = null;
    _notify();
    try {
      if (policy == null) {
        await repository.create(input);
      } else {
        await repository.update(policy.id, input);
      }
      if (_disposed) return false;
      busyPolicyId = null;
      await load();
      return true;
    } on Object catch (exception) {
      if (!_disposed) {
        busyPolicyId = null;
        error = exception;
        _notify();
      }
      return false;
    }
  }

  Future<void> toggleActive(AdminAiPolicy policy) async {
    busyPolicyId = policy.id;
    error = null;
    _notify();
    try {
      await repository.setActive(policy.id, !policy.isActive);
      if (_disposed) return;
      busyPolicyId = null;
      await load();
    } on Object catch (exception) {
      if (!_disposed) {
        busyPolicyId = null;
        error = exception;
        _notify();
      }
    }
  }

  Future<bool> deletePolicy(AdminAiPolicy policy) async {
    busyPolicyId = policy.id;
    error = null;
    _notify();
    try {
      await repository.delete(policy.id);
      if (_disposed) return false;
      busyPolicyId = null;
      await load();
      return true;
    } on Object catch (exception) {
      if (!_disposed) {
        busyPolicyId = null;
        error = exception;
        _notify();
      }
      return false;
    }
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
