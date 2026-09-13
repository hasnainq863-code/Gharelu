import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'upcoming tracking action copy distinguishes live journey from service status',
    () {
      final source = File(
        'lib/features/booking/presentation/screens/upcoming_booking_screen.dart',
      ).readAsStringSync();

      final compact = source.replaceAll(RegExp(r'\s+'), '');

      expect(
        compact,
        contains(
          "Stringget_trackingActionLabel=>switch(_status){"
          "BookingStatus.workerArriving=>'OpenLiveTracking',"
          "BookingStatus.arrived||BookingStatus.inProgress=>'ViewServiceStatus',"
          "_=>'OpenLiveTracking',};",
        ),
      );

      expect(
        compact,
        contains(
          "returnstatus==BookingStatus.workerArriving||"
          "status==BookingStatus.arrived||"
          "status==BookingStatus.inProgress;",
        ),
      );

      expect(compact, contains('label:_trackingActionLabel,'));
    },
  );
}
