import 'package:flutter/material.dart';

import '../../../../core/di/service_locator.dart';
import '../../../../core/routes/app_routes.dart';
import '../../../auth/presentation/controllers/auth_controller.dart';
import '../../domain/entities/service_category.dart';
import '../controllers/customer_home_controller.dart';
import '../widgets/customer_header.dart';
import '../widgets/customer_search_field.dart';
import '../widgets/service_category_card.dart';

class CustomerHomeScreen extends StatefulWidget {
  const CustomerHomeScreen({super.key});

  @override
  State<CustomerHomeScreen> createState() => _CustomerHomeScreenState();
}

class _CustomerHomeScreenState extends State<CustomerHomeScreen> {
  late final CustomerHomeController _customerController;
  late final AuthController _authController;

  final TextEditingController _searchController = TextEditingController();

  @override
  void initState() {
    super.initState();

    _customerController = serviceLocator<CustomerHomeController>();

    _authController = serviceLocator<AuthController>();

    _customerController.addListener(_onControllerChanged);
  }

  @override
  void dispose() {
    _customerController.removeListener(_onControllerChanged);
    _customerController.dispose();
    _searchController.dispose();

    super.dispose();
  }

  void _onControllerChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  void _clearSearch() {
    _searchController.clear();
    _customerController.clearSearch();
    FocusScope.of(context).unfocus();
  }

  void _openCategory(ServiceCategory category) {
    FocusScope.of(context).unfocus();

    Navigator.pushNamed(context, AppRoutes.service, arguments: category);
  }

  String get _customerName {
    final name = _authController.currentUser?.fullName?.trim();

    if (name == null || name.isEmpty) {
      return 'Servly Customer';
    }

    return name;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final categories = _customerController.categories;

    return Scaffold(
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: () async {},
          child: CustomScrollView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(22, 22, 22, 12),
                sliver: SliverToBoxAdapter(
                  child: CustomerHeader(customerName: _customerName),
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(22, 18, 22, 8),
                sliver: SliverToBoxAdapter(
                  child: CustomerSearchField(
                    controller: _searchController,
                    onChanged: _customerController.updateSearchQuery,
                    onClear: _clearSearch,
                  ),
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(22, 22, 22, 12),
                sliver: SliverToBoxAdapter(
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Services',
                          style: theme.textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      Text(
                        '${categories.length} available',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (categories.isEmpty)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: _EmptySearchState(
                    query: _customerController.searchQuery,
                    onClear: _clearSearch,
                  ),
                )
              else
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(22, 0, 22, 32),
                  sliver: SliverGrid(
                    delegate: SliverChildBuilderDelegate((context, index) {
                      final category = categories[index];

                      return ServiceCategoryCard(
                        category: category,
                        onTap: () => _openCategory(category),
                      );
                    }, childCount: categories.length),
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 2,
                          mainAxisSpacing: 14,
                          crossAxisSpacing: 14,
                          childAspectRatio: 0.88,
                        ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EmptySearchState extends StatelessWidget {
  const _EmptySearchState({required this.query, required this.onClear});

  final String query;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 76,
              height: 76,
              decoration: BoxDecoration(
                color: colorScheme.primaryContainer,
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.search_off_rounded,
                size: 36,
                color: colorScheme.primary,
              ),
            ),
            const SizedBox(height: 20),
            Text(
              'No service found',
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'We could not find a service matching “$query”.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 18),
            OutlinedButton.icon(
              onPressed: onClear,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Show all services'),
            ),
          ],
        ),
      ),
    );
  }
}
