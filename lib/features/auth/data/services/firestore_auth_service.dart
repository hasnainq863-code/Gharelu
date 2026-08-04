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
    await _users.doc(user.uid).set(user.toMap());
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

  Future<void> updateUserRole({
    required String uid,
    required String role,
  }) async {
    await _users.doc(uid).update({'role': role, 'updatedAt': DateTime.now()});
  }

  Future<void> deleteUser(String uid) async {
    await _users.doc(uid).delete();
  }
}
