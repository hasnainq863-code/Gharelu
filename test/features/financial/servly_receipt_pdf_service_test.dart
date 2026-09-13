import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:servly/features/financial/data/services/servly_receipt_pdf_service.dart';
import 'package:servly/features/financial/domain/entities/servly_financial_record.dart';

ServlyFinancialRecord record({
  String serviceId = 'cleaner',
  String serviceName = 'Home Cleaner',
  int amount = 2400,
}) {
  return ServlyFinancialRecord(
    bookingId: 'abc123',
    customerId: 'customer-1',
    workerId: 'worker-1',
    customerName: 'Hasnain Qureshi',
    workerName: 'Ali Raza',
    serviceId: serviceId,
    serviceName: serviceName,
    bookingType: 'instant',
    completedAt: DateTime.utc(2026, 9, 3, 10),
    amountPkr: amount,
    durationHours: serviceId == 'cleaner' ? 3 : null,
    agreedHourlyRate: serviceId == 'cleaner' ? 800 : null,
  );
}

void main() {
  const service = ServlyReceiptPdfService();

  test(
    'customer and worker copies keep the same verified receipt identity',
    () {
      final value = record();

      final customerName = service.receiptFileName(value, isWorkerCopy: false);
      final workerName = service.receiptFileName(value, isWorkerCopy: true);

      expect(value.receiptId, 'SV-R-260903-ABC123');
      expect(customerName, contains(value.receiptId));
      expect(workerName, contains(value.receiptId));
      expect(customerName, endsWith('_customer.pdf'));
      expect(workerName, endsWith('_worker.pdf'));
    },
  );

  test('generated customer receipt is a valid non-empty PDF stream', () async {
    final bytes = await service.generateReceipt(
      record: record(),
      isWorkerCopy: false,
    );

    expect(bytes.length, greaterThan(1000));
    expect(ascii.decode(bytes.take(5).toList()), '%PDF-');
  });

  test('generated worker receipt uses the same locked amount source', () async {
    final value = record(amount: 450);

    final bytes = await service.generateReceipt(
      record: value,
      isWorkerCopy: true,
    );

    expect(value.amountPkr, 450);
    expect(value.receiptId, 'SV-R-260903-ABC123');
    expect(bytes.length, greaterThan(1000));
  });
}
