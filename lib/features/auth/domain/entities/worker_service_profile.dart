class WorkerServiceProfile {
  const WorkerServiceProfile({
    required this.yearsExperience,
    this.workTypes = const <String>[],
    this.cuisineTypes = const <String>[],
    this.hasOwnTools,
    this.canBringSupplies,
    this.qualification,
    this.description,
  });

  final int yearsExperience;
  final List<String> workTypes;
  final List<String> cuisineTypes;
  final bool? hasOwnTools;
  final bool? canBringSupplies;
  final String? qualification;
  final String? description;

  Map<String, dynamic> toMap() {
    return <String, dynamic>{
      'yearsExperience': yearsExperience,
      'workTypes': workTypes,
      if (cuisineTypes.isNotEmpty) 'cuisineTypes': cuisineTypes,
      if (hasOwnTools != null) 'hasOwnTools': hasOwnTools,
      if (canBringSupplies != null) 'canBringSupplies': canBringSupplies,
      if (qualification != null && qualification!.trim().isNotEmpty)
        'qualification': qualification!.trim(),
      if (description != null && description!.trim().isNotEmpty)
        'description': description!.trim(),
    };
  }

  factory WorkerServiceProfile.fromMap(Map<String, dynamic> map) {
    return WorkerServiceProfile(
      yearsExperience: (map['yearsExperience'] as num?)?.toInt() ?? 0,
      workTypes:
          (map['workTypes'] as List?)?.whereType<String>().toList() ??
          const <String>[],
      cuisineTypes:
          (map['cuisineTypes'] as List?)?.whereType<String>().toList() ??
          const <String>[],
      hasOwnTools: map['hasOwnTools'] as bool?,
      canBringSupplies: map['canBringSupplies'] as bool?,
      qualification: map['qualification'] as String?,
      description: map['description'] as String?,
    );
  }

  static Map<String, WorkerServiceProfile> mapFromValue(dynamic value) {
    if (value is! Map) {
      return const <String, WorkerServiceProfile>{};
    }

    final result = <String, WorkerServiceProfile>{};
    value.forEach((dynamic key, dynamic profileValue) {
      if (key is String && profileValue is Map) {
        result[key] = WorkerServiceProfile.fromMap(
          Map<String, dynamic>.from(profileValue),
        );
      }
    });
    return result;
  }

  static Map<String, dynamic> mapToValue(
    Map<String, WorkerServiceProfile> profiles,
  ) {
    return <String, dynamic>{
      for (final entry in profiles.entries) entry.key: entry.value.toMap(),
    };
  }
}

class WorkerServiceIds {
  WorkerServiceIds._();

  static const String electrician = 'electrician';
  static const String plumber = 'plumber';
  static const String cleaner = 'cleaner';
  static const String cook = 'cook';
  static const String driver = 'driver';
  static const List<String> supported = <String>[
    electrician,
    plumber,
    cleaner,
    cook,
    driver,
  ];

  static String? normalize(String raw) {
    final value = raw.trim().toLowerCase();
    if (value.isEmpty) {
      return null;
    }
    if (value == electrician || value.contains('electric')) {
      return electrician;
    }
    if (value == plumber || value.contains('plumb')) {
      return plumber;
    }
    if (value == cleaner || value.contains('clean')) {
      return cleaner;
    }
    if (value == cook || value.contains('cook')) {
      return cook;
    }
    if (value == driver || value.contains('driv') || value.contains('chauff')) {
      return driver;
    }
    return null;
  }
}
