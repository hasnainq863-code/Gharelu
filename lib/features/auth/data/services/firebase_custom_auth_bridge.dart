import 'package:firebase_auth/firebase_auth.dart';
import 'package:supabase_flutter/supabase_flutter.dart' hide User;

class FirebaseCustomAuthBridge {
  FirebaseCustomAuthBridge({
    SupabaseClient? supabaseClient,
    FirebaseAuth? firebaseAuth,
  }) : _supabaseClient = supabaseClient ?? Supabase.instance.client,
       _firebaseAuth = firebaseAuth ?? FirebaseAuth.instance;

  final SupabaseClient _supabaseClient;
  final FirebaseAuth _firebaseAuth;

  Future<User> signInFirebaseFromSupabase() async {
    final session = _supabaseClient.auth.currentSession;

    if (session == null) {
      throw const FirebaseCustomAuthBridgeException(
        'Supabase session was not found.',
      );
    }

    try {
      final response = await _supabaseClient.functions.invoke(
        'firebase-auth-bridge',
        headers: {'Authorization': 'Bearer ${session.accessToken}'},
      );

      final data = response.data;

      if (data is! Map) {
        throw const FirebaseCustomAuthBridgeException(
          'Invalid Firebase bridge response.',
        );
      }

      final customToken = data['firebaseCustomToken'];

      if (customToken is! String || customToken.trim().isEmpty) {
        throw const FirebaseCustomAuthBridgeException(
          'Firebase authentication token was not returned.',
        );
      }

      final credential = await _firebaseAuth.signInWithCustomToken(
        customToken.trim(),
      );

      final user = credential.user;

      if (user == null) {
        throw const FirebaseCustomAuthBridgeException(
          'Firebase sign-in failed.',
        );
      }

      return user;
    } on FirebaseAuthException catch (error) {
      throw FirebaseCustomAuthBridgeException(
        error.message ?? 'Unable to authenticate with Firebase.',
      );
    } on FunctionException {
      throw const FirebaseCustomAuthBridgeException(
        'Unable to connect Servly authentication. Please try again.',
      );
    } catch (error) {
      if (error is FirebaseCustomAuthBridgeException) {
        rethrow;
      }

      throw const FirebaseCustomAuthBridgeException(
        'Unable to authenticate your Servly account. Please try again.',
      );
    }
  }
}

class FirebaseCustomAuthBridgeException implements Exception {
  const FirebaseCustomAuthBridgeException(this.message);

  final String message;

  @override
  String toString() => message;
}
