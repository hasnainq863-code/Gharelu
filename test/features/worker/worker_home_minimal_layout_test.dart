import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Worker Home uses the approved minimal operating layout', () {
    final source = File(
      r'D:\servly\lib\features\worker\presentation\screens\worker_home_screen.dart',
    ).readAsStringSync();

    if (source.contains('child: _WorkerDashboardHero(')) {
      fail('SERVLY_WORKER_HOME_RED_HERO_PRESENT');
    }

    expect(source, contains('child: _WorkerAvailabilityStrip('));
    expect(source, contains('isEnabled: canWork && !hasActiveJob,'));
    expect(source, contains('isProcessing: isChangingOnlineStatus,'));
    expect(source, contains('onChanged: _controller.setOnline,'));

    expect(source, isNot(contains('class _WorkerDashboardHero')));
    expect(source, isNot(contains('class _WorkerMetric')));
    expect(source, isNot(contains('class _WorkerEarningsShortcut')));
    expect(source, isNot(contains("label: 'Profile'")));
    expect(source, isNot(contains("tooltip: 'Sign out'")));
    expect(source, isNot(contains('Future<void> _signOut()')));
    expect(source, isNot(contains('_isSigningOut')));
    expect(source, isNot(contains('TrackingController')));
    expect(source, isNot(contains('AppRoutes.financialOverview')));
    expect(source, isNot(contains('3 => AppRoutes.settings,')));

    expect(source, contains("label: 'Home'"));
    expect(source, contains("label: 'Jobs'"));
    expect(source, contains("label: 'Alerts'"));
    expect(source, contains("tooltip: 'Settings'"));
    expect(source, contains('Navigator.pushNamed(context, AppRoutes.settings);'));
  });
}