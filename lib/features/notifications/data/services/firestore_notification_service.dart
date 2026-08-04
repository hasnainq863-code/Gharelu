import 'package:cloud_firestore/cloud_firestore.dart';

import '../../domain/servly_notification.dart';
import '../../domain/servly_notification_type.dart';

class FirestoreNotificationService {
  FirestoreNotificationService({FirebaseFirestore? firestore})
    : _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _firestore;

  CollectionReference<Map<String, dynamic>> get _notifications =>
      _firestore.collection('notifications');

  Stream<List<ServlyNotification>> watchForUser(String userId) {
    return _notifications
        .where('recipientId', isEqualTo: userId)
        .limit(100)
        .snapshots()
        .map((snapshot) {
          final notifications = snapshot.docs.map((document) {
            final data = document.data();
            final createdAt = data['createdAt'];
            final readAt = data['readAt'];
            final rawData = data['data'];
            return ServlyNotification(
              id: document.id,
              recipientId: data['recipientId'] as String? ?? '',
              type:
                  ServlyNotificationType.tryParse(data['type'] as String?) ??
                  ServlyNotificationType.bookingCancelled,
              title: data['title'] as String? ?? 'Servly update',
              body: data['body'] as String? ?? '',
              bookingId: data['bookingId'] as String?,
              senderId: data['senderId'] as String?,
              createdAt: createdAt is Timestamp
                  ? createdAt.toDate()
                  : DateTime.fromMillisecondsSinceEpoch(0),
              readAt: readAt is Timestamp ? readAt.toDate() : null,
              data: rawData is Map
                  ? rawData.map(
                      (key, value) => MapEntry('$key', value?.toString() ?? ''),
                    )
                  : const <String, String>{},
              status: data['status'] as String? ?? 'pending',
            );
          }).toList();
          notifications.sort((a, b) => b.createdAt.compareTo(a.createdAt));
          return notifications;
        });
  }

  Future<void> markRead({
    required String notificationId,
    required String recipientId,
  }) async {
    final reference = _notifications.doc(notificationId);
    await _firestore.runTransaction((transaction) async {
      final snapshot = await transaction.get(reference);
      final data = snapshot.data();
      if (!snapshot.exists || data?['recipientId'] != recipientId) {
        throw const NotificationServiceException(
          'This notification is unavailable.',
        );
      }
      if (data?['readAt'] == null) {
        transaction.update(reference, {'readAt': FieldValue.serverTimestamp()});
      }
    });
  }
}

class NotificationRecordWriter {
  NotificationRecordWriter(this.firestore);

  final FirebaseFirestore firestore;

  DocumentReference<Map<String, dynamic>> reference(String eventId) {
    return firestore.collection('notifications').doc(eventId);
  }

  Map<String, dynamic> data({
    required String recipientId,
    required ServlyNotificationType type,
    required String title,
    required String body,
    required String bookingId,
    required String senderId,
    Map<String, String> extraData = const {},
  }) {
    return {
      'recipientId': recipientId,
      'type': type.name,
      'title': title,
      'body': body,
      'bookingId': bookingId,
      'senderId': senderId,
      'createdAt': FieldValue.serverTimestamp(),
      'readAt': null,
      'data': <String, String>{
        'type': type.name,
        'bookingId': bookingId,
        ...extraData,
      },
      'status': 'pending',
    };
  }
}

class NotificationServiceException implements Exception {
  const NotificationServiceException(this.message);

  final String message;

  @override
  String toString() => message;
}
