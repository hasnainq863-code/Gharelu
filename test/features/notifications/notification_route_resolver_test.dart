import 'package:flutter_test/flutter_test.dart';
import 'package:servly/core/routes/app_routes.dart';
import 'package:servly/features/chat/domain/chat_arguments.dart';
import 'package:servly/features/notifications/domain/notification_route_resolver.dart';
import 'package:servly/features/notifications/domain/servly_notification_type.dart';

void main() {
  test('every notification type maps to its expected destination', () {
    const expected = <ServlyNotificationType, String>{
      ServlyNotificationType.newBooking: AppRoutes.worker,
      ServlyNotificationType.offerReceived: AppRoutes.customer,
      ServlyNotificationType.offerAccepted: AppRoutes.workerActiveJob,
      ServlyNotificationType.workerArriving: AppRoutes.tracking,
      ServlyNotificationType.serviceCompleted: AppRoutes.bookingHistory,
      ServlyNotificationType.bookingCancelled: AppRoutes.bookingHistory,
      ServlyNotificationType.chatMessage: AppRoutes.chat,
    };

    for (final entry in expected.entries) {
      final target = NotificationRouteResolver.resolve(
        type: entry.key,
        data: const {'bookingId': 'booking-1'},
      );
      expect(target.route, entry.value, reason: entry.key.name);
    }
  });

  test('chat notification carries booking-only chat arguments', () {
    final target = NotificationRouteResolver.resolve(
      type: ServlyNotificationType.chatMessage,
      data: const {'bookingId': 'booking-1'},
    );

    expect(target.route, AppRoutes.chat);
    expect(target.arguments, isA<ChatArguments>());

    final arguments = target.arguments! as ChatArguments;
    expect(arguments.normalizedBookingId, 'booking-1');
    expect(arguments.hasValidScope, isTrue);
  });

  test('missing booking data and unknown type use safe fallbacks', () {
    expect(
      NotificationRouteResolver.resolve(
        type: ServlyNotificationType.offerAccepted,
        data: const {},
      ).route,
      AppRoutes.worker,
    );
    expect(
      NotificationRouteResolver.resolve(
        type: ServlyNotificationType.chatMessage,
        data: const {},
      ).route,
      AppRoutes.customer,
    );
    expect(
      NotificationRouteResolver.resolve(type: null, data: const {}).route,
      AppRoutes.settings,
    );
  });
}
