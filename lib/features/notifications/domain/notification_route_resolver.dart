import '../../../core/routes/app_routes.dart';
import '../../chat/domain/chat_arguments.dart';
import '../../tracking/domain/entities/tracking_arguments.dart';
import '../../worker/domain/entities/worker_active_job_arguments.dart';
import 'servly_notification_type.dart';

class NotificationRouteTarget {
  const NotificationRouteTarget({required this.route, this.arguments});

  final String route;
  final Object? arguments;
}

class NotificationRouteResolver {
  NotificationRouteResolver._();

  static NotificationRouteTarget resolve({
    required ServlyNotificationType? type,
    required Map<String, dynamic> data,
  }) {
    final rawBookingId = data['bookingId'];
    final bookingId = rawBookingId is String ? rawBookingId : null;

    return switch (type) {
      ServlyNotificationType.newBooking => const NotificationRouteTarget(
        route: AppRoutes.worker,
      ),
      ServlyNotificationType.offerReceived => const NotificationRouteTarget(
        route: AppRoutes.customer,
      ),
      ServlyNotificationType.offerAccepted => _withBooking(
        bookingId,
        (id) => NotificationRouteTarget(
          route: AppRoutes.workerActiveJob,
          arguments: WorkerActiveJobArguments(bookingId: id),
        ),
        AppRoutes.worker,
      ),
      ServlyNotificationType.workerArriving => _withBooking(
        bookingId,
        (id) => NotificationRouteTarget(
          route: AppRoutes.tracking,
          arguments: NotificationTrackingArguments(bookingId: id),
        ),
        AppRoutes.customer,
      ),
      ServlyNotificationType.serviceCompleted ||
      ServlyNotificationType.bookingCancelled => const NotificationRouteTarget(
        route: AppRoutes.bookingHistory,
      ),
      ServlyNotificationType.chatMessage => _withBooking(
        bookingId,
        (id) => NotificationRouteTarget(
          route: AppRoutes.chat,
          arguments: ChatArguments(bookingId: id),
        ),
        AppRoutes.customer,
      ),
      null => const NotificationRouteTarget(route: AppRoutes.settings),
    };
  }

  static NotificationRouteTarget _withBooking(
    String? bookingId,
    NotificationRouteTarget Function(String id) build,
    String fallback,
  ) {
    if (bookingId == null || bookingId.trim().isEmpty) {
      return NotificationRouteTarget(route: fallback);
    }
    return build(bookingId.trim());
  }
}
