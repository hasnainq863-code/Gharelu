import 'dart:io';

import 'package:firebase_storage/firebase_storage.dart';

class WorkerDocumentStorageService {
  WorkerDocumentStorageService({FirebaseStorage? storage})
    : _storage = storage ?? FirebaseStorage.instance;

  final FirebaseStorage _storage;

  Future<String> uploadProfilePhoto({
    required String workerId,
    required String filePath,
  }) {
    return _uploadImage(
      workerId: workerId,
      filePath: filePath,
      fileName: 'profile_photo',
    );
  }

  Future<String> uploadCnicImage({
    required String workerId,
    required String filePath,
  }) {
    return _uploadImage(
      workerId: workerId,
      filePath: filePath,
      fileName: 'cnic',
      returnStoragePath: true,
    );
  }

  Future<String> uploadSelfie({
    required String workerId,
    required String filePath,
  }) {
    return _uploadImage(
      workerId: workerId,
      filePath: filePath,
      fileName: 'selfie',
      returnStoragePath: true,
    );
  }

  Future<String> _uploadImage({
    required String workerId,
    required String filePath,
    required String fileName,
    bool returnStoragePath = false,
  }) async {
    final normalizedWorkerId = workerId.trim();
    final normalizedPath = filePath.trim();

    if (normalizedWorkerId.isEmpty) {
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

    try {
      final reference = _storage
          .ref()
          .child('worker_verification')
          .child(normalizedWorkerId)
          .child('$fileName.jpg');

      final metadata = SettableMetadata(
        contentType: 'image/jpeg',
        customMetadata: {
          'workerId': normalizedWorkerId,
          'documentType': fileName,
        },
      );

      final snapshot = await reference.putFile(file, metadata);

      return returnStoragePath
          ? snapshot.ref.fullPath
          : snapshot.ref.getDownloadURL();
    } on FirebaseException catch (error) {
      throw WorkerDocumentStorageException(
        error.message ?? 'Unable to upload worker verification image.',
      );
    } catch (_) {
      throw const WorkerDocumentStorageException(
        'Unable to upload worker verification image.',
      );
    }
  }
}

class WorkerDocumentStorageException implements Exception {
  const WorkerDocumentStorageException(this.message);

  final String message;

  @override
  String toString() => message;
}
