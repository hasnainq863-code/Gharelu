import 'package:flutter/material.dart';

import '../../../../core/design_system/design_system.dart';
import '../../../../core/di/service_locator.dart';
import '../../../../shared/widgets/surfaces/servly_background.dart';
import '../../../../shared/widgets/surfaces/servly_glass_surface.dart';
import '../../../../shared/widgets/worker/servly_worker_ui.dart';
import '../../../auth/presentation/controllers/auth_controller.dart';
import '../../data/services/firestore_driver_hire_service.dart';
import '../../domain/driver_hire_rules.dart';

class DriverHireProfileSetupScreen extends StatefulWidget {
  const DriverHireProfileSetupScreen({super.key});

  @override
  State<DriverHireProfileSetupScreen> createState() =>
      _DriverHireProfileSetupScreenState();
}

class _DriverHireProfileSetupScreenState
    extends State<DriverHireProfileSetupScreen> {
  final FirestoreDriverHireService _service = FirestoreDriverHireService();
  final TextEditingController _dailyController = TextEditingController(
    text: DriverHireRules.minimumDailyRate.toString(),
  );
  final TextEditingController _monthlyController = TextEditingController(
    text: DriverHireRules.minimumPartTimeMonthlySalary.toString(),
  );
  final TextEditingController _experienceController = TextEditingController();

  final Set<String> _capabilities = <String>{'local', 'automatic', 'sedan'};
  final Set<DriverHireArrangement> _arrangements = <DriverHireArrangement>{
    DriverHireArrangement.partTime,
  };
  final Set<String> _terms = <String>{'weekly', 'monthly'};
  DateTime _availableFrom = DateTime.now();
  bool _saving = false;

  @override
  void dispose() {
    _dailyController.dispose();
    _monthlyController.dispose();
    _experienceController.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final selected = await showDatePicker(
      context: context,
      initialDate: _availableFrom,
      firstDate: DateTime(now.year, now.month, now.day),
      lastDate: now.add(const Duration(days: 365)),
    );
    if (selected != null && mounted) setState(() => _availableFrom = selected);
  }

  Future<void> _save() async {
    if (_saving) return;
    final workerId = serviceLocator<AuthController>().currentUser?.uid.trim();
    if (workerId == null || workerId.isEmpty) {
      _message('Driver account is unavailable.');
      return;
    }
    final daily = int.tryParse(_dailyController.text.trim());
    final monthly = int.tryParse(_monthlyController.text.trim());
    if (daily == null || daily < DriverHireRules.minimumDailyRate) {
      _message('Daily rate must be at least Rs 2,000.');
      return;
    }
    final monthlyFloor = _arrangements.contains(DriverHireArrangement.fullTime)
        ? DriverHireRules.minimumFullTimeMonthlySalary
        : DriverHireRules.minimumPartTimeMonthlySalary;
    if (monthly == null || monthly < monthlyFloor) {
      _message('Monthly salary must be at least Rs $monthlyFloor.');
      return;
    }
    if (_capabilities.isEmpty || _arrangements.isEmpty || _terms.isEmpty) {
      _message('Complete capabilities, arrangement and hire terms.');
      return;
    }

    setState(() => _saving = true);
    try {
      await _service.saveDriverHireProfile(
        workerId: workerId,
        capabilities: _capabilities.toList(),
        arrangements: _arrangements.toList(),
        terms: _terms.toList(),
        expectedDailyRate: daily,
        expectedMonthlySalary: monthly,
        availableFrom: _availableFrom,
        drivingExperience: _experienceController.text,
      );
      if (!mounted) return;
      _message('Regular Driver profile saved.');
      Navigator.pop(context);
    } on DriverHireServiceException catch (error) {
      _message(error.message);
    } catch (_) {
      _message('Unable to save the Regular Driver profile.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _message(String value) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(value), behavior: SnackBarBehavior.floating),
      );
  }

  Widget _choice({
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return ServlyGlassSurface(
      level: selected ? ServlyGlassLevel.liquid : ServlyGlassLevel.card,
      radius: 999,
      blur: selected
          ? ServlyWorkerMetrics.interactiveBlur
          : ServlyWorkerMetrics.nestedBlur,
      animateBorder: false,
      onTap: _saving ? null : onTap,
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelMedium?.copyWith(
          color: selected ? AppColors.primary : AppColors.textSecondary,
          fontSize: 10.5,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }

  Widget _field({
    required TextEditingController controller,
    required String label,
    String? helperText,
    String? hintText,
    TextInputType? keyboardType,
    int maxLines = 1,
    int? maxLength,
  }) {
    return ServlyGlassSurface(
      level: ServlyGlassLevel.card,
      radius: ServlyWorkerMetrics.compactRadius,
      blur: ServlyWorkerMetrics.nestedBlur,
      animateBorder: false,
      padding: EdgeInsets.zero,
      child: TextField(
        controller: controller,
        keyboardType: keyboardType,
        maxLines: maxLines,
        maxLength: maxLength,
        enabled: !_saving,
        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
          color: AppColors.textPrimary,
          fontSize: 12.5,
          fontWeight: FontWeight.w600,
        ),
        decoration: InputDecoration(
          labelText: label,
          helperText: helperText,
          hintText: hintText,
          border: InputBorder.none,
          enabledBorder: InputBorder.none,
          focusedBorder: InputBorder.none,
          contentPadding: const EdgeInsets.fromLTRB(13, 12, 13, 11),
          labelStyle: Theme.of(context).textTheme.bodySmall?.copyWith(
            color: AppColors.textSecondary,
            fontSize: 10.5,
            fontWeight: FontWeight.w600,
          ),
          helperStyle: Theme.of(context).textTheme.bodySmall?.copyWith(
            color: AppColors.textMuted,
            fontSize: 8.8,
          ),
          counterStyle: Theme.of(context).textTheme.labelSmall?.copyWith(
            color: AppColors.textMuted,
            fontSize: 8.5,
          ),
        ),
      ),
    );
  }

  Widget _section({
    required String title,
    required IconData icon,
    required Widget child,
  }) {
    return ServlyGlassSurface(
      level: ServlyGlassLevel.card,
      radius: ServlyWorkerMetrics.cardRadius,
      blur: ServlyWorkerMetrics.cardBlur,
      animateBorder: false,
      padding: const EdgeInsets.fromLTRB(14, 13, 14, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              ServlyWorkerIconTile(
                icon: icon,
                size: 38,
                iconSize: 18,
                radius: 13,
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Text(
                  title,
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    color: AppColors.textPrimary,
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 11),
          child,
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final monthlyFloor = _arrangements.contains(DriverHireArrangement.fullTime)
        ? DriverHireRules.minimumFullTimeMonthlySalary
        : DriverHireRules.minimumPartTimeMonthlySalary;

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: ServlyBackground(
        child: SafeArea(
          child: Column(
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 8),
                child: Row(
                  children: <Widget>[
                    ServlyGlassIconButton(
                      icon: Icons.arrow_back_ios_new_rounded,
                      onPressed: () => Navigator.pop(context),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            'Regular Driver Profile',
                            style: Theme.of(context).textTheme.titleLarge
                                ?.copyWith(
                                  color: AppColors.textPrimary,
                                  fontSize: 20,
                                  fontWeight: FontWeight.w800,
                                ),
                          ),
                          Text(
                            'Longer-term Driver hiring profile',
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(
                                  color: AppColors.textSecondary,
                                  fontSize: 10,
                                ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: ListView(
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  padding: const EdgeInsets.fromLTRB(20, 10, 20, 30),
                  children: <Widget>[
                    ServlyGlassSurface(
                      level: ServlyGlassLevel.liquid,
                      radius: ServlyWorkerMetrics.optionRadius,
                      blur: ServlyWorkerMetrics.interactiveBlur,
                      animateBorder: false,
                      padding: const EdgeInsets.fromLTRB(13, 12, 13, 12),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          const ServlyWorkerIconTile(
                            icon: Icons.verified_user_outlined,
                            selected: true,
                            size: 42,
                            iconSize: 20,
                            radius: 14,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              'This profile is shown to customers hiring a Driver for days, weeks, months or ongoing. Your driving-licence document stays private.',
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(
                                    color: AppColors.textSecondary,
                                    fontSize: 9.5,
                                    height: 1.42,
                                    fontWeight: FontWeight.w500,
                                  ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    _section(
                      title: 'Driving capabilities',
                      icon: Icons.route_outlined,
                      child: Wrap(
                        spacing: 7,
                        runSpacing: 7,
                        children: DriverHireRules.capabilities.map((value) {
                          final selected = _capabilities.contains(value);

                          return _choice(
                            label: _label(value),
                            selected: selected,
                            onTap: () {
                              setState(() {
                                if (selected) {
                                  _capabilities.remove(value);
                                } else {
                                  _capabilities.add(value);
                                }
                              });
                            },
                          );
                        }).toList(),
                      ),
                    ),
                    const SizedBox(height: 12),
                    _section(
                      title: 'Preferred arrangement',
                      icon: Icons.work_outline_rounded,
                      child: Wrap(
                        spacing: 7,
                        runSpacing: 7,
                        children: DriverHireArrangement.values.map((value) {
                          final selected = _arrangements.contains(value);

                          return _choice(
                            label: value.label,
                            selected: selected,
                            onTap: () {
                              setState(() {
                                if (selected) {
                                  _arrangements.remove(value);
                                } else {
                                  _arrangements.add(value);
                                }

                                if (_arrangements.contains(
                                  DriverHireArrangement.fullTime,
                                )) {
                                  final current =
                                      int.tryParse(
                                        _monthlyController.text.trim(),
                                      ) ??
                                      0;

                                  if (current <
                                      DriverHireRules
                                          .minimumFullTimeMonthlySalary) {
                                    _monthlyController.text = DriverHireRules
                                        .minimumFullTimeMonthlySalary
                                        .toString();
                                  }
                                }
                              });
                            },
                          );
                        }).toList(),
                      ),
                    ),
                    const SizedBox(height: 12),
                    _section(
                      title: 'Hire terms',
                      icon: Icons.calendar_view_week_outlined,
                      child: Wrap(
                        spacing: 7,
                        runSpacing: 7,
                        children: <Widget>[
                          _choice(
                            label: 'Weekly',
                            selected: _terms.contains('weekly'),
                            onTap: () {
                              setState(() {
                                _terms.contains('weekly')
                                    ? _terms.remove('weekly')
                                    : _terms.add('weekly');
                              });
                            },
                          ),
                          _choice(
                            label: 'Monthly',
                            selected: _terms.contains('monthly'),
                            onTap: () {
                              setState(() {
                                _terms.contains('monthly')
                                    ? _terms.remove('monthly')
                                    : _terms.add('monthly');
                              });
                            },
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    _section(
                      title: 'Expected pay',
                      icon: Icons.payments_outlined,
                      child: Column(
                        children: <Widget>[
                          _field(
                            controller: _dailyController,
                            label: 'Expected daily rate',
                            helperText:
                                'Minimum Rs ${DriverHireRules.minimumDailyRate}',
                            keyboardType: TextInputType.number,
                          ),
                          const SizedBox(height: 10),
                          _field(
                            controller: _monthlyController,
                            label: 'Expected monthly salary',
                            helperText:
                                _arrangements.contains(
                                  DriverHireArrangement.fullTime,
                                )
                                ? 'Full-Time minimum Rs $monthlyFloor'
                                : 'Part-Time minimum Rs $monthlyFloor',
                            keyboardType: TextInputType.number,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    _section(
                      title: 'Availability & experience',
                      icon: Icons.event_available_outlined,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: <Widget>[
                          _field(
                            controller: _experienceController,
                            label: 'Driving experience — optional',
                            hintText:
                                'Household driving, office pickup/drop, intercity, motorway, etc.',
                            maxLength: 180,
                            maxLines: 3,
                          ),
                          const SizedBox(height: 10),
                          ServlyWorkerSecondaryButton(
                            label:
                                'Available from ${_availableFrom.day}/${_availableFrom.month}/${_availableFrom.year}',
                            icon: Icons.calendar_month_rounded,
                            enabled: !_saving,
                            onPressed: _pickDate,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 18),
                    ServlyWorkerPrimaryButton(
                      label: _saving
                          ? 'Saving...'
                          : 'Save Regular Driver Profile',
                      icon: Icons.save_rounded,
                      enabled: !_saving,
                      loading: _saving,
                      onPressed: _save,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _label(String value) => switch (value) {
    'local' => 'Local city',
    'intercity' => 'Intercity',
    'motorway' => 'Motorway',
    'night' => 'Night driving',
    'manual' => 'Manual',
    'automatic' => 'Automatic',
    'sedan' => 'Sedan',
    'hatchback' => 'Hatchback',
    'suv' => 'SUV / 4x4',
    'van' => 'Van',
    _ => value,
  };
}
