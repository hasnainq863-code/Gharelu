import 'package:flutter/material.dart';

import '../../../../core/routes/app_routes.dart';
import '../../../customer/domain/entities/service_category.dart';
import '../../domain/entities/booking_draft.dart';
import '../../domain/entities/booking_type.dart';
import '../widgets/booking_type_card.dart';

class BookingTypeScreen extends StatefulWidget {
  const BookingTypeScreen({required this.category, super.key});

  final ServiceCategory category;

  @override
  State<BookingTypeScreen> createState() => _BookingTypeScreenState();
}

class _BookingTypeScreenState extends State<BookingTypeScreen> {
  BookingType? _selectedType;

  void _selectBookingType(BookingType type) {
    if (_selectedType == type) {
      return;
    }

    setState(() {
      _selectedType = type;
    });
  }

  void _continue() {
    final selectedType = _selectedType;

    if (selectedType == null) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text('Please choose instant or scheduled booking.'),
            behavior: SnackBarBehavior.floating,
          ),
        );

      return;
    }

    Navigator.pushNamed(
      context,
      AppRoutes.booking,
      arguments: BookingDraft(
        category: widget.category,
        bookingType: selectedType,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Booking Type')),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: SingleChildScrollView(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                padding: const EdgeInsets.fromLTRB(22, 18, 22, 28),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 620),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(18),
                          decoration: BoxDecoration(
                            color: colorScheme.primaryContainer.withValues(
                              alpha: 0.38,
                            ),
                            borderRadius: BorderRadius.circular(22),
                            border: Border.all(
                              color: colorScheme.primary.withValues(
                                alpha: 0.18,
                              ),
                            ),
                          ),
                          child: Row(
                            children: [
                              Container(
                                width: 54,
                                height: 54,
                                decoration: BoxDecoration(
                                  color: colorScheme.primary,
                                  borderRadius: BorderRadius.circular(17),
                                ),
                                child: Icon(
                                  widget.category.icon,
                                  color: colorScheme.onPrimary,
                                  size: 28,
                                ),
                              ),
                              const SizedBox(width: 16),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Selected Service',
                                      style: theme.textTheme.labelMedium
                                          ?.copyWith(
                                            color: colorScheme.onSurfaceVariant,
                                            fontWeight: FontWeight.w600,
                                          ),
                                    ),
                                    const SizedBox(height: 3),
                                    Text(
                                      widget.category.name,
                                      style: theme.textTheme.titleLarge
                                          ?.copyWith(
                                            fontWeight: FontWeight.w800,
                                          ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 30),
                        Text(
                          'When do you need this service?',
                          style: theme.textTheme.headlineSmall?.copyWith(
                            fontWeight: FontWeight.w800,
                            height: 1.2,
                          ),
                        ),
                        const SizedBox(height: 10),
                        Text(
                          'Choose the option that best matches your needs.',
                          style: theme.textTheme.bodyLarge?.copyWith(
                            color: colorScheme.onSurfaceVariant,
                            height: 1.45,
                          ),
                        ),
                        const SizedBox(height: 28),
                        BookingTypeCard(
                          bookingType: BookingType.instant,
                          icon: Icons.bolt_rounded,
                          isSelected: _selectedType == BookingType.instant,
                          onTap: () {
                            _selectBookingType(BookingType.instant);
                          },
                        ),
                        const SizedBox(height: 16),
                        BookingTypeCard(
                          bookingType: BookingType.scheduled,
                          icon: Icons.calendar_month_rounded,
                          isSelected: _selectedType == BookingType.scheduled,
                          onTap: () {
                            _selectBookingType(BookingType.scheduled);
                          },
                        ),
                        const SizedBox(height: 24),
                        _InformationBanner(selectedType: _selectedType),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            Container(
              padding: EdgeInsets.fromLTRB(
                22,
                14,
                22,
                16 + MediaQuery.paddingOf(context).bottom,
              ),
              decoration: BoxDecoration(
                color: colorScheme.surface,
                border: Border(
                  top: BorderSide(color: colorScheme.outlineVariant),
                ),
              ),
              child: SafeArea(
                top: false,
                child: FilledButton.icon(
                  onPressed: _selectedType == null ? null : _continue,
                  icon: const Icon(Icons.arrow_forward_rounded),
                  label: const Text('Continue'),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(58),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _InformationBanner extends StatelessWidget {
  const _InformationBanner({required this.selectedType});

  final BookingType? selectedType;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    final String message;

    switch (selectedType) {
      case BookingType.instant:
        message =
            'We’ll search for verified workers who are available near you now.';

      case BookingType.scheduled:
        message =
            'You’ll choose your preferred date and time on the next step.';

      case null:
        message =
            'Select a booking type to continue with your service request.';
    }

    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 220),
      child: Container(
        key: ValueKey<BookingType?>(selectedType),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: colorScheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              Icons.info_outline_rounded,
              size: 21,
              color: colorScheme.primary,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                message,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                  height: 1.4,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
