import '../../../../shared/domain/regular_requirement_policy.dart';
import 'package:flutter/material.dart';

import '../../../../shared/widgets/loading/servly_loading.dart';

import '../../../../core/design_system/design_system.dart';
import '../../../../core/routes/app_routes.dart';
import '../../../../core/di/service_locator.dart';
import '../../../../shared/widgets/customer/servly_customer_ui.dart';
import '../../../../shared/widgets/surfaces/servly_background.dart';
import '../../../../shared/widgets/surfaces/servly_glass_surface.dart';
import '../../../auth/presentation/controllers/auth_controller.dart';
import '../../../booking/domain/cook_pricing_rules.dart';
import '../../../booking/domain/entities/booking_draft.dart';
import '../../../booking/domain/entities/booking_type.dart';
import '../../../customer/domain/entities/service_category.dart';
import '../../data/services/firestore_cook_hire_service.dart';
import '../../domain/cook_hire_rules.dart';
import '../../domain/entities/cook_hire_models.dart';

class RegularCookScreen extends StatefulWidget {
  const RegularCookScreen({super.key});

  @override
  State<RegularCookScreen> createState() => _RegularCookScreenState();
}

class _RegularCookScreenState extends State<RegularCookScreen> {
  final FirestoreCookHireService _service = FirestoreCookHireService();
  final TextEditingController _budgetController = TextEditingController();
  final TextEditingController _notesController = TextEditingController();

  final _selection = RegularRequirementSelection();
  CookHireDuration get _duration =>
      CookHireDurationDetails.tryParse(_selection.duration)!;
  set _duration(CookHireDuration value) =>
      _selection.changeDuration(value.name);
  CookHireArrangement get _arrangement =>
      CookHireArrangementDetails.tryParse(_selection.arrangement)!;
  set _arrangement(CookHireArrangement value) =>
      _selection.changeArrangement(value.name);
  List<int> get _workingDays => _selection.days;
  final Set<String> _preferredSkills = <String>{};
  DateTime _startDate = DateTime.now().add(const Duration(days: 1));
  int _peopleCount = 1;
  bool _showBrowse = true;
  bool _submitting = false;
  CookHireProfile? _targetProfile;

  @override
  void initState() {
    super.initState();
    _syncMinimumBudget(force: true);
  }

  @override
  void dispose() {
    _budgetController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  String? get _customerId =>
      serviceLocator<AuthController>().currentUser?.uid.trim();

  String get _customerName {
    final value = serviceLocator<AuthController>().currentUser?.fullName
        ?.trim();
    return value == null || value.isEmpty ? 'Customer' : value;
  }

  int get _minimumBudget => CookHireRules.minimumBudget(
    duration: _duration,
    arrangement: _arrangement,
    workingDays: _workingDays,
  );

  String get _workingDaysHint => _selection.requiredDays == null
      ? 'Choose your working days.'
      : 'Choose exactly ${_selection.requiredDays} working days (${_workingDays.length} selected).';

  void _syncMinimumBudget({bool force = false}) {
    final current = int.tryParse(_budgetController.text.trim());
    final minimum = _minimumBudget;
    if (force || current == null || current < minimum) {
      _budgetController.text = minimum.toString();
    }
  }

  Future<void> _pickStartDate() async {
    final now = DateTime.now();
    final selected = await showDatePicker(
      context: context,
      initialDate: _startDate.isBefore(now) ? now : _startDate,
      firstDate: DateTime(now.year, now.month, now.day),
      lastDate: now.add(const Duration(days: 365)),
    );
    if (selected != null && mounted) setState(() => _startDate = selected);
  }

  Future<void> _postRequest() async {
    if (_submitting) return;
    final customerId = _customerId;
    if (customerId == null || customerId.isEmpty) {
      _message('Customer account is unavailable.');
      return;
    }
    final budget = int.tryParse(_budgetController.text.trim());
    if (!_selection.hasExactDays) {
      _message(_workingDaysHint);
      return;
    }
    if (!CookHireRules.isValidCustomerBudget(
      duration: _duration,
      arrangement: _arrangement,
      workingDays: _workingDays,
      amount: budget,
    )) {
      _message('Budget must be at least ${_money(_minimumBudget)}.');
      return;
    }

    setState(() => _submitting = true);
    try {
      await _service.createRequest(
        customerId: customerId,
        customerName: _customerName,
        duration: _duration,
        arrangement: _arrangement,
        workingDays: _workingDays.toList(),
        startDate: _startDate,
        peopleCount: _peopleCount,
        preferredSkills: _preferredSkills.toList(),
        customerBudget: budget!,
        targetWorkerId: _targetProfile?.workerId,
        notes: _notesController.text,
      );
      if (!mounted) return;
      _message(
        _targetProfile == null
            ? 'Regular Cook requirement posted.'
            : 'Invitation sent to ${_targetProfile!.fullName}.',
      );
      setState(() {
        _targetProfile = null;
        _showBrowse = false;
      });
    } on CookHireServiceException catch (error) {
      _message(error.message);
    } catch (_) {
      _message('Unable to post the Regular Cook requirement.');
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _counter(
    CookHireRequest request,
    CookHireApplication application,
  ) async {
    final controller = TextEditingController(
      text: (application.customerCounter ?? request.customerBudget).toString(),
    );

    final amount = await showDialog<int>(
      context: context,
      barrierColor: AppColors.customerPrimaryDeep.withValues(alpha: 0.18),
      builder: (dialogContext) {
        return _CookModalFrame(
          icon: Icons.swap_horiz_rounded,
          title: 'Counter salary / rate',
          body: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text(
                'Send a revised amount to ${application.workerName}. The cook can accept it or respond according to the existing negotiation flow.',
                style: Theme.of(dialogContext).textTheme.bodyMedium?.copyWith(
                  color: AppColors.customerTextSecondary,
                  fontSize: 12.5,
                  height: 1.45,
                  fontWeight: FontWeight.w500,
                ),
              ),
              const SizedBox(height: 12),
              ServlyCustomerStatusPill(
                label: 'Original budget ${_money(request.customerBudget)}',
                icon: Icons.account_balance_wallet_outlined,
              ),
              const SizedBox(height: 13),
              ServlyCustomerGlassField(
                controller: controller,
                label: 'Your counter (Rs)',
                hintText: 'Enter amount',
                keyboardType: TextInputType.number,
                textInputAction: TextInputAction.done,
                onSubmitted: (_) {
                  Navigator.pop(
                    dialogContext,
                    int.tryParse(controller.text.trim()),
                  );
                },
              ),
            ],
          ),
          actions: Row(
            children: <Widget>[
              Expanded(
                child: ServlyCustomerSecondaryButton(
                  label: 'Cancel',
                  onPressed: () => Navigator.pop(dialogContext),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: ServlyCustomerPrimaryButton(
                  label: 'Send Counter',
                  icon: Icons.send_rounded,
                  height: 52,
                  onPressed: () => Navigator.pop(
                    dialogContext,
                    int.tryParse(controller.text.trim()),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );

    controller.dispose();

    if (amount == null || !mounted) return;

    try {
      await _service.counterApplication(
        requestId: request.id,
        applicationId: application.id,
        customerId: request.customerId,
        amount: amount,
      );
      _message('Counter sent to ${application.workerName}.');
    } on CookHireServiceException catch (error) {
      _message(error.message);
    }
  }

  Future<void> _accept(
    CookHireRequest request,
    CookHireApplication application,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      barrierColor: AppColors.customerPrimaryDeep.withValues(alpha: 0.18),
      builder: (dialogContext) {
        final amountSuffix = request.duration.isMonthlyOrOngoing
            ? '/month'
            : request.duration.isWeekly
            ? ' total for ${request.duration.label}'
            : '';

        return _CookModalFrame(
          icon: Icons.handshake_outlined,
          title: 'Confirm Regular Cook hire?',
          body: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text(
                'You are hiring ${application.workerName}.',
                style: Theme.of(dialogContext).textTheme.bodyMedium?.copyWith(
                  color: AppColors.customerTextPrimary,
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 11),
              ServlyGlassSurface(
                level: ServlyGlassLevel.customerCard,
                radius: ServlyCustomerMetrics.cardRadius,
                blur: ServlyCustomerMetrics.cardBlur,
                animateBorder: false,
                padding: const EdgeInsets.fromLTRB(12, 11, 12, 11),
                child: Row(
                  children: <Widget>[
                    const Icon(
                      Icons.payments_outlined,
                      size: 18,
                      color: AppColors.customerPrimary,
                    ),
                    const SizedBox(width: 9),
                    Expanded(
                      child: Text(
                        '${_money(application.workerAsk)}$amountSuffix',
                        style: Theme.of(dialogContext).textTheme.titleMedium
                            ?.copyWith(
                              color: AppColors.customerPrimary,
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                            ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 11),
              Text(
                'Servly hiring fee is Rs 0 during the launch period. You pay the cook directly.',
                style: Theme.of(dialogContext).textTheme.bodySmall?.copyWith(
                  color: AppColors.customerTextSecondary,
                  fontSize: 11.5,
                  height: 1.4,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
          actions: Row(
            children: <Widget>[
              Expanded(
                child: ServlyCustomerSecondaryButton(
                  label: 'Not Yet',
                  onPressed: () => Navigator.pop(dialogContext, false),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: ServlyCustomerPrimaryButton(
                  label: 'Confirm Hire',
                  icon: Icons.check_rounded,
                  height: 52,
                  onPressed: () => Navigator.pop(dialogContext, true),
                ),
              ),
            ],
          ),
        );
      },
    );

    if (confirmed != true || !mounted) return;

    try {
      await _service.acceptApplication(
        requestId: request.id,
        applicationId: application.id,
        customerId: request.customerId,
      );
      _message('Regular Cook hire confirmed.');
    } on CookHireServiceException catch (error) {
      _message(error.message);
    }
  }

  void _bookPaidTrial(
    CookHireRequest request,
    CookHireApplication application,
  ) {
    Navigator.pushNamed(
      context,
      AppRoutes.booking,
      arguments: BookingDraft(
        category: const ServiceCategory(
          id: 'cook',
          name: 'Cook',
          description: 'Home cooking and meal preparation',
          icon: Icons.soup_kitchen_rounded,
        ),
        bookingType: BookingType.scheduled,
        cookPeopleCount: request.peopleCount,
        customerCookOffer: CookPricingRules.minimumMealOffer,
        targetWorkerId: application.workerId,
      ),
    );
  }

  Future<void> _reportIssue(CookHireRequest request) async {
    final customerId = _customerId;
    if (customerId == null || customerId.isEmpty) return;

    const reasons = <String>[
      'Cook did not arrive',
      'Repeated lateness',
      'Work not as agreed',
      'Behaviour issue',
      'Other',
    ];

    final reason = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: AppColors.customerPrimaryDeep.withValues(alpha: 0.16),
      builder: (sheetContext) {
        return SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
            child: ServlyGlassSurface(
              level: ServlyGlassLevel.customerLiquid,
              radius: ServlyCustomerMetrics.liquidRadius,
              blur: ServlyCustomerMetrics.liquidBlur,
              padding: const EdgeInsets.fromLTRB(16, 15, 16, 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Center(
                    child: Container(
                      width: 42,
                      height: 4,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(999),
                        color: AppColors.customerPrimary.withValues(
                          alpha: 0.22,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: <Widget>[
                      Container(
                        width: 42,
                        height: 42,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(14),
                          color: AppColors.error.withValues(alpha: 0.08),
                          border: Border.all(
                            color: AppColors.error.withValues(alpha: 0.14),
                          ),
                        ),
                        child: const Icon(
                          Icons.report_problem_outlined,
                          size: 20,
                          color: AppColors.error,
                        ),
                      ),
                      const SizedBox(width: 11),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(
                              'Report an issue',
                              style: Theme.of(sheetContext)
                                  .textTheme
                                  .titleMedium
                                  ?.copyWith(
                                    color: AppColors.customerTextPrimary,
                                    fontSize: 16,
                                    fontWeight: FontWeight.w800,
                                  ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Choose the reason that best describes the problem.',
                              style: Theme.of(sheetContext).textTheme.bodySmall
                                  ?.copyWith(
                                    color: AppColors.customerTextSecondary,
                                    fontSize: 11.5,
                                    height: 1.35,
                                  ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  ...reasons.map(
                    (value) => Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: ServlyGlassSurface(
                        level: ServlyGlassLevel.customerCard,
                        radius: ServlyCustomerMetrics.cardRadius,
                        blur: ServlyCustomerMetrics.cardBlur,
                        animateBorder: false,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 12,
                        ),
                        onTap: () => Navigator.pop(sheetContext, value),
                        child: Row(
                          children: <Widget>[
                            const Icon(
                              Icons.radio_button_unchecked_rounded,
                              size: 17,
                              color: AppColors.customerPrimary,
                            ),
                            const SizedBox(width: 9),
                            Expanded(
                              child: Text(
                                value,
                                style: Theme.of(sheetContext)
                                    .textTheme
                                    .bodyMedium
                                    ?.copyWith(
                                      color: AppColors.customerTextPrimary,
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w600,
                                    ),
                              ),
                            ),
                            const Icon(
                              Icons.chevron_right_rounded,
                              size: 18,
                              color: AppColors.customerTextSecondary,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 2),
                  ServlyCustomerSecondaryButton(
                    label: 'Cancel',
                    onPressed: () => Navigator.pop(sheetContext),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );

    if (reason == null || !mounted) return;

    try {
      await _service.reportHireIssue(
        requestId: request.id,
        reporterId: customerId,
        reporterRole: 'customer',
        reason: reason,
      );
      _message('Issue reported to Servly.');
    } on CookHireServiceException catch (error) {
      _message(error.message);
    }
  }

  Future<void> _endOrCancel(CookHireRequest request) async {
    final isHired = request.isHired;

    final confirmed = await showDialog<bool>(
      context: context,
      barrierColor: AppColors.customerPrimaryDeep.withValues(alpha: 0.18),
      builder: (dialogContext) {
        return _CookModalFrame(
          icon: isHired ? Icons.stop_circle_outlined : Icons.cancel_outlined,
          title: isHired ? 'End this hire?' : 'Cancel this request?',
          destructive: true,
          body: Text(
            isHired
                ? 'This closes the Regular Cook agreement in Servly.'
                : 'Cooks will no longer be able to apply.',
            style: Theme.of(dialogContext).textTheme.bodyMedium?.copyWith(
              color: AppColors.customerTextSecondary,
              fontSize: 12.5,
              height: 1.45,
              fontWeight: FontWeight.w500,
            ),
          ),
          actions: Row(
            children: <Widget>[
              Expanded(
                child: ServlyCustomerSecondaryButton(
                  label: 'Keep',
                  onPressed: () => Navigator.pop(dialogContext, false),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _CookDestructiveButton(
                  label: isHired ? 'End Hire' : 'Cancel Request',
                  icon: isHired
                      ? Icons.stop_circle_outlined
                      : Icons.cancel_outlined,
                  onPressed: () => Navigator.pop(dialogContext, true),
                ),
              ),
            ],
          ),
        );
      },
    );

    if (confirmed != true) return;

    try {
      if (isHired) {
        await _service.endHire(
          requestId: request.id,
          customerId: request.customerId,
        );
      } else {
        await _service.cancelRequest(
          requestId: request.id,
          customerId: request.customerId,
        );
      }
    } on CookHireServiceException catch (error) {
      _message(error.message);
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

  String _money(num value) {
    final digits = value.round().toString();
    final buffer = StringBuffer();
    for (var i = 0; i < digits.length; i++) {
      if (i > 0 && (digits.length - i) % 3 == 0) buffer.write(',');
      buffer.write(digits[i]);
    }
    return 'Rs $buffer';
  }

  @override
  Widget build(BuildContext context) {
    final customerId = _customerId;
    return Scaffold(
      backgroundColor: AppColors.customerBackground,
      body: ServlyBackground(
        customerStyle: true,
        child: SafeArea(
          child: Column(
            children: <Widget>[
              _Header(onBack: () => Navigator.pop(context)),
              Expanded(
                child: customerId == null || customerId.isEmpty
                    ? const Center(
                        child: Text('Customer account is unavailable.'),
                      )
                    : StreamBuilder<List<CookHireRequest>>(
                        stream: _service.watchCustomerRequests(customerId),
                        builder: (context, snapshot) {
                          final requests =
                              snapshot.data ?? const <CookHireRequest>[];
                          CookHireRequest? current;
                          for (final request in requests) {
                            if (!request.isTerminal) {
                              current = request;
                              break;
                            }
                          }
                          if (current != null) {
                            return _activeRequestView(current);
                          }
                          return _discoveryAndPostView();
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _discoveryAndPostView() {
    return ListView(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(
        ServlyCustomerMetrics.pageHorizontal,
        14,
        ServlyCustomerMetrics.pageHorizontal,
        30,
      ),
      children: <Widget>[
        Text(
          'Hire a Regular Cook',
          style: Theme.of(context).textTheme.headlineSmall?.copyWith(
            color: AppColors.customerTextPrimary,
            fontSize: 24,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.55,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          'Hire for days, weeks, months, or ongoing. You provide the ingredients while the cook provides the cooking skill.',
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
            color: AppColors.customerTextSecondary,
            fontSize: 13,
            height: 1.42,
            fontWeight: FontWeight.w500,
          ),
        ),
        const SizedBox(height: 18),
        Row(
          children: <Widget>[
            Expanded(
              child: _CookModeOption(
                icon: Icons.people_outline_rounded,
                title: 'Browse Cooks',
                subtitle: 'Compare verified profiles',
                selected: _showBrowse,
                onTap: () => setState(() => _showBrowse = true),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _CookModeOption(
                icon: Icons.post_add_rounded,
                title: 'Post Requirement',
                subtitle: 'Let suitable cooks apply',
                selected: !_showBrowse,
                onTap: () => setState(() => _showBrowse = false),
              ),
            ),
          ],
        ),
        const SizedBox(height: 18),
        if (_showBrowse) _browseProfiles() else _requestForm(),
      ],
    );
  }

  Widget _browseProfiles() {
    return StreamBuilder<List<CookHireProfile>>(
      stream: _service.watchAvailableProfiles(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const ServlySkeletonList(
            itemCount: 3,
            padding: EdgeInsets.symmetric(vertical: 10),
            shrinkWrap: true,
            scrollable: false,
          );
        }

        final profiles = snapshot.data ?? const <CookHireProfile>[];

        if (profiles.isEmpty) {
          return Column(
            children: <Widget>[
              const ServlyCustomerInfoCard(
                title: 'No Regular Cook profiles yet',
                body:
                    'Post your requirement and eligible Regular Cook workers can apply.',
                icon: Icons.person_search_outlined,
              ),
              const SizedBox(height: 12),
              ServlyCustomerSecondaryButton(
                label: 'Post Your Requirement',
                icon: Icons.post_add_rounded,
                onPressed: () => setState(() => _showBrowse = false),
              ),
            ],
          );
        }

        return Column(
          children: profiles.map((profile) {
            return Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: _CookProfileCard(
                profile: profile,
                money: _money,
                onInvite: () {
                  setState(() {
                    _targetProfile = profile;
                    _showBrowse = false;
                    if (profile.skills.isNotEmpty) {
                      _preferredSkills
                        ..clear()
                        ..addAll(profile.skills.take(3));
                    }
                  });
                },
              ),
            );
          }).toList(),
        );
      },
    );
  }

  Widget _requestForm() {
    return Column(
      children: <Widget>[
        if (_targetProfile != null) ...<Widget>[
          ServlyCustomerInfoCard(
            title: 'Direct invitation',
            body:
                'You are preparing this requirement for ${_targetProfile!.fullName}.',
            icon: Icons.mail_outline_rounded,
            emphasized: true,
            trailing: IconButton(
              onPressed: () => setState(() => _targetProfile = null),
              icon: const Icon(Icons.close_rounded),
              color: AppColors.customerPrimary,
              tooltip: 'Remove selected cook',
            ),
          ),
          const SizedBox(height: 12),
        ],
        _Card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              const _FieldTitle('Hire duration'),
              const SizedBox(height: 9),
              _CookDropdown<CookHireDuration>(
                value: _duration,
                label: 'Duration',
                icon: Icons.event_repeat_rounded,
                items: CookHireDuration.values,
                itemLabel: (value) => value.label,
                onChanged: (value) {
                  setState(() {
                    _duration = value;
                    _syncMinimumBudget(force: true);
                  });
                },
              ),
              const SizedBox(height: 17),
              const _FieldTitle('Work arrangement'),
              const SizedBox(height: 9),
              Row(
                children: <Widget>[
                  Expanded(
                    child: _CookChoicePill(
                      label: 'Part-Time',
                      icon: Icons.schedule_rounded,
                      selected: _arrangement == CookHireArrangement.partTime,
                      onTap: () => setState(() {
                        _arrangement = CookHireArrangement.partTime;
                        _syncMinimumBudget(force: true);
                      }),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _CookChoicePill(
                      label: 'Full-Time',
                      icon: Icons.work_outline_rounded,
                      selected: _arrangement == CookHireArrangement.fullTime,
                      onTap: () => setState(() {
                        _arrangement = CookHireArrangement.fullTime;
                        _syncMinimumBudget(force: true);
                      }),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 17),
              const _FieldTitle('Working days'),
              Text(_workingDaysHint),
              const SizedBox(height: 9),
              Wrap(
                spacing: 7,
                runSpacing: 7,
                children: CookHireRules.weekdays.map((day) {
                  final selected = _workingDays.contains(day);
                  return _CookChoicePill(
                    label: CookHireRules.weekdayLabel(day),
                    selected: selected,
                    compact: true,
                    onTap: () {
                      setState(() {
                        if (!_selection.toggleDay(day)) {
                          _message('Deselect a day first. $_workingDaysHint');
                        }
                        // Weekday names do not change the approved short-hire floor.
                        if (_selection.requiredDays == null) {
                          _syncMinimumBudget();
                        }
                      });
                    },
                  );
                }).toList(),
              ),
              const SizedBox(height: 17),
              const _FieldTitle('Start date'),
              const SizedBox(height: 9),
              ServlyCustomerSecondaryButton(
                label:
                    '${_startDate.day}/${_startDate.month}/${_startDate.year}',
                icon: Icons.calendar_month_outlined,
                onPressed: _pickStartDate,
              ),
              const SizedBox(height: 17),
              const _FieldTitle('People regularly cooked for'),
              const SizedBox(height: 9),
              _PeopleStepper(
                value: _peopleCount,
                onChanged: (value) => setState(() => _peopleCount = value),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        _Card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              const _FieldTitle('Preferred cooking skills'),
              const SizedBox(height: 9),
              Wrap(
                spacing: 7,
                runSpacing: 7,
                children: CookHireRules.skills.map((skill) {
                  final selected = _preferredSkills.contains(skill);
                  return _CookChoicePill(
                    label: skill,
                    selected: selected,
                    compact: true,
                    onTap: () => setState(() {
                      selected
                          ? _preferredSkills.remove(skill)
                          : _preferredSkills.add(skill);
                    }),
                  );
                }).toList(),
              ),
              const SizedBox(height: 18),
              const _FieldTitle('Standard responsibilities'),
              const SizedBox(height: 9),
              ...CookHireRules.standardResponsibilities.map(
                (value) => Padding(
                  padding: const EdgeInsets.only(bottom: 7),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      const Icon(
                        Icons.check_circle_outline_rounded,
                        color: AppColors.customerPrimary,
                        size: 18,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          value,
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(
                                color: AppColors.customerTextPrimary,
                                fontSize: 12,
                                height: 1.4,
                                fontWeight: FontWeight.w500,
                              ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'General home cleaning, laundry, and unrelated household work are not included.',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: AppColors.customerTextSecondary,
                  fontSize: 11.5,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 16),
              ServlyCustomerGlassField(
                controller: _notesController,
                label: 'Additional notes (optional)',
                hintText:
                    'Meal preferences, household expectations, or timing notes',
                prefixIcon: Icons.notes_rounded,
                minLines: 3,
                maxLines: 4,
                maxLength: 250,
                showCounter: true,
                textCapitalization: TextCapitalization.sentences,
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        _Card(
          emphasized: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              _FieldTitle(
                _duration.isMonthlyOrOngoing
                    ? 'Monthly salary budget'
                    : _duration.isWeekly
                    ? 'Total budget for ${_duration.label}'
                    : 'Total budget for this short hire',
              ),
              const SizedBox(height: 9),
              ServlyCustomerGlassField(
                controller: _budgetController,
                label: 'Your budget (PKR)',
                hintText: 'Enter your offer',
                helperText:
                    'Minimum ${_money(_minimumBudget)}${_duration.isMonthlyOrOngoing
                        ? '/month'
                        : _duration.isWeekly
                        ? ' total for ${_duration.label}'
                        : ''}',
                prefixIcon: Icons.payments_outlined,
                keyboardType: TextInputType.number,
                textInputAction: TextInputAction.done,
                onSubmitted: (_) {
                  if (!_submitting) {
                    _postRequest();
                  }
                },
              ),
              const SizedBox(height: 12),
              Text(
                'The cook may accept your amount or counter higher. Servly hiring fee is Rs 0 during launch.',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: AppColors.customerTextSecondary,
                  fontSize: 11.5,
                  height: 1.4,
                  fontWeight: FontWeight.w500,
                ),
              ),
              const SizedBox(height: 16),
              ServlyCustomerPrimaryButton(
                label: _targetProfile == null
                    ? 'Post Requirement'
                    : 'Send Invitation',
                icon: Icons.send_rounded,
                loading: _submitting,
                enabled: !_submitting && _selection.hasExactDays,
                onPressed: _postRequest,
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _activeRequestView(CookHireRequest request) {
    return ListView(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(
        ServlyCustomerMetrics.pageHorizontal,
        14,
        ServlyCustomerMetrics.pageHorizontal,
        30,
      ),
      children: <Widget>[
        _Card(
          emphasized: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      request.isHired
                          ? 'Regular Cook Hire Active'
                          : 'Requirement Posted',
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        color: AppColors.customerTextPrimary,
                        fontSize: 19,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  ServlyCustomerStatusPill(
                    label: request.status.toUpperCase(),
                    icon: request.isHired
                        ? Icons.check_circle_rounded
                        : Icons.pending_actions_rounded,
                    color: request.isHired
                        ? AppColors.success
                        : AppColors.customerPrimary,
                    emphasized: true,
                  ),
                ],
              ),
              const SizedBox(height: 14),
              _CookInfoRow(
                icon: Icons.event_repeat_rounded,
                label: 'Hire',
                value:
                    '${request.duration.label} - ${request.arrangement.label}',
              ),
              const SizedBox(height: 9),
              _CookInfoRow(
                icon: Icons.calendar_view_week_rounded,
                label: 'Days',
                value: request.workingDays
                    .map(CookHireRules.weekdayLabel)
                    .join(', '),
              ),
              const SizedBox(height: 9),
              _CookInfoRow(
                icon: Icons.people_outline_rounded,
                label: 'People',
                value: '${request.peopleCount}',
              ),
              const SizedBox(height: 9),
              _CookInfoRow(
                icon: Icons.payments_outlined,
                label: 'Budget',
                value:
                    '${_money(request.customerBudget)}${request.duration.isMonthlyOrOngoing
                        ? '/month'
                        : request.duration.isWeekly
                        ? ' total for ${request.duration.label}'
                        : ''}',
                emphasized: true,
              ),
              if (request.agreedAmount != null) ...<Widget>[
                const SizedBox(height: 9),
                _CookInfoRow(
                  icon: Icons.handshake_outlined,
                  label: 'Agreed',
                  value:
                      '${_money(request.agreedAmount!)}${request.duration.isMonthlyOrOngoing
                          ? '/month'
                          : request.duration.isWeekly
                          ? ' total for ${request.duration.label}'
                          : ''}',
                  emphasized: true,
                ),
              ],
              const SizedBox(height: 13),
              Text(
                'Ingredients are provided by the customer. Servly does not deduct salary from the cook.',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: AppColors.customerTextSecondary,
                  fontSize: 11.5,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 14),
              if (request.isHired)
                Row(
                  children: <Widget>[
                    Expanded(
                      child: ServlyCustomerSecondaryButton(
                        label: 'Report Issue',
                        icon: Icons.report_problem_outlined,
                        height: 50,
                        onPressed: () => _reportIssue(request),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _CookDestructiveButton(
                        label: 'End Hire',
                        icon: Icons.stop_circle_outlined,
                        onPressed: () => _endOrCancel(request),
                      ),
                    ),
                  ],
                )
              else
                _CookDestructiveButton(
                  label: 'Cancel Requirement',
                  icon: Icons.cancel_outlined,
                  onPressed: () => _endOrCancel(request),
                ),
            ],
          ),
        ),
        if (!request.isHired) ...<Widget>[
          const SizedBox(height: 22),
          const ServlyCustomerSectionHeader(
            title: 'Cook Applications',
            subtitle:
                'Compare each cook carefully before shortlisting, booking a paid trial, or confirming the hire.',
          ),
          const SizedBox(height: 12),
          StreamBuilder<List<CookHireApplication>>(
            stream: _service.watchApplications(request.id),
            builder: (context, snapshot) {
              final applications =
                  snapshot.data ?? const <CookHireApplication>[];

              if (snapshot.connectionState == ConnectionState.waiting) {
                return const ServlySkeletonList(
                  itemCount: 3,
                  padding: EdgeInsets.symmetric(vertical: 10),
                  shrinkWrap: true,
                  scrollable: false,
                );
              }

              if (applications.isEmpty) {
                return const ServlyCustomerInfoCard(
                  title: 'No applications yet',
                  body:
                      'Eligible Regular Cook workers can apply from Worker mode.',
                  icon: Icons.person_search_outlined,
                );
              }

              return Column(
                children: applications.map((application) {
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: _ApplicationCard(
                      request: request,
                      application: application,
                      money: _money,
                      onShortlist: () async {
                        try {
                          await _service.shortlistApplication(
                            requestId: request.id,
                            applicationId: application.id,
                            customerId: request.customerId,
                          );
                        } on CookHireServiceException catch (error) {
                          _message(error.message);
                        }
                      },
                      onCounter:
                          application.customerTurn &&
                              application.workerAsk > request.customerBudget
                          ? () => _counter(request, application)
                          : null,
                      onTrial: application.isShortlisted
                          ? () => _bookPaidTrial(request, application)
                          : null,
                      onAccept: application.customerTurn
                          ? () => _accept(request, application)
                          : null,
                    ),
                  );
                }).toList(),
              );
            },
          ),
        ],
      ],
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.onBack});

  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    return ServlyCustomerPageHeader(
      title: 'Regular Cook',
      subtitle: 'Longer-term home cooking help',
      onBack: onBack,
    );
  }
}

class _Card extends StatelessWidget {
  const _Card({required this.child, this.emphasized = false});

  final Widget child;
  final bool emphasized;

  @override
  Widget build(BuildContext context) {
    return ServlyGlassSurface(
      level: emphasized
          ? ServlyGlassLevel.customerLiquid
          : ServlyGlassLevel.customerCard,
      radius: emphasized
          ? ServlyCustomerMetrics.optionRadius
          : ServlyCustomerMetrics.cardRadius,
      blur: emphasized
          ? ServlyCustomerMetrics.interactiveBlur
          : ServlyCustomerMetrics.cardBlur,
      animateBorder: emphasized,
      padding: const EdgeInsets.all(15),
      child: child,
    );
  }
}

class _FieldTitle extends StatelessWidget {
  const _FieldTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: Theme.of(context).textTheme.titleSmall?.copyWith(
        color: AppColors.customerTextPrimary,
        fontSize: 15,
        fontWeight: FontWeight.w800,
      ),
    );
  }
}

class _CookModalFrame extends StatelessWidget {
  const _CookModalFrame({
    required this.icon,
    required this.title,
    required this.body,
    required this.actions,
    this.destructive = false,
  });

  final IconData icon;
  final String title;
  final Widget body;
  final Widget actions;
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    final accent = destructive ? AppColors.error : AppColors.customerPrimary;

    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: ServlyGlassSurface(
          level: ServlyGlassLevel.customerLiquid,
          radius: ServlyCustomerMetrics.liquidRadius,
          blur: ServlyCustomerMetrics.liquidBlur,
          padding: const EdgeInsets.fromLTRB(17, 17, 17, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: <Widget>[
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(15),
                      color: accent.withValues(alpha: 0.09),
                      border: Border.all(color: accent.withValues(alpha: 0.15)),
                    ),
                    child: Icon(icon, size: 21, color: accent),
                  ),
                  const SizedBox(width: 11),
                  Expanded(
                    child: Text(
                      title,
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        color: AppColors.customerTextPrimary,
                        fontSize: 18,
                        height: 1.15,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.3,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 15),
              body,
              const SizedBox(height: 17),
              actions,
            ],
          ),
        ),
      ),
    );
  }
}

class _CookModeOption extends StatelessWidget {
  const _CookModeOption({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return AnimatedScale(
      duration: const Duration(milliseconds: 180),
      scale: selected ? 1.012 : 1,
      child: ServlyGlassSurface(
        level: selected
            ? ServlyGlassLevel.customerLiquid
            : ServlyGlassLevel.customerCard,
        radius: ServlyCustomerMetrics.cardRadius,
        blur: selected
            ? ServlyCustomerMetrics.interactiveBlur
            : ServlyCustomerMetrics.cardBlur,
        animateBorder: selected,
        onTap: onTap,
        padding: const EdgeInsets.fromLTRB(11, 12, 11, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            ServlyCustomerIconTile(
              icon: icon,
              selected: selected,
              size: 40,
              iconSize: 19,
              radius: 14,
            ),
            const SizedBox(height: 10),
            Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.titleSmall?.copyWith(
                color: AppColors.customerTextPrimary,
                fontSize: 12.5,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 3),
            Text(
              subtitle,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(
                color: AppColors.customerTextSecondary,
                fontSize: 10.5,
                height: 1.3,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CookChoicePill extends StatelessWidget {
  const _CookChoicePill({
    required this.label,
    required this.selected,
    required this.onTap,
    this.icon,
    this.compact = false,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final IconData? icon;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return AnimatedScale(
      duration: const Duration(milliseconds: 160),
      scale: selected ? 1.015 : 1,
      child: ServlyGlassSurface(
        level: selected
            ? ServlyGlassLevel.customerLiquid
            : ServlyGlassLevel.customerCard,
        radius: ServlyCustomerMetrics.pillRadius,
        blur: selected
            ? ServlyCustomerMetrics.cardBlur
            : ServlyCustomerMetrics.nestedBlur,
        animateBorder: false,
        onTap: onTap,
        padding: EdgeInsets.symmetric(
          horizontal: compact ? 11 : 13,
          vertical: compact ? 8 : 10,
        ),
        child: Row(
          mainAxisAlignment: compact
              ? MainAxisAlignment.start
              : MainAxisAlignment.center,
          mainAxisSize: compact ? MainAxisSize.min : MainAxisSize.max,
          children: <Widget>[
            if (icon != null) ...<Widget>[
              Icon(icon, size: 16, color: AppColors.customerPrimary),
              const SizedBox(width: 6),
            ],
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  color: selected
                      ? AppColors.customerPrimary
                      : AppColors.customerTextSecondary,
                  fontSize: compact ? 10.5 : 12,
                  fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                ),
              ),
            ),
            if (selected) ...<Widget>[
              const SizedBox(width: 5),
              const Icon(
                Icons.check_rounded,
                size: 14,
                color: AppColors.customerPrimary,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _CookDropdown<T> extends StatelessWidget {
  const _CookDropdown({
    required this.value,
    required this.label,
    required this.icon,
    required this.items,
    required this.itemLabel,
    required this.onChanged,
  });

  final T value;
  final String label;
  final IconData icon;
  final List<T> items;
  final String Function(T value) itemLabel;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    return ServlyGlassSurface(
      level: ServlyGlassLevel.customerCard,
      radius: ServlyCustomerMetrics.cardRadius,
      blur: ServlyCustomerMetrics.cardBlur,
      animateBorder: false,
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
      child: DropdownButtonFormField<T>(
        key: ValueKey<T>(value),
        initialValue: value,
        isExpanded: true,
        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
          color: AppColors.customerTextPrimary,
          fontSize: 13.5,
          fontWeight: FontWeight.w700,
        ),
        decoration: InputDecoration(
          labelText: label,
          prefixIcon: Icon(icon, size: 18, color: AppColors.customerPrimary),
          border: InputBorder.none,
          enabledBorder: InputBorder.none,
          focusedBorder: InputBorder.none,
          errorBorder: InputBorder.none,
          focusedErrorBorder: InputBorder.none,
          filled: false,
          labelStyle: const TextStyle(
            color: AppColors.customerTextSecondary,
            fontSize: 11,
            fontWeight: FontWeight.w600,
          ),
          contentPadding: const EdgeInsets.fromLTRB(10, 12, 10, 11),
        ),
        items: items
            .map(
              (item) => DropdownMenuItem<T>(
                value: item,
                child: Text(itemLabel(item)),
              ),
            )
            .toList(),
        onChanged: (next) {
          if (next != null) {
            onChanged(next);
          }
        },
      ),
    );
  }
}

class _PeopleStepper extends StatelessWidget {
  const _PeopleStepper({required this.value, required this.onChanged});

  final int value;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: <Widget>[
        _CookStepButton(
          icon: Icons.remove_rounded,
          enabled: value > 1,
          onPressed: () => onChanged(value - 1),
        ),
        SizedBox(
          width: 104,
          child: Column(
            children: <Widget>[
              Text(
                '$value',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  color: AppColors.customerPrimary,
                  fontSize: 22,
                  fontWeight: FontWeight.w900,
                ),
              ),
              Text(
                value == 1 ? 'person' : 'people',
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: AppColors.customerTextSecondary,
                  fontSize: 10.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
        _CookStepButton(
          icon: Icons.add_rounded,
          onPressed: () => onChanged(value + 1),
        ),
      ],
    );
  }
}

class _CookStepButton extends StatelessWidget {
  const _CookStepButton({
    required this.icon,
    required this.onPressed,
    this.enabled = true,
  });

  final IconData icon;
  final VoidCallback onPressed;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return AnimatedOpacity(
      duration: const Duration(milliseconds: 160),
      opacity: enabled ? 1 : 0.42,
      child: SizedBox(
        width: 44,
        height: 44,
        child: ServlyGlassSurface(
          level: ServlyGlassLevel.customerLiquid,
          radius: ServlyCustomerMetrics.smallRadius,
          blur: ServlyCustomerMetrics.cardBlur,
          animateBorder: false,
          padding: EdgeInsets.zero,
          onTap: enabled ? onPressed : null,
          child: Icon(icon, size: 21, color: AppColors.customerPrimary),
        ),
      ),
    );
  }
}

class _CookInfoRow extends StatelessWidget {
  const _CookInfoRow({
    required this.icon,
    required this.label,
    required this.value,
    this.emphasized = false,
  });

  final IconData icon;
  final String label;
  final String value;
  final bool emphasized;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Icon(icon, size: 17, color: AppColors.customerPrimary),
        const SizedBox(width: 8),
        SizedBox(
          width: 58,
          child: Text(
            label,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: AppColors.customerTextSecondary,
              fontSize: 10.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        Expanded(
          child: Text(
            value,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: emphasized
                  ? AppColors.customerPrimary
                  : AppColors.customerTextPrimary,
              fontSize: emphasized ? 12.5 : 12,
              height: 1.38,
              fontWeight: emphasized ? FontWeight.w800 : FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }
}

class _CookDestructiveButton extends StatelessWidget {
  const _CookDestructiveButton({
    required this.label,
    required this.icon,
    required this.onPressed,
  });

  final String label;
  final IconData icon;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 50,
      child: ServlyGlassSurface(
        level: ServlyGlassLevel.customerCard,
        radius: 18,
        blur: ServlyCustomerMetrics.cardBlur,
        animateBorder: false,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        onTap: onPressed,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            Icon(icon, size: 18, color: AppColors.error),
            const SizedBox(width: 7),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.labelLarge?.copyWith(
                  color: AppColors.error,
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CookCompactAction extends StatelessWidget {
  const _CookCompactAction({
    required this.label,
    required this.icon,
    required this.onPressed,
  });

  final String label;
  final IconData icon;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return ServlyGlassSurface(
      level: ServlyGlassLevel.customerCard,
      radius: ServlyCustomerMetrics.pillRadius,
      blur: ServlyCustomerMetrics.cardBlur,
      animateBorder: false,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      onTap: onPressed,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(icon, size: 16, color: AppColors.customerPrimary),
          const SizedBox(width: 6),
          Text(
            label,
            style: Theme.of(context).textTheme.labelMedium?.copyWith(
              color: AppColors.customerPrimary,
              fontSize: 11,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }
}

class _CookProfileCard extends StatelessWidget {
  const _CookProfileCard({
    required this.profile,
    required this.money,
    required this.onInvite,
  });

  final CookHireProfile profile;
  final String Function(num) money;
  final VoidCallback onInvite;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return _Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              CircleAvatar(
                radius: 26,
                backgroundColor: AppColors.customerGlassBlue,
                backgroundImage:
                    profile.profilePhotoUrl?.trim().isNotEmpty == true
                    ? NetworkImage(profile.profilePhotoUrl!)
                    : null,
                child: profile.profilePhotoUrl?.trim().isNotEmpty == true
                    ? null
                    : const Icon(
                        Icons.person_rounded,
                        color: AppColors.customerPrimary,
                      ),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      profile.fullName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: AppColors.customerTextPrimary,
                        fontSize: 16.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: <Widget>[
                        const Icon(
                          Icons.star_rounded,
                          size: 15,
                          color: AppColors.customerPrimary,
                        ),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            '${profile.ratingAverage.toStringAsFixed(1)} (${profile.reviewCount} reviews) - ${profile.yearsExperience} yrs experience',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: AppColors.customerTextSecondary,
                              fontSize: 11.2,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 7),
              const ServlyCustomerStatusPill(
                label: 'Verified',
                icon: Icons.verified_rounded,
                color: AppColors.success,
              ),
            ],
          ),
          if (profile.skills.isNotEmpty) ...<Widget>[
            const SizedBox(height: 12),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: profile.skills
                  .take(5)
                  .map((skill) => ServlyCustomerStatusPill(label: skill))
                  .toList(),
            ),
          ],
          const SizedBox(height: 11),
          Text(
            '${profile.arrangements.map((value) => value.label).join(' / ')} - ${profile.terms.map((value) => value == 'weekly' ? 'Weekly' : 'Monthly').join(' / ')}',
            style: theme.textTheme.bodySmall?.copyWith(
              color: AppColors.customerTextSecondary,
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 7),
          Text(
            'From ${money(profile.expectedDailyRate)}/day - ${money(profile.expectedMonthlySalary)}/month',
            style: theme.textTheme.titleSmall?.copyWith(
              color: AppColors.customerPrimary,
              fontSize: 15,
              fontWeight: FontWeight.w800,
            ),
          ),
          if (profile.householdExperience.isNotEmpty) ...<Widget>[
            const SizedBox(height: 7),
            Text(
              profile.householdExperience,
              style: theme.textTheme.bodySmall?.copyWith(
                color: AppColors.customerTextSecondary,
                fontSize: 11.5,
                height: 1.4,
              ),
            ),
          ],
          const SizedBox(height: 13),
          ServlyCustomerPrimaryButton(
            label: 'Invite to Requirement',
            icon: Icons.mail_outline_rounded,
            height: 50,
            onPressed: onInvite,
          ),
        ],
      ),
    );
  }
}

class _ApplicationCard extends StatelessWidget {
  const _ApplicationCard({
    required this.request,
    required this.application,
    required this.money,
    required this.onShortlist,
    required this.onCounter,
    required this.onTrial,
    required this.onAccept,
  });

  final CookHireRequest request;
  final CookHireApplication application;
  final String Function(num) money;
  final VoidCallback onShortlist;
  final VoidCallback? onCounter;
  final VoidCallback? onTrial;
  final VoidCallback? onAccept;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return _Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              CircleAvatar(
                radius: 23,
                backgroundColor: AppColors.customerGlassBlue,
                backgroundImage:
                    application.profilePhotoUrl?.trim().isNotEmpty == true
                    ? NetworkImage(application.profilePhotoUrl!)
                    : null,
                child: application.profilePhotoUrl?.trim().isNotEmpty == true
                    ? null
                    : const Icon(
                        Icons.person_rounded,
                        color: AppColors.customerPrimary,
                      ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      application.workerName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: AppColors.customerTextPrimary,
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '${application.ratingAverage.toStringAsFixed(1)} (${application.reviewCount} reviews) - ${application.yearsExperience} yrs experience',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: AppColors.customerTextSecondary,
                        fontSize: 11.2,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              if (application.isShortlisted) ...<Widget>[
                const SizedBox(width: 7),
                const ServlyCustomerStatusPill(
                  label: 'Shortlisted',
                  icon: Icons.bookmark_added_rounded,
                  emphasized: true,
                ),
              ],
            ],
          ),
          if (application.skills.isNotEmpty) ...<Widget>[
            const SizedBox(height: 10),
            Text(
              application.skills.take(5).join(' - '),
              style: theme.textTheme.bodySmall?.copyWith(
                color: AppColors.customerTextSecondary,
                fontSize: 11.5,
                height: 1.35,
              ),
            ),
          ],
          const SizedBox(height: 11),
          Text(
            'Cook amount: ${money(application.workerAsk)}${request.duration.isMonthlyOrOngoing
                ? '/month'
                : request.duration.isWeekly
                ? ' total for ${request.duration.label}'
                : ''}',
            style: theme.textTheme.titleSmall?.copyWith(
              color: AppColors.customerPrimary,
              fontSize: 14.5,
              fontWeight: FontWeight.w800,
            ),
          ),
          if (application.customerCounter != null) ...<Widget>[
            const SizedBox(height: 5),
            Text(
              'Your latest counter: ${money(application.customerCounter!)}',
              style: theme.textTheme.bodySmall?.copyWith(
                color: AppColors.customerTextPrimary,
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
          if (application.workerTurn) ...<Widget>[
            const SizedBox(height: 5),
            Text(
              'Waiting for the cook to accept or counter.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: AppColors.customerTextSecondary,
                fontSize: 11.5,
              ),
            ),
          ],
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: <Widget>[
              if (!application.isShortlisted)
                _CookCompactAction(
                  label: 'Shortlist',
                  icon: Icons.bookmark_add_outlined,
                  onPressed: onShortlist,
                ),
              if (onCounter != null)
                _CookCompactAction(
                  label: 'Counter',
                  icon: Icons.swap_horiz_rounded,
                  onPressed: onCounter!,
                ),
              if (onTrial != null)
                _CookCompactAction(
                  label: 'Book Paid Trial',
                  icon: Icons.restaurant_menu_rounded,
                  onPressed: onTrial!,
                ),
            ],
          ),
          if (onAccept != null) ...<Widget>[
            const SizedBox(height: 10),
            ServlyCustomerPrimaryButton(
              label: 'Confirm Hire',
              icon: Icons.handshake_outlined,
              height: 50,
              onPressed: onAccept!,
            ),
          ],
        ],
      ),
    );
  }
}
