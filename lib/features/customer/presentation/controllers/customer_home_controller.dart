import 'package:flutter/material.dart';

import '../../domain/entities/service_category.dart';

class CustomerHomeController extends ChangeNotifier {
  CustomerHomeController();

  final List<ServiceCategory> _categories = const [
    ServiceCategory(
      id: 'electrician',
      name: 'Electrician',
      description: 'Wiring, switches and electrical repairs',
      icon: Icons.electrical_services_rounded,
    ),
    ServiceCategory(
      id: 'plumber',
      name: 'Plumber',
      description: 'Leaks, pipes, taps and water fittings',
      icon: Icons.plumbing_rounded,
    ),
    ServiceCategory(
      id: 'cleaner',
      name: 'Home Cleaner',
      description: 'Reliable cleaning for your home',
      icon: Icons.cleaning_services_rounded,
    ),
    ServiceCategory(
      id: 'cook',
      name: 'Cook',
      description: 'Home cooking and meal preparation',
      icon: Icons.soup_kitchen_rounded,
    ),
    ServiceCategory(
      id: 'mover',
      name: 'Mover',
      description: 'Moving, lifting and shifting assistance',
      icon: Icons.local_shipping_rounded,
    ),
    ServiceCategory(
      id: 'helper',
      name: 'Helper',
      description: 'Everyday household and general assistance',
      icon: Icons.handyman_rounded,
    ),
  ];

  String _searchQuery = '';

  String get searchQuery => _searchQuery;

  List<ServiceCategory> get categories {
    final query = _searchQuery.trim().toLowerCase();

    if (query.isEmpty) {
      return List<ServiceCategory>.unmodifiable(
        _categories.where((category) => category.isActive),
      );
    }

    return List<ServiceCategory>.unmodifiable(
      _categories.where((category) {
        if (!category.isActive) {
          return false;
        }

        return category.name.toLowerCase().contains(query) ||
            category.description.toLowerCase().contains(query);
      }),
    );
  }

  bool get hasSearchResults => categories.isNotEmpty;

  ServiceCategory? categoryById(String id) {
    final normalizedId = id.trim().toLowerCase();

    for (final category in _categories) {
      if (category.id == normalizedId) {
        return category;
      }
    }

    return null;
  }

  void updateSearchQuery(String value) {
    final normalizedValue = value.trimLeft();

    if (_searchQuery == normalizedValue) {
      return;
    }

    _searchQuery = normalizedValue;
    notifyListeners();
  }

  void clearSearch() {
    if (_searchQuery.isEmpty) {
      return;
    }

    _searchQuery = '';
    notifyListeners();
  }
}
