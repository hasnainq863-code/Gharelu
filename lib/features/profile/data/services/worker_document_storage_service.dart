import 'dart:io';
import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

class WorkerDocumentStorageService {
  WorkerDocumentStorageService({SupabaseClient? supabase})
    : _supabase = supabase;

  static const int _maxImageBytes = 5 * 1024 * 1024;
  static const String _verificationFunction = 'worker-verification-storage';

  final SupabaseClient? _supabase;

  SupabaseClient get _supabaseClient => _supabase ?? Supabase.instance.client;

  Future<String> uploadProfilePhoto({
    required String workerId,
    required String filePath,
  }) {
    return _uploadDocument(
      workerId: workerId,
      filePath: filePath,
      action: 'upload-profile-photo',
      responseField: 'publicUrl',
      documentLabel: 'Professional photo',
    );
  }

  Future<String> uploadCnicImage({
    required String workerId,
    required String filePath,
  }) {
    return _uploadDocument(
      workerId: workerId,
      filePath: filePath,
      action: 'upload-cnic',
      responseField: 'storagePath',
      documentLabel: 'CNIC image',
    );
  }

  Future<String> uploadSelfie({
    required String workerId,
    required String filePath,
  }) {
    return _uploadDocument(
      workerId: workerId,
      filePath: filePath,
      action: 'upload-selfie',
      responseField: 'storagePath',
      documentLabel: 'Verification selfie',
    );
  }

  Future<String> uploadDrivingLicense({
    required String workerId,
    required String filePath,
  }) {
    return _uploadDocument(
      workerId: workerId,
      filePath: filePath,
      action: 'upload-driving-license',
      responseField: 'storagePath',
      documentLabel: 'Driving licence image',
    );
  }

  Future<Uint8List> loadCnic({required String workerId}) {
    return _loadPrivateDocument(
      workerId: workerId,
      action: 'read-cnic',
      documentLabel: 'CNIC',
    );
  }

  Future<Uint8List> loadSelfie({required String workerId}) {
    return _loadPrivateDocument(
      workerId: workerId,
      action: 'read-selfie',
      documentLabel: 'verification selfie',
    );
  }

  Future<Uint8List> loadDrivingLicense({required String workerId}) {
    return _loadPrivateDocument(
      workerId: workerId,
      action: 'read-driving-license',
      documentLabel: 'driving licence',
    );
  }

  Future<String> _uploadDocument({
    required String workerId,
    required String filePath,
    required String action,
    required String responseField,
    required String documentLabel,
  }) async {
    final normalizedWorkerId = workerId.trim();

    final file = await _validatedFile(
      workerId: normalizedWorkerId,
      filePath: filePath,
    );

    final supabase = _supabaseClient;
    final currentUser = supabase.auth.currentUser;

    if (currentUser == null || currentUser.id != normalizedWorkerId) {
      throw const WorkerDocumentStorageException(
        'Worker authentication could not be verified. Please sign in again.',
      );
    }

    final fileLength = await file.length();

    if (fileLength <= 0 || fileLength > _maxImageBytes) {
      throw WorkerDocumentStorageException(
        '$documentLabel must be smaller than 5 MB.',
      );
    }

    final bytes = await file.readAsBytes();

    try {
      final response = await supabase.functions.invoke(
        _verificationFunction,
        headers: <String, String>{
          'Content-Type': 'image/jpeg',
          'x-servly-action': action,
        },
        body: bytes,
      );

      final data = response.data;

      if (data is! Map) {
        throw WorkerDocumentStorageException(
          '$documentLabel storage response was invalid.',
        );
      }

      final value = data[responseField];

      if (value is! String || value.trim().isEmpty) {
        throw WorkerDocumentStorageException(
          '$documentLabel storage reference was not returned.',
        );
      }

      return value.trim();
    } on FunctionException {
      throw WorkerDocumentStorageException(
        'Unable to upload $documentLabel. Check your connection and try again.',
      );
    } on WorkerDocumentStorageException {
      rethrow;
    } catch (_) {
      throw WorkerDocumentStorageException(
        'Unable to upload $documentLabel. Please try again.',
      );
    }
  }

  Future<Uint8List> _loadPrivateDocument({
    required String workerId,
    required String action,
    required String documentLabel,
  }) async {
    final normalizedWorkerId = workerId.trim();

    if (normalizedWorkerId.isEmpty) {
      throw const WorkerDocumentStorageException(
        'Worker account could not be identified.',
      );
    }

    final supabase = _supabaseClient;

    if (supabase.auth.currentSession == null) {
      throw const WorkerDocumentStorageException(
        'Authentication is required to view this document.',
      );
    }

    try {
      final response = await supabase.functions.invoke(
        _verificationFunction,
        headers: <String, String>{
          'x-servly-action': action,
          'x-servly-worker-id': normalizedWorkerId,
        },
      );

      final data = response.data;

      if (data is! Map) {
        throw WorkerDocumentStorageException(
          '$documentLabel response was invalid.',
        );
      }

      final signedUrl = data['signedUrl'];

      if (signedUrl is! String || signedUrl.trim().isEmpty) {
        throw WorkerDocumentStorageException(
          '$documentLabel could not be opened.',
        );
      }

      return _downloadPrivateImage(signedUrl.trim());
    } on FunctionException {
      throw WorkerDocumentStorageException('Unable to load $documentLabel.');
    } on WorkerDocumentStorageException {
      rethrow;
    } catch (_) {
      throw WorkerDocumentStorageException('Unable to load $documentLabel.');
    }
  }

  Future<File> _validatedFile({
    required String workerId,
    required String filePath,
  }) async {
    final normalizedPath = filePath.trim();

    if (workerId.isEmpty) {
      throw const WorkerDocumentStorageException(
        'Worker account could not be identified.',
      );
    }

    if (normalizedPath.isEmpty) {
      throw const WorkerDocumentStorageException(
        'Selected image could not be found.',
      );
    }

    final file = File(normalizedPath);

    if (!await file.exists()) {
      throw const WorkerDocumentStorageException(
        'Selected image no longer exists.',
      );
    }

    return file;
  }

  Future<Uint8List> _downloadPrivateImage(String url) async {
    final uri = Uri.tryParse(url);

    if (uri == null || uri.scheme != 'https') {
      throw const WorkerDocumentStorageException(
        'Private document link was invalid.',
      );
    }

    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 20);

    try {
      final request = await client.getUrl(uri);
      final response = await request.close();

      if (response.statusCode != HttpStatus.ok) {
        throw const WorkerDocumentStorageException(
          'Unable to load private document.',
        );
      }

      final builder = BytesBuilder(copy: false);

      await for (final chunk in response) {
        builder.add(chunk);

        if (builder.length > _maxImageBytes) {
          throw const WorkerDocumentStorageException(
            'Private document exceeded the allowed size.',
          );
        }
      }

      final bytes = builder.takeBytes();

      if (bytes.isEmpty) {
        throw const WorkerDocumentStorageException(
          'Private document was empty.',
        );
      }

      return bytes;
    } finally {
      client.close(force: true);
    }
  }
}

class WorkerDocumentStorageException implements Exception {
  const WorkerDocumentStorageException(this.message);

  final String message;

  @override
  String toString() => message;
}
