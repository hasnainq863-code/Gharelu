import 'package:flutter/material.dart';

import '../../../../core/di/service_locator.dart';
import '../../../auth/presentation/controllers/auth_controller.dart';
import '../../../notifications/data/services/firestore_notification_service.dart';
import '../../../notifications/domain/notification_route_resolver.dart';
import '../../../notifications/domain/servly_notification.dart';

class NotificationsScreen extends StatelessWidget {
  const NotificationsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final userId = serviceLocator<AuthController>().currentUser?.uid;
    if (userId == null) {
      return const Scaffold(body: Center(child: Text('Account unavailable.')));
    }
    final service = serviceLocator<FirestoreNotificationService>();
    return Scaffold(
      appBar: AppBar(title: const Text('Notifications')),
      body: StreamBuilder<List<ServlyNotification>>(
        stream: service.watchForUser(userId),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return const Center(
              child: Text('Notifications are temporarily unavailable.'),
            );
          }
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final items = snapshot.data!;
          if (items.isEmpty) {
            return const Center(child: Text('No notifications yet.'));
          }
          return ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: items.length,
            separatorBuilder: (_, _) => const Divider(),
            itemBuilder: (context, index) {
              final notification = items[index];
              return ListTile(
                leading: Icon(
                  notification.readAt != null
                      ? Icons.notifications_none_rounded
                      : Icons.notifications_active_rounded,
                ),
                title: Text(notification.title),
                subtitle: Text(notification.body),
                onTap: () => _openNotification(
                  context: context,
                  service: service,
                  notification: notification,
                  userId: userId,
                ),
              );
            },
          );
        },
      ),
    );
  }

  Future<void> _openNotification({
    required BuildContext context,
    required FirestoreNotificationService service,
    required ServlyNotification notification,
    required String userId,
  }) async {
    try {
      await service.markRead(
        notificationId: notification.id,
        recipientId: userId,
      );
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Unable to update notification state.')),
        );
      }
    }
    if (!context.mounted) {
      return;
    }
    final target = NotificationRouteResolver.resolve(
      type: notification.type,
      data: <String, dynamic>{
        ...notification.data,
        if (notification.bookingId != null)
          'bookingId': notification.bookingId!,
      },
    );
    Navigator.pushNamed(context, target.route, arguments: target.arguments);
  }
}
