import 'package:flutter/material.dart';

import '../../../../shared/widgets/loading/servly_loading.dart';

import '../../../../core/design_system/design_system.dart';
import '../../../../core/di/service_locator.dart';
import '../../../../shared/widgets/surfaces/servly_background.dart';
import '../../../../shared/widgets/surfaces/servly_glass_surface.dart';
import '../../../../shared/widgets/worker/servly_worker_ui.dart';
import '../../../auth/presentation/controllers/auth_controller.dart';
import '../../../booking/domain/entities/worker_offer.dart';
import '../../data/services/firestore_cook_hire_service.dart';
import '../../domain/cook_hire_rules.dart';
import '../../domain/entities/cook_hire_models.dart';
import 'cook_hire_profile_setup_screen.dart';

class RegularCookWorkerScreen extends StatefulWidget {
  const RegularCookWorkerScreen({super.key});

  @override
  State<RegularCookWorkerScreen> createState() =>
      _RegularCookWorkerScreenState();
}

class _RegularCookWorkerScreenState extends State<RegularCookWorkerScreen> {
  final FirestoreCookHireService _service = FirestoreCookHireService();

  String? get _workerId =>
      serviceLocator<AuthController>().currentUser?.uid.trim();

  String _money(num value) {
    final digits = value.round().toString();
    final buffer = StringBuffer();
    for (var i = 0; i < digits.length; i++) {
      if (i > 0 && (digits.length - i) % 3 == 0) buffer.write(',');
      buffer.write(digits[i]);
    }
    return 'Rs $buffer';
  }

  void _message(String value) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(value), behavior: SnackBarBehavior.floating),
      );
  }

  Future<void> _apply(CookHireRequest request) async {
    final workerId = _workerId;
    final user = serviceLocator<AuthController>().currentUser;
    if (workerId == null || user == null) return;

    final controller = TextEditingController(
      text: request.customerBudget.toString(),
    );

    final amount = await showDialog<int>(
      context: context,
      barrierColor: AppColors.primary.withValues(alpha: 0.12),
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return ServlyWorkerModalFrame(
              icon: Icons.restaurant_menu_rounded,
              title: 'Apply for Regular Cook',
              body: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Text(
                    'Accept the customer budget or enter a higher amount.',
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
                        'Customer budget ${_money(request.customerBudget)}${request.duration.isMonthlyOrOngoing
                            ? '/month'
                            : request.duration.isWeekly
                            ? ' total for ${request.duration.label}'
                            : ''}',
                    icon: Icons.account_balance_wallet_outlined,
                  ),
                  const SizedBox(height: 12),
                  _workerAmountField(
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

    if (amount == null || !mounted) return;

    try {
      await _service.submitWorkerApplication(
        requestId: request.id,
        offer: WorkerOffer(
          id: '',
          workerId: workerId,
          workerName: user.fullName?.trim().isNotEmpty == true
              ? user.fullName!.trim()
              : 'Cook',
          rating: 0,
          reviewCount: 0,
          yearsExperience: user.yearsExperience,
          distanceKm: 0,
          estimatedArrivalMinutes: 0,
          price: amount.toDouble(),
          isVerified: user.verificationStatus == 'approved',
          jobsCompleted: 0,
          profilePhotoUrl: user.profilePhotoUrl,
        ),
      );
      _message('Regular Cook application submitted.');
    } on CookHireServiceException catch (error) {
      _message(error.message);
    }
  }

  Future<void> _respond(
    CookHireApplication application, {
    required bool acceptCounter,
  }) async {
    final workerId = _workerId;
    final customerCounter = application.customerCounter;
    if (workerId == null || customerCounter == null) return;

    int? amount = customerCounter;

    if (!acceptCounter) {
      final controller = TextEditingController(
        text: application.workerAsk.toString(),
      );

      amount = await showDialog<int>(
        context: context,
        barrierColor: AppColors.primary.withValues(alpha: 0.12),
        builder: (dialogContext) {
          return StatefulBuilder(
            builder: (context, setDialogState) {
              return ServlyWorkerModalFrame(
                icon: Icons.swap_horiz_rounded,
                title: 'Counter customer',
                body: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    Text(
                      'Choose an amount between the customer counter and your current ask.',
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
                          '${_money(customerCounter)} to ${_money(application.workerAsk)}',
                      icon: Icons.payments_outlined,
                    ),
                    const SizedBox(height: 12),
                    _workerAmountField(
                      context: dialogContext,
                      controller: controller,
                      hintText: application.workerAsk.toString(),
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
        },
      );

      controller.dispose();
    }

    if (amount == null || !mounted) return;

    try {
      await _service.respondToCustomerCounter(
        requestId: application.requestId,
        workerId: workerId,
        amount: amount,
      );
      _message(acceptCounter ? 'Customer counter accepted.' : 'Counter sent.');
    } on CookHireServiceException catch (error) {
      _message(error.message);
    }
  }

  Future<void> _endHire(CookHireRequest request) async {
    final workerId = _workerId;
    if (workerId == null) return;

    final confirmed = await showDialog<bool>(
      context: context,
      barrierColor: AppColors.primary.withValues(alpha: 0.12),
      builder: (dialogContext) {
        return ServlyWorkerModalFrame(
          icon: Icons.event_busy_outlined,
          title: 'End Regular Cook hire?',
          body: Text(
            'This closes the ongoing Regular Cook agreement in Servly.',
            style: Theme.of(dialogContext).textTheme.bodyMedium?.copyWith(
              color: AppColors.textSecondary,
              fontSize: 12.5,
              height: 1.45,
              fontWeight: FontWeight.w500,
            ),
          ),
          actions: Row(
            children: <Widget>[
              Expanded(
                child: ServlyWorkerSecondaryButton(
                  label: 'Keep Hire',
                  icon: Icons.arrow_back_rounded,
                  onPressed: () => Navigator.pop(dialogContext, false),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: ServlyWorkerDestructiveButton(
                  label: 'End Hire',
                  icon: Icons.close_rounded,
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
      await _service.endHireByWorker(requestId: request.id, workerId: workerId);
      _message('Regular Cook hire ended.');
    } on CookHireServiceException catch (error) {
      _message(error.message);
    }
  }

  Future<void> _reportIssue(CookHireRequest request) async {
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

    final reason = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: AppColors.primary.withValues(alpha: 0.12),
      builder: (sheetContext) {
        return SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
            child: ServlyGlassSurface(
              level: ServlyGlassLevel.liquid,
              radius: ServlyWorkerMetrics.liquidRadius,
              blur: ServlyWorkerMetrics.liquidBlur,
              padding: const EdgeInsets.fromLTRB(15, 14, 15, 15),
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
                        color: AppColors.primary.withValues(alpha: 0.22),
                      ),
                    ),
                  ),
                  const SizedBox(height: 13),
                  Row(
                    children: <Widget>[
                      const ServlyWorkerIconTile(
                        icon: Icons.report_problem_outlined,
                        selected: true,
                        size: 42,
                        iconSize: 20,
                        radius: 14,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Report hire issue',
                          style: Theme.of(sheetContext).textTheme.titleMedium
                              ?.copyWith(
                                color: AppColors.textPrimary,
                                fontSize: 16,
                                fontWeight: FontWeight.w800,
                              ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  ...reasons.map(
                    (value) => Padding(
                      padding: const EdgeInsets.only(bottom: 7),
                      child: ServlyGlassSurface(
                        level: ServlyGlassLevel.card,
                        radius: ServlyWorkerMetrics.compactRadius,
                        blur: ServlyWorkerMetrics.nestedBlur,
                        animateBorder: false,
                        onTap: () => Navigator.pop(sheetContext, value),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 11,
                        ),
                        child: Row(
                          children: <Widget>[
                            const Icon(
                              Icons.chevron_right_rounded,
                              size: 17,
                              color: AppColors.primary,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                value,
                                style: Theme.of(sheetContext)
                                    .textTheme
                                    .bodyMedium
                                    ?.copyWith(
                                      color: AppColors.textPrimary,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                    ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );

    if (reason == null) return;

    try {
      await _service.reportHireIssue(
        requestId: request.id,
        reporterId: workerId,
        reporterRole: 'worker',
        reason: reason,
      );
      _message('Issue reported to Servly.');
    } on CookHireServiceException catch (error) {
      _message(error.message);
    }
  }

  Widget _workerAmountField({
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

  Widget _sectionTitle(
    BuildContext context, {
    required String title,
    required IconData icon,
  }) {
    return Row(
      children: <Widget>[
        ServlyWorkerIconTile(icon: icon, size: 36, iconSize: 17, radius: 12),
        const SizedBox(width: 9),
        Expanded(
          child: Text(
            title,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              color: AppColors.textPrimary,
              fontSize: 15,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
      ],
    );
  }

  Widget _emptyCard(BuildContext context, String message) {
    return ServlyGlassSurface(
      level: ServlyGlassLevel.card,
      radius: ServlyWorkerMetrics.cardRadius,
      blur: ServlyWorkerMetrics.cardBlur,
      animateBorder: false,
      padding: const EdgeInsets.fromLTRB(13, 12, 13, 12),
      child: Row(
        children: <Widget>[
          const ServlyWorkerIconTile(
            icon: Icons.inbox_outlined,
            size: 38,
            iconSize: 18,
            radius: 13,
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Text(
              message,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: AppColors.textSecondary,
                fontSize: 10,
                height: 1.4,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _activeHireCard(BuildContext context, CookHireRequest request) {
    final suffix = request.duration.isMonthlyOrOngoing
        ? '/month'
        : request.duration.isWeekly
        ? ' total for ${request.duration.label}'
        : '';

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
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              const ServlyWorkerIconTile(
                icon: Icons.restaurant_menu_rounded,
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
                      '${request.duration.label} • ${request.arrangement.label}',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        color: AppColors.textPrimary,
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${request.workingDays.map(CookHireRules.weekdayLabel).join(', ')} • ${request.peopleCount} people',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: AppColors.textSecondary,
                        fontSize: 9.5,
                        height: 1.35,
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
          const SizedBox(height: 11),
          ServlyGlassSurface(
            level: ServlyGlassLevel.card,
            radius: ServlyWorkerMetrics.compactRadius,
            blur: ServlyWorkerMetrics.nestedBlur,
            animateBorder: false,
            padding: const EdgeInsets.fromLTRB(11, 10, 11, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Text(
                  'Agreed pay',
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: AppColors.textMuted,
                    fontSize: 8.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${_money(request.agreedAmount ?? request.customerBudget)}$suffix',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    color: AppColors.primary,
                    fontSize: 15,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'Ingredients are provided by the customer. Servly does not deduct your agreed pay.',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: AppColors.textSecondary,
                    fontSize: 9.2,
                    height: 1.38,
                  ),
                ),
              ],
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

  Widget _opportunityCard(BuildContext context, CookHireRequest request) {
    final workerId = _workerId;
    final suffix = request.duration.isMonthlyOrOngoing
        ? '/month'
        : request.duration.isWeekly
        ? ' total for ${request.duration.label}'
        : '';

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
            children: <Widget>[
              Expanded(
                child: Text(
                  '${request.duration.label} • ${request.arrangement.label}',
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    color: AppColors.textPrimary,
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              ServlyWorkerStatusPill(
                label: request.targetWorkerId == workerId
                    ? 'INVITATION'
                    : 'OPEN',
                icon: request.targetWorkerId == workerId
                    ? Icons.mail_outline_rounded
                    : Icons.work_outline_rounded,
                emphasized: request.targetWorkerId == workerId,
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            '${request.workingDays.map(CookHireRules.weekdayLabel).join(', ')} • ${request.peopleCount} people',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: AppColors.textSecondary,
              fontSize: 9.5,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Budget: ${_money(request.customerBudget)}$suffix',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              color: AppColors.primary,
              fontSize: 14,
              fontWeight: FontWeight.w900,
            ),
          ),
          const SizedBox(height: 5),
          Text(
            'Customer provides ingredients. Standard Cook responsibilities only.',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: AppColors.textSecondary,
              fontSize: 9.2,
              height: 1.35,
            ),
          ),
          const SizedBox(height: 10),
          ServlyWorkerPrimaryButton(
            label: request.targetWorkerId == workerId
                ? 'Respond to Invitation'
                : 'Apply',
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
    CookHireApplication application,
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
                  'Your amount: ${_money(application.workerAsk)}',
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
              'Customer counter: ${_money(application.customerCounter!)}',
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
            Row(
              children: <Widget>[
                Expanded(
                  child: ServlyWorkerPrimaryButton(
                    label: 'Accept Counter',
                    icon: Icons.check_rounded,
                    height: 48,
                    onPressed: () => _respond(application, acceptCounter: true),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: ServlyWorkerSecondaryButton(
                    label: 'Counter Higher',
                    icon: Icons.swap_horiz_rounded,
                    height: 48,
                    onPressed: () =>
                        _respond(application, acceptCounter: false),
                  ),
                ),
              ],
            ),
          ],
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
                            'Regular Cook',
                            style: Theme.of(context).textTheme.titleLarge
                                ?.copyWith(
                                  color: AppColors.textPrimary,
                                  fontSize: 20,
                                  fontWeight: FontWeight.w800,
                                ),
                          ),
                          Text(
                            'Manage longer-term Cook opportunities and hires',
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
                child: workerId == null || workerId.isEmpty
                    ? Center(
                        child: _emptyCard(
                          context,
                          'Worker account is unavailable.',
                        ),
                      )
                    : ListView(
                        padding: const EdgeInsets.fromLTRB(20, 10, 20, 28),
                        children: <Widget>[
                          ServlyGlassSurface(
                            level: ServlyGlassLevel.liquid,
                            radius: ServlyWorkerMetrics.optionRadius,
                            blur: ServlyWorkerMetrics.interactiveBlur,
                            animateBorder: false,
                            onTap: () {
                              Navigator.push(
                                context,
                                MaterialPageRoute<void>(
                                  builder: (_) =>
                                      const CookHireProfileSetupScreen(),
                                ),
                              );
                            },
                            padding: const EdgeInsets.fromLTRB(13, 12, 13, 12),
                            child: Row(
                              children: <Widget>[
                                const ServlyWorkerIconTile(
                                  icon: Icons.badge_outlined,
                                  selected: true,
                                  size: 44,
                                  iconSize: 21,
                                  radius: 15,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: <Widget>[
                                      Text(
                                        'Regular Cook Profile',
                                        style: Theme.of(context)
                                            .textTheme
                                            .titleSmall
                                            ?.copyWith(
                                              color: AppColors.textPrimary,
                                              fontSize: 12,
                                              fontWeight: FontWeight.w800,
                                            ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        'Skills, availability, work type and expected pay',
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodySmall
                                            ?.copyWith(
                                              color: AppColors.textSecondary,
                                              fontSize: 9,
                                            ),
                                      ),
                                    ],
                                  ),
                                ),
                                const Icon(
                                  Icons.arrow_forward_ios_rounded,
                                  size: 15,
                                  color: AppColors.primary,
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 18),
                          _sectionTitle(
                            context,
                            title: 'Active Hire',
                            icon: Icons.handshake_outlined,
                          ),
                          const SizedBox(height: 9),
                          StreamBuilder<List<CookHireRequest>>(
                            stream: _service.watchWorkerHires(workerId),
                            builder: (context, snapshot) {
                              final hires =
                                  (snapshot.data ?? const <CookHireRequest>[])
                                      .where((request) => request.isHired)
                                      .toList();

                              if (hires.isEmpty) {
                                return _emptyCard(
                                  context,
                                  'No active Regular Cook hire.',
                                );
                              }

                              return _activeHireCard(context, hires.first);
                            },
                          ),
                          const SizedBox(height: 18),
                          _sectionTitle(
                            context,
                            title: 'Regular Cook Opportunities',
                            icon: Icons.work_outline_rounded,
                          ),
                          const SizedBox(height: 9),
                          StreamBuilder<List<CookHireRequest>>(
                            stream: _service.watchOpenRequestsForWorker(
                              workerId,
                            ),
                            builder: (context, snapshot) {
                              final requests =
                                  snapshot.data ?? const <CookHireRequest>[];

                              if (snapshot.connectionState ==
                                  ConnectionState.waiting) {
                                return const Column(
                                  children: <Widget>[
                                    ServlySkeletonBox(height: 110, radius: 22),
                                    SizedBox(height: 9),
                                    ServlySkeletonBox(height: 110, radius: 22),
                                  ],
                                );
                              }

                              if (requests.isEmpty) {
                                return _emptyCard(
                                  context,
                                  'No matching Regular Cook requirements right now.',
                                );
                              }

                              return Column(
                                children: requests
                                    .map(
                                      (request) => Padding(
                                        padding: const EdgeInsets.only(
                                          bottom: 9,
                                        ),
                                        child: _opportunityCard(
                                          context,
                                          request,
                                        ),
                                      ),
                                    )
                                    .toList(),
                              );
                            },
                          ),
                          const SizedBox(height: 18),
                          _sectionTitle(
                            context,
                            title: 'Applications & Counters',
                            icon: Icons.swap_horiz_rounded,
                          ),
                          const SizedBox(height: 9),
                          StreamBuilder<List<CookHireApplication>>(
                            stream: _service.watchWorkerApplications(workerId),
                            builder: (context, snapshot) {
                              final applications =
                                  snapshot.data ??
                                  const <CookHireApplication>[];

                              if (applications.isEmpty) {
                                return _emptyCard(
                                  context,
                                  'No Regular Cook applications yet.',
                                );
                              }

                              return Column(
                                children: applications
                                    .map(
                                      (application) => Padding(
                                        padding: const EdgeInsets.only(
                                          bottom: 9,
                                        ),
                                        child: _applicationCard(
                                          context,
                                          application,
                                        ),
                                      ),
                                    )
                                    .toList(),
                              );
                            },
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
