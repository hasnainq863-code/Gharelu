import 'package:cloud_firestore/cloud_firestore.dart';

class AccountSettingsService {
  AccountSettingsService({FirebaseFirestore? firestore})
    : _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _firestore;

  Future<NotificationPreferences> loadNotificationPreferences(
    String userId,
  ) async {
    final snapshot = await _firestore.collection('users').doc(userId).get();
    final preferences = snapshot.data()?['notificationPreferences'];
    if (preferences is! Map) {
      return const NotificationPreferences();
    }
    return NotificationPreferences(
      bookingUpdates: preferences['bookingUpdates'] as bool? ?? true,
      chatMessages: preferences['chatMessages'] as bool? ?? true,
    );
  }

  Future<void> saveNotificationPreferences({
    required String userId,
    required NotificationPreferences preferences,
  }) {
    return _firestore.collection('users').doc(userId).update({
      'notificationPreferences': preferences.toMap(),
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> requestAccountDeletion({required String userId}) async {
    final activeBookings = await _firestore
        .collection('bookings')
        .where('customerId', isEqualTo: userId)
        .where(
          'status',
          whereIn: const [
            'searching',
            'workerSelected',
            'workerArriving',
            'arrived',
            'inProgress',
          ],
        )
        .limit(1)
        .get();
    final activeJobs = await _firestore
        .collection('bookings')
        .where('selectedWorkerId', isEqualTo: userId)
        .where(
          'status',
          whereIn: const [
            'workerSelected',
            'workerArriving',
            'arrived',
            'inProgress',
          ],
        )
        .limit(1)
        .get();
    if (activeBookings.docs.isNotEmpty || activeJobs.docs.isNotEmpty) {
      throw const AccountSettingsException(
        'Complete or cancel active bookings before requesting account deletion.',
      );
    }

    final requestRef = _firestore
        .collection('account_deletion_requests')
        .doc(userId);
    final bookingGuardRef = _firestore
        .collection('active_booking_guards')
        .doc(userId);
    final jobGuardRef = _firestore.collection('active_job_guards').doc(userId);
    await _firestore.runTransaction((transaction) async {
      final existing = await transaction.get(requestRef);
      final bookingGuard = await transaction.get(bookingGuardRef);
      final jobGuard = await transaction.get(jobGuardRef);
      if (existing.exists) {
        final status = existing.data()?['status'] as String? ?? 'pending';
        throw AccountSettingsException(
          'A deletion request already exists with status ${status.toLowerCase()}.',
        );
      }
      if (bookingGuard.data()?['bookingId'] != null ||
          jobGuard.data()?['bookingId'] != null) {
        throw const AccountSettingsException(
          'Complete or cancel active bookings before requesting account deletion.',
        );
      }
      transaction.set(requestRef, {
        'userId': userId,
        'status': 'pending',
        'requestedAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
    });
  }

  Stream<AccountDeletionRequest?> watchAccountDeletionRequest(String userId) {
    if (userId.trim().isEmpty) return Stream.value(null);
    return _firestore
        .collection('account_deletion_requests')
        .doc(userId)
        .snapshots()
        .map((snapshot) {
          final data = snapshot.data();
          if (!snapshot.exists || data == null) return null;
          return AccountDeletionRequest(
            status: AccountDeletionStatus.tryParse(data['status'] as String?),
          );
        });
  }
}

enum AccountDeletionStatus {
  pending,
  processing,
  completed,
  failed;

  static AccountDeletionStatus tryParse(String? value) {
    return AccountDeletionStatus.values.firstWhere(
      (status) => status.name == value,
      orElse: () => AccountDeletionStatus.pending,
    );
  }

  String get label => switch (this) {
    AccountDeletionStatus.pending => 'Pending',
    AccountDeletionStatus.processing => 'Processing',
    AccountDeletionStatus.completed => 'Completed',
    AccountDeletionStatus.failed => 'Failed',
  };
}

class AccountDeletionRequest {
  const AccountDeletionRequest({required this.status});

  final AccountDeletionStatus status;
}

class NotificationPreferences {
  const NotificationPreferences({
    this.bookingUpdates = true,
    this.chatMessages = true,
  });

  final bool bookingUpdates;
  final bool chatMessages;

  NotificationPreferences copyWith({bool? bookingUpdates, bool? chatMessages}) {
    return NotificationPreferences(
      bookingUpdates: bookingUpdates ?? this.bookingUpdates,
      chatMessages: chatMessages ?? this.chatMessages,
    );
  }

  Map<String, dynamic> toMap() => {
    'bookingUpdates': bookingUpdates,
    'chatMessages': chatMessages,
  };
}

class AccountSettingsException implements Exception {
  const AccountSettingsException(this.message);

  final String message;

  @override
  String toString() => message;
}
