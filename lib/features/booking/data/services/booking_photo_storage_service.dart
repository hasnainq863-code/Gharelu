import 'dart:io';

import 'package:supabase_flutter/supabase_flutter.dart';

class BookingPhotoStorageService {
  BookingPhotoStorageService({SupabaseClient? supabase}) : _supabase = supabase;

  static const int maximumPhotos = 3;
  static const int _maximumImageBytes = 5 * 1024 * 1024;
  static const String _functionName = 'booking-photo-storage';

  final SupabaseClient? _supabase;

  SupabaseClient get _client => _supabase ?? Supabase.instance.client;

  Future<void> uploadBookingPhotos({
    required String bookingId,
    required List<String> filePaths,
  }) async {
    final normalizedBookingId = bookingId.trim();

    if (!_validIdentifier(normalizedBookingId)) {
      throw const BookingPhotoStorageException(
        'Booking could not be identified for photo upload.',
      );
    }

    if (filePaths.isEmpty) {
      return;
    }

    if (filePaths.length > maximumPhotos) {
      throw const BookingPhotoStorageException(
        'Only 3 booking photos can be uploaded.',
      );
    }

    final client = _client;

    if (client.auth.currentSession == null || client.auth.currentUser == null) {
      throw const BookingPhotoStorageException(
        'Authentication is required to upload booking photos.',
      );
    }

    var attemptedUpload = false;

    try {
      for (var index = 0; index < filePaths.length; index += 1) {
        final normalizedPath = filePaths[index].trim();

        if (normalizedPath.isEmpty) {
          throw const BookingPhotoStorageException(
            'A selected booking photo could not be found.',
          );
        }

        final file = File(normalizedPath);

        if (!await file.exists()) {
          throw const BookingPhotoStorageException(
            'A selected booking photo no longer exists.',
          );
        }

        final fileLength = await file.length();

        if (fileLength <= 0 || fileLength > _maximumImageBytes) {
          throw const BookingPhotoStorageException(
            'Each booking photo must be smaller than 5 MB.',
          );
        }

        final bytes = await file.readAsBytes();

        attemptedUpload = true;

        final response = await client.functions.invoke(
          _functionName,
          headers: <String, String>{
            'Content-Type': 'image/jpeg',
            'x-servly-action': 'upload',
            'x-servly-booking-id': normalizedBookingId,
            'x-servly-photo-index': '$index',
          },
          body: bytes,
        );

        final data = response.data;

        if (data is! Map) {
          throw const BookingPhotoStorageException(
            'Booking photo storage returned an invalid response.',
          );
        }

        final storagePath = data['storagePath'];

        if (storagePath is! String || storagePath.trim().isEmpty) {
          throw const BookingPhotoStorageException(
            'Booking photo storage did not return a secure reference.',
          );
        }
      }
    } on BookingPhotoStorageException {
      if (attemptedUpload) {
        await _clearBestEffort(normalizedBookingId);
      }

      rethrow;
    } on FunctionException {
      if (attemptedUpload) {
        await _clearBestEffort(normalizedBookingId);
      }

      throw const BookingPhotoStorageException(
        'Unable to upload booking photos. Check your connection and try again.',
      );
    } catch (_) {
      if (attemptedUpload) {
        await _clearBestEffort(normalizedBookingId);
      }

      throw const BookingPhotoStorageException(
        'Unable to upload booking photos. Please try again.',
      );
    }
  }

  Future<List<String>> fetchSignedPhotoUrls({required String bookingId}) async {
    final normalizedBookingId = bookingId.trim();

    if (!_validIdentifier(normalizedBookingId)) {
      throw const BookingPhotoStorageException(
        'Booking could not be identified for photo access.',
      );
    }

    final client = _client;

    if (client.auth.currentSession == null || client.auth.currentUser == null) {
      throw const BookingPhotoStorageException(
        'Authentication is required to view booking photos.',
      );
    }

    try {
      final response = await client.functions.invoke(
        _functionName,
        headers: <String, String>{
          'x-servly-action': 'read',
          'x-servly-booking-id': normalizedBookingId,
        },
        body: const <String, dynamic>{},
      );

      final data = response.data;

      if (data is! Map) {
        throw const BookingPhotoStorageException(
          'Booking photo access returned an invalid response.',
        );
      }

      final rawSignedUrls = data['signedUrls'];

      if (rawSignedUrls is! List) {
        throw const BookingPhotoStorageException(
          'Secure booking photo links are unavailable.',
        );
      }

      final urls = rawSignedUrls
          .whereType<String>()
          .map((url) => url.trim())
          .where((url) => url.isNotEmpty)
          .toList(growable: false);

      if (urls.length != rawSignedUrls.length || urls.length > maximumPhotos) {
        throw const BookingPhotoStorageException(
          'Secure booking photo links are invalid.',
        );
      }

      return List<String>.unmodifiable(urls);
    } on BookingPhotoStorageException {
      rethrow;
    } on FunctionException {
      throw const BookingPhotoStorageException(
        'Unable to load booking photos. Check your connection and try again.',
      );
    } catch (_) {
      throw const BookingPhotoStorageException(
        'Unable to load booking photos. Please try again.',
      );
    }
  }

  Future<void> _clearBestEffort(String bookingId) async {
    try {
      await _client.functions.invoke(
        _functionName,
        headers: <String, String>{
          'x-servly-action': 'clear',
          'x-servly-booking-id': bookingId,
        },
        body: const <String, dynamic>{},
      );
    } catch (_) {
      // Preserve the original upload failure.
    }
  }

  bool _validIdentifier(String value) {
    return value.isNotEmpty &&
        value.length <= 128 &&
        RegExp(r'^[A-Za-z0-9_-]+$').hasMatch(value);
  }
}

class BookingPhotoStorageException implements Exception {
  const BookingPhotoStorageException(this.message);

  final String message;

  @override
  String toString() => message;
}
