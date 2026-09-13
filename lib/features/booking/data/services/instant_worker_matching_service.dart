import 'package:supabase_flutter/supabase_flutter.dart';

class InstantWorkerMatchingService {
  InstantWorkerMatchingService({SupabaseClient? client})
    : _client = client ?? Supabase.instance.client;

  static const String _functionName = 'instant-worker-matching';

  final SupabaseClient _client;

  Future<bool> syncBookingMatches({required String bookingId}) async {
    final normalizedBookingId = bookingId.trim();
    if (normalizedBookingId.isEmpty || _client.auth.currentUser == null) {
      throw const InstantWorkerMatchingException(
        'Instant matching is unavailable. Please sign in again.',
      );
    }

    final response = await _client.functions.invoke(
      _functionName,
      body: <String, dynamic>{
        'action': 'syncBookingMatches',
        'bookingId': normalizedBookingId,
      },
    );

    final data = response.data;
    if (response.status < 200 || response.status >= 300) {
      throw InstantWorkerMatchingException(
        _messageFrom(data) ??
            'Unable to refresh nearby worker matching. Please try again.',
      );
    }

    if (data is! Map || data['active'] is! bool) {
      throw const InstantWorkerMatchingException(
        'Instant matching returned an invalid response.',
      );
    }

    return data['active'] == true;
  }

  Future<void> authorizeInstantOffer({
    required String workerId,
    required String bookingId,
  }) async {
    final normalizedWorkerId = workerId.trim();
    final normalizedBookingId = bookingId.trim();
    final authUserId = _client.auth.currentUser?.id;

    if (normalizedWorkerId.isEmpty ||
        normalizedBookingId.isEmpty ||
        authUserId == null ||
        authUserId != normalizedWorkerId) {
      throw const InstantWorkerMatchingException(
        'Worker matching authorization is unavailable. Please sign in again.',
      );
    }

    final response = await _client.functions.invoke(
      _functionName,
      body: <String, dynamic>{
        'action': 'authorizeOffer',
        'bookingId': normalizedBookingId,
      },
    );

    final data = response.data;
    if (response.status < 200 || response.status >= 300) {
      throw InstantWorkerMatchingException(
        _messageFrom(data) ??
            'This Instant request is no longer available at your current location.',
      );
    }

    if (data is! Map || data['authorized'] != true) {
      throw const InstantWorkerMatchingException(
        'This Instant request is no longer available at your current location.',
      );
    }
  }

  static String? _messageFrom(Object? data) {
    if (data is! Map) {
      return null;
    }

    final message = data['error'];
    return message is String && message.trim().isNotEmpty
        ? message.trim()
        : null;
  }
}

class InstantWorkerMatchingException implements Exception {
  const InstantWorkerMatchingException(this.message);

  final String message;

  @override
  String toString() => message;
}
