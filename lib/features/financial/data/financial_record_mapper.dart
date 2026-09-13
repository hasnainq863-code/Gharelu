import 'package:cloud_firestore/cloud_firestore.dart';

import '../domain/entities/servly_financial_record.dart';

class FinancialRecordMapper {
  const FinancialRecordMapper._();

  static ServlyFinancialRecord? tryFromBooking(
    Map<String, dynamic> booking, {
    String? fallbackBookingId,
  }) {
    if (booking['status'] != 'completed') {
      return null;
    }

    final bookingId = _string(booking['id']) ?? _string(fallbackBookingId);
    final customerId = _string(booking['customerId']);
    final workerId =
        _string(booking['selectedWorkerId']) ?? _string(booking['workerId']);
    final serviceId = _string(booking['serviceId']);
    final serviceName = _string(booking['serviceName']);
    final bookingType = _string(booking['bookingType']);
    final completedAt = _dateTime(booking['completedAt']);
    final finalPrice = booking['finalPrice'];

    if (bookingId == null ||
        customerId == null ||
        workerId == null ||
        serviceId == null ||
        serviceName == null ||
        bookingType == null ||
        completedAt == null ||
        finalPrice is! num ||
        !finalPrice.isFinite ||
        finalPrice <= 0) {
      return null;
    }

    final roundedAmount = finalPrice.round();
    if ((finalPrice.toDouble() - roundedAmount).abs() > 0.001) {
      return null;
    }

    return ServlyFinancialRecord(
      bookingId: bookingId,
      customerId: customerId,
      workerId: workerId,
      customerName: _string(booking['customerName']) ?? 'Customer',
      workerName: _string(booking['workerName']) ?? 'Worker',
      serviceId: serviceId,
      serviceName: serviceName,
      bookingType: bookingType,
      completedAt: completedAt.toUtc(),
      amountPkr: roundedAmount,
      durationHours: _int(booking['durationHours']),
      agreedHourlyRate: _int(booking['agreedHourlyRate']),
      cookPeopleCount: _int(booking['cookPeopleCount']),
      driverTripType: _string(booking['driverTripType']),
      driverDurationHours: _int(booking['driverDurationHours']),
      driverDrivingDays: _int(booking['driverDrivingDays']),
      tradeStage: _string(booking['tradeStage']),
      inspectionFee: _int(booking['inspectionFee']),
      agreedTradePrice: _int(booking['agreedTradePrice']),
    );
  }

  static String? _string(Object? value) {
    if (value is! String) {
      return null;
    }

    final normalized = value.trim();
    return normalized.isEmpty ? null : normalized;
  }

  static int? _int(Object? value) {
    if (value is! num || !value.isFinite) {
      return null;
    }

    final rounded = value.round();
    return (value.toDouble() - rounded).abs() <= 0.001 ? rounded : null;
  }

  static DateTime? _dateTime(Object? value) {
    if (value is Timestamp) {
      return value.toDate();
    }
    if (value is DateTime) {
      return value;
    }
    return null;
  }
}
