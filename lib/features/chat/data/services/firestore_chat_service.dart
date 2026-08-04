import 'package:cloud_firestore/cloud_firestore.dart';

import '../../../booking/domain/booking_lifecycle.dart';
import '../../domain/chat_message.dart';
import '../../domain/message_safety.dart';
import '../../../notifications/data/services/firestore_notification_service.dart';
import '../../../notifications/domain/servly_notification_type.dart';

class FirestoreChatService {
  FirestoreChatService({FirebaseFirestore? firestore})
    : _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _firestore;

  CollectionReference<Map<String, dynamic>> _messages(String bookingId) {
    return _firestore
        .collection('bookings')
        .doc(bookingId)
        .collection('messages');
  }

  Stream<List<ChatMessage>> watchMessages({required String bookingId}) {
    return _messages(bookingId)
        .orderBy('createdAt', descending: true)
        .limit(200)
        .snapshots()
        .map((snapshot) {
          return snapshot.docs.map((document) {
            final data = document.data();
            final createdAt = data['createdAt'];
            return ChatMessage(
              id: document.id,
              senderId: data['senderId'] as String? ?? '',
              text: data['text'] as String? ?? '',
              createdAt: createdAt is Timestamp
                  ? createdAt.toDate()
                  : DateTime.now(),
              readBy:
                  (data['readBy'] as List?)?.whereType<String>().toList() ??
                  const <String>[],
            );
          }).toList();
        });
  }

  Future<void> sendMessage({
    required String bookingId,
    required String senderId,
    required String text,
  }) async {
    final normalizedText = text.trim();
    if (normalizedText.isEmpty) {
      throw const ChatServiceException('Enter a message first.');
    }
    if (normalizedText.length > 1000) {
      throw const ChatServiceException(
        'Messages can contain up to 1000 characters.',
      );
    }
    if (MessageSafety.containsPhoneNumber(normalizedText)) {
      throw const ChatServiceException(
        'For your safety, do not share phone numbers in chat.',
      );
    }

    final bookingRef = _firestore.collection('bookings').doc(bookingId);
    final messageRef = _messages(bookingId).doc();
    await _firestore.runTransaction((transaction) async {
      final bookingSnapshot = await transaction.get(bookingRef);
      final booking = bookingSnapshot.data();
      if (!bookingSnapshot.exists || booking == null) {
        throw const ChatServiceException('This booking is unavailable.');
      }
      final isParticipant =
          booking['customerId'] == senderId ||
          booking['selectedWorkerId'] == senderId;
      if (!isParticipant) {
        throw const ChatServiceException(
          'Only booking participants can send messages.',
        );
      }
      final status = BookingLifecycle.tryParse(booking['status'] as String?);
      if (status == null ||
          BookingLifecycle.terminalStatuses.contains(status)) {
        throw const ChatServiceException(
          'This booking is closed, so new messages cannot be sent.',
        );
      }

      transaction.set(messageRef, {
        'id': messageRef.id,
        'bookingId': bookingId,
        'senderId': senderId,
        'text': normalizedText,
        'readBy': [senderId],
        'createdAt': FieldValue.serverTimestamp(),
      });
      final customerId = booking['customerId'] as String?;
      final workerId = booking['selectedWorkerId'] as String?;
      final recipientId = senderId == customerId ? workerId : customerId;
      if (recipientId != null && recipientId.isNotEmpty) {
        final writer = NotificationRecordWriter(_firestore);
        final eventId = '${messageRef.id}_chatMessage_$recipientId';
        transaction.set(
          writer.reference(eventId),
          writer.data(
            recipientId: recipientId,
            type: ServlyNotificationType.chatMessage,
            title: 'New booking message',
            body: 'You received a new message about your booking.',
            bookingId: bookingId,
            senderId: senderId,
            extraData: {'messageId': messageRef.id},
          ),
        );
      }
    });
  }

  Future<void> markMessagesRead({
    required String bookingId,
    required String userId,
  }) async {
    final snapshot = await _messages(bookingId).limit(200).get();
    final batch = _firestore.batch();
    var hasUpdates = false;
    for (final document in snapshot.docs) {
      final data = document.data();
      final readBy =
          (data['readBy'] as List?)?.whereType<String>().toList() ?? <String>[];
      if (data['senderId'] != userId && !readBy.contains(userId)) {
        batch.update(document.reference, {
          'readBy': FieldValue.arrayUnion([userId]),
        });
        hasUpdates = true;
      }
    }
    if (hasUpdates) {
      await batch.commit();
    }
  }
}

class ChatServiceException implements Exception {
  const ChatServiceException(this.message);

  final String message;

  @override
  String toString() => message;
}
