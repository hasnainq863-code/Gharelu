import 'package:supabase_flutter/supabase_flutter.dart';

import '../../domain/entities/worker_discovery_presence.dart';

class SupabaseWorkerDiscoveryService {
  SupabaseWorkerDiscoveryService({SupabaseClient? client})
    : _client = client ?? Supabase.instance.client;

  static const String _tableName = 'worker_discovery_presence';
  static const String _authorizationFunction =
      'sync-worker-discovery-authorization';

  final SupabaseClient _client;

  Future<List<String>> authorizeWorkerPresence({
    required String workerId,
  }) async {
    final normalizedWorkerId = workerId.trim();
    final authUserId = _client.auth.currentUser?.id;

    if (normalizedWorkerId.isEmpty ||
        authUserId == null ||
        authUserId != normalizedWorkerId) {
      throw const WorkerDiscoveryException(
        'Worker discovery authorization is unavailable.',
      );
    }

    final response = await _client.functions.invoke(
      _authorizationFunction,
      body: const <String, dynamic>{'active': true},
    );

    if (response.status < 200 || response.status >= 300) {
      throw const WorkerDiscoveryException(
        'Only an approved active worker can publish nearby-worker presence.',
      );
    }

    final data = response.data;
    if (data is! Map || data['active'] != true) {
      throw const WorkerDiscoveryException(
        'Worker discovery authorization is unavailable.',
      );
    }

    final rawServices = data['serviceIds'];
    if (rawServices is! List) {
      throw const WorkerDiscoveryException(
        'Worker discovery authorization returned invalid services.',
      );
    }

    final serviceIds = rawServices
        .whereType<String>()
        .map((serviceId) => serviceId.trim())
        .where((serviceId) => serviceId.isNotEmpty)
        .toSet()
        .toList(growable: false);

    if (serviceIds.isEmpty) {
      throw const WorkerDiscoveryException(
        'Add at least one approved service before going online.',
      );
    }

    return serviceIds;
  }

  Future<void> upsertPresence({
    required String workerId,
    required String serviceId,
    required double latitude,
    required double longitude,
  }) async {
    final normalizedWorkerId = workerId.trim();
    final normalizedServiceId = serviceId.trim();
    final authUserId = _client.auth.currentUser?.id;

    if (normalizedWorkerId.isEmpty ||
        normalizedServiceId.isEmpty ||
        authUserId == null ||
        authUserId != normalizedWorkerId) {
      throw const WorkerDiscoveryException(
        'Worker discovery authorization is unavailable.',
      );
    }

    if (!latitude.isFinite ||
        !longitude.isFinite ||
        latitude < -90 ||
        latitude > 90 ||
        longitude < -180 ||
        longitude > 180) {
      throw const WorkerDiscoveryException(
        'Worker discovery received an invalid location.',
      );
    }

    // The trusted Edge Function creates the authorized (worker, service) rows.
    // Authenticated clients only receive UPDATE permission for the two coarse
    // coordinate columns, so a customer cannot create a fake worker row and a
    // worker cannot add an unapproved service or extend authorization.
    await _client
        .from(_tableName)
        .update(<String, dynamic>{'latitude': latitude, 'longitude': longitude})
        .eq('worker_id', normalizedWorkerId)
        .eq('service_id', normalizedServiceId);
  }

  Future<void> removeWorkerPresence({required String workerId}) async {
    final normalizedWorkerId = workerId.trim();
    final authUserId = _client.auth.currentUser?.id;

    if (normalizedWorkerId.isEmpty) {
      return;
    }

    if (authUserId == null || authUserId != normalizedWorkerId) {
      throw const WorkerDiscoveryException(
        'Worker discovery authorization is unavailable.',
      );
    }

    final response = await _client.functions.invoke(
      _authorizationFunction,
      body: const <String, dynamic>{'active': false},
    );

    if (response.status < 200 || response.status >= 300) {
      throw const WorkerDiscoveryException(
        'Unable to remove nearby-worker presence right now.',
      );
    }
  }

  Stream<List<WorkerDiscoveryPresence>> watchPresence({
    required String serviceId,
  }) {
    final normalizedServiceId = serviceId.trim();

    if (normalizedServiceId.isEmpty) {
      return Stream.value(const <WorkerDiscoveryPresence>[]);
    }

    return _client
        .from(_tableName)
        .stream(primaryKey: const ['worker_id', 'service_id'])
        .eq('service_id', normalizedServiceId)
        .map((rows) {
          final result = <WorkerDiscoveryPresence>[];

          for (final row in rows) {
            try {
              final presence = WorkerDiscoveryPresence.fromMap(
                Map<String, dynamic>.from(row),
              );

              if (presence.workerId.isNotEmpty &&
                  presence.serviceId == normalizedServiceId) {
                result.add(presence);
              }
            } catch (_) {
              // Ignore malformed rows instead of breaking the whole stream.
            }
          }

          return result;
        });
  }
}

class WorkerDiscoveryException implements Exception {
  const WorkerDiscoveryException(this.message);

  final String message;

  @override
  String toString() => message;
}
