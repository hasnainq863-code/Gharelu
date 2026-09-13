import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class AdminManagementService {
  AdminManagementService({SupabaseClient? client})
    : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;

  Future<List<AdministratorSummary>> listAdministrators() async {
    final data = await _invoke({'action': 'listAdministrators'});
    final rows = data['administrators'];
    if (rows is! List) return const [];
    return rows
        .whereType<Map>()
        .map(
          (row) => AdministratorSummary.fromMap(Map<String, dynamic>.from(row)),
        )
        .toList(growable: false);
  }

  Future<AdministratorLookup> lookupAccount(String phone) async {
    if (kDebugMode) {
      debugPrint('SERVLY_ADMIN_LOOKUP service:start');
    }

    try {
      final data = await _invoke({'action': 'lookupAccount', 'phone': phone})
          .timeout(
            const Duration(seconds: 15),
            onTimeout: () => throw const AdminManagementException(
              'Phone check timed out. Check your connection and try again.',
            ),
          );

      if (kDebugMode) {
        debugPrint('SERVLY_ADMIN_LOOKUP service:invoke-complete');
      }

      final lookup = AdministratorLookup.fromMap(data);

      if (kDebugMode) {
        debugPrint(
          'SERVLY_ADMIN_LOOKUP service:parsed exists=${lookup.exists}',
        );
      }

      return lookup;
    } catch (error) {
      if (kDebugMode) {
        debugPrint('SERVLY_ADMIN_LOOKUP service:error=${error.runtimeType}');
      }

      rethrow;
    } finally {
      if (kDebugMode) {
        debugPrint('SERVLY_ADMIN_LOOKUP service:end');
      }
    }
  }

  Future<String> issueReauthTicket({
    required String password,
    required String action,
    String? targetUid,
  }) async {
    final data = await _invoke({
      'action': 'issueReauthTicket',
      'password': password,
      'intendedAction': action,
      'targetUid': ?targetUid,
    });
    final ticket = data['ticket'];
    if (ticket is! String || ticket.isEmpty) {
      throw const AdminManagementException(
        'Password verification could not be completed.',
      );
    }
    return ticket;
  }

  Future<void> createAdministrator({
    required String phone,
    required String role,
    required String temporaryPassword,
    required String ticket,
  }) => _mutation({
    'action': 'createAdministrator',
    'phone': phone,
    'role': role,
    'temporaryPassword': temporaryPassword,
    'ticket': ticket,
  });

  Future<void> grantRole({
    required String uid,
    required String role,
    required String ticket,
  }) => _mutation({
    'action': 'grantRole',
    'targetUid': uid,
    'role': role,
    'ticket': ticket,
  });

  Future<void> changeRole({
    required String uid,
    required String role,
    required String ticket,
  }) => _mutation({
    'action': 'changeRole',
    'targetUid': uid,
    'role': role,
    'ticket': ticket,
  });

  Future<void> removeRole({required String uid, required String ticket}) =>
      _mutation({'action': 'removeRole', 'targetUid': uid, 'ticket': ticket});

  Future<void> resetPassword({
    required String uid,
    required String temporaryPassword,
    required String ticket,
  }) => _mutation({
    'action': 'resetPassword',
    'targetUid': uid,
    'temporaryPassword': temporaryPassword,
    'ticket': ticket,
  });

  Future<void> completeTemporaryPassword(String newPassword) => _mutation({
    'action': 'completeTemporaryPassword',
    'newPassword': newPassword,
  });

  Future<void> consumeSwitchToAdmin(String ticket) =>
      _mutation({'action': 'consumeSwitchToAdmin', 'ticket': ticket});

  Future<void> _mutation(Map<String, dynamic> body) async {
    await _invoke(body);
  }

  Future<Map<String, dynamic>> _invoke(Map<String, dynamic> body) async {
    try {
      final response = await _client.functions.invoke(
        'admin-management',
        body: body,
      );
      final data = response.data;
      if (data is! Map) {
        throw const AdminManagementException(
          'Admin service returned an invalid response.',
        );
      }
      final mapped = Map<String, dynamic>.from(data);
      if (response.status < 200 ||
          response.status >= 300 ||
          mapped['error'] != null) {
        throw AdminManagementException(
          mapped['error']?.toString() ?? 'The administrative action failed.',
        );
      }
      return mapped;
    } on FunctionException catch (error) {
      final details = error.details;
      final message = details is Map ? details['error']?.toString() : null;
      throw AdminManagementException(
        message ??
            'Unable to reach Admin security services. Check your connection and try again.',
      );
    } on AuthException {
      throw const AdminManagementException(
        'Your session is no longer valid. Please sign in again.',
      );
    }
  }
}

class AdministratorSummary {
  const AdministratorSummary({
    required this.uid,
    required this.role,
    required this.status,
    this.name,
    this.phone,
  });
  final String uid;
  final String role;
  final String status;
  final String? name;
  final String? phone;
  bool get isRoot => role == 'rootSuperAdmin';
  factory AdministratorSummary.fromMap(Map<String, dynamic> map) =>
      AdministratorSummary(
        uid: map['uid']?.toString() ?? '',
        role: map['adminRole']?.toString() ?? 'admin',
        status: map['accountStatus']?.toString() ?? 'unknown',
        name: map['fullName']?.toString(),
        phone: map['phone']?.toString(),
      );
}

class AdministratorLookup {
  const AdministratorLookup({
    required this.exists,
    required this.phone,
    this.account,
  });
  final bool exists;
  final String phone;
  final AdministratorSummary? account;
  factory AdministratorLookup.fromMap(Map<String, dynamic> map) {
    final raw = map['account'];
    return AdministratorLookup(
      exists: map['exists'] == true,
      phone:
          map['phone']?.toString() ??
          (raw is Map ? raw['phone']?.toString() ?? '' : ''),
      account: raw is Map
          ? AdministratorSummary.fromMap(Map<String, dynamic>.from(raw))
          : null,
    );
  }
}

class AdminManagementException implements Exception {
  const AdminManagementException(this.message);
  final String message;
  @override
  String toString() => message;
}
