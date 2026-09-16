import '../../../../shared/domain/regular_requirement_policy.dart';
import 'package:flutter/material.dart';

import '../../../../shared/widgets/loading/servly_loading.dart';

import '../../../../core/design_system/design_system.dart';
import '../../../../core/di/service_locator.dart';
import '../../../../core/routes/app_routes.dart';
import '../../../../shared/widgets/customer/servly_customer_ui.dart';
import '../../../../shared/widgets/surfaces/servly_background.dart';
import '../../../../shared/widgets/surfaces/servly_glass_surface.dart';
import '../../../auth/presentation/controllers/auth_controller.dart';
import '../../../booking/domain/driver_pricing_rules.dart';
import '../../../booking/domain/entities/booking_draft.dart';
import '../../../booking/domain/entities/booking_type.dart';
import '../../../customer/domain/entities/service_category.dart';
import '../../data/services/firestore_driver_hire_service.dart';
import '../../domain/driver_hire_rules.dart';
import '../../domain/entities/driver_hire_models.dart';

class RegularDriverScreen extends StatefulWidget {
  const RegularDriverScreen({super.key});

  @override
  State<RegularDriverScreen> createState() => _RegularDriverScreenState();
}

class _RegularDriverScreenState extends State<RegularDriverScreen> {
  final FirestoreDriverHireService _service = FirestoreDriverHireService();
  final TextEditingController _budgetController = TextEditingController();
  final TextEditingController _notesController = TextEditingController();

  final _selection = RegularRequirementSelection();
  DriverHireDuration get _duration =>
      DriverHireDurationDetails.tryParse(_selection.duration)!;
  set _duration(DriverHireDuration value) =>
      _selection.changeDuration(value.name);
  DriverHireArrangement get _arrangement =>
      DriverHireArrangementDetails.tryParse(_selection.arrangement)!;
  set _arrangement(DriverHireArrangement value) =>
      _selection.changeArrangement(value.name);
  List<int> get _workingDays => _selection.days;
  final Set<String> _preferredCapabilities = <String>{'local'};
  DateTime _startDate = DateTime.now().add(const Duration(days: 1));
  TimeOfDay _dutyStart = const TimeOfDay(hour: 8, minute: 0);
  TimeOfDay _dutyEnd = const TimeOfDay(hour: 17, minute: 0);
  String _vehicleType = 'sedan';
  String _transmission = 'automatic';
  bool _showBrowse = true;
  bool _submitting = false;
  DriverHireProfile? _targetProfile;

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

  int get _minimumBudget => DriverHireRules.minimumBudget(
    duration: _duration,
    arrangement: _arrangement,
    workingDayCount: _workingDays.length,
  );

  int _minutes(TimeOfDay value) => value.hour * 60 + value.minute;

  String get _workingDaysHint => _selection.requiredDays == null
      ? 'Choose your working days.'
      : 'Choose exactly ${_selection.requiredDays} working days (${_workingDays.length} selected).';

  void _syncMinimumBudget({bool force = false}) {
    final current = int.tryParse(_budgetController.text.trim());
    if (force || current == null || current < _minimumBudget) {
      _budgetController.text = _minimumBudget.toString();
    }
  }

  Future<void> _pickStartDate() async {
    final now = DateTime.now();
    final selected = await showDatePicker(
      context: context,
      initialDate: _startDate,
      firstDate: DateTime(now.year, now.month, now.day),
      lastDate: now.add(const Duration(days: 365)),
      builder: (pickerContext, child) {
        final theme = Theme.of(pickerContext);

        return Theme(
          data: theme.copyWith(
            colorScheme: theme.colorScheme.copyWith(
              primary: AppColors.customerPrimary,
              onPrimary: Colors.white,
              surface: AppColors.customerBackground,
              onSurface: AppColors.customerTextPrimary,
            ),
          ),
          child: child ?? const SizedBox.shrink(),
        );
      },
    );
    if (selected != null && mounted) setState(() => _startDate = selected);
  }

  Future<void> _pickDutyTime({required bool start}) async {
    final selected = await showTimePicker(
      context: context,
      initialTime: start ? _dutyStart : _dutyEnd,
      builder: (pickerContext, child) {
        final theme = Theme.of(pickerContext);

        return Theme(
          data: theme.copyWith(
            colorScheme: theme.colorScheme.copyWith(
              primary: AppColors.customerPrimary,
              onPrimary: Colors.white,
              surface: AppColors.customerBackground,
              onSurface: AppColors.customerTextPrimary,
            ),
          ),
          child: child ?? const SizedBox.shrink(),
        );
      },
    );
    if (selected != null && mounted) {
      setState(() {
        if (start) {
          _dutyStart = selected;
        } else {
          _dutyEnd = selected;
        }
      });
    }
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
    if (!DriverHireRules.isValidDutyWindow(
      _minutes(_dutyStart),
      _minutes(_dutyEnd),
    )) {
      _message('Duty end time must be later than duty start time.');
      return;
    }
    if (budget == null ||
        !DriverHireRules.isValidCustomerBudget(
          duration: _duration,
          arrangement: _arrangement,
          workingDayCount: _workingDays.length,
          budget: budget,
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
        dutyStartMinutes: _minutes(_dutyStart),
        dutyEndMinutes: _minutes(_dutyEnd),
        startDate: _startDate,
        vehicleType: _vehicleType,
        transmission: _transmission,
        preferredCapabilities: _preferredCapabilities.toList(),
        customerBudget: budget,
        targetWorkerId: _targetProfile?.workerId,
        notes: _notesController.text,
      );
      if (!mounted) return;
      setState(() {
        _targetProfile = null;
        _showBrowse = false;
      });
      _message('Regular Driver requirement posted.');
    } on DriverHireServiceException catch (error) {
      _message(error.message);
    } catch (_) {
      _message('Unable to post this Driver requirement.');
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _counter(
    DriverHireRequest request,
    DriverHireApplication application,
  ) async {
    final controller = TextEditingController(
      text: (application.customerCounter ?? request.customerBudget).toString(),
    );

    final value = await showDialog<int>(
      context: context,
      barrierColor: AppColors.customerPrimary.withValues(alpha: 0.12),
      builder: (dialogContext) {
        return _DriverModalFrame(
          icon: Icons.swap_horiz_rounded,
          title: 'Counter salary / rate',
          body: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text(
                'Negotiate within the existing Regular Driver range.',
                style: Theme.of(dialogContext).textTheme.bodyMedium?.copyWith(
                  color: AppColors.customerTextSecondary,
                  fontSize: 12.5,
                  height: 1.4,
                  fontWeight: FontWeight.w500,
                ),
              ),
              const SizedBox(height: 12),
              ServlyCustomerGlassField(
                controller: controller,
                label: 'Your counter',
                helperText:
                    'Between ${_money(request.customerBudget)} and ${_money(application.workerAsk - 1)}',
                hintText: 'Enter amount',
                prefixIcon: Icons.payments_outlined,
                keyboardType: TextInputType.number,
                textInputAction: TextInputAction.done,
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

    if (value == null) return;

    try {
      await _service.counterApplication(
        requestId: request.id,
        applicationId: application.id,
        customerId: request.customerId,
        counter: value,
      );
      _message('Counter sent to ${application.workerName}.');
    } on DriverHireServiceException catch (error) {
      _message(error.message);
    }
  }

  Future<void> _accept(
    DriverHireRequest request,
    DriverHireApplication application,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      barrierColor: AppColors.customerPrimary.withValues(alpha: 0.12),
      builder: (dialogContext) {
        return _DriverModalFrame(
          icon: Icons.handshake_outlined,
          title: 'Confirm Regular Driver',
          body: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text(
                'Hire ${application.workerName} at ${_money(application.workerAsk)}?',
                style: Theme.of(dialogContext).textTheme.titleMedium?.copyWith(
                  color: AppColors.customerTextPrimary,
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 11),
              const ServlyCustomerInfoCard(
                title: 'Direct Driver payment',
                body:
                    'The customer pays the Driver directly. Servly is the facilitator, not the employer.',
                icon: Icons.payments_outlined,
              ),
            ],
          ),
          actions: Row(
            children: <Widget>[
              Expanded(
                child: ServlyCustomerSecondaryButton(
                  label: 'Back',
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

    if (confirmed != true) return;

    try {
      await _service.acceptApplication(
        requestId: request.id,
        applicationId: application.id,
        customerId: request.customerId,
      );
      _message('Regular Driver hire confirmed.');
    } on DriverHireServiceException catch (error) {
      _message(error.message);
    }
  }

  void _bookPaidTrial(
    DriverHireRequest request,
    DriverHireApplication application,
  ) {
    Navigator.pushNamed(
      context,
      AppRoutes.booking,
      arguments: BookingDraft(
        category: const ServiceCategory(
          id: 'driver',
          name: 'Driver',
          description: 'Professional driver for your vehicle',
          icon: Icons.drive_eta_rounded,
        ),
        bookingType: BookingType.scheduled,
        scheduledAt: request.startDate,
        description:
            'Paid 2-hour Driver trial for ${application.workerName}. Customer provides the vehicle. This Scheduled Driver trial is payable even if no Regular Driver hire follows.',
        driverTripType: 'local',
        driverVehicleType: request.vehicleType,
        driverTransmission: request.transmission,
        driverDurationHours: 2,
        customerDriverOffer: DriverPricingRules.localMinimumForHours(2),
        targetWorkerId: application.workerId,
      ),
    );
  }

  Future<void> _endOrCancel(DriverHireRequest request) async {
    try {
      if (request.isHired) {
        await _service.endHire(
          requestId: request.id,
          customerId: request.customerId,
        );
        _message('Regular Driver hire ended.');
      } else {
        await _service.cancelRequest(
          requestId: request.id,
          customerId: request.customerId,
        );
        _message('Driver requirement cancelled.');
      }
    } on DriverHireServiceException catch (error) {
      _message(error.message);
    }
  }

  Future<void> _reportIssue(DriverHireRequest request) async {
    const reasons = <String>[
      'Driver did not arrive',
      'Repeated lateness',
      'Work not as agreed',
      'Unsafe driving',
      'Behaviour issue',
      'Other',
    ];

    String selected = reasons.first;
    final notes = TextEditingController();

    final submitted = await showDialog<bool>(
      context: context,
      barrierColor: AppColors.customerPrimary.withValues(alpha: 0.12),
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (dialogContext, setDialogState) {
            return _DriverModalFrame(
              icon: Icons.report_problem_outlined,
              title: 'Report Driver issue',
              body: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Text(
                    'Choose the issue and add details if they help explain what happened.',
                    style: Theme.of(dialogContext).textTheme.bodyMedium
                        ?.copyWith(
                          color: AppColors.customerTextSecondary,
                          fontSize: 12.5,
                          height: 1.4,
                          fontWeight: FontWeight.w500,
                        ),
                  ),
                  const SizedBox(height: 12),
                  _DriverDialogDropdown<String>(
                    label: 'Issue',
                    icon: Icons.report_outlined,
                    value: selected,
                    values: reasons,
                    text: (value) => value,
                    onChanged: (value) {
                      setDialogState(() => selected = value);
                    },
                  ),
                  const SizedBox(height: 12),
                  ServlyCustomerGlassField(
                    controller: notes,
                    label: 'Details (optional)',
                    hintText: 'Add any useful context',
                    prefixIcon: Icons.notes_rounded,
                    maxLength: 300,
                    maxLines: 3,
                    showCounter: true,
                    textCapitalization: TextCapitalization.sentences,
                  ),
                ],
              ),
              actions: Row(
                children: <Widget>[
                  Expanded(
                    child: ServlyCustomerSecondaryButton(
                      label: 'Cancel',
                      onPressed: () => Navigator.pop(dialogContext, false),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: ServlyCustomerPrimaryButton(
                      label: 'Submit',
                      icon: Icons.send_rounded,
                      height: 52,
                      onPressed: () => Navigator.pop(dialogContext, true),
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );

    if (submitted == true) {
      try {
        await _service.reportHireIssue(
          request: request,
          reporterId: request.customerId,
          reporterRole: 'customer',
          reason: selected,
          details: notes.text,
        );
        _message('Issue reported.');
      } on DriverHireServiceException catch (error) {
        _message(error.message);
      }
    }

    notes.dispose();
  }

  void _message(String value) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(value), behavior: SnackBarBehavior.floating),
      );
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
              ServlyCustomerPageHeader(
                title: 'Regular Driver',
                subtitle: 'Longer-term Driver hiring for your own vehicle',
                onBack: () => Navigator.pop(context),
              ),
              const SizedBox(height: 18),
              Expanded(
                child: customerId == null || customerId.isEmpty
                    ? const Center(
                        child: Text('Customer account is unavailable.'),
                      )
                    : StreamBuilder<List<DriverHireRequest>>(
                        stream: _service.watchCustomerRequests(customerId),
                        builder: (context, snapshot) {
                          final requests =
                              snapshot.data ?? const <DriverHireRequest>[];

                          DriverHireRequest? current;
                          for (final request in requests) {
                            if (request.isOpen || request.isHired) {
                              current = request;
                              break;
                            }
                          }

                          return ListView(
                            keyboardDismissBehavior:
                                ScrollViewKeyboardDismissBehavior.onDrag,
                            physics: const BouncingScrollPhysics(),
                            padding: const EdgeInsets.fromLTRB(20, 0, 20, 30),
                            children: <Widget>[
                              if (current == null)
                                _discoveryAndPostView()
                              else
                                _activeRequestView(current),
                            ],
                          );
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
    final theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Text(
          'Hire a Regular Driver',
          style: theme.textTheme.headlineSmall?.copyWith(
            color: AppColors.customerTextPrimary,
            fontSize: 24,
            height: 1.08,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.6,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          'Hire for days, weeks, months, or ongoing. You provide the vehicle; the Driver provides professional driving.',
          style: theme.textTheme.bodyMedium?.copyWith(
            color: AppColors.customerTextSecondary,
            fontSize: 13,
            height: 1.4,
            fontWeight: FontWeight.w500,
          ),
        ),
        const SizedBox(height: 16),
        Row(
          children: <Widget>[
            Expanded(
              child: _DriverModeOption(
                icon: Icons.person_search_rounded,
                title: 'Browse Drivers',
                subtitle: 'View verified Driver profiles',
                selected: _showBrowse,
                onTap: () => setState(() => _showBrowse = true),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _DriverModeOption(
                icon: Icons.post_add_rounded,
                title: 'Post Requirement',
                subtitle: 'Let eligible Drivers apply',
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
    return StreamBuilder<List<DriverHireProfile>>(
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

        final profiles = snapshot.data ?? const <DriverHireProfile>[];

        if (profiles.isEmpty) {
          return _Card(
            child: Column(
              children: <Widget>[
                const ServlyCustomerIconTile(
                  icon: Icons.person_search_outlined,
                  size: 48,
                  iconSize: 23,
                  radius: 16,
                ),
                const SizedBox(height: 10),
                Text(
                  'No Regular Driver profiles are available yet.',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: AppColors.customerTextPrimary,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  'Post your requirement so eligible Drivers can apply.',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: AppColors.customerTextSecondary,
                    fontSize: 11.5,
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 12),
                ServlyCustomerSecondaryButton(
                  label: 'Post Your Requirement',
                  icon: Icons.post_add_rounded,
                  onPressed: () => setState(() => _showBrowse = false),
                ),
              ],
            ),
          );
        }

        return Column(
          children: profiles
              .map(
                (profile) => Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: _DriverProfileCard(
                    profile: profile,
                    onInvite: () {
                      setState(() {
                        _targetProfile = profile;
                        _showBrowse = false;
                        _preferredCapabilities
                          ..clear()
                          ..addAll(profile.capabilities.take(3));
                      });
                    },
                  ),
                ),
              )
              .toList(),
        );
      },
    );
  }

  Widget _requestForm() {
    final theme = Theme.of(context);

    return Column(
      children: <Widget>[
        if (_targetProfile != null) ...<Widget>[
          ServlyGlassSurface(
            level: ServlyGlassLevel.customerLiquid,
            radius: ServlyCustomerMetrics.cardRadius,
            blur: ServlyCustomerMetrics.interactiveBlur,
            animateBorder: false,
            padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
            child: Row(
              children: <Widget>[
                const ServlyCustomerIconTile(
                  icon: Icons.mail_outline_rounded,
                  size: 38,
                  iconSize: 18,
                  radius: 13,
                  selected: true,
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: Text(
                    'Inviting ${_targetProfile!.fullName}',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: AppColors.customerTextPrimary,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                IconButton(
                  onPressed: () => setState(() => _targetProfile = null),
                  icon: const Icon(Icons.close_rounded),
                  color: AppColors.customerPrimary,
                  tooltip: 'Remove direct invitation',
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
        ],
        _Card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              const _FieldTitle('Hire duration'),
              _DriverDropdown<DriverHireDuration>(
                value: _duration,
                icon: Icons.calendar_view_week_rounded,
                label: 'Duration',
                values: DriverHireDuration.values,
                text: (value) => value.label,
                onChanged: (value) {
                  setState(() {
                    _duration = value;
                    _syncMinimumBudget(force: true);
                  });
                },
              ),
              const SizedBox(height: 16),
              const _FieldTitle('Arrangement'),
              Row(
                children: DriverHireArrangement.values.map((value) {
                  final selected = _arrangement == value;

                  return Expanded(
                    child: Padding(
                      padding: EdgeInsets.only(
                        right: value == DriverHireArrangement.partTime ? 5 : 0,
                        left: value == DriverHireArrangement.fullTime ? 5 : 0,
                      ),
                      child: _DriverChoicePill(
                        label: value.label,
                        selected: selected,
                        onTap: () {
                          setState(() {
                            _arrangement = value;
                            _syncMinimumBudget(force: true);
                          });
                        },
                      ),
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: 16),
              const _FieldTitle('Working days'),
              Text(_workingDaysHint),
              Wrap(
                spacing: 7,
                runSpacing: 7,
                children: DriverHireRules.weekdays.map((day) {
                  return _DriverChoicePill(
                    label: DriverHireRules.weekdayLabel(day),
                    selected: _workingDays.contains(day),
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
              const SizedBox(height: 16),
              const _FieldTitle('Duty time'),
              Row(
                children: <Widget>[
                  Expanded(
                    child: _DriverSelectionButton(
                      icon: Icons.login_rounded,
                      label: 'Start',
                      value: _dutyStart.format(context),
                      onTap: () => _pickDutyTime(start: true),
                    ),
                  ),
                  const SizedBox(width: 9),
                  Expanded(
                    child: _DriverSelectionButton(
                      icon: Icons.logout_rounded,
                      label: 'End',
                      value: _dutyEnd.format(context),
                      onTap: () => _pickDutyTime(start: false),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              const _FieldTitle('Customer vehicle'),
              Row(
                children: <Widget>[
                  Expanded(
                    child: _DriverDropdown<String>(
                      value: _vehicleType,
                      icon: Icons.directions_car_outlined,
                      label: 'Vehicle',
                      values: DriverHireRules.vehicleTypes,
                      text: DriverHireRules.vehicleLabel,
                      onChanged: (value) {
                        setState(() => _vehicleType = value);
                      },
                    ),
                  ),
                  const SizedBox(width: 9),
                  Expanded(
                    child: _DriverDropdown<String>(
                      value: _transmission,
                      icon: Icons.settings_suggest_outlined,
                      label: 'Transmission',
                      values: DriverHireRules.transmissions,
                      text: DriverHireRules.transmissionLabel,
                      onChanged: (value) {
                        setState(() => _transmission = value);
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              const _FieldTitle('Preferred capabilities'),
              Wrap(
                spacing: 7,
                runSpacing: 7,
                children: DriverHireRules.capabilities.map((value) {
                  return _DriverChoicePill(
                    label: _capabilityLabel(value),
                    selected: _preferredCapabilities.contains(value),
                    compact: true,
                    onTap: () {
                      setState(() {
                        _preferredCapabilities.contains(value)
                            ? _preferredCapabilities.remove(value)
                            : _preferredCapabilities.add(value);
                      });
                    },
                  );
                }).toList(),
              ),
              const SizedBox(height: 16),
              const _FieldTitle('Start date'),
              _DriverSelectionButton(
                icon: Icons.calendar_month_rounded,
                label: 'Preferred start',
                value: _date(_startDate),
                onTap: _pickStartDate,
              ),
              const SizedBox(height: 16),
              ServlyCustomerGlassField(
                controller: _budgetController,
                label: _duration.isMonthly || _duration.isOngoing
                    ? 'Monthly salary / budget'
                    : 'Total hire budget',
                helperText: 'Minimum ${_money(_minimumBudget)}',
                hintText: 'Enter your budget',
                prefixIcon: Icons.payments_outlined,
                keyboardType: TextInputType.number,
                textInputAction: TextInputAction.next,
              ),
              const SizedBox(height: 12),
              ServlyCustomerGlassField(
                controller: _notesController,
                label: 'Notes (optional)',
                hintText: 'Duty expectations, regular routes, or other details',
                prefixIcon: Icons.notes_rounded,
                maxLength: 300,
                maxLines: 3,
                showCounter: true,
                textCapitalization: TextCapitalization.sentences,
              ),
              const SizedBox(height: 13),
              const ServlyCustomerInfoCard(
                title: 'Your vehicle, your running costs',
                body:
                    'You provide the vehicle and pay fuel, tolls and parking directly.',
                icon: Icons.directions_car_filled_outlined,
              ),
              const SizedBox(height: 15),
              ServlyCustomerPrimaryButton(
                label: _submitting ? 'Posting...' : 'Post Requirement',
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

  Widget _activeRequestView(DriverHireRequest request) {
    final theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        _Card(
          emphasized: request.isHired,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      request.isHired
                          ? 'Regular Driver Hire Active'
                          : 'Requirement Posted',
                      style: theme.textTheme.titleLarge?.copyWith(
                        color: AppColors.customerTextPrimary,
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.3,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  ServlyCustomerStatusPill(
                    label: request.isHired ? 'Hired' : 'Open',
                    icon: request.isHired
                        ? Icons.handshake_rounded
                        : Icons.hourglass_top_rounded,
                    emphasized: true,
                  ),
                ],
              ),
              const SizedBox(height: 13),
              _DriverDetailRow(
                icon: Icons.calendar_view_week_rounded,
                label: 'Hire',
                value:
                    '${request.duration.label} · ${request.arrangement.label}',
              ),
              const SizedBox(height: 8),
              _DriverDetailRow(
                icon: Icons.schedule_rounded,
                label: 'Schedule',
                value:
                    '${request.workingDays.map(DriverHireRules.weekdayLabel).join(', ')} · ${_time(request.dutyStartMinutes)}–${_time(request.dutyEndMinutes)}',
              ),
              const SizedBox(height: 8),
              _DriverDetailRow(
                icon: Icons.directions_car_outlined,
                label: 'Vehicle',
                value:
                    '${DriverHireRules.vehicleLabel(request.vehicleType)} · ${DriverHireRules.transmissionLabel(request.transmission)}',
              ),
              const SizedBox(height: 8),
              _DriverDetailRow(
                icon: Icons.payments_outlined,
                label: request.isHired ? 'Agreed amount' : 'Your budget',
                value: _money(
                  request.isHired
                      ? request.agreedAmount ?? request.customerBudget
                      : request.customerBudget,
                ),
                emphasized: true,
              ),
              const SizedBox(height: 13),
              if (request.isHired)
                Row(
                  children: <Widget>[
                    Expanded(
                      child: ServlyCustomerSecondaryButton(
                        label: 'Report Issue',
                        icon: Icons.report_outlined,
                        onPressed: () => _reportIssue(request),
                      ),
                    ),
                    const SizedBox(width: 9),
                    Expanded(
                      child: _DriverDestructiveButton(
                        label: 'End Hire',
                        icon: Icons.stop_circle_outlined,
                        onPressed: () => _endOrCancel(request),
                      ),
                    ),
                  ],
                )
              else
                _DriverDestructiveButton(
                  label: 'Cancel Requirement',
                  icon: Icons.cancel_outlined,
                  onPressed: () => _endOrCancel(request),
                ),
            ],
          ),
        ),
        if (!request.isHired) ...<Widget>[
          const SizedBox(height: 20),
          const ServlyCustomerSectionHeader(
            title: 'Applicants',
            subtitle:
                'Compare verified Drivers, shortlist, negotiate, or book a paid trial.',
          ),
          const SizedBox(height: 11),
          StreamBuilder<List<DriverHireApplication>>(
            stream: _service.watchApplications(request.id),
            builder: (context, snapshot) {
              final applications =
                  snapshot.data ?? const <DriverHireApplication>[];

              if (applications.isEmpty) {
                return const _Card(
                  child: Padding(
                    padding: EdgeInsets.symmetric(vertical: 8),
                    child: Text(
                      'No Driver applications yet.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: AppColors.customerTextSecondary,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                );
              }

              return Column(
                children: applications
                    .map(
                      (application) => Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: _ApplicationCard(
                          application: application,
                          money: _money,
                          onShortlist: () async {
                            try {
                              await _service.shortlistApplication(
                                requestId: request.id,
                                applicationId: application.id,
                                customerId: request.customerId,
                              );
                            } on DriverHireServiceException catch (error) {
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
                      ),
                    )
                    .toList(),
              );
            },
          ),
        ],
      ],
    );
  }

  String _money(int value) => DriverPriceFormatter.amount(value);
  String _date(DateTime value) => '${value.day}/${value.month}/${value.year}';
  String _time(int minutes) =>
      TimeOfDay(hour: minutes ~/ 60, minute: minutes % 60).format(context);
  String _capabilityLabel(String value) => switch (value) {
    'suv' => 'SUV / 4x4',
    'intercity' => 'Intercity',
    'motorway' => 'Motorway',
    'night' => 'Night driving',
    'local' => 'Local city',
    'manual' => 'Manual',
    'automatic' => 'Automatic',
    'sedan' => 'Sedan',
    'hatchback' => 'Hatchback',
    'van' => 'Van',
    _ => value,
  };
}

class _DriverModalFrame extends StatelessWidget {
  const _DriverModalFrame({
    required this.icon,
    required this.title,
    required this.body,
    required this.actions,
  });

  final IconData icon;
  final String title;
  final Widget body;
  final Widget actions;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final maxHeight = MediaQuery.sizeOf(context).height * 0.82;

    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: 460, maxHeight: maxHeight),
        child: ServlyGlassSurface(
          level: ServlyGlassLevel.customerLiquid,
          radius: ServlyCustomerMetrics.liquidRadius,
          blur: ServlyCustomerMetrics.liquidBlur,
          padding: const EdgeInsets.fromLTRB(17, 17, 17, 16),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    ServlyCustomerIconTile(
                      icon: icon,
                      selected: true,
                      size: 44,
                      iconSize: 21,
                      radius: 15,
                    ),
                    const SizedBox(width: 11),
                    Expanded(
                      child: Text(
                        title,
                        style: theme.textTheme.titleLarge?.copyWith(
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
      ),
    );
  }
}

class _DriverDialogDropdown<T> extends StatelessWidget {
  const _DriverDialogDropdown({
    required this.label,
    required this.icon,
    required this.value,
    required this.values,
    required this.text,
    required this.onChanged,
  });

  final String label;
  final IconData icon;
  final T value;
  final List<T> values;
  final String Function(T value) text;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          label,
          style: theme.textTheme.labelLarge?.copyWith(
            color: AppColors.customerTextPrimary,
            fontSize: 12.5,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 7),
        ServlyGlassSurface(
          level: ServlyGlassLevel.customerCard,
          radius: ServlyCustomerMetrics.cardRadius,
          blur: ServlyCustomerMetrics.cardBlur,
          animateBorder: false,
          padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
          child: Row(
            children: <Widget>[
              Icon(icon, size: 19, color: AppColors.customerPrimary),
              const SizedBox(width: 8),
              Expanded(
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<T>(
                    value: value,
                    isExpanded: true,
                    borderRadius: BorderRadius.circular(
                      ServlyCustomerMetrics.cardRadius,
                    ),
                    icon: const Icon(
                      Icons.expand_more_rounded,
                      color: AppColors.customerPrimary,
                    ),
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: AppColors.customerTextPrimary,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                    ),
                    items: values
                        .map(
                          (item) => DropdownMenuItem<T>(
                            value: item,
                            child: Text(
                              text(item),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        )
                        .toList(),
                    onChanged: (next) {
                      if (next != null) onChanged(next);
                    },
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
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
      padding: const EdgeInsets.all(16),
      child: child,
    );
  }
}

class _FieldTitle extends StatelessWidget {
  const _FieldTitle(this.value);

  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
        value,
        style: Theme.of(context).textTheme.titleSmall?.copyWith(
          color: AppColors.customerTextPrimary,
          fontSize: 14,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}

class _DriverModeOption extends StatelessWidget {
  const _DriverModeOption({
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
      duration: AppAnimations.fast,
      scale: selected ? 1.01 : 1,
      child: ServlyGlassSurface(
        level: selected
            ? ServlyGlassLevel.customerLiquid
            : ServlyGlassLevel.customerCard,
        radius: ServlyCustomerMetrics.optionRadius,
        blur: selected
            ? ServlyCustomerMetrics.interactiveBlur
            : ServlyCustomerMetrics.cardBlur,
        animateBorder: selected,
        onTap: onTap,
        padding: const EdgeInsets.fromLTRB(12, 13, 12, 12),
        child: Column(
          children: <Widget>[
            ServlyCustomerIconTile(
              icon: icon,
              selected: selected,
              size: 44,
              iconSize: 21,
              radius: 15,
            ),
            const SizedBox(height: 9),
            Text(
              title,
              textAlign: TextAlign.center,
              style: theme.textTheme.titleSmall?.copyWith(
                color: AppColors.customerTextPrimary,
                fontSize: 13,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 3),
            Text(
              subtitle,
              textAlign: TextAlign.center,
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

class _DriverChoicePill extends StatelessWidget {
  const _DriverChoicePill({
    required this.label,
    required this.selected,
    required this.onTap,
    this.compact = false,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return ServlyGlassSurface(
      level: selected
          ? ServlyGlassLevel.customerLiquid
          : ServlyGlassLevel.customerCard,
      radius: ServlyCustomerMetrics.pillRadius,
      blur: selected
          ? ServlyCustomerMetrics.interactiveBlur
          : ServlyCustomerMetrics.cardBlur,
      animateBorder: false,
      onTap: onTap,
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 10 : 13,
        vertical: compact ? 8 : 10,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: <Widget>[
          if (selected) ...<Widget>[
            const Icon(
              Icons.check_rounded,
              size: 14,
              color: AppColors.customerPrimary,
            ),
            const SizedBox(width: 4),
          ],
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelMedium?.copyWith(
                color: selected
                    ? AppColors.customerPrimary
                    : AppColors.customerTextPrimary,
                fontSize: compact ? 10.5 : 12,
                fontWeight: selected ? FontWeight.w800 : FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DriverDropdown<T> extends StatelessWidget {
  const _DriverDropdown({
    required this.value,
    required this.icon,
    required this.label,
    required this.values,
    required this.text,
    required this.onChanged,
  });

  final T value;
  final IconData icon;
  final String label;
  final List<T> values;
  final String Function(T value) text;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return ServlyGlassSurface(
      level: ServlyGlassLevel.customerCard,
      radius: ServlyCustomerMetrics.cardRadius,
      blur: ServlyCustomerMetrics.cardBlur,
      animateBorder: false,
      padding: const EdgeInsets.fromLTRB(11, 8, 8, 8),
      child: Row(
        children: <Widget>[
          Icon(icon, size: 18, color: AppColors.customerPrimary),
          const SizedBox(width: 8),
          Expanded(
            child: DropdownButtonHideUnderline(
              child: DropdownButton<T>(
                value: value,
                isExpanded: true,
                borderRadius: BorderRadius.circular(
                  ServlyCustomerMetrics.cardRadius,
                ),
                icon: const Icon(
                  Icons.expand_more_rounded,
                  color: AppColors.customerPrimary,
                ),
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: AppColors.customerTextPrimary,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                ),
                items: values
                    .map(
                      (item) => DropdownMenuItem<T>(
                        value: item,
                        child: Text(
                          text(item),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    )
                    .toList(),
                onChanged: (next) {
                  if (next != null) onChanged(next);
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DriverSelectionButton extends StatelessWidget {
  const _DriverSelectionButton({
    required this.icon,
    required this.label,
    required this.value,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final String value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return ServlyGlassSurface(
      level: ServlyGlassLevel.customerCard,
      radius: ServlyCustomerMetrics.cardRadius,
      blur: ServlyCustomerMetrics.cardBlur,
      animateBorder: false,
      onTap: onTap,
      padding: const EdgeInsets.fromLTRB(11, 10, 10, 10),
      child: Row(
        children: <Widget>[
          Icon(icon, size: 18, color: AppColors.customerPrimary),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  label,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: AppColors.customerTextSecondary,
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: AppColors.customerTextPrimary,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
          ),
          const Icon(
            Icons.chevron_right_rounded,
            size: 18,
            color: AppColors.customerPrimary,
          ),
        ],
      ),
    );
  }
}

class _DriverDetailRow extends StatelessWidget {
  const _DriverDetailRow({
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
    final theme = Theme.of(context);

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Icon(
          icon,
          size: 17,
          color: emphasized
              ? AppColors.customerPrimary
              : AppColors.customerTextSecondary,
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                label,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: AppColors.customerTextSecondary,
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 1),
              Text(
                value,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: emphasized
                      ? AppColors.customerPrimary
                      : AppColors.customerTextPrimary,
                  fontSize: emphasized ? 13.5 : 12.2,
                  height: 1.35,
                  fontWeight: emphasized ? FontWeight.w800 : FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _DriverDestructiveButton extends StatelessWidget {
  const _DriverDestructiveButton({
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
      height: 52,
      child: ServlyGlassSurface(
        level: ServlyGlassLevel.customerCard,
        radius: 18,
        blur: ServlyCustomerMetrics.cardBlur,
        animateBorder: false,
        onTap: onPressed,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            Icon(icon, size: 18, color: AppColors.error),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: AppColors.error,
                  fontSize: 12.5,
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

class _DriverCompactAction extends StatelessWidget {
  const _DriverCompactAction({
    required this.label,
    required this.icon,
    required this.onTap,
    this.primary = false,
  });

  final String label;
  final IconData icon;
  final VoidCallback onTap;
  final bool primary;

  @override
  Widget build(BuildContext context) {
    final child = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(
            icon,
            size: 15,
            color: primary ? Colors.white : AppColors.customerPrimary,
          ),
          const SizedBox(width: 5),
          Text(
            label,
            style: TextStyle(
              color: primary ? Colors.white : AppColors.customerPrimary,
              fontSize: 11,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );

    if (primary) {
      return GestureDetector(
        onTap: onTap,
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(
              ServlyCustomerMetrics.pillRadius,
            ),
            gradient: AppGradients.customerButton,
            boxShadow: AppShadows.customerGlow,
            border: Border.all(color: Colors.white.withValues(alpha: 0.72)),
          ),
          child: child,
        ),
      );
    }

    return ServlyGlassSurface(
      level: ServlyGlassLevel.customerCard,
      radius: ServlyCustomerMetrics.pillRadius,
      blur: ServlyCustomerMetrics.cardBlur,
      animateBorder: false,
      onTap: onTap,
      padding: EdgeInsets.zero,
      child: child,
    );
  }
}

class _DriverMetaPill extends StatelessWidget {
  const _DriverMetaPill({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return ServlyCustomerStatusPill(label: label);
  }
}

class _DriverProfileCard extends StatelessWidget {
  const _DriverProfileCard({required this.profile, required this.onInvite});

  final DriverHireProfile profile;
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
                radius: 25,
                backgroundColor: AppColors.customerPrimary.withValues(
                  alpha: 0.09,
                ),
                backgroundImage: profile.profilePhotoUrl?.isNotEmpty == true
                    ? NetworkImage(profile.profilePhotoUrl!)
                    : null,
                child: profile.profilePhotoUrl?.isNotEmpty == true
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
                      profile.fullName,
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
                      '★ ${profile.ratingAverage.toStringAsFixed(1)} · ${profile.reviewCount} reviews · ${profile.yearsExperience} yrs',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: AppColors.customerTextSecondary,
                        fontSize: 11.2,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 9),
          const Align(
            alignment: Alignment.centerLeft,
            child: ServlyCustomerStatusPill(
              label: 'Driving Licence Verified',
              icon: Icons.verified_rounded,
              emphasized: true,
            ),
          ),
          if (profile.capabilities.isNotEmpty) ...<Widget>[
            const SizedBox(height: 9),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: profile.capabilities
                  .take(5)
                  .map(
                    (value) => _DriverMetaPill(
                      label: value == 'suv' ? 'SUV / 4x4' : value,
                    ),
                  )
                  .toList(),
            ),
          ],
          const SizedBox(height: 10),
          Text(
            'Daily from ${DriverPriceFormatter.amount(profile.expectedDailyRate)}',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: AppColors.customerTextPrimary,
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            'Monthly from ${DriverPriceFormatter.amount(profile.expectedMonthlySalary)}',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: AppColors.customerPrimary,
              fontSize: 13,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 12),
          ServlyCustomerPrimaryButton(
            label: 'Invite Driver',
            icon: Icons.person_add_alt_1_rounded,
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
    required this.application,
    required this.money,
    required this.onShortlist,
    required this.onCounter,
    required this.onTrial,
    required this.onAccept,
  });

  final DriverHireApplication application;
  final String Function(int) money;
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
            children: <Widget>[
              Expanded(
                child: Text(
                  application.workerName,
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: AppColors.customerTextPrimary,
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              if (application.isShortlisted)
                const ServlyCustomerStatusPill(
                  label: 'Shortlisted',
                  icon: Icons.bookmark_added_rounded,
                  emphasized: true,
                ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            '★ ${application.ratingAverage.toStringAsFixed(1)} · ${application.reviewCount} reviews · ${application.yearsExperience} yrs',
            style: theme.textTheme.bodySmall?.copyWith(
              color: AppColors.customerTextSecondary,
              fontSize: 11.2,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 9),
          Text(
            'Driver ask: ${money(application.workerAsk)}',
            style: theme.textTheme.titleMedium?.copyWith(
              color: AppColors.customerPrimary,
              fontSize: 15,
              fontWeight: FontWeight.w800,
            ),
          ),
          if (application.customerCounter != null) ...<Widget>[
            const SizedBox(height: 3),
            Text(
              'Your latest counter: ${money(application.customerCounter!)}',
              style: theme.textTheme.bodySmall?.copyWith(
                color: AppColors.customerTextSecondary,
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
          const SizedBox(height: 11),
          Wrap(
            spacing: 7,
            runSpacing: 7,
            children: <Widget>[
              if (!application.isShortlisted)
                _DriverCompactAction(
                  label: 'Shortlist',
                  icon: Icons.bookmark_add_outlined,
                  onTap: onShortlist,
                ),
              if (onCounter != null)
                _DriverCompactAction(
                  label: 'Counter',
                  icon: Icons.swap_horiz_rounded,
                  onTap: onCounter!,
                ),
              if (onTrial != null)
                _DriverCompactAction(
                  label: 'Book Paid Trial',
                  icon: Icons.route_rounded,
                  onTap: onTrial!,
                ),
              if (onAccept != null)
                _DriverCompactAction(
                  label: 'Confirm Hire',
                  icon: Icons.check_rounded,
                  primary: true,
                  onTap: onAccept!,
                ),
            ],
          ),
          if (onTrial != null) ...<Widget>[
            const SizedBox(height: 9),
            Text(
              '2-hour Scheduled Driver trial · minimum Rs 1,000 · payable even if you do not hire later.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: AppColors.customerTextSecondary,
                fontSize: 11.2,
                height: 1.4,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
