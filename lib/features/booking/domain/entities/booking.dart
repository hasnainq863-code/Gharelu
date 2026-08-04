import 'booking_type.dart';

enum BookingStatus {
  searching,
  workerSelected,
  workerArriving,
  arrived,
  inProgress,
  completed,
  cancelled,
  expired,
}

class Booking {
  const Booking({
    required this.id,
    required this.customerId,
    required this.serviceId,
    required this.serviceName,
    required this.bookingType,
    required this.status,
    required this.latitude,
    required this.longitude,
    required this.createdAt,
    this.description,
    this.detectedAddress,
    this.completeAddress,
    this.landmark,
    this.scheduledAt,
    this.selectedWorkerId,
    this.acceptedOfferId,
    this.acceptedPrice,
  });

  final String id;

  final String customerId;

  final String serviceId;
  final String serviceName;

  final BookingType bookingType;
  final BookingStatus status;

  final String? description;

  final double latitude;
  final double longitude;

  final String? detectedAddress;
  final String? completeAddress;
  final String? landmark;

  final DateTime? scheduledAt;

  final String? selectedWorkerId;
  final String? acceptedOfferId;
  final double? acceptedPrice;

  final DateTime createdAt;
}
