class UserAddress {
  const UserAddress({
    required this.houseNumber,
    required this.street,
    required this.townSector,
    required this.city,
    this.buildingName,
    this.area,
    this.landmark,
  });

  final String houseNumber;
  final String? buildingName;
  final String street;
  final String townSector;
  final String? area;
  final String city;
  final String? landmark;

  String get formattedAddress {
    final parts = <String>[
      houseNumber.trim(),
      if (buildingName?.trim().isNotEmpty ?? false) buildingName!.trim(),
      street.trim(),
      townSector.trim(),
      if (area?.trim().isNotEmpty ?? false) area!.trim(),
      city.trim(),
    ];

    return parts.where((part) => part.isNotEmpty).join(', ');
  }

  bool get isComplete {
    return houseNumber.trim().isNotEmpty &&
        street.trim().isNotEmpty &&
        townSector.trim().isNotEmpty &&
        city.trim().isNotEmpty;
  }

  Map<String, dynamic> toMap() {
    return {
      'houseNumber': houseNumber.trim(),
      'buildingName': _nullableValue(buildingName),
      'street': street.trim(),
      'townSector': townSector.trim(),
      'area': _nullableValue(area),
      'city': city.trim(),
      'landmark': _nullableValue(landmark),
    };
  }

  factory UserAddress.fromMap(Map<String, dynamic> map) {
    return UserAddress(
      houseNumber: map['houseNumber'] as String? ?? '',
      buildingName: map['buildingName'] as String?,
      street: map['street'] as String? ?? '',
      townSector: map['townSector'] as String? ?? '',
      area: map['area'] as String?,
      city: map['city'] as String? ?? '',
      landmark: map['landmark'] as String?,
    );
  }

  UserAddress copyWith({
    String? houseNumber,
    String? buildingName,
    String? street,
    String? townSector,
    String? area,
    String? city,
    String? landmark,
  }) {
    return UserAddress(
      houseNumber: houseNumber ?? this.houseNumber,
      buildingName: buildingName ?? this.buildingName,
      street: street ?? this.street,
      townSector: townSector ?? this.townSector,
      area: area ?? this.area,
      city: city ?? this.city,
      landmark: landmark ?? this.landmark,
    );
  }

  static String? _nullableValue(String? value) {
    final normalizedValue = value?.trim();

    if (normalizedValue == null || normalizedValue.isEmpty) {
      return null;
    }

    return normalizedValue;
  }
}
