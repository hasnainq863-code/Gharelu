import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/auth_user_model.dart';

class FirestoreAuthService {
  FirestoreAuthService({FirebaseFirestore? firestore})
    : _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _firestore;

  static const String _usersCollection = 'users';

  CollectionReference<Map<String, dynamic>> get _users {
    return _firestore.collection(_usersCollection);
  }

  Future<bool> userExists(String uid) async {
    final document = await _users.doc(uid).get();

    return document.exists;
  }

  Future<AuthUserModel?> getUser(String uid) async {
    final document = await _users.doc(uid).get();

    if (!document.exists) {
      return null;
    }

    final data = document.data();

    if (data == null) {
      return null;
    }

    Map<String, dynamic> profileData = data;
    if (data['role'] == 'worker') {
      final publicProfile = await _firestore
          .collection('worker_public_profiles')
          .doc(uid)
          .get();
      if (publicProfile.data() case final publicData?) {
        profileData = {...data, ...publicData};
      }
    }
    return AuthUserModel.fromMap({...profileData, 'uid': document.id});
  }

  Future<void> createUser(AuthUserModel user) async {
    final userReference = _users.doc(user.uid);

    await _firestore.runTransaction((transaction) async {
      final existing = await transaction.get(userReference);
      if (existing.exists) {
        return;
      }

      transaction.set(userReference, user.toMap());
    });
  }

  Future<void> updateUser(AuthUserModel user) async {
    await _users.doc(user.uid).update({
      'fullName': user.fullName,
      'email': user.email,
      'profilePhotoUrl': user.profilePhotoUrl,
      'permanentAddress': user.permanentAddress?.toMap(),
      'isProfileComplete': user.isProfileComplete,
      'updatedAt': user.updatedAt,
    });
  }

  Future<void> updateUserMode({
    required String uid,
    required String mode,
  }) async {
    final userReference = _users.doc(uid);

    await _firestore.runTransaction((transaction) async {
      final snapshot = await transaction.get(userReference);
      final data = snapshot.data();

      if (!snapshot.exists || data == null) {
        throw StateError('Your Servly profile could not be found.');
      }

      final currentRole = (data['role'] as String?)?.trim().toLowerCase();
      final updates = <String, dynamic>{
        'activeMode': mode,
        'updatedAt': FieldValue.serverTimestamp(),
      };

      if (currentRole == null || currentRole.isEmpty) {
        updates['role'] = mode;
      } else if (mode == 'worker' && currentRole == 'customer') {
        // Becoming a worker adds a durable capability. It is intentionally
        // never removed when the user later returns to customer mode.
        updates['role'] = 'worker';
      } else if (currentRole != 'customer' && currentRole != 'worker') {
        throw StateError('Your Servly account role is not supported.');
      }

      transaction.update(userReference, updates);
    });
  }

  Future<void> deleteUser(String uid) async {
    await _users.doc(uid).delete();
  }
}
