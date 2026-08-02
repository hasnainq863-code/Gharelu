import 'package:supabase_flutter/supabase_flutter.dart';

import '../../domain/entities/worker_location.dart';

class SupabaseTrackingService {
  SupabaseTrackingService({SupabaseClient? client})
    : _client = client ?? Supabase.instance.client;

  static const String _tableName = 'worker_locations';

  final SupabaseClient _client;

  Future<void> updateWorkerLocation(WorkerLocation location) async {
    await _client
        .from(_tableName)
        .upsert(location.toMap(), onConflict: 'booking_id');
  }

  Stream<WorkerLocation?> watchWorkerLocation({required String bookingId}) {
    return _client
        .from(_tableName)
        .stream(primaryKey: const ['booking_id'])
        .eq('booking_id', bookingId)
        .map((rows) {
          if (rows.isEmpty) {
            return null;
          }

          return WorkerLocation.fromMap(rows.first);
        });
  }

  Future<WorkerLocation?> getWorkerLocation({required String bookingId}) async {
    final rows = await _client
        .from(_tableName)
        .select()
        .eq('booking_id', bookingId)
        .limit(1);

    if (rows.isEmpty) {
      return null;
    }

    return WorkerLocation.fromMap(Map<String, dynamic>.from(rows.first));
  }

  Future<void> removeWorkerLocation({required String bookingId}) async {
    await _client.from(_tableName).delete().eq('booking_id', bookingId);
  }
}
