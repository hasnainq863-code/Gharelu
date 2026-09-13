import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:servly/features/financial/data/financial_record_mapper.dart';

Map<String, dynamic> baseCompletedBooking() {
  return <String, dynamic>{
    'id': 'abc123',
    'customerId': 'customer-1',
    'customerName': 'Customer One',
    'selectedWorkerId': 'worker-1',
    'workerName': 'Worker One',
    'serviceId': 'cleaner',
    'serviceName': 'Home Cleaner',
    'bookingType': 'instant',
    'status': 'completed',
    'finalPrice': 2400,
    'completedAt': Timestamp.fromDate(DateTime.utc(2026, 9, 3, 10)),
  };
}

void main() {
  test('completed Cleaner booking becomes a financial record', () {
    final booking = baseCompletedBooking()
      ..addAll(<String, dynamic>{'durationHours': 3, 'agreedHourlyRate': 800});

    final record = FinancialRecordMapper.tryFromBooking(booking);

    expect(record, isNotNull);
    expect(record!.amountPkr, 2400);
    expect(record.receiptId, 'SV-R-260903-ABC123');
    expect(record.receiptBreakdown[0].value, '3 hours');
    expect(record.receiptBreakdown[1].value, 'Rs 800');
    expect(record.receiptBreakdown.last.value, 'Rs 2,400');
  });

  test('inspection-only trade uses only the inspection fee', () {
    final booking = baseCompletedBooking()
      ..addAll(<String, dynamic>{
        'serviceId': 'plumber',
        'serviceName': 'Plumber',
        'tradeStage': 'repairDeclined',
        'inspectionFee': 450,
        'finalPrice': 450,
      });

    final record = FinancialRecordMapper.tryFromBooking(booking);

    expect(record, isNotNull);
    expect(record!.isInspectionOnly, isTrue);
    expect(record.amountPkr, 450);
    expect(record.receiptBreakdown.last.value, 'Rs 450');
  });

  test('trade repair does not double-count inspection fee', () {
    final booking = baseCompletedBooking()
      ..addAll(<String, dynamic>{
        'serviceId': 'electrician',
        'serviceName': 'Electrician',
        'tradeStage': 'repairLocked',
        'inspectionFee': 500,
        'agreedTradePrice': 3000,
        'finalPrice': 3000,
      });

    final record = FinancialRecordMapper.tryFromBooking(booking);

    expect(record, isNotNull);
    expect(record!.amountPkr, 3000);
    expect(
      record.receiptBreakdown
          .firstWhere(
            (line) => line.label == 'Remaining repair / service amount',
          )
          .value,
      'Rs 2,500',
    );
    expect(record.receiptBreakdown.last.value, 'Rs 3,000');
  });

  test('non-completed bookings never become financial records', () {
    final booking = baseCompletedBooking()..['status'] = 'inProgress';

    expect(FinancialRecordMapper.tryFromBooking(booking), isNull);
  });

  test('completed record requires a positive immutable final price', () {
    final booking = baseCompletedBooking()..['finalPrice'] = 0;

    expect(FinancialRecordMapper.tryFromBooking(booking), isNull);
  });
}
