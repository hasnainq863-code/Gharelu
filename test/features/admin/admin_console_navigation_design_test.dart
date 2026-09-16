import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Admin Console uses readable scrollable Liquid Glass module navigation', () {
    final source = File(
      r'D:\servly\lib\features\admin\presentation\screens\admin_console_screen.dart',
    ).readAsStringSync();

    if (!source.contains('isScrollable: true,')) {
      fail('SERVLY_NAV_RED_SCROLLABLE_MISSING');
    }

    expect(source, contains('tabAlignment: TabAlignment.start,'));
    expect(source, contains('physics: const BouncingScrollPhysics(),'));
    expect(source, contains('indicator: BoxDecoration('));
    expect(source, contains('gradient: AppGradients.customerButton,'));
    expect(source, contains('labelColor: Colors.white,'));
    expect(source, contains('softWrap: false,'));
    expect(source, contains('letterSpacing: -0.1,'));
    expect(source, isNot(contains('isScrollable: false,')));

    const labels = <String>[
      "label: 'Dashboard'",
      "label: 'Verification'",
      "label: 'Users'",
      "label: 'Bookings'",
      "label: 'Complaints'",
      "label: 'Activity'",
      "label: 'Deletions'",
    ];

    var previousIndex = -1;
    for (final label in labels) {
      final index = source.indexOf(label);
      expect(index, greaterThan(previousIndex), reason: 'Tab order changed at $label');
      previousIndex = index;
    }

    expect(source, contains('length: 7,'));
    expect(source, contains('child: TabBarView('));
  });
}
