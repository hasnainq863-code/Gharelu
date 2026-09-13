import 'package:flutter/material.dart';

import '../../../../shared/widgets/loading/servly_loading.dart';

import '../../../../core/design_system/design_system.dart';
import '../../../../core/di/service_locator.dart';
import '../../../../shared/widgets/surfaces/servly_background.dart';
import '../../../../shared/widgets/surfaces/servly_glass_surface.dart';
import '../../../../shared/widgets/worker/servly_worker_ui.dart';
import '../../../auth/presentation/controllers/auth_controller.dart';
import '../../../booking/domain/driver_pricing_rules.dart';
import '../../data/services/firestore_driver_hire_service.dart';
import '../../domain/driver_hire_rules.dart';
import '../../domain/entities/driver_hire_models.dart';
import 'driver_hire_profile_setup_screen.dart';

class RegularDriverWorkerScreen extends StatefulWidget {
  const RegularDriverWorkerScreen({super.key});

  @override
  State<RegularDriverWorkerScreen> createState() =>
      _RegularDriverWorkerScreenState();
}

class _RegularDriverWorkerScreenState extends State<RegularDriverWorkerScreen> {
  final FirestoreDriverHireService _service = FirestoreDriverHireService();

  String? get _workerId =>
      serviceLocator<AuthController>().currentUser?.uid.trim();

  Future<void> _apply(DriverHireRequest request) async {
    final workerId = _workerId;
    if (workerId == null || workerId.isEmpty) return;

    final controller = TextEditingController(
      text: request.customerBudget.toString(),
    );

    final value = await showDialog<int>(
      context: context,
      barrierColor: AppColors.primary.withValues(alpha: 0.12),
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return ServlyWorkerModalFrame(
              icon: Icons.drive_eta_rounded,
              title: 'Apply for Regular Driver',
              body: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Text(
                    'Enter your amount. It cannot be below the customer budget.',
                    style: Theme.of(dialogContext).textTheme.bodySmall
                        ?.copyWith(
                          color: AppColors.textSecondary,
                          fontSize: 10.5,
                          height: 1.42,
                        ),
                  ),
                  const SizedBox(height: 10),
                  ServlyWorkerStatusPill(
                    label:
                        'Minimum ${DriverPriceFormatter.amount(request.customerBudget)}',
                    icon: Icons.payments_outlined,
                  ),
                  const SizedBox(height: 12),
                  _driverAmountField(
                    context: dialogContext,
                    controller: controller,
                    hintText: request.customerBudget.toString(),
                    onChanged: (_) => setDialogState(() {}),
                  ),
                ],
              ),
              actions: Row(
                children: <Widget>[
                  Expanded(
                    child: ServlyWorkerSecondaryButton(
                      label: 'Cancel',
                      icon: Icons.close_rounded,
                      onPressed: () => Navigator.pop(dialogContext),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: ServlyWorkerPrimaryButton(
                      label: 'Apply',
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
      },
    );

    controller.dispose();

    if (value == null) return;

    try {
      await _service.submitWorkerApplication(
        requestId: request.id,
        workerId: workerId,
        workerAsk: value,
      );
      _message('Application sent.');
    } on DriverHireServiceException catch (error) {
      _message(error.message);
    }
  }

  Future<void> _respond(DriverHireApplication application) async {
    final workerId = _workerId;
    final counter = application.customerCounter;
    if (workerId == null || counter == null) return;

    final controller = TextEditingController(text: counter.toString());

    final response = await showDialog<int>(
      context: context,
      barrierColor: AppColors.primary.withValues(alpha: 0.12),
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return ServlyWorkerModalFrame(
              icon: Icons.swap_horiz_rounded,
              title: 'Respond to customer counter',
              body: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Text(
                    'Respond within the existing Regular Driver negotiation range.',
                    style: Theme.of(dialogContext).textTheme.bodySmall
                        ?.copyWith(
                          color: AppColors.textSecondary,
                          fontSize: 10.5,
                          height: 1.42,
                        ),
                  ),
                  const SizedBox(height: 10),
                  ServlyWorkerStatusPill(
                    label:
                        '${DriverPriceFormatter.amount(counter)} to ${DriverPriceFormatter.amount(application.workerAsk)}',
                    icon: Icons.payments_outlined,
                  ),
                  const SizedBox(height: 12),
                  _driverAmountField(
                    context: dialogContext,
                    controller: controller,
                    hintText: counter.toString(),
                    onChanged: (_) => setDialogState(() {}),
                  ),
                ],
              ),
              actions: Row(
                children: <Widget>[
                  Expanded(
                    child: ServlyWorkerSecondaryButton(
                      label: 'Cancel',
                      icon: Icons.close_rounded,
                      onPressed: () => Navigator.pop(dialogContext),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: ServlyWorkerPrimaryButton(
                      label: 'Send',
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
      },
    );

    controller.dispose();

    if (response == null) return;

    try {
      await _service.respondToCustomerCounter(
        requestId: application.requestId,
        workerId: workerId,
        response: response,
      );
      _message('Response sent.');
    } on DriverHireServiceException catch (error) {
      _message(error.message);
    }
  }

  Future<void> _endHire(DriverHireRequest request) async {
    final workerId = _workerId;
    if (workerId == null) return;
    try {
      await _service.endHireByWorker(requestId: request.id, workerId: workerId);
      _message('Regular Driver hire ended.');
    } on DriverHireServiceException catch (error) {
      _message(error.message);
    }
  }

  Future<void> _reportIssue(DriverHireRequest request) async {
    final workerId = _workerId;
    if (workerId == null) return;

    const reasons = <String>[
      'Payment problem',
      'Responsibilities changed',
      'Working days changed',
      'Unsafe environment',
      'Customer behaviour',
      'Other',
    ];

    String selected = reasons.first;
    final notes = TextEditingController();

    final submit = await showDialog<bool>(
      context: context,
      barrierColor: AppColors.primary.withValues(alpha: 0.12),
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return ServlyWorkerModalFrame(
              icon: Icons.report_problem_outlined,
              title: 'Report hire issue',
              body: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Text(
                    'Choose the issue and add details if they help explain what happened.',
                    style: Theme.of(dialogContext).textTheme.bodySmall
                        ?.copyWith(
                          color: AppColors.textSecondary,
                          fontSize: 10.5,
                          height: 1.42,
                        ),
                  ),
                  const SizedBox(height: 12),
                  ServlyGlassSurface(
                    level: ServlyGlassLevel.card,
                    radius: ServlyWorkerMetrics.compactRadius,
                    blur: ServlyWorkerMetrics.nestedBlur,
                    animateBorder: false,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 11,
                      vertical: 4,
                    ),
                    child: DropdownButtonHideUnderline(
                      child: DropdownButton<String>(
                        value: selected,
                        isExpanded: true,
                        borderRadius: BorderRadius.circular(
                          ServlyWorkerMetrics.compactRadius,
                        ),
                        items: reasons
                            .map(
                              (value) => DropdownMenuItem<String>(
                                value: value,
                                child: Text(value),
                              ),
                            )
                            .toList(),
                        onChanged: (value) {
                          if (value == null) return;
                          setDialogState(() {
                            selected = value;
                          });
                        },
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  ServlyGlassSurface(
                    level: ServlyGlassLevel.card,
                    radius: ServlyWorkerMetrics.compactRadius,
                    blur: ServlyWorkerMetrics.nestedBlur,
                    animateBorder: false,
                    padding: EdgeInsets.zero,
                    child: TextField(
                      controller: notes,
                      maxLength: 300,
                      maxLines: 3,
                      style: Theme.of(dialogContext).textTheme.bodyMedium
                          ?.copyWith(
                            color: AppColors.textPrimary,
                            fontSize: 12,
                          ),
                      decoration: InputDecoration(
                        hintText: 'Details — optional',
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        contentPadding: const EdgeInsets.fromLTRB(
                          12,
                          11,
                          12,
                          8,
                        ),
                        counterStyle: Theme.of(dialogContext)
                            .textTheme
                            .labelSmall
                            ?.copyWith(
                              color: AppColors.textMuted,
                              fontSize: 8.5,
                            ),
                      ),
                    ),
                  ),
                ],
              ),
              actions: Row(
                children: <Widget>[
                  Expanded(
                    child: ServlyWorkerSecondaryButton(
                      label: 'Cancel',
                      icon: Icons.close_rounded,
                      onPressed: () => Navigator.pop(dialogContext, false),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: ServlyWorkerPrimaryButton(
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

    if (submit == true) {
      try {
        await _service.reportHireIssue(
          request: request,
          reporterId: workerId,
          reporterRole: 'worker',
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

  Widget _driverAmountField({
    required BuildContext context,
    required TextEditingController controller,
    required String hintText,
    ValueChanged<String>? onChanged,
  }) {
    return ServlyGlassSurface(
      level: ServlyGlassLevel.card,
      radius: ServlyWorkerMetrics.compactRadius,
      blur: ServlyWorkerMetrics.cardBlur,
      animateBorder: false,
      padding: EdgeInsets.zero,
      child: TextField(
        controller: controller,
        keyboardType: TextInputType.number,
        onChanged: onChanged,
        style: Theme.of(context).textTheme.titleMedium?.copyWith(
          color: AppColors.textPrimary,
          fontSize: 16,
          fontWeight: FontWeight.w800,
        ),
        decoration: InputDecoration(
          prefixText: 'Rs ',
          hintText: hintText,
          border: InputBorder.none,
          enabledBorder: InputBorder.none,
          focusedBorder: InputBorder.none,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 13,
            vertical: 14,
          ),
        ),
      ),
    );
  }

  Widget _emptyState(BuildContext context, String message) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: ServlyGlassSurface(
          level: ServlyGlassLevel.card,
          radius: ServlyWorkerMetrics.cardRadius,
          blur: ServlyWorkerMetrics.cardBlur,
          animateBorder: false,
          padding: const EdgeInsets.fromLTRB(13, 12, 13, 12),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              const ServlyWorkerIconTile(
                icon: Icons.inbox_outlined,
                size: 38,
                iconSize: 18,
                radius: 13,
              ),
              const SizedBox(width: 9),
              Flexible(
                child: Text(
                  message,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: AppColors.textSecondary,
                    fontSize: 10,
                    height: 1.4,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _requestCard(BuildContext context, DriverHireRequest request) {
    return ServlyGlassSurface(
      level: ServlyGlassLevel.card,
      radius: ServlyWorkerMetrics.cardRadius,
      blur: ServlyWorkerMetrics.cardBlur,
      animateBorder: false,
      padding: const EdgeInsets.fromLTRB(13, 13, 13, 13),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              const ServlyWorkerIconTile(
                icon: Icons.drive_eta_rounded,
                size: 42,
                iconSize: 20,
                radius: 14,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      '${request.duration.label} • ${request.arrangement.label}',
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        color: AppColors.textPrimary,
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '${DriverHireRules.vehicleLabel(request.vehicleType)} • ${DriverHireRules.transmissionLabel(request.transmission)}',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: AppColors.textSecondary,
                        fontSize: 9.5,
                      ),
                    ),
                  ],
                ),
              ),
              const ServlyWorkerStatusPill(
                label: 'OPEN',
                icon: Icons.work_outline_rounded,
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            '${request.workingDays.map(DriverHireRules.weekdayLabel).join(', ')} • ${_time(request.dutyStartMinutes)}–${_time(request.dutyEndMinutes)}',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: AppColors.textSecondary,
              fontSize: 9.5,
              height: 1.35,
            ),
          ),
          const SizedBox(height: 7),
          Text(
            'Customer budget: ${DriverPriceFormatter.amount(request.customerBudget)}',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              color: AppColors.primary,
              fontSize: 14,
              fontWeight: FontWeight.w900,
            ),
          ),
          if (request.notes.isNotEmpty) ...<Widget>[
            const SizedBox(height: 7),
            Text(
              request.notes,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: AppColors.textSecondary,
                fontSize: 9.3,
                height: 1.4,
              ),
            ),
          ],
          const SizedBox(height: 10),
          ServlyWorkerPrimaryButton(
            label: 'Apply',
            icon: Icons.send_rounded,
            height: 50,
            onPressed: () => _apply(request),
          ),
        ],
      ),
    );
  }

  Widget _applicationCard(
    BuildContext context,
    DriverHireApplication application,
  ) {
    return ServlyGlassSurface(
      level: application.workerTurn
          ? ServlyGlassLevel.liquid
          : ServlyGlassLevel.card,
      radius: ServlyWorkerMetrics.cardRadius,
      blur: application.workerTurn
          ? ServlyWorkerMetrics.interactiveBlur
          : ServlyWorkerMetrics.cardBlur,
      animateBorder: false,
      padding: const EdgeInsets.fromLTRB(13, 13, 13, 13),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  'Your ask: ${DriverPriceFormatter.amount(application.workerAsk)}',
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    color: AppColors.textPrimary,
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              ServlyWorkerStatusPill(
                label: application.status.toUpperCase(),
                icon: application.workerTurn
                    ? Icons.swap_horiz_rounded
                    : Icons.hourglass_top_rounded,
                emphasized: application.workerTurn,
              ),
            ],
          ),
          if (application.customerCounter != null) ...<Widget>[
            const SizedBox(height: 8),
            Text(
              'Customer counter: ${DriverPriceFormatter.amount(application.customerCounter!)}',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: AppColors.textSecondary,
                fontSize: 10,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
          if (application.workerTurn &&
              application.customerCounter != null) ...<Widget>[
            const SizedBox(height: 10),
            ServlyWorkerPrimaryButton(
              label: 'Respond to Counter',
              icon: Icons.swap_horiz_rounded,
              height: 50,
              onPressed: () => _respond(application),
            ),
          ],
        ],
      ),
    );
  }

  Widget _activeHireCard(BuildContext context, DriverHireRequest request) {
    return ServlyGlassSurface(
      level: ServlyGlassLevel.liquid,
      radius: ServlyWorkerMetrics.optionRadius,
      blur: ServlyWorkerMetrics.interactiveBlur,
      animateBorder: false,
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              const ServlyWorkerIconTile(
                icon: Icons.handshake_outlined,
                selected: true,
                size: 44,
                iconSize: 21,
                radius: 15,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      request.customerName,
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        color: AppColors.textPrimary,
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      request.duration.label,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: AppColors.textSecondary,
                        fontSize: 9.5,
                      ),
                    ),
                  ],
                ),
              ),
              const ServlyWorkerStatusPill(
                label: 'ACTIVE HIRE',
                icon: Icons.check_circle_outline_rounded,
                color: AppColors.success,
                emphasized: true,
              ),
            ],
          ),
          const SizedBox(height: 9),
          Text(
            'Agreed: ${DriverPriceFormatter.amount(request.agreedAmount ?? request.customerBudget)}',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              color: AppColors.primary,
              fontSize: 14,
              fontWeight: FontWeight.w900,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '${request.workingDays.map(DriverHireRules.weekdayLabel).join(', ')} • ${_time(request.dutyStartMinutes)}–${_time(request.dutyEndMinutes)}',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: AppColors.textSecondary,
              fontSize: 9.5,
              height: 1.35,
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: <Widget>[
              Expanded(
                child: ServlyWorkerSecondaryButton(
                  label: 'Report Issue',
                  icon: Icons.report_outlined,
                  height: 48,
                  onPressed: () => _reportIssue(request),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: ServlyWorkerDestructiveButton(
                  label: 'End Hire',
                  icon: Icons.close_rounded,
                  height: 48,
                  onPressed: () => _endHire(request),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final workerId = _workerId;

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: ServlyBackground(
        child: SafeArea(
          child: workerId == null || workerId.isEmpty
              ? _emptyState(context, 'Driver account is unavailable.')
              : DefaultTabController(
                  length: 3,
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
                                    'Regular Driver',
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleLarge
                                        ?.copyWith(
                                          color: AppColors.textPrimary,
                                          fontSize: 20,
                                          fontWeight: FontWeight.w800,
                                        ),
                                  ),
                                  Text(
                                    'Longer-term Driver opportunities and hires',
                                    style: Theme.of(context).textTheme.bodySmall
                                        ?.copyWith(
                                          color: AppColors.textSecondary,
                                          fontSize: 10,
                                        ),
                                  ),
                                ],
                              ),
                            ),
                            ServlyGlassIconButton(
                              icon: Icons.manage_accounts_rounded,
                              tooltip: 'Driver hiring profile',
                              onPressed: () => Navigator.push(
                                context,
                                MaterialPageRoute<void>(
                                  builder: (_) =>
                                      const DriverHireProfileSetupScreen(),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
                        child: ServlyGlassSurface(
                          level: ServlyGlassLevel.card,
                          radius: ServlyWorkerMetrics.compactRadius,
                          blur: ServlyWorkerMetrics.nestedBlur,
                          animateBorder: false,
                          padding: const EdgeInsets.all(4),
                          child: TabBar(
                            indicatorSize: TabBarIndicatorSize.tab,
                            dividerColor: Colors.transparent,
                            labelColor: AppColors.primary,
                            unselectedLabelColor: AppColors.textSecondary,
                            labelStyle: const TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w800,
                            ),
                            indicator: BoxDecoration(
                              borderRadius: BorderRadius.circular(14),
                              color: AppColors.primary.withValues(alpha: 0.10),
                              border: Border.all(
                                color: AppColors.primary.withValues(
                                  alpha: 0.18,
                                ),
                              ),
                            ),
                            tabs: const <Widget>[
                              Tab(text: 'Requirements'),
                              Tab(text: 'Applications'),
                              Tab(text: 'Active Hire'),
                            ],
                          ),
                        ),
                      ),
                      Expanded(
                        child: TabBarView(
                          children: <Widget>[
                            _requirements(workerId),
                            _applications(workerId),
                            _activeHires(workerId),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
        ),
      ),
    );
  }

  Widget _requirements(String workerId) {
    return StreamBuilder<List<DriverHireRequest>>(
      stream: _service.watchOpenRequestsForWorker(workerId),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return ListView(
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 28),
            children: <Widget>[
              ServlySkeletonBox(height: 112, radius: 22),
              const SizedBox(height: 10),
              ServlySkeletonBox(height: 112, radius: 22),
              const SizedBox(height: 10),
              ServlySkeletonBox(height: 112, radius: 22),
            ],
          );
        }

        final requests = snapshot.data ?? const <DriverHireRequest>[];

        if (requests.isEmpty) {
          return _emptyState(context, 'No open Regular Driver requirements.');
        }

        return ListView.separated(
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 28),
          itemCount: requests.length,
          separatorBuilder: (_, _) => const SizedBox(height: 10),
          itemBuilder: (context, index) {
            return _requestCard(context, requests[index]);
          },
        );
      },
    );
  }

  Widget _applications(String workerId) {
    return StreamBuilder<List<DriverHireApplication>>(
      stream: _service.watchWorkerApplications(workerId),
      builder: (context, snapshot) {
        final applications = snapshot.data ?? const <DriverHireApplication>[];

        if (applications.isEmpty) {
          return _emptyState(context, 'No Regular Driver applications yet.');
        }

        return ListView.separated(
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 28),
          itemCount: applications.length,
          separatorBuilder: (_, _) => const SizedBox(height: 10),
          itemBuilder: (context, index) {
            return _applicationCard(context, applications[index]);
          },
        );
      },
    );
  }

  Widget _activeHires(String workerId) {
    return StreamBuilder<List<DriverHireRequest>>(
      stream: _service.watchWorkerHires(workerId),
      builder: (context, snapshot) {
        final hires = snapshot.data ?? const <DriverHireRequest>[];

        if (hires.isEmpty) {
          return _emptyState(context, 'No active Regular Driver hire.');
        }

        return ListView.separated(
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 28),
          itemCount: hires.length,
          separatorBuilder: (_, _) => const SizedBox(height: 10),
          itemBuilder: (context, index) {
            return _activeHireCard(context, hires[index]);
          },
        );
      },
    );
  }

  String _time(int minutes) =>
      TimeOfDay(hour: minutes ~/ 60, minute: minutes % 60).format(context);
}
