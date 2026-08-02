import 'package:flutter/material.dart';

class ServiceCategory {
  const ServiceCategory({
    required this.id,
    required this.name,
    required this.description,
    required this.icon,
    this.isActive = true,
  });

  final String id;
  final String name;
  final String description;
  final IconData icon;
  final bool isActive;

  ServiceCategory copyWith({
    String? id,
    String? name,
    String? description,
    IconData? icon,
    bool? isActive,
  }) {
    return ServiceCategory(
      id: id ?? this.id,
      name: name ?? this.name,
      description: description ?? this.description,
      icon: icon ?? this.icon,
      isActive: isActive ?? this.isActive,
    );
  }
}
