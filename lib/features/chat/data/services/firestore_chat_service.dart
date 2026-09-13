import 'package:cloud_firestore/cloud_firestore.dart';

import '../../../booking/domain/booking_lifecycle.dart';
import '../../../booking/domain/entities/booking.dart';
import '../../../notifications/data/services/firestore_notification_service.dart';
import '../../../notifications/domain/servly_notification_type.dart';
import '../../domain/chat_arguments.dart';
import '../../domain/chat_message.dart';
import '../../domain/message_safety.dart';

class FirestoreChatService {
  FirestoreChatService({FirebaseFirestore? firestore})
    : _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _firestore;

  CollectionReference<Map<String, dynamic>> _messages(String bookingId) =>
      _firestore.collection('bookings').doc(bookingId).collection('messages');

  String _validatedBookingId({required String bookingId}) {
    final scope = ChatArguments(bookingId: bookingId);
    if (!scope.hasValidScope) {
      throw const ChatServiceException('This chat link is invalid.');
    }
    return scope.normalizedBookingId!;
  }

  Stream<List<ChatMessage>> watchMessages({required String bookingId}) {
    String normalizedBookingId;
    try {
      normalizedBookingId = _validatedBookingId(bookingId: bookingId);
    } on ChatServiceException catch (error) {
      return Stream<List<ChatMessage>>.error(error);
    }
    return _messages(normalizedBookingId)
        .orderBy('createdAt', descending: true)
        .limit(200)
        .snapshots()
        .map(
          (snapshot) => snapshot.docs.map((document) {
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
          }).toList(),
        );
  }

  Future<void> sendMessage({
    required String bookingId,
    required String senderId,
    required String text,
  }) async {
    final normalizedBookingId = _validatedBookingId(bookingId: bookingId);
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

    final bookingRef = _firestore
        .collection('bookings')
        .doc(normalizedBookingId);
    final messageRef = _messages(normalizedBookingId).doc();

    await _firestore.runTransaction((transaction) async {
      final bookingSnapshot = await transaction.get(bookingRef);
      final booking = bookingSnapshot.data();
      if (!bookingSnapshot.exists || booking == null) {
        throw const ChatServiceException('This booking is unavailable.');
      }

      final customerId = booking['customerId'] as String?;
      final workerId = booking['selectedWorkerId'] as String?;
      final status = BookingLifecycle.tryParse(booking['status'] as String?);
      if (customerId != senderId && workerId != senderId) {
        throw const ChatServiceException(
          'Only booking participants can send messages.',
        );
      }
      if (workerId == null ||
          status == null ||
          BookingLifecycle.terminalStatuses.contains(status) ||
          (status != BookingStatus.workerSelected &&
              status != BookingStatus.workerArriving &&
              status != BookingStatus.arrived &&
              status != BookingStatus.inProgress)) {
        throw const ChatServiceException(
          'Chat is available only after a worker is selected and before the booking closes.',
        );
      }

      transaction.set(messageRef, <String, dynamic>{
        'id': messageRef.id,
        'bookingId': normalizedBookingId,
        'senderId': senderId,
        'text': normalizedText,
        'readBy': [senderId],
        'createdAt': FieldValue.serverTimestamp(),
      });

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
            bookingId: normalizedBookingId,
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
    final normalizedBookingId = _validatedBookingId(bookingId: bookingId);
    final snapshot = await _messages(normalizedBookingId).limit(200).get();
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
    if (hasUpdates) await batch.commit();
  }
}

class ChatServiceException implements Exception {
  const ChatServiceException(this.message);
  final String message;
  @override
  String toString() => message;
}
