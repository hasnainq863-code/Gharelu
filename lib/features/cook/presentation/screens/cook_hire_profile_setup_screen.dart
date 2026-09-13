import 'package:flutter/material.dart';

import '../../../../shared/widgets/loading/servly_loading.dart';

import '../../../../core/design_system/design_system.dart';
import '../../../../core/di/service_locator.dart';
import '../../../../shared/widgets/surfaces/servly_background.dart';
import '../../../../shared/widgets/surfaces/servly_glass_surface.dart';
import '../../../../shared/widgets/worker/servly_worker_ui.dart';
import '../../../auth/presentation/controllers/auth_controller.dart';
import '../../data/services/firestore_cook_hire_service.dart';
import '../../domain/cook_hire_rules.dart';

class CookHireProfileSetupScreen extends StatefulWidget {
  const CookHireProfileSetupScreen({super.key});

  @override
  State<CookHireProfileSetupScreen> createState() =>
      _CookHireProfileSetupScreenState();
}

class _CookHireProfileSetupScreenState
    extends State<CookHireProfileSetupScreen> {
  final _service = FirestoreCookHireService();
  final _dailyController = TextEditingController(
    text: CookHireRules.minimumDailyRate.toString(),
  );
  final _monthlyController = TextEditingController(
    text: CookHireRules.minimumMonthlySalary.toString(),
  );
  final _experienceController = TextEditingController();

  final Set<String> _skills = <String>{};
  final Set<CookHireArrangement> _arrangements = <CookHireArrangement>{
    CookHireArrangement.partTime,
  };
  final Set<String> _terms = <String>{'weekly', 'monthly'};

  DateTime _availableFrom = DateTime.now();
  bool _enabled = true;
  bool _loading = true;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _dailyController.dispose();
    _monthlyController.dispose();
    _experienceController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final workerId = serviceLocator<AuthController>().currentUser?.uid;
    if (workerId == null || workerId.trim().isEmpty) {
      if (mounted) setState(() => _loading = false);
      return;
    }
    try {
      final profile = await _service.getCookHireProfile(workerId);
      if (!mounted || profile == null) return;
      setState(() {
        _skills
          ..clear()
          ..addAll(profile.skills);
        _arrangements
          ..clear()
          ..addAll(
            profile.arrangements.isEmpty
                ? const <CookHireArrangement>[CookHireArrangement.partTime]
                : profile.arrangements,
          );
        _terms
          ..clear()
          ..addAll(
            profile.terms.isEmpty
                ? const <String>['weekly', 'monthly']
                : profile.terms,
          );
        _dailyController.text = profile.expectedDailyRate.toString();
        _monthlyController.text = profile.expectedMonthlySalary.toString();
        _experienceController.text = profile.householdExperience;
        _availableFrom = profile.availableFrom ?? DateTime.now();
        _enabled = profile.cookHireEnabled;
      });
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _chooseAvailableFrom() async {
    final now = DateTime.now();
    final value = await showDatePicker(
      context: context,
      initialDate: _availableFrom.isBefore(now) ? now : _availableFrom,
      firstDate: DateTime(now.year, now.month, now.day),
      lastDate: now.add(const Duration(days: 365)),
    );
    if (value != null && mounted) setState(() => _availableFrom = value);
  }

  Future<void> _save() async {
    if (_saving) return;
    final workerId = serviceLocator<AuthController>().currentUser?.uid;
    if (workerId == null || workerId.trim().isEmpty) {
      _message('Worker account is unavailable.');
      return;
    }
    final daily = int.tryParse(_dailyController.text.trim());
    final monthly = int.tryParse(_monthlyController.text.trim());
    if (daily == null || daily < CookHireRules.minimumDailyRate) {
      _message('Daily expectation must be at least Rs 1,500.');
      return;
    }
    if (monthly == null || monthly < CookHireRules.minimumMonthlySalary) {
      _message('Monthly salary expectation must be at least Rs 45,000.');
      return;
    }
    if (_skills.isEmpty) {
      _message('Choose at least one cooking skill.');
      return;
    }
    if (_arrangements.isEmpty || _terms.isEmpty) {
      _message('Choose at least one work arrangement and hire term.');
      return;
    }

    setState(() => _saving = true);
    try {
      await _service.saveCookHireProfile(
        workerId: workerId,
        skills: _skills.toList(),
        arrangements: _arrangements.toList(),
        terms: _terms.toList(),
        expectedDailyRate: daily,
        expectedMonthlySalary: monthly,
        availableFrom: _availableFrom,
        householdExperience: _experienceController.text,
        enabled: _enabled,
      );
      if (!mounted) return;
      _message('Regular Cook profile saved.');
      Navigator.pop(context);
    } on CookHireServiceException catch (error) {
      _message(error.message);
    } catch (_) {
      _message('Unable to save your Regular Cook profile.');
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

  Widget _profileField({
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

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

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
                      size: 44,
                      onPressed: () => Navigator.pop(context),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            'Regular Cook Profile',
                            style: theme.textTheme.titleLarge?.copyWith(
                              color: AppColors.textPrimary,
                              fontSize: 20,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          Text(
                            'Control how customers can hire you',
                            style: theme.textTheme.bodySmall?.copyWith(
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
                child: _loading
                    ? ListView(
                        padding: const EdgeInsets.fromLTRB(20, 10, 20, 28),
                        children: <Widget>[
                          ServlySkeletonBox(height: 88, radius: 22),
                          const SizedBox(height: 12),
                          ServlySkeletonBox(height: 116, radius: 22),
                          const SizedBox(height: 12),
                          ServlySkeletonBox(height: 96, radius: 22),
                        ],
                      )
                    : ListView(
                        keyboardDismissBehavior:
                            ScrollViewKeyboardDismissBehavior.onDrag,
                        padding: const EdgeInsets.fromLTRB(20, 10, 20, 28),
                        children: <Widget>[
                          _Section(
                            title: 'Profile availability',
                            child: Row(
                              children: <Widget>[
                                const ServlyWorkerIconTile(
                                  icon: Icons.visibility_outlined,
                                  size: 40,
                                  iconSize: 19,
                                  radius: 13,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: <Widget>[
                                      Text(
                                        'Available for Regular Cook hiring',
                                        style: theme.textTheme.labelLarge
                                            ?.copyWith(
                                              color: AppColors.textPrimary,
                                              fontSize: 11,
                                              fontWeight: FontWeight.w800,
                                            ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        'Customers can discover this profile when enabled.',
                                        style: theme.textTheme.bodySmall
                                            ?.copyWith(
                                              color: AppColors.textSecondary,
                                              fontSize: 9,
                                              height: 1.35,
                                            ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 8),
                                ServlyWorkerToggle(
                                  value: _enabled,
                                  enabled: !_saving,
                                  semanticLabel:
                                      'Available for Regular Cook hiring',
                                  onChanged: (value) {
                                    setState(() {
                                      _enabled = value;
                                    });
                                  },
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 12),
                          _Section(
                            title: 'Work arrangement',
                            child: Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: CookHireArrangement.values.map((value) {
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
                                    });
                                  },
                                );
                              }).toList(),
                            ),
                          ),
                          const SizedBox(height: 12),
                          _Section(
                            title: 'Hire preference',
                            child: Wrap(
                              spacing: 8,
                              runSpacing: 8,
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
                                  label: 'Monthly / Ongoing',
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
                          _Section(
                            title: 'Cooking skills',
                            child: Wrap(
                              spacing: 7,
                              runSpacing: 7,
                              children: CookHireRules.skills.map((skill) {
                                final selected = _skills.contains(skill);
                                return _choice(
                                  label: skill,
                                  selected: selected,
                                  onTap: () {
                                    setState(() {
                                      if (selected) {
                                        _skills.remove(skill);
                                      } else {
                                        _skills.add(skill);
                                      }
                                    });
                                  },
                                );
                              }).toList(),
                            ),
                          ),
                          const SizedBox(height: 12),
                          _Section(
                            title: 'Expected pay',
                            child: Column(
                              children: <Widget>[
                                _profileField(
                                  controller: _dailyController,
                                  label: 'Daily rate expectation',
                                  helperText: 'Minimum Rs 1,500/day',
                                  keyboardType: TextInputType.number,
                                ),
                                const SizedBox(height: 10),
                                _profileField(
                                  controller: _monthlyController,
                                  label: 'Monthly salary expectation',
                                  helperText: 'Minimum Rs 45,000/month',
                                  keyboardType: TextInputType.number,
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 12),
                          _Section(
                            title: 'Availability & experience',
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: <Widget>[
                                ServlyWorkerSecondaryButton(
                                  label:
                                      'Available from ${_availableFrom.day}/${_availableFrom.month}/${_availableFrom.year}',
                                  icon: Icons.calendar_month_outlined,
                                  enabled: !_saving,
                                  onPressed: _chooseAvailableFrom,
                                ),
                                const SizedBox(height: 10),
                                _profileField(
                                  controller: _experienceController,
                                  label: 'Household cooking experience',
                                  hintText:
                                      'Example: Experienced cooking for families of 4-8 people.',
                                  maxLength: 180,
                                  maxLines: 3,
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 12),
                          _Section(
                            title: 'Standard Cook responsibilities',
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: CookHireRules.standardResponsibilities
                                  .map(
                                    (value) => Padding(
                                      padding: const EdgeInsets.only(bottom: 7),
                                      child: Row(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: <Widget>[
                                          const Icon(
                                            Icons.check_circle_outline_rounded,
                                            size: 17,
                                            color: AppColors.success,
                                          ),
                                          const SizedBox(width: 7),
                                          Expanded(
                                            child: Text(
                                              value,
                                              style: theme.textTheme.bodySmall
                                                  ?.copyWith(
                                                    color:
                                                        AppColors.textSecondary,
                                                    fontSize: 9.5,
                                                    height: 1.35,
                                                  ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  )
                                  .toList(),
                            ),
                          ),
                          const SizedBox(height: 18),
                          ServlyWorkerPrimaryButton(
                            label: _saving
                                ? 'Saving...'
                                : 'Save Regular Cook Profile',
                            icon: Icons.save_outlined,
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
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return ServlyGlassSurface(
      level: ServlyGlassLevel.card,
      radius: 22,
      blur: 18,
      padding: const EdgeInsets.all(15),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(
            title,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              color: AppColors.textPrimary,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 11),
          child,
        ],
      ),
    );
  }
}
