import '../../../customer/domain/entities/service_category.dart';
import 'booking_type.dart';

class BookingDraft {
  const BookingDraft({
    required this.category,
    required this.bookingType,
    this.description = '',
    this.photoPaths = const <String>[],
    this.scheduledAt,
    this.latitude,
    this.longitude,
    this.detectedAddress = '',
    this.completeAddress = '',
    this.landmark = '',
  });

  final ServiceCategory category;
  final BookingType bookingType;

  final String description;
  final List<String> photoPaths;
  final DateTime? scheduledAt;

  final double? latitude;
  final double? longitude;

  final String detectedAddress;
  final String completeAddress;
  final String landmark;

  bool get isInstant => bookingType == BookingType.instant;

  bool get isScheduled => bookingType == BookingType.scheduled;

  bool get hasCoordinates => latitude != null && longitude != null;

  String get bestAvailableAddress {
    if (completeAddress.trim().isNotEmpty) {
      return completeAddress.trim();
    }

    return detectedAddress.trim();
  }

  BookingDraft copyWith({
    ServiceCategory? category,
    BookingType? bookingType,
    String? description,
    List<String>? photoPaths,
    DateTime? scheduledAt,
    double? latitude,
    double? longitude,
    String? detectedAddress,
    String? completeAddress,
    String? landmark,
  }) {
    return BookingDraft(
      category: category ?? this.category,
      bookingType: bookingType ?? this.bookingType,
      description: description ?? this.description,
      photoPaths: photoPaths ?? this.photoPaths,
      scheduledAt: scheduledAt ?? this.scheduledAt,
      latitude: latitude ?? this.latitude,
      longitude: longitude ?? this.longitude,
      detectedAddress: detectedAddress ?? this.detectedAddress,
      completeAddress: completeAddress ?? this.completeAddress,
      landmark: landmark ?? this.landmark,
    );
  }
}
