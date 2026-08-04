import 'servly_notification_type.dart';

class ServlyNotification {
  const ServlyNotification({
    required this.id,
    required this.recipientId,
    required this.type,
    required this.title,
    required this.body,
    required this.createdAt,
    required this.data,
    this.bookingId,
    this.senderId,
    this.readAt,
    this.status = 'pending',
  });

  final String id;
  final String recipientId;
  final ServlyNotificationType type;
  final String title;
  final String body;
  final String? bookingId;
  final String? senderId;
  final DateTime createdAt;
  final DateTime? readAt;
  final Map<String, String> data;
  final String status;
}
