import 'package:flutter/material.dart';

import '../../../../core/design_system/design_system.dart';
import '../../../../core/di/service_locator.dart';
import '../../../../core/routes/app_routes.dart';
import '../../../../shared/widgets/loading/servly_loading.dart';
import '../../../../shared/widgets/surfaces/servly_background.dart';
import '../../../../shared/widgets/surfaces/servly_glass_surface.dart';
import '../../../auth/presentation/controllers/auth_controller.dart';
import '../../../booking/domain/entities/booking_history_arguments.dart';
import '../../data/services/firestore_financial_service.dart';
import '../../domain/entities/servly_financial_record.dart';
import '../../domain/financial_period.dart';
import '../../domain/financial_summary.dart';

class FinancialOverviewScreen extends StatefulWidget {
  const FinancialOverviewScreen({super.key});

  @override
  State<FinancialOverviewScreen> createState() =>
      _FinancialOverviewScreenState();
}

class _FinancialOverviewScreenState extends State<FinancialOverviewScreen> {
  late final AuthController _authController;
  late final FirestoreFinancialService _financialService;

  FinancialPeriod _period = FinancialPeriod.today;
  FinancialSummary? _summary;
  List<ServlyFinancialRecord> _transactions = const <ServlyFinancialRecord>[];

  bool _loading = true;
  bool _refreshing = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _authController = serviceLocator<AuthController>();
    _financialService = serviceLocator<FirestoreFinancialService>();
    _load();
  }

  Future<void> _load({bool silent = false}) async {
    if (_refreshing) {
      return;
    }

    final user = _authController.currentUser;
    if (user == null) {
      if (mounted) {
        setState(() {
          _loading = false;
          _error = 'Account unavailable.';
        });
      }
      return;
    }

    _refreshing = true;

    if (!silent && _summary == null && mounted) {
      setState(() {
        _loading = true;
        _error = null;
      });
    } else if (mounted) {
      setState(() {});
    }

    try {
      final isWorker = user.isWorkerMode;

      final summaryFuture = isWorker
          ? _financialService.fetchWorkerSummary(
              workerId: user.uid,
              period: _period,
            )
          : _financialService.fetchCustomerSummary(
              customerId: user.uid,
              period: _period,
            );

      final transactionsFuture = isWorker
          ? _financialService.fetchWorkerTransactions(
              workerId: user.uid,
              period: _period,
              limit: 50,
            )
          : _financialService.fetchCustomerTransactions(
              customerId: user.uid,
              period: _period,
              limit: 50,
            );

      final values = await Future.wait<Object>([
        summaryFuture,
        transactionsFuture,
      ]);

      if (!mounted) {
        return;
      }

      setState(() {
        _summary = values[0] as FinancialSummary;
        _transactions = values[1] as List<ServlyFinancialRecord>;
        _error = null;
      });
    } catch (_) {
      if (!mounted) {
        return;
      }

      setState(() {
        _error =
            'Unable to load financial records. Check your connection and try again.';
      });
    } finally {
      _refreshing = false;

      if (mounted) {
        setState(() {
          _loading = false;
        });
      }
    }
  }

  Future<void> _selectPeriod(FinancialPeriod value) async {
    if (_period == value || _refreshing) {
      return;
    }

    setState(() {
      _period = value;
      _summary = null;
      _transactions = const <ServlyFinancialRecord>[];
      _loading = true;
      _error = null;
    });

    await _load();
  }

  void _openRecord(ServlyFinancialRecord record) {
    Navigator.pushNamed(
      context,
      AppRoutes.bookingHistoryDetail,
      arguments: BookingHistoryDetailArguments(bookingId: record.bookingId),
    );
  }

  @override
  Widget build(BuildContext context) {
    final user = _authController.currentUser;
    if (user == null) {
      return const Scaffold(body: Center(child: Text('Account unavailable.')));
    }

    final isWorker = user.isWorkerMode;
    final primary = isWorker
        ? AppColors.customerPrimary
        : AppColors.customerPrimary;
    final textPrimary = isWorker
        ? AppColors.customerTextPrimary
        : AppColors.customerTextPrimary;
    final textSecondary = isWorker
        ? AppColors.customerTextSecondary
        : AppColors.customerTextSecondary;

    final title = isWorker ? 'Earnings' : 'Spending & Receipts';
    final subtitle = isWorker
        ? 'Completed Servly jobs'
        : 'Completed Servly services';
    final summary = _summary;

    return Scaffold(
      backgroundColor: AppColors.customerBackground,
      body: ServlyBackground(
        customerStyle: true,
        child: SafeArea(
          child: Column(
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
                child: Row(
                  children: <Widget>[
                    SizedBox(
                      width: 45,
                      height: 45,
                      child: ServlyGlassSurface(
                        level: isWorker
                            ? ServlyGlassLevel.customerLiquid
                            : ServlyGlassLevel.customerLiquid,
                        radius: 999,
                        blur: 18,
                        animateBorder: false,
                        padding: EdgeInsets.zero,
                        onTap: () => Navigator.maybePop(context),
                        child: Center(
                          child: Icon(
                            Icons.arrow_back_ios_new_rounded,
                            size: 18,
                            color: textPrimary,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 13),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            title,
                            style: Theme.of(context).textTheme.titleLarge
                                ?.copyWith(
                                  color: textPrimary,
                                  fontSize: 20,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: -0.4,
                                ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            subtitle,
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(color: textSecondary, fontSize: 9.5),
                          ),
                        ],
                      ),
                    ),
                    if (_refreshing)
                      ServlyProcessingLabel(
                        label: 'Refreshing...',
                        icon: Icons.sync_rounded,
                        color: primary,
                        compact: true,
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 15),
              Expanded(
                child: RefreshIndicator(
                  color: primary,
                  onRefresh: () => _load(silent: true),
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(
                      parent: BouncingScrollPhysics(),
                    ),
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
                    children: <Widget>[
                      _FinancialPeriodPicker(
                        selected: _period,
                        isWorker: isWorker,
                        onSelected: _selectPeriod,
                      ),
                      const SizedBox(height: 14),
                      if (_loading && summary == null)
                        const _FinancialOverviewSkeleton()
                      else if (summary == null)
                        _FinancialErrorCard(
                          isWorker: isWorker,
                          message:
                              _error ?? 'Financial records are unavailable.',
                          onRetry: _load,
                        )
                      else ...<Widget>[
                        _FinancialHero(isWorker: isWorker, summary: summary),
                        if (_error != null) ...<Widget>[
                          const SizedBox(height: 10),
                          _FinancialErrorCard(
                            isWorker: isWorker,
                            message: _error!,
                            onRetry: () => _load(silent: true),
                          ),
                        ],
                        const SizedBox(height: 17),
                        Text(
                          isWorker ? 'Completed jobs' : 'Completed services',
                          style: Theme.of(context).textTheme.titleMedium
                              ?.copyWith(
                                color: textPrimary,
                                fontSize: 14.5,
                                fontWeight: FontWeight.w800,
                              ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          _transactions.isEmpty
                              ? 'No completed Servly records in this period.'
                              : 'Tap a record to view booking details and its Servly Verified receipt.',
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(
                                color: textSecondary,
                                fontSize: 9.5,
                                height: 1.35,
                              ),
                        ),
                        const SizedBox(height: 9),
                        if (_transactions.isEmpty)
                          _FinancialEmptyCard(isWorker: isWorker)
                        else
                          ..._transactions.map(
                            (record) => Padding(
                              padding: const EdgeInsets.only(bottom: 9),
                              child: _FinancialRecordCard(
                                record: record,
                                isWorker: isWorker,
                                onTap: () => _openRecord(record),
                              ),
                            ),
                          ),
                      ],
                    ],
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

class _FinancialPeriodPicker extends StatelessWidget {
  const _FinancialPeriodPicker({
    required this.selected,
    required this.isWorker,
    required this.onSelected,
  });

  final FinancialPeriod selected;
  final bool isWorker;
  final ValueChanged<FinancialPeriod> onSelected;

  @override
  Widget build(BuildContext context) {
    final primary = isWorker
        ? AppColors.customerPrimary
        : AppColors.customerPrimary;
    final text = isWorker
        ? AppColors.customerTextSecondary
        : AppColors.customerTextSecondary;

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      physics: const BouncingScrollPhysics(),
      child: Row(
        children: FinancialPeriod.values
            .map((period) {
              final active = period == selected;

              return Padding(
                padding: const EdgeInsets.only(right: 7),
                child: ServlyGlassSurface(
                  level: active
                      ? isWorker
                            ? ServlyGlassLevel.customerLiquid
                            : ServlyGlassLevel.customerLiquid
                      : isWorker
                      ? ServlyGlassLevel.customerCard
                      : ServlyGlassLevel.customerCard,
                  radius: 999,
                  blur: 14,
                  animateBorder: false,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  onTap: () => onSelected(period),
                  child: Text(
                    period.label,
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: active ? primary : text,
                      fontSize: 9.5,
                      fontWeight: active ? FontWeight.w800 : FontWeight.w600,
                    ),
                  ),
                ),
              );
            })
            .toList(growable: false),
      ),
    );
  }
}

class _FinancialHero extends StatelessWidget {
  const _FinancialHero({required this.isWorker, required this.summary});

  final bool isWorker;
  final FinancialSummary summary;

  @override
  Widget build(BuildContext context) {
    final primary = isWorker
        ? AppColors.customerPrimary
        : AppColors.customerPrimary;
    final textSecondary = isWorker
        ? AppColors.customerTextSecondary
        : AppColors.customerTextSecondary;

    return ServlyGlassSurface(
      level: isWorker
          ? ServlyGlassLevel.customerLiquid
          : ServlyGlassLevel.customerLiquid,
      radius: 28,
      blur: 28,
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 15),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: AppGradients.customerButton,
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.78),
                  ),
                  boxShadow: AppShadows.customerGlow,
                ),
                child: Icon(
                  isWorker
                      ? Icons.account_balance_wallet_outlined
                      : Icons.receipt_long_outlined,
                  color: Colors.white,
                  size: 23,
                ),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      isWorker
                          ? 'Completed Earnings'
                          : 'Completed Service Spend',
                      style: Theme.of(context).textTheme.labelLarge?.copyWith(
                        color: textSecondary,
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      ServlyFinancialRecord.formatPkr(
                        summary.completedServiceValuePkr,
                      ),
                      style: Theme.of(context).textTheme.headlineSmall
                          ?.copyWith(
                            color: primary,
                            fontSize: 25,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.5,
                          ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 13),
          Text(
            isWorker
                ? 'Value of completed Servly jobs. Cash settlement is not independently verified by Servly.'
                : 'Agreed value of completed Servly services. Cash settlement is not independently verified by Servly.',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: textSecondary,
              fontSize: 9.2,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 13),
          Row(
            children: <Widget>[
              Expanded(
                child: _FinancialMetric(
                  isWorker: isWorker,
                  label: 'Completed',
                  value: '${summary.completedBookingCount}',
                  icon: Icons.task_alt_rounded,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _FinancialMetric(
                  isWorker: isWorker,
                  label: 'Average',
                  value: ServlyFinancialRecord.formatPkr(
                    summary.averageBookingValuePkr,
                  ),
                  icon: Icons.analytics_outlined,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _FinancialMetric extends StatelessWidget {
  const _FinancialMetric({
    required this.isWorker,
    required this.label,
    required this.value,
    required this.icon,
  });

  final bool isWorker;
  final String label;
  final String value;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final primary = isWorker
        ? AppColors.customerPrimary
        : AppColors.customerPrimary;
    final textPrimary = isWorker
        ? AppColors.customerTextPrimary
        : AppColors.customerTextPrimary;
    final textSecondary = isWorker
        ? AppColors.customerTextSecondary
        : AppColors.customerTextSecondary;

    return ServlyGlassSurface(
      level: isWorker
          ? ServlyGlassLevel.customerCard
          : ServlyGlassLevel.customerCard,
      radius: 17,
      blur: 14,
      animateBorder: false,
      padding: const EdgeInsets.fromLTRB(11, 10, 11, 10),
      child: Row(
        children: <Widget>[
          Icon(icon, size: 16, color: primary),
          const SizedBox(width: 7),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.labelLarge?.copyWith(
                    color: textPrimary,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 1),
                Text(
                  label,
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: textSecondary,
                    fontSize: 8.2,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _FinancialRecordCard extends StatelessWidget {
  const _FinancialRecordCard({
    required this.record,
    required this.isWorker,
    required this.onTap,
  });

  final ServlyFinancialRecord record;
  final bool isWorker;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final primary = isWorker
        ? AppColors.customerPrimary
        : AppColors.customerPrimary;
    final textPrimary = isWorker
        ? AppColors.customerTextPrimary
        : AppColors.customerTextPrimary;
    final textSecondary = isWorker
        ? AppColors.customerTextSecondary
        : AppColors.customerTextSecondary;

    final wall = PakistanBusinessTime.wallClockFromUtc(record.completedAt);

    return ServlyGlassSurface(
      level: isWorker
          ? ServlyGlassLevel.customerCard
          : ServlyGlassLevel.customerCard,
      radius: 19,
      blur: 17,
      animateBorder: false,
      padding: const EdgeInsets.fromLTRB(12, 11, 11, 11),
      onTap: onTap,
      child: Row(
        children: <Widget>[
          Container(
            width: 39,
            height: 39,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: primary.withValues(alpha: 0.08),
            ),
            child: Icon(Icons.receipt_long_outlined, size: 18, color: primary),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  record.serviceName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    color: textPrimary,
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${wall.day.toString().padLeft(2, '0')}/'
                  '${wall.month.toString().padLeft(2, '0')}/'
                  '${wall.year} · ${record.receiptId}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: textSecondary,
                    fontSize: 8.3,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: <Widget>[
              Text(
                ServlyFinancialRecord.formatPkr(record.amountPkr),
                style: Theme.of(context).textTheme.labelLarge?.copyWith(
                  color: primary,
                  fontSize: 10.8,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 3),
              Icon(Icons.chevron_right_rounded, size: 17, color: textSecondary),
            ],
          ),
        ],
      ),
    );
  }
}

class _FinancialEmptyCard extends StatelessWidget {
  const _FinancialEmptyCard({required this.isWorker});

  final bool isWorker;

  @override
  Widget build(BuildContext context) {
    final primary = isWorker
        ? AppColors.customerPrimary
        : AppColors.customerPrimary;
    final text = isWorker
        ? AppColors.customerTextSecondary
        : AppColors.customerTextSecondary;

    return ServlyGlassSurface(
      level: isWorker
          ? ServlyGlassLevel.customerCard
          : ServlyGlassLevel.customerCard,
      radius: 19,
      blur: 17,
      animateBorder: false,
      padding: const EdgeInsets.all(15),
      child: Row(
        children: <Widget>[
          Icon(Icons.inbox_outlined, size: 20, color: primary),
          const SizedBox(width: 9),
          Expanded(
            child: Text(
              'Completed bookings will appear here after the service is finished.',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: text,
                fontSize: 9.5,
                height: 1.35,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _FinancialErrorCard extends StatelessWidget {
  const _FinancialErrorCard({
    required this.isWorker,
    required this.message,
    required this.onRetry,
  });

  final bool isWorker;
  final String message;
  final Future<void> Function() onRetry;

  @override
  Widget build(BuildContext context) {
    final primary = isWorker
        ? AppColors.customerPrimary
        : AppColors.customerPrimary;
    final text = isWorker
        ? AppColors.customerTextSecondary
        : AppColors.customerTextSecondary;

    return ServlyGlassSurface(
      level: isWorker
          ? ServlyGlassLevel.customerCard
          : ServlyGlassLevel.customerCard,
      radius: 19,
      blur: 17,
      animateBorder: false,
      padding: const EdgeInsets.all(14),
      child: Row(
        children: <Widget>[
          Icon(Icons.cloud_off_outlined, size: 20, color: primary),
          const SizedBox(width: 9),
          Expanded(
            child: Text(
              message,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: text,
                fontSize: 9.3,
                height: 1.35,
              ),
            ),
          ),
          TextButton(onPressed: onRetry, child: const Text('Retry')),
        ],
      ),
    );
  }
}

class _FinancialOverviewSkeleton extends StatelessWidget {
  const _FinancialOverviewSkeleton();

  @override
  Widget build(BuildContext context) {
    return const Column(
      children: <Widget>[
        ServlySkeletonBox(height: 174, radius: 26),
        SizedBox(height: 17),
        ServlySkeletonBox(height: 70, radius: 19),
        SizedBox(height: 9),
        ServlySkeletonBox(height: 70, radius: 19),
        SizedBox(height: 9),
        ServlySkeletonBox(height: 70, radius: 19),
      ],
    );
  }
}
