import '../../../booking/domain/entities/booking_type.dart';

class WorkerJobRequest {
  const WorkerJobRequest({
    required this.id,
    required this.customerId,
    required this.customerName,
    required this.serviceId,
    required this.serviceName,
    required this.bookingType,
    required this.distanceKm,
    required this.address,
    required this.createdAt,
    this.description,
    this.landmark,
    this.scheduledAt,
  });

  final String id;

  final String customerId;
  final String customerName;

  final String serviceId;
  final String serviceName;

  final BookingType bookingType;

  final double distanceKm;

  final String address;

  final String? description;
  final String? landmark;

  final DateTime createdAt;
  final DateTime? scheduledAt;

  bool get isInstant => bookingType == BookingType.instant;

  bool get isScheduled => bookingType == BookingType.scheduled;
}
