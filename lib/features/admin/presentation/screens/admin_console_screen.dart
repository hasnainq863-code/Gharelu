import 'dart:async';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../../../../shared/widgets/loading/servly_loading.dart';

import '../../../../core/design_system/design_system.dart';
import '../../../../core/di/service_locator.dart';
import '../../../../core/routes/app_routes.dart';
import '../../../../shared/widgets/surfaces/servly_background.dart';
import '../../../../shared/widgets/surfaces/servly_glass_surface.dart';
import '../../../auth/presentation/controllers/auth_controller.dart';
import '../../../financial/data/services/firestore_financial_service.dart';
import '../../../financial/domain/entities/servly_financial_record.dart';
import '../../../financial/domain/financial_period.dart';
import '../../../financial/domain/financial_summary.dart';
import '../../../profile/data/services/worker_document_storage_service.dart';
import '../../data/services/firestore_admin_service.dart';

class AdminConsoleScreen extends StatefulWidget {
  const AdminConsoleScreen({super.key});

  @override
  State<AdminConsoleScreen> createState() => _AdminConsoleScreenState();
}

class _AdminConsoleScreenState extends State<AdminConsoleScreen> {
  late final AuthController _authController;
  late final FirestoreAdminService _adminService;

  bool _isRefreshingAccess = true;

  // ==========================================================================
  // LIFECYCLE
  // ==========================================================================

  @override
  void initState() {
    super.initState();

    _authController = serviceLocator<AuthController>();

    _adminService = serviceLocator<FirestoreAdminService>();

    _refreshAccess();
  }

  // ==========================================================================
  // ACCESS
  // ==========================================================================

  Future<void> _refreshAccess() async {
    await _authController.refreshUserProfile();

    if (!mounted) {
      return;
    }

    final user = _authController.currentUser;

    if (user?.hasActiveAdminAuthority != true) {
      Navigator.pushReplacementNamed(
        context,
        user == null ? AppRoutes.phoneLogin : AppRoutes.settings,
      );

      return;
    }

    setState(() {
      _isRefreshingAccess = false;
    });
  }

  // ==========================================================================
  // MESSAGE
  // ==========================================================================

  void _showMessage(String message) {
    if (!mounted) {
      return;
    }

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
      );
  }

  // ==========================================================================
  // WORKER REVIEW
  // ==========================================================================

  Future<void> _reviewWorker(Map<String, dynamic> worker, bool approved) async {
    String? reason;

    if (!approved) {
      var rejectionReasonInput = '';

      reason = await showDialog<String>(
        context: context,
        barrierColor: AppColors.customerPrimaryDeep.withValues(alpha: 0.18),
        builder: (dialogContext) {
          return Dialog(
            backgroundColor: Colors.transparent,
            insetPadding: const EdgeInsets.symmetric(horizontal: 24),
            child: ServlyGlassSurface(
              level: ServlyGlassLevel.customerLiquid,
              radius: 30,
              blur: 30,
              padding: const EdgeInsets.fromLTRB(17, 17, 17, 15),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      SizedBox(
                        width: 46,
                        height: 46,
                        child: ServlyGlassSurface(
                          level: ServlyGlassLevel.customerCard,
                          radius: 16,
                          blur: 15,
                          animateBorder: false,
                          padding: EdgeInsets.zero,
                          child: const Center(
                            child: Icon(
                              Icons.gpp_bad_outlined,
                              size: 20,
                              color: AppColors.error,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 11),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(
                              'Reject Verification',
                              style: Theme.of(dialogContext)
                                  .textTheme
                                  .titleMedium
                                  ?.copyWith(
                                    color: AppColors.customerTextPrimary,
                                    fontSize: 14,
                                    fontWeight: FontWeight.w800,
                                  ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Explain what the worker needs to correct before resubmitting.',
                              style: Theme.of(dialogContext).textTheme.bodySmall
                                  ?.copyWith(
                                    color: AppColors.customerTextSecondary,
                                    fontSize: 8.9,
                                    height: 1.35,
                                  ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    maxLines: 3,
                    maxLength: 500,
                    onChanged: (value) => rejectionReasonInput = value,
                    decoration: _verificationDialogFieldDecoration(),
                  ),
                  const SizedBox(height: 11),
                  Row(
                    children: <Widget>[
                      _VerificationDialogAction(
                        label: 'Cancel',
                        filled: false,
                        onPressed: () {
                          Navigator.pop(dialogContext);
                        },
                      ),
                      const SizedBox(width: 9),
                      _VerificationDialogAction(
                        label: 'Reject',
                        filled: true,
                        onPressed: () {
                          Navigator.pop(dialogContext, rejectionReasonInput);
                        },
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      );

      rejectionReasonInput = '';

      if (reason == null) {
        return;
      }
    }

    try {
      await _adminService.reviewWorker(
        adminId: _authController.currentUser!.uid,
        workerId: worker['uid'] as String,
        approved: approved,
        rejectionReason: reason,
      );

      _showMessage(approved ? 'Worker approved.' : 'Worker rejected.');
    } on AdminServiceException catch (error) {
      _showMessage(error.message);
    } catch (_) {
      _showMessage('Unable to update worker verification. Try again.');
    }
  }

  // ==========================================================================
  // USER STATUS
  // ==========================================================================

  Future<bool> _setSuspended(
    String userId,
    bool suspended,
    VoidCallback onStarted,
  ) async {
    String? reason;

    if (suspended) {
      var suspensionReasonInput = '';

      reason = await showDialog<String>(
        context: context,
        builder: (dialogContext) {
          return AlertDialog(
            title: const Text('Suspend account'),
            content: TextField(
              maxLength: 300,
              maxLines: 3,
              onChanged: (value) => suspensionReasonInput = value,
              decoration: const InputDecoration(labelText: 'Suspension reason'),
            ),
            actions: <Widget>[
              TextButton(
                onPressed: () {
                  Navigator.pop(dialogContext);
                },
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () {
                  Navigator.pop(dialogContext, suspensionReasonInput);
                },
                child: const Text('Suspend'),
              ),
            ],
          );
        },
      );

      suspensionReasonInput = '';

      if (reason == null) {
        return false;
      }
    }

    onStarted();

    try {
      await _adminService.setAccountSuspended(
        adminId: _authController.currentUser!.uid,
        userId: userId,
        suspended: suspended,
        suspensionReason: reason,
      );

      _showMessage(suspended ? 'Account suspended.' : 'Account reactivated.');
      return true;
    } on AdminServiceException catch (error) {
      _showMessage(error.message);
      return false;
    } catch (error) {
      final value = error.toString().toLowerCase();
      final networkUnavailable =
          value.contains('unavailable') ||
          value.contains('network') ||
          value.contains('socket') ||
          value.contains('failed host lookup') ||
          value.contains('timeout');

      _showMessage(
        networkUnavailable
            ? 'Internet connection required to perform this action.'
            : 'Unable to update this account. Try again.',
      );
      return false;
    }
  }

  // ==========================================================================
  // COMPLAINT
  // ==========================================================================

  Future<void> _updateComplaint(
    Map<String, dynamic> complaint,
    String status,
    String notes,
  ) async {
    try {
      await _adminService.updateComplaint(
        adminId: _authController.currentUser!.uid,
        complaintId: complaint['id'] as String,
        status: status,
        adminNotes: notes,
        expectedStatus: complaint['status'] as String? ?? 'open',
        expectedUpdatedAt: complaint['updatedAt'] as Timestamp,
      );

      _showMessage('Complaint updated.');
    } on AdminServiceException catch (error) {
      _showMessage(error.message);
    } catch (_) {
      _showMessage('Unable to update this complaint. Try again.');
    }
  }

  // ==========================================================================
  // BUILD
  // ==========================================================================

  @override
  Widget build(BuildContext context) {
    if (_isRefreshingAccess) {
      return const _AdminLoadingScreen();
    }

    final user = _authController.currentUser;

    if (user?.isAdmin != true || user?.accountStatus != 'active') {
      return const _AdminRestrictedScreen();
    }

    final roleBadgeLabel = switch (user?.effectiveAdminRole) {
      'rootSuperAdmin' => 'ROOT',
      'superAdmin' => 'SUPER',
      'admin' => 'ADMIN',
      _ => 'ADMIN',
    };

    return DefaultTabController(
      length: 7,

      child: Theme(
        data: _adminConsoleTheme(context),
        child: Scaffold(
          backgroundColor: AppColors.customerBackground,

          body: ServlyBackground(
            customerStyle: true,
            child: SafeArea(
              child: Column(
                children: <Widget>[
                  // ============================================================
                  // HEADER
                  // ============================================================
                  Padding(
                    padding: const EdgeInsets.fromLTRB(18, 13, 18, 0),
                    child: Row(
                      children: <Widget>[
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Text(
                                'Admin Console',
                                style: Theme.of(context).textTheme.titleLarge
                                    ?.copyWith(
                                      color: AppColors.customerTextPrimary,
                                      fontSize: 20,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: -0.45,
                                    ),
                              ),

                              const SizedBox(height: 2),

                              Text(
                                'Servly platform operations',
                                style: Theme.of(context).textTheme.bodySmall
                                    ?.copyWith(
                                      color: AppColors.customerTextSecondary,
                                      fontSize: 9.2,
                                    ),
                              ),
                            ],
                          ),
                        ),

                        if (user?.canManageAdministrators == true) ...<Widget>[
                          ServlyGlassIconButton(
                            icon: Icons.manage_accounts_outlined,
                            tooltip: 'Admin Management',
                            customerStyle: true,
                            size: 40,
                            onPressed: () => Navigator.pushNamed(
                              context,
                              AppRoutes.adminManagement,
                            ),
                          ),
                          const SizedBox(width: 6),
                        ],

                        ServlyGlassIconButton(
                          icon: Icons.storefront_outlined,
                          tooltip: 'Switch to Customer',
                          customerStyle: true,
                          size: 40,
                          onPressed: () async {
                            final switched = await _authController.updateMode(
                              'customer',
                            );

                            if (!context.mounted) {
                              return;
                            }

                            if (!switched) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    _authController.errorMessage ??
                                        'Unable to switch to Customer mode.',
                                  ),
                                ),
                              );
                              return;
                            }

                            Navigator.pushNamedAndRemoveUntil(
                              context,
                              AppRoutes.customer,
                              (_) => false,
                            );
                          },
                        ),

                        const SizedBox(width: 7),

                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 9,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(999),
                            color: AppColors.customerPrimary.withValues(
                              alpha: 0.08,
                            ),
                            border: Border.all(
                              color: AppColors.customerPrimary.withValues(
                                alpha: 0.15,
                              ),
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: <Widget>[
                              Icon(
                                Icons.admin_panel_settings_rounded,
                                size: 13,
                                color: AppColors.customerPrimary,
                              ),
                              SizedBox(width: 4),
                              Text(
                                roleBadgeLabel,
                                style: TextStyle(
                                  color: AppColors.customerPrimary,
                                  fontSize: 8,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 0.4,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 15),

                  // ============================================================
                  // TAB BAR
                  // ============================================================
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    child: ServlyGlassSurface(
                      level: ServlyGlassLevel.customerLiquid,
                      radius: 22,
                      blur: 22,
                      padding: const EdgeInsets.all(5),
                      child: TabBar(
                        isScrollable: true,
                        tabAlignment: TabAlignment.start,
                        physics: const BouncingScrollPhysics(),
                        dividerColor: Colors.transparent,
                        indicatorSize: TabBarIndicatorSize.tab,
                        indicatorPadding: const EdgeInsets.symmetric(
                          horizontal: 2,
                          vertical: 3,
                        ),
                        indicator: BoxDecoration(
                          gradient: AppGradients.customerButton,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.72),
                          ),
                          boxShadow: AppShadows.customerGlow,
                        ),
                        labelColor: Colors.white,
                        unselectedLabelColor: AppColors.customerTextSecondary,
                        labelPadding: const EdgeInsets.symmetric(horizontal: 10),
                        tabs: const <Widget>[
                          _AdminTab(
                            icon: Icons.dashboard_outlined,
                            label: 'Dashboard',
                          ),
                          _AdminTab(
                            icon: Icons.verified_user_outlined,
                            label: 'Verification',
                          ),
                          _AdminTab(
                            icon: Icons.people_outline_rounded,
                            label: 'Users',
                          ),
                          _AdminTab(
                            icon: Icons.receipt_long_outlined,
                            label: 'Bookings',
                          ),
                          _AdminTab(
                            icon: Icons.report_problem_outlined,
                            label: 'Complaints',
                          ),
                          _AdminTab(
                            icon: Icons.history_rounded,
                            label: 'Activity',
                          ),
                          _AdminTab(
                            icon: Icons.person_remove_outlined,
                            label: 'Deletions',
                          ),
                        ],
                      ),
                    ),
                  ),

                  const SizedBox(height: 7),

                  // ============================================================
                  // TABS
                  // ============================================================
                  Expanded(
                    child: TabBarView(
                      children: <Widget>[
                        _DashboardTab(service: _adminService),

                        _WorkerVerificationTab(
                          service: _adminService,
                          onReview: _reviewWorker,
                        ),

                        _UsersTab(
                          service: _adminService,
                          adminId: user!.uid,
                          onSetSuspended: _setSuspended,
                        ),

                        _BookingsTab(service: _adminService),
                        _ComplaintsTab(
                          service: _adminService,
                          onUpdate: _updateComplaint,
                          canReopen: user.canManageAdministrators,
                        ),
                        _ActivityTab(service: _adminService),
                        _DeletionTab(service: _adminService),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

ThemeData _adminConsoleTheme(BuildContext context) {
  final base = Theme.of(context);
  final scheme = base.colorScheme.copyWith(
    primary: AppColors.customerPrimary,
    secondary: AppColors.customerPrimaryLight,
    primaryContainer: AppColors.customerBackgroundBlue,
    secondaryContainer: AppColors.customerGlassBlue,
    surface: AppColors.customerBackgroundLight,
    onSurface: AppColors.customerTextPrimary,
  );

  return base.copyWith(
    colorScheme: scheme,
    dividerColor: AppColors.customerBorder.withValues(alpha: 0.36),
  );
}

// ============================================================================
// ADMIN TAB
// ============================================================================

class _AdminTab extends StatelessWidget {
  const _AdminTab({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Tab(
      height: 48,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: <Widget>[
          Icon(icon, size: 15),
          const SizedBox(height: 3),
          Text(
            label,
            maxLines: 1,
            softWrap: false,
            style: const TextStyle(
              fontSize: 10.2,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.1,
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================================
// DASHBOARD
// ============================================================================

class _DashboardTab extends StatefulWidget {
  const _DashboardTab({required this.service});

  final FirestoreAdminService service;

  @override
  State<_DashboardTab> createState() => _DashboardTabState();
}

class _DashboardTabState extends State<_DashboardTab> {
  AdminDashboardStatistics? _stats;
  Timer? _refreshTimer;
  bool _loading = true;
  bool _refreshing = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadDashboard();
    _refreshTimer = Timer.periodic(
      const Duration(seconds: 30),
      (_) => _loadDashboard(silent: true),
    );
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    super.dispose();
  }

  Future<void> _loadDashboard({bool silent = false}) async {
    if (_refreshing) return;

    _refreshing = true;
    if (mounted && _stats != null) {
      setState(() {});
    }

    if (!silent && _stats == null && mounted) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }

    try {
      final stats = await widget.service.fetchDashboardStatistics();
      if (!mounted) return;

      setState(() {
        _stats = stats;
        _error = null;
      });
    } catch (_) {
      if (!mounted) return;

      if (!silent || _stats == null) {
        setState(() {
          _error =
              'Unable to refresh the Admin dashboard. Check your connection and try again.';
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          _refreshing = false;
          _loading = false;
        });
      } else {
        _refreshing = false;
      }
    }
  }

  void _openTab(int index) {
    DefaultTabController.of(context).animateTo(index);
  }

  int _attentionDestination(AdminDashboardStatistics stats) {
    if (stats.pendingWorkers > 0) return 1;
    if (stats.openComplaints > 0) return 4;
    if (stats.failedDeletionRequests > 0) return 6;
    return 5;
  }

  @override
  Widget build(BuildContext context) {
    final stats = _stats;

    if (_loading && stats == null) {
      return const _AdminLoading();
    }

    if (stats == null) {
      return RefreshIndicator(
        onRefresh: _loadDashboard,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(
            parent: BouncingScrollPhysics(),
          ),
          padding: const EdgeInsets.fromLTRB(18, 14, 18, 30),
          children: <Widget>[
            _AdminInlineError(
              message:
                  _error ??
                  'Dashboard statistics are unavailable. Pull down or retry.',
              onRetry: _loadDashboard,
            ),
          ],
        ),
      );
    }

    final cards = <_DashboardStat>[
      _DashboardStat(
        title: 'Total Users',
        value: stats.totalUsers,
        icon: Icons.people_outline_rounded,
        tabIndex: 2,
        color: AppColors.customerPrimary,
      ),
      _DashboardStat(
        title: 'Workers',
        value: stats.totalWorkers,
        icon: Icons.handyman_outlined,
        tabIndex: 1,
        color: AppColors.customerPrimary,
      ),
      _DashboardStat(
        title: 'Approved Workers',
        value: stats.approvedWorkers,
        icon: Icons.verified_rounded,
        tabIndex: 1,
        color: AppColors.success,
      ),
      _DashboardStat(
        title: 'Pending Workers',
        value: stats.pendingWorkers,
        icon: Icons.hourglass_top_rounded,
        tabIndex: 1,
        color: stats.pendingWorkers > 0 ? AppColors.warning : AppColors.success,
      ),
      _DashboardStat(
        title: 'Suspended Users',
        value: stats.suspendedUsers,
        icon: Icons.block_rounded,
        tabIndex: 2,
        color: stats.suspendedUsers > 0 ? AppColors.error : AppColors.success,
      ),
      _DashboardStat(
        title: 'Active Bookings',
        value: stats.activeBookings,
        icon: Icons.pending_actions_rounded,
        tabIndex: 3,
        color: AppColors.customerPrimary,
      ),
      _DashboardStat(
        title: 'Completed',
        value: stats.completedBookings,
        icon: Icons.task_alt_rounded,
        tabIndex: 3,
        color: AppColors.success,
      ),
      _DashboardStat(
        title: 'Today Completed',
        value: stats.todayCompleted,
        icon: Icons.today_outlined,
        tabIndex: 3,
        color: AppColors.success,
      ),
      _DashboardStat(
        title: 'Cancelled',
        value: stats.cancelledBookings,
        icon: Icons.cancel_outlined,
        tabIndex: 3,
        color: stats.cancelledBookings > 0
            ? AppColors.error
            : AppColors.success,
      ),
      _DashboardStat(
        title: 'Open Complaints',
        value: stats.openComplaints,
        icon: Icons.report_problem_outlined,
        tabIndex: 4,
        color: stats.openComplaints > 0 ? AppColors.warning : AppColors.success,
      ),
      _DashboardStat(
        title: 'Deletion Requests',
        value: stats.deletionRequests,
        icon: Icons.person_remove_outlined,
        tabIndex: 6,
        color: AppColors.customerPrimary,
      ),
      _DashboardStat(
        title: 'Attention Required',
        value: stats.attentionRequired,
        icon: Icons.priority_high_rounded,
        tabIndex: _attentionDestination(stats),
        color: stats.attentionRequired > 0
            ? AppColors.warning
            : AppColors.success,
      ),
    ];

    return RefreshIndicator(
      onRefresh: _loadDashboard,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(
          parent: BouncingScrollPhysics(),
        ),
        padding: const EdgeInsets.fromLTRB(18, 14, 18, 30),
        children: <Widget>[
          _DashboardHero(stats: stats),
          const SizedBox(height: 14),
          if (_error != null)
            _AdminInlineError(message: _error!, onRetry: _loadDashboard),
          const _AdminFinancialOverview(),
          const SizedBox(height: 18),
          _DashboardSectionHeader(
            title: 'Platform Overview',
            subtitle: 'Tap any metric to open its operational module.',
            trailing: _refreshing ? 'Refreshing...' : 'Auto refresh - 30s',
          ),
          const SizedBox(height: 9),
          LayoutBuilder(
            builder: (context, constraints) {
              final columns = constraints.maxWidth > 760
                  ? 4
                  : constraints.maxWidth > 500
                  ? 3
                  : 2;

              return GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: columns,
                  mainAxisSpacing: 11,
                  crossAxisSpacing: 11,
                  childAspectRatio: 1.58,
                ),
                itemCount: cards.length,
                itemBuilder: (context, index) {
                  final stat = cards[index];
                  return _DashboardStatCard(
                    stat: stat,
                    onTap: () => _openTab(stat.tabIndex),
                  );
                },
              );
            },
          ),
          const SizedBox(height: 18),
          _DashboardSectionHeader(
            title: 'Recent Admin Activity',
            subtitle: stats.recentActivity.isEmpty
                ? 'No recent immutable audit events.'
                : 'Latest ${stats.recentActivity.length} recorded Admin events.',
            trailing: 'View all',
            onTrailingTap: () => _openTab(5),
          ),
          const SizedBox(height: 9),
          if (stats.recentActivity.isEmpty)
            const _AdminInlineNotice(
              icon: Icons.history_rounded,
              message: 'No recent Admin activity is available.',
            )
          else
            ServlyGlassSurface(
              level: ServlyGlassLevel.customerCard,
              radius: 22,
              blur: 18,
              animateBorder: false,
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Column(
                children: <Widget>[
                  for (
                    var index = 0;
                    index < stats.recentActivity.length;
                    index++
                  ) ...<Widget>[
                    _DashboardRecentActivityRow(
                      event: stats.recentActivity[index],
                      onTap: () => _openTab(5),
                    ),
                    if (index != stats.recentActivity.length - 1)
                      Divider(
                        height: 1,
                        color: AppColors.customerTextMuted.withValues(
                          alpha: 0.10,
                        ),
                      ),
                  ],
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _AdminFinancialOverview extends StatefulWidget {
  const _AdminFinancialOverview();

  @override
  State<_AdminFinancialOverview> createState() =>
      _AdminFinancialOverviewState();
}

class _AdminFinancialOverviewState extends State<_AdminFinancialOverview> {
  late final FirestoreFinancialService _service;

  FinancialPeriod _period = FinancialPeriod.today;
  FinancialSummary? _summary;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _service = serviceLocator<FirestoreFinancialService>();
    _load();
  }

  Future<void> _load() async {
    if (mounted) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }

    try {
      final summary = await _service.fetchAdminSummary(period: _period);

      if (!mounted) {
        return;
      }

      setState(() {
        _summary = summary;
      });
    } catch (_) {
      if (!mounted) {
        return;
      }

      setState(() {
        _error =
            'Completed Service Value is temporarily unavailable. Check Firestore indexes and connectivity.';
      });
    } finally {
      if (mounted) {
        setState(() {
          _loading = false;
        });
      }
    }
  }

  Future<void> _selectPeriod(FinancialPeriod value) async {
    if (_period == value || _loading) {
      return;
    }

    setState(() {
      _period = value;
      _summary = null;
    });

    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final summary = _summary;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        _DashboardSectionHeader(
          title: 'Completed Service Value',
          subtitle:
              'Gross marketplace value of completed Servly service bookings \u2014 not Servly revenue.',
          trailing: _loading ? 'Refreshing...' : _period.label,
        ),
        const SizedBox(height: 9),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          physics: const BouncingScrollPhysics(),
          child: Row(
            children: FinancialPeriod.values
                .map((period) {
                  final selected = period == _period;

                  return Padding(
                    padding: const EdgeInsets.only(right: 7),
                    child: ServlyGlassSurface(
                      level: selected
                          ? ServlyGlassLevel.customerLiquid
                          : ServlyGlassLevel.customerCard,
                      radius: 999,
                      blur: 13,
                      animateBorder: false,
                      onTap: _loading ? null : () => _selectPeriod(period),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 11,
                        vertical: 7,
                      ),
                      child: Text(
                        period.label,
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: selected
                              ? AppColors.customerPrimary
                              : AppColors.customerTextSecondary,
                          fontSize: 8.5,
                          fontWeight: selected
                              ? FontWeight.w800
                              : FontWeight.w600,
                        ),
                      ),
                    ),
                  );
                })
                .toList(growable: false),
          ),
        ),
        const SizedBox(height: 9),
        if (_loading && summary == null)
          const ServlySkeletonBox(height: 126, radius: 22)
        else if (summary == null)
          _AdminInlineError(
            message: _error ?? 'Completed Service Value is unavailable.',
            onRetry: _load,
          )
        else
          ServlyGlassSurface(
            level: ServlyGlassLevel.customerLiquid,
            radius: 22,
            blur: 21,
            padding: const EdgeInsets.fromLTRB(14, 13, 14, 13),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: AppColors.customerPrimary.withValues(
                          alpha: 0.08,
                        ),
                      ),
                      child: const Icon(
                        Icons.payments_outlined,
                        size: 19,
                        color: AppColors.customerPrimary,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            ServlyFinancialRecord.formatPkr(
                              summary.completedServiceValuePkr,
                            ),
                            style: Theme.of(context).textTheme.headlineSmall
                                ?.copyWith(
                                  color: AppColors.customerPrimary,
                                  fontSize: 22,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: -0.4,
                                ),
                          ),
                          const SizedBox(height: 1),
                          Text(
                            'Completed Service Value \u00B7 ${_period.label}',
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(
                                  color: AppColors.customerTextSecondary,
                                  fontSize: 8.8,
                                  fontWeight: FontWeight.w600,
                                ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 11),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: _AdminFinancialMetric(
                        label: 'Completed bookings',
                        value: '${summary.completedBookingCount}',
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _AdminFinancialMetric(
                        label: 'Average booking',
                        value: ServlyFinancialRecord.formatPkr(
                          summary.averageBookingValuePkr,
                        ),
                      ),
                    ),
                  ],
                ),
                if (_error != null) ...<Widget>[
                  const SizedBox(height: 9),
                  Text(
                    _error!,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: AppColors.warning,
                      fontSize: 8.4,
                    ),
                  ),
                ],
              ],
            ),
          ),
      ],
    );
  }
}

class _AdminFinancialMetric extends StatelessWidget {
  const _AdminFinancialMetric({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return ServlyGlassSurface(
      level: ServlyGlassLevel.customerCard,
      radius: 16,
      blur: 13,
      animateBorder: false,
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.labelLarge?.copyWith(
              color: AppColors.customerTextPrimary,
              fontSize: 10,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: AppColors.customerTextSecondary,
              fontSize: 7.8,
            ),
          ),
        ],
      ),
    );
  }
}

class _DashboardHero extends StatelessWidget {
  const _DashboardHero({required this.stats});

  final AdminDashboardStatistics stats;

  @override
  Widget build(BuildContext context) {
    final attention = stats.attentionRequired;

    return ServlyGlassSurface(
      level: ServlyGlassLevel.customerLiquid,
      radius: 28,
      blur: 28,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: <Widget>[
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: AppGradients.customerButton,
                  boxShadow: AppShadows.customerGlow,
                ),
                child: const Icon(
                  Icons.dashboard_customize_outlined,
                  color: Colors.white,
                  size: 23,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      'Operations Overview',
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        color: AppColors.customerTextPrimary,
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.25,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      attention == 0
                          ? 'No pending trust, complaint, or deletion failures require Admin attention.'
                          : '$attention operational item${attention == 1 ? '' : 's'} currently require Admin attention.',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: AppColors.customerTextSecondary,
                        fontSize: 9,
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: <Widget>[
              _DashboardHeroMetric(
                icon: Icons.priority_high_rounded,
                label: 'Attention',
                value: attention,
                color: attention > 0 ? AppColors.warning : AppColors.success,
              ),
              _DashboardHeroMetric(
                icon: Icons.today_outlined,
                label: 'Today completed',
                value: stats.todayCompleted,
                color: AppColors.success,
              ),
              _DashboardHeroMetric(
                icon: Icons.report_problem_outlined,
                label: 'Open complaints',
                value: stats.openComplaints,
                color: stats.openComplaints > 0
                    ? AppColors.warning
                    : AppColors.success,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _DashboardHeroMetric extends StatelessWidget {
  const _DashboardHeroMetric({
    required this.icon,
    required this.label,
    required this.value,
    required this.color,
  });

  final IconData icon;
  final String label;
  final int value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return ServlyGlassSurface(
      level: ServlyGlassLevel.customerCard,
      radius: 999,
      blur: 13,
      animateBorder: false,
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 7),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(icon, size: 13, color: color),
          const SizedBox(width: 5),
          Text(
            '$label $value',
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: AppColors.customerTextPrimary,
              fontSize: 8.4,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _DashboardSectionHeader extends StatelessWidget {
  const _DashboardSectionHeader({
    required this.title,
    required this.subtitle,
    required this.trailing,
    this.onTrailingTap,
  });

  final String title;
  final String subtitle;
  final String trailing;
  final VoidCallback? onTrailingTap;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: <Widget>[
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                title,
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  color: AppColors.customerTextPrimary,
                  fontSize: 13.2,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: AppColors.customerTextSecondary,
                  fontSize: 8.6,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 10),
        if (onTrailingTap == null)
          Text(
            trailing,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: AppColors.customerTextMuted,
              fontSize: 8,
              fontWeight: FontWeight.w700,
            ),
          )
        else
          TextButton(onPressed: onTrailingTap, child: Text(trailing)),
      ],
    );
  }
}

class _DashboardStat {
  const _DashboardStat({
    required this.title,
    required this.value,
    required this.icon,
    required this.tabIndex,
    required this.color,
  });

  final String title;
  final int value;
  final IconData icon;
  final int tabIndex;
  final Color color;
}

class _DashboardStatCard extends StatelessWidget {
  const _DashboardStatCard({required this.stat, required this.onTap});

  final _DashboardStat stat;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ServlyGlassSurface(
      level: ServlyGlassLevel.customerCard,
      radius: 22,
      blur: 21,
      onTap: onTap,
      padding: const EdgeInsets.all(13),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Container(
                width: 39,
                height: 39,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: stat.color.withValues(alpha: 0.08),
                ),
                child: Icon(stat.icon, size: 18, color: stat.color),
              ),
              const Spacer(),
              const Icon(
                Icons.arrow_forward_rounded,
                size: 15,
                color: AppColors.customerTextMuted,
              ),
            ],
          ),
          const Spacer(),
          Text(
            '${stat.value}',
            style: Theme.of(context).textTheme.headlineSmall?.copyWith(
              color: AppColors.customerTextPrimary,
              fontSize: 23,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.5,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            stat.title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: AppColors.customerTextSecondary,
              fontSize: 9,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _DashboardRecentActivityRow extends StatelessWidget {
  const _DashboardRecentActivityRow({required this.event, required this.onTap});

  final Map<String, dynamic> event;
  final VoidCallback onTap;

  String _actionLabel(String value) {
    if (value.isEmpty) return 'Administrative action';

    final buffer = StringBuffer();
    for (var index = 0; index < value.length; index++) {
      final char = value[index];
      if (index > 0 &&
          char.toUpperCase() == char &&
          char.toLowerCase() != char) {
        buffer.write(' ');
      }
      buffer.write(char);
    }

    return buffer
        .toString()
        .replaceAll('_', ' ')
        .split(' ')
        .where((word) => word.isNotEmpty)
        .map(
          (word) =>
              '${word[0].toUpperCase()}${word.substring(1).toLowerCase()}',
        )
        .join(' ');
  }

  @override
  Widget build(BuildContext context) {
    final actorName = _auditActorLabel(event);
    final targetLabel = _auditTargetLabel(event);

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: AppColors.customerPrimary.withValues(alpha: 0.08),
              ),
              child: const Icon(
                Icons.policy_outlined,
                size: 16,
                color: AppColors.customerPrimary,
              ),
            ),
            const SizedBox(width: 9),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    _actionLabel(event['action'] as String? ?? ''),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      color: AppColors.customerTextPrimary,
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    '$actorName \u00B7 $targetLabel',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: AppColors.customerTextSecondary,
                      fontSize: 8,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    _formatTimestamp(event['createdAt']),
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: AppColors.customerTextMuted,
                      fontSize: 7.8,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 6),
            const Icon(
              Icons.chevron_right_rounded,
              size: 17,
              color: AppColors.customerTextMuted,
            ),
          ],
        ),
      ),
    );
  }
}
// ============================================================================
// WORKER VERIFICATION
// ============================================================================

class _WorkerVerificationTab extends StatefulWidget {
  const _WorkerVerificationTab({required this.service, required this.onReview});

  final FirestoreAdminService service;
  final Future<void> Function(Map<String, dynamic>, bool) onReview;

  @override
  State<_WorkerVerificationTab> createState() => _WorkerVerificationTabState();
}

class _WorkerVerificationTabState extends State<_WorkerVerificationTab> {
  static const _pageSize = 25;
  static const _services = <String>[
    'All services',
    'Plumber',
    'Electrician',
    'Home Cleaner',
    'Cook',
    'Driver',
  ];

  final TextEditingController _searchController = TextEditingController();
  final List<Map<String, dynamic>> _workers = <Map<String, dynamic>>[];

  DocumentSnapshot<Map<String, dynamic>>? _cursor;
  AdminWorkerCounts? _counts;

  String _selectedStatus = 'pending';
  String _selectedService = 'All services';
  bool _loading = true;
  bool _loadingMore = false;
  bool _hasMore = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadInitial();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadInitial() async {
    setState(() {
      _loading = true;
      _loadingMore = false;
      _error = null;
      _workers.clear();
      _cursor = null;
      _hasMore = true;
    });

    try {
      final pageFuture = widget.service.fetchWorkersPage(pageSize: _pageSize);
      final countsFuture = widget.service.fetchWorkerCounts();
      final page = await pageFuture;
      final counts = await countsFuture;

      if (!mounted) return;
      setState(() {
        _workers.addAll(page.workers);
        _cursor = page.cursor;
        _hasMore = page.hasMore;
        _counts = counts;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'Unable to load workers. Check your connection and try again.';
      });
    } finally {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  Future<void> _loadMore() async {
    if (_loadingMore || !_hasMore) return;

    setState(() {
      _loadingMore = true;
      _error = null;
    });

    try {
      final page = await widget.service.fetchWorkersPage(
        startAfter: _cursor,
        pageSize: _pageSize,
      );
      if (!mounted) return;

      setState(() {
        _workers.addAll(page.workers);
        _cursor = page.cursor;
        _hasMore = page.hasMore;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error =
            'Unable to load more workers. Check your connection and try again.';
      });
    } finally {
      if (mounted) {
        setState(() => _loadingMore = false);
      }
    }
  }

  String _effectiveStatus(Map<String, dynamic> worker) {
    if (worker['accountStatus'] == 'suspended') {
      return 'suspended';
    }
    return worker['verificationStatus'] as String? ?? 'none';
  }

  bool _matchesSearch(Map<String, dynamic> worker) {
    final query = _searchController.text.trim().toLowerCase();
    if (query.isEmpty) return true;

    final name = (worker['fullName'] as String? ?? '').toLowerCase();
    final phone = (worker['phoneNumber'] as String? ?? '')
        .replaceAll(RegExp(r'\s+'), '')
        .toLowerCase();
    final normalizedQuery = query.replaceAll(RegExp(r'\s+'), '');

    return name.contains(query) || phone.contains(normalizedQuery);
  }

  bool _matchesService(Map<String, dynamic> worker) {
    if (_selectedService == 'All services') return true;

    final target = _selectedService.toLowerCase();
    final services =
        (worker['servicesProvided'] as List?)?.whereType<String>().toList() ??
        const <String>[];

    return services.any((service) => service.trim().toLowerCase() == target);
  }

  List<Map<String, dynamic>> get _visibleWorkers {
    return _workers.where((worker) {
      return _effectiveStatus(worker) == _selectedStatus &&
          _matchesSearch(worker) &&
          _matchesService(worker);
    }).toList();
  }

  int _countForStatus(String status) {
    final counts = _counts;
    if (counts == null) return 0;

    return switch (status) {
      'pending' => counts.pending,
      'approved' => counts.approved,
      'rejected' => counts.rejected,
      'suspended' => counts.suspended,
      _ => 0,
    };
  }

  Future<void> _reviewAndRefresh(
    Map<String, dynamic> worker,
    bool approved,
  ) async {
    await widget.onReview(worker, approved);
    await _loadInitial();
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const _VerificationLoadingState();
    }

    final counts = _counts;
    final visible = _visibleWorkers;

    return RefreshIndicator(
      onRefresh: _loadInitial,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(
          parent: BouncingScrollPhysics(),
        ),
        padding: const EdgeInsets.fromLTRB(18, 14, 18, 30),
        children: <Widget>[
          _VerificationQueueHero(
            total: counts?.total ?? _workers.length,
            pending: counts?.pending ?? 0,
            approved: counts?.approved ?? 0,
            rejected: counts?.rejected ?? 0,
            suspended: counts?.suspended ?? 0,
          ),
          const SizedBox(height: 14),
          _WorkerVerificationFilters(
            selectedStatus: _selectedStatus,
            selectedService: _selectedService,
            services: _services,
            searchController: _searchController,
            countForStatus: _countForStatus,
            onStatusChanged: (value) {
              setState(() => _selectedStatus = value);
            },
            onServiceChanged: (value) {
              if (value == null) return;
              setState(() => _selectedService = value);
            },
            onSearchChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 14),
          if (_error != null)
            _AdminInlineError(
              message: _error!,
              onRetry: _workers.isEmpty ? _loadInitial : _loadMore,
            ),
          _VerificationSectionHeader(
            count: visible.length,
            pending: _countForStatus('pending'),
            status: _selectedStatus,
          ),
          const SizedBox(height: 10),
          if (visible.isEmpty)
            _WorkerFilteredEmptyState(
              status: _selectedStatus,
              hasMore: _hasMore,
              onLoadMore: _hasMore ? _loadMore : null,
            )
          else
            for (var index = 0; index < visible.length; index++) ...<Widget>[
              _WorkerVerificationCard(
                worker: visible[index],
                onReview: _reviewAndRefresh,
              ),
              if (index != visible.length - 1) const SizedBox(height: 11),
            ],
          if (_hasMore) ...<Widget>[
            const SizedBox(height: 14),
            _WorkerLoadMoreButton(
              busy: _loadingMore,
              onPressed: _loadingMore ? null : _loadMore,
            ),
          ],
        ],
      ),
    );
  }
}

class _WorkerVerificationFilters extends StatelessWidget {
  const _WorkerVerificationFilters({
    required this.selectedStatus,
    required this.selectedService,
    required this.services,
    required this.searchController,
    required this.countForStatus,
    required this.onStatusChanged,
    required this.onServiceChanged,
    required this.onSearchChanged,
  });

  final String selectedStatus;
  final String selectedService;
  final List<String> services;
  final TextEditingController searchController;
  final int Function(String) countForStatus;
  final ValueChanged<String> onStatusChanged;
  final ValueChanged<String?> onServiceChanged;
  final ValueChanged<String> onSearchChanged;

  @override
  Widget build(BuildContext context) {
    const statuses = <String, (String, IconData)>{
      'pending': ('Pending', Icons.hourglass_top_rounded),
      'approved': ('Approved', Icons.verified_rounded),
      'rejected': ('Rejected', Icons.error_outline_rounded),
      'suspended': ('Suspended', Icons.block_rounded),
    };

    return ServlyGlassSurface(
      level: ServlyGlassLevel.customerLiquid,
      radius: 24,
      blur: 22,
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          TextField(
            controller: searchController,
            onChanged: onSearchChanged,
            decoration: InputDecoration(
              hintText: 'Search loaded workers by name or phone',
              prefixIcon: const Icon(Icons.search_rounded, size: 18),
              suffixIcon: searchController.text.isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'Clear search',
                      onPressed: () {
                        searchController.clear();
                        onSearchChanged('');
                      },
                      icon: const Icon(Icons.close_rounded, size: 17),
                    ),
              isDense: true,
              filled: true,
              fillColor: Colors.white.withValues(alpha: 0.34),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(15),
                borderSide: BorderSide(
                  color: AppColors.customerCyan.withValues(alpha: 0.18),
                ),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(15),
                borderSide: BorderSide(
                  color: AppColors.customerCyan.withValues(alpha: 0.18),
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: statuses.entries.map((entry) {
                final selected = selectedStatus == entry.key;
                return Padding(
                  padding: const EdgeInsets.only(right: 7),
                  child: ChoiceChip(
                    selected: selected,
                    onSelected: (_) => onStatusChanged(entry.key),
                    avatar: Icon(entry.value.$2, size: 14),
                    label: Text(
                      '${entry.value.$1} ${countForStatus(entry.key)}',
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            initialValue: selectedService,
            isExpanded: true,
            decoration: InputDecoration(
              labelText: 'Service',
              prefixIcon: const Icon(Icons.handyman_outlined, size: 18),
              isDense: true,
              filled: true,
              fillColor: Colors.white.withValues(alpha: 0.34),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(15),
              ),
            ),
            items: services
                .map(
                  (service) => DropdownMenuItem<String>(
                    value: service,
                    child: Text(service),
                  ),
                )
                .toList(),
            onChanged: onServiceChanged,
          ),
          const SizedBox(height: 7),
          Text(
            'Search and service filtering apply to workers loaded so far. Use Load more to extend the result set.',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: AppColors.customerTextMuted,
              fontSize: 8.2,
              height: 1.35,
            ),
          ),
        ],
      ),
    );
  }
}

class _WorkerFilteredEmptyState extends StatelessWidget {
  const _WorkerFilteredEmptyState({
    required this.status,
    required this.hasMore,
    required this.onLoadMore,
  });

  final String status;
  final bool hasMore;
  final VoidCallback? onLoadMore;

  @override
  Widget build(BuildContext context) {
    return ServlyGlassSurface(
      level: ServlyGlassLevel.customerCard,
      radius: 20,
      blur: 16,
      animateBorder: false,
      padding: const EdgeInsets.all(16),
      child: Column(
        children: <Widget>[
          const Icon(
            Icons.search_off_rounded,
            color: AppColors.customerTextMuted,
          ),
          const SizedBox(height: 8),
          Text(
            'No ${_statusLabel(status).toLowerCase()} workers match the current filters.',
            textAlign: TextAlign.center,
          ),
          if (hasMore && onLoadMore != null) ...<Widget>[
            const SizedBox(height: 8),
            TextButton(
              onPressed: onLoadMore,
              child: const Text('Load more workers'),
            ),
          ],
        ],
      ),
    );
  }
}

class _WorkerLoadMoreButton extends StatelessWidget {
  const _WorkerLoadMoreButton({required this.busy, required this.onPressed});

  final bool busy;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 46,
      child: FilledButton.tonalIcon(
        onPressed: onPressed,
        icon: Icon(
          busy ? Icons.hourglass_top_rounded : Icons.expand_more_rounded,
          size: 17,
        ),
        label: Text(busy ? 'Loading more...' : 'Load more'),
      ),
    );
  }
}

class _VerificationQueueHero extends StatelessWidget {
  const _VerificationQueueHero({
    required this.total,
    required this.pending,
    required this.approved,
    required this.rejected,
    required this.suspended,
  });

  final int total;
  final int pending;
  final int approved;
  final int rejected;
  final int suspended;

  @override
  Widget build(BuildContext context) {
    return ServlyGlassSurface(
      level: ServlyGlassLevel.customerLiquid,
      radius: 30,
      blur: 30,
      padding: const EdgeInsets.fromLTRB(17, 17, 17, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: <Widget>[
              Container(
                width: 58,
                height: 58,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: AppGradients.customerButton,
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.76),
                  ),
                  boxShadow: AppShadows.customerGlow,
                ),
                child: const Icon(
                  Icons.verified_user_rounded,
                  size: 26,
                  color: Colors.white,
                ),
              ),
              const SizedBox(width: 13),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(999),
                        color: AppColors.customerCyan.withValues(alpha: 0.10),
                        border: Border.all(
                          color: AppColors.customerCyan.withValues(alpha: 0.18),
                        ),
                      ),
                      child: const Text(
                        'TRUST & SAFETY REVIEW',
                        style: TextStyle(
                          color: AppColors.customerPrimary,
                          fontSize: 7.8,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.55,
                        ),
                      ),
                    ),
                    const SizedBox(height: 7),
                    Text(
                      'Worker Verification',
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        color: AppColors.customerTextPrimary,
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.35,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      'Review worker identity, service profile and private evidence before approving marketplace access.',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: AppColors.customerTextSecondary,
                        fontSize: 9.3,
                        height: 1.42,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 15),
          Container(
            height: 1,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: <Color>[
                  Colors.transparent,
                  Colors.white.withValues(alpha: 0.78),
                  AppColors.customerCyan.withValues(alpha: 0.20),
                  Colors.transparent,
                ],
              ),
            ),
          ),
          const SizedBox(height: 13),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: <Widget>[
              _VerificationMetric(
                icon: Icons.hourglass_top_rounded,
                label: 'Pending',
                value: pending,
                color: AppColors.warning,
              ),
              _VerificationMetric(
                icon: Icons.verified_rounded,
                label: 'Approved',
                value: approved,
                color: AppColors.success,
              ),
              _VerificationMetric(
                icon: Icons.error_outline_rounded,
                label: 'Rejected',
                value: rejected,
                color: AppColors.error,
              ),
              _VerificationMetric(
                icon: Icons.block_rounded,
                label: 'Suspended',
                value: suspended,
                color: AppColors.error,
              ),
              _VerificationMetric(
                icon: Icons.groups_2_outlined,
                label: 'Total',
                value: total,
                color: AppColors.customerPrimary,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _VerificationMetric extends StatelessWidget {
  const _VerificationMetric({
    required this.icon,
    required this.label,
    required this.value,
    required this.color,
  });

  final IconData icon;
  final String label;
  final int value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return ServlyGlassSurface(
      level: ServlyGlassLevel.customerCard,
      radius: 999,
      blur: 13,
      animateBorder: false,
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 7),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(icon, size: 13, color: color),
          const SizedBox(width: 5),
          Text(
            '$label $value',
            style: TextStyle(
              color: AppColors.customerTextPrimary,
              fontSize: 8.5,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _VerificationSectionHeader extends StatelessWidget {
  const _VerificationSectionHeader({
    required this.count,
    required this.pending,
    required this.status,
  });

  final int count;
  final int pending;
  final String status;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  '${_statusLabel(status)} workers',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    color: AppColors.customerTextPrimary,
                    fontSize: 13.2,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  status == 'pending'
                      ? '$pending waiting for review - $count loaded matches'
                      : '$count loaded matches',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: AppColors.customerTextSecondary,
                    fontSize: 8.8,
                    height: 1.3,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          ServlyGlassSurface(
            level: ServlyGlassLevel.customerCard,
            radius: 999,
            blur: 12,
            animateBorder: false,
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                const Icon(
                  Icons.lock_outline_rounded,
                  size: 12,
                  color: AppColors.customerPrimary,
                ),
                const SizedBox(width: 4),
                Text(
                  'Private review',
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: AppColors.customerPrimary,
                    fontSize: 8,
                    fontWeight: FontWeight.w800,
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

class _WorkerVerificationCard extends StatefulWidget {
  const _WorkerVerificationCard({required this.worker, required this.onReview});

  final Map<String, dynamic> worker;
  final Future<void> Function(Map<String, dynamic>, bool) onReview;

  @override
  State<_WorkerVerificationCard> createState() =>
      _WorkerVerificationCardState();
}

class _WorkerVerificationCardState extends State<_WorkerVerificationCard> {
  bool _profileReviewed = false;
  bool _professionalReviewed = false;
  bool _cnicReviewed = false;
  bool _selfieReviewed = false;
  bool _licenceReviewed = false;
  bool _cnicLoaded = false;
  bool _selfieLoaded = false;
  bool _licenceLoaded = false;
  bool _reviewBusy = false;
  bool _reviewEvidenceLoaded = false;
  bool _reviewEvidenceLoading = false;
  String? _reviewEvidenceError;

  Future<void> _loadReviewEvidence() async {
    if (_reviewEvidenceLoaded || _reviewEvidenceLoading) return;
    setState(() {
      _reviewEvidenceLoading = true;
      _reviewEvidenceError = null;
    });
    try {
      final data = await serviceLocator<FirestoreAdminService>()
          .loadWorkerReviewEvidence(widget.worker['uid'] as String);
      widget.worker.addAll(data);
      if (mounted) setState(() => _reviewEvidenceLoaded = true);
    } catch (_) {
      if (mounted) {
        setState(
          () => _reviewEvidenceError =
              'Unable to load private verification evidence. Check your connection and try again.',
        );
      }
    } finally {
      if (mounted) setState(() => _reviewEvidenceLoading = false);
    }
  }

  Future<void> _submitReview(bool approved) async {
    if (_reviewBusy) return;
    setState(() => _reviewBusy = true);
    try {
      await widget.onReview(widget.worker, approved);
    } finally {
      if (mounted) setState(() => _reviewBusy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final worker = widget.worker;
    final status = worker['accountStatus'] == 'suspended'
        ? 'suspended'
        : worker['verificationStatus'] as String? ?? 'none';
    final services =
        (worker['servicesProvided'] as List?)?.whereType<String>().toList() ??
        const <String>[];
    final reviewCount = (worker['reviewCount'] as num?)?.toInt() ?? 0;
    final rating = (worker['ratingAverage'] as num?)?.toDouble() ?? 0;
    final statusColor = _statusColor(status);

    return ServlyGlassSurface(
      level: ServlyGlassLevel.customerLiquid,
      radius: 27,
      blur: 27,
      padding: EdgeInsets.zero,
      child: Theme(
        data: Theme.of(context).copyWith(
          dividerColor: Colors.transparent,
          splashColor: Colors.transparent,
          highlightColor: Colors.transparent,
        ),
        child: ExpansionTile(
          onExpansionChanged: (expanded) {
            if (expanded) _loadReviewEvidence();
          },
          tilePadding: const EdgeInsets.fromLTRB(14, 9, 12, 9),
          childrenPadding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
          iconColor: AppColors.customerPrimary,
          collapsedIconColor: AppColors.customerTextSecondary,
          leading: _VerificationStatusAvatar(status: status),
          title: Text(
            worker['fullName'] as String? ?? 'Worker',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.titleSmall?.copyWith(
              color: AppColors.customerTextPrimary,
              fontSize: 12.4,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.15,
            ),
          ),
          subtitle: Padding(
            padding: const EdgeInsets.only(top: 5),
            child: Wrap(
              spacing: 6,
              runSpacing: 6,
              children: <Widget>[
                _VerificationStatusPill(
                  label: _statusLabel(status),
                  status: status,
                ),
                if (services.isNotEmpty)
                  _VerificationSoftPill(
                    icon: Icons.handyman_outlined,
                    label:
                        '${services.length} service${services.length == 1 ? '' : 's'}',
                  ),
                _VerificationSoftPill(
                  icon: reviewCount == 0
                      ? Icons.fiber_new_rounded
                      : Icons.star_rounded,
                  label: reviewCount == 0
                      ? 'New professional'
                      : '${rating.toStringAsFixed(1)} rating',
                ),
              ],
            ),
          ),
          children: <Widget>[
            Container(
              height: 1,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: <Color>[
                    Colors.transparent,
                    Colors.white.withValues(alpha: 0.72),
                    statusColor.withValues(alpha: 0.16),
                    Colors.transparent,
                  ],
                ),
              ),
            ),
            const SizedBox(height: 13),
            if (_reviewEvidenceLoading)
              const ServlySkeletonBox(height: 96, radius: 18),
            if (_reviewEvidenceError != null)
              _AdminInlineError(
                message: _reviewEvidenceError!,
                onRetry: _loadReviewEvidence,
              ),
            if (!_reviewEvidenceLoaded &&
                !_reviewEvidenceLoading &&
                _reviewEvidenceError == null)
              const Text(
                'Open this application to load private evidence securely.',
              ),
            _VerificationInformationCard(
              children: <Widget>[
                _VerificationInfoRow(
                  icon: Icons.phone_outlined,
                  label: 'Phone',
                  value: worker['phoneNumber'] as String? ?? 'Unavailable',
                ),
                _VerificationInfoRow(
                  icon: Icons.work_history_outlined,
                  label: 'Experience',
                  value: '${worker['yearsExperience'] ?? 0} years',
                ),
                _VerificationInfoRow(
                  icon: Icons.location_on_outlined,
                  label: 'Address',
                  value: _formatAddress(worker['permanentAddress']),
                ),
                _VerificationInfoRow(
                  icon: Icons.star_outline_rounded,
                  label: 'Rating',
                  value: reviewCount == 0
                      ? 'New'
                      : '${rating.toStringAsFixed(1)} ($reviewCount)',
                ),
                if (services.isNotEmpty)
                  _VerificationInfoRow(
                    icon: Icons.handyman_outlined,
                    label: 'Services',
                    value: services.join(', '),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            const _VerificationEvidenceHeader(),
            const SizedBox(height: 9),
            _PrivateDocumentPreview(
              label: 'CNIC',
              storagePath: worker['cnicStoragePath'] as String?,
              loadBytes: () => WorkerDocumentStorageService().loadCnic(
                workerId: worker['uid'] as String,
              ),
              onLoadState: (loaded) {
                if (mounted && _cnicLoaded != loaded) {
                  setState(() => _cnicLoaded = loaded);
                }
              },
            ),
            const SizedBox(height: 10),
            _PrivateDocumentPreview(
              label: 'Verification Selfie',
              storagePath: worker['selfieStoragePath'] as String?,
              loadBytes: () => WorkerDocumentStorageService().loadSelfie(
                workerId: worker['uid'] as String,
              ),
              onLoadState: (loaded) {
                if (mounted && _selfieLoaded != loaded) {
                  setState(() => _selfieLoaded = loaded);
                }
              },
            ),
            if (services
                .map((value) => value.trim().toLowerCase())
                .contains('driver')) ...<Widget>[
              const SizedBox(height: 10),
              _PrivateDocumentPreview(
                label: 'Driving Licence',
                storagePath: worker['drivingLicenseStoragePath'] as String?,
                loadBytes: () => WorkerDocumentStorageService()
                    .loadDrivingLicense(workerId: worker['uid'] as String),
                onLoadState: (loaded) {
                  if (mounted && _licenceLoaded != loaded) {
                    setState(() => _licenceLoaded = loaded);
                  }
                },
              ),
              const SizedBox(height: 10),
              _VerificationInformationCard(
                children: <Widget>[
                  _VerificationInfoRow(
                    icon: Icons.badge_outlined,
                    label: 'Licence category',
                    value: switch (worker['drivingLicenseCategory']
                        as String?) {
                      'car_ltv' => 'Car / LTV',
                      'htv' => 'HTV',
                      'psv' => 'PSV',
                      'other' => 'Other',
                      _ => 'Unavailable',
                    },
                  ),
                  _VerificationInfoRow(
                    icon: Icons.event_outlined,
                    label: 'Licence expiry',
                    value: worker['drivingLicenseExpiry'] is Timestamp
                        ? _formatAdminDate(
                            (worker['drivingLicenseExpiry'] as Timestamp)
                                .toDate(),
                          )
                        : 'Unavailable',
                  ),
                ],
              ),
            ],
            const SizedBox(height: 13),
            if (status == 'pending') ...<Widget>[
              _VerificationChecklist(
                isDriver: services
                    .map((value) => value.trim().toLowerCase())
                    .contains('driver'),
                profileReviewed: _profileReviewed,
                professionalReviewed: _professionalReviewed,
                cnicReviewed: _cnicReviewed,
                selfieReviewed: _selfieReviewed,
                licenceReviewed: _licenceReviewed,
                onChanged: (key, value) => setState(() {
                  switch (key) {
                    case 'profile':
                      _profileReviewed = value;
                    case 'professional':
                      _professionalReviewed = value;
                    case 'cnic':
                      _cnicReviewed = value;
                    case 'selfie':
                      _selfieReviewed = value;
                    case 'licence':
                      _licenceReviewed = value;
                  }
                }),
              ),
              const SizedBox(height: 11),
            ],
            _VerificationReviewNotice(status: status),
            const SizedBox(height: 11),
            if (status == 'pending')
              Row(
                children: <Widget>[
                  Expanded(
                    child: _VerificationReviewButton(
                      label: _reviewBusy ? 'Rejecting...' : 'Reject',
                      icon: Icons.close_rounded,
                      color: AppColors.error,
                      filled: false,
                      onPressed: _reviewBusy
                          ? null
                          : () => _submitReview(false),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _VerificationReviewButton(
                      label: _reviewBusy ? 'Approving...' : 'Approve',
                      icon: Icons.verified_rounded,
                      color: AppColors.customerPrimary,
                      filled: true,
                      onPressed: !_reviewBusy && _canApprove(worker, services)
                          ? () => _submitReview(true)
                          : null,
                    ),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }

  bool _canApprove(Map<String, dynamic> worker, List<String> services) {
    final driver = services
        .map((value) => value.trim().toLowerCase())
        .contains('driver');
    final expiry = worker['drivingLicenseExpiry'];
    final driverValid =
        !driver ||
        (_licenceLoaded &&
            worker['drivingLicenseCategory'] is String &&
            expiry is Timestamp &&
            expiry.toDate().isAfter(DateTime.now()));
    final professionalAvailable =
        services.isNotEmpty &&
        ((worker['yearsExperience'] as num?)?.toInt() ?? 0) >= 0;
    return _cnicLoaded &&
        _selfieLoaded &&
        driverValid &&
        professionalAvailable &&
        _profileReviewed &&
        _professionalReviewed &&
        _cnicReviewed &&
        _selfieReviewed &&
        (!driver || _licenceReviewed);
  }
}

class _VerificationChecklist extends StatelessWidget {
  const _VerificationChecklist({
    required this.isDriver,
    required this.profileReviewed,
    required this.professionalReviewed,
    required this.cnicReviewed,
    required this.selfieReviewed,
    required this.licenceReviewed,
    required this.onChanged,
  });
  final bool isDriver,
      profileReviewed,
      professionalReviewed,
      cnicReviewed,
      selfieReviewed,
      licenceReviewed;
  final void Function(String, bool) onChanged;
  @override
  Widget build(BuildContext context) => _VerificationInformationCard(
    children: [
      Text(
        'Verification checklist',
        style: Theme.of(context).textTheme.titleSmall,
      ),
      _check('profile', 'Profile information reviewed', profileReviewed),
      _check(
        'professional',
        'Professional/service information reviewed',
        professionalReviewed,
      ),
      _check('cnic', 'CNIC reviewed', cnicReviewed),
      _check('selfie', 'Selfie reviewed', selfieReviewed),
      if (isDriver)
        _check('licence', 'Driver licence reviewed', licenceReviewed),
    ],
  );
  Widget _check(String key, String label, bool value) => CheckboxListTile(
    contentPadding: EdgeInsets.zero,
    dense: true,
    value: value,
    onChanged: (next) => onChanged(key, next ?? false),
    title: Text(label),
  );
}

class _AdminInlineError extends StatelessWidget {
  const _AdminInlineError({required this.message, required this.onRetry});
  final String message;
  final VoidCallback onRetry;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: DecoratedBox(
      decoration: BoxDecoration(
        color: AppColors.error.withValues(alpha: .07),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            const Icon(Icons.error_outline_rounded, color: AppColors.error),
            const SizedBox(width: 10),
            Expanded(child: Text(message)),
            TextButton(onPressed: onRetry, child: const Text('Retry')),
          ],
        ),
      ),
    ),
  );
}

class _VerificationEvidenceHeader extends StatelessWidget {
  const _VerificationEvidenceHeader();

  @override
  Widget build(BuildContext context) {
    return Row(
      children: <Widget>[
        SizedBox(
          width: 34,
          height: 34,
          child: ServlyGlassSurface(
            level: ServlyGlassLevel.customerCard,
            radius: 12,
            blur: 13,
            animateBorder: false,
            padding: EdgeInsets.zero,
            child: const Center(
              child: Icon(
                Icons.lock_person_outlined,
                size: 16,
                color: AppColors.customerPrimary,
              ),
            ),
          ),
        ),
        const SizedBox(width: 9),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                'Private verification evidence',
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                  color: AppColors.customerTextPrimary,
                  fontSize: 10.8,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                'Review identity documents carefully before making a verification decision.',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: AppColors.customerTextSecondary,
                  fontSize: 8.5,
                  height: 1.35,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _VerificationReviewNotice extends StatelessWidget {
  const _VerificationReviewNotice({required this.status});

  final String status;

  @override
  Widget build(BuildContext context) {
    final color = _statusColor(status);
    final message = switch (status) {
      'approved' => 'This worker is currently approved.',
      'rejected' => 'This worker was rejected and may resubmit verification.',
      'suspended' =>
        'This worker account is suspended. Verification state is preserved.',
      'pending' => 'This submission is waiting for an administrator decision.',
      _ => 'This worker has not completed a verified approval state yet.',
    };

    return ServlyGlassSurface(
      level: ServlyGlassLevel.customerCard,
      radius: 17,
      blur: 14,
      animateBorder: false,
      padding: const EdgeInsets.fromLTRB(10, 9, 10, 9),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Icon(
            status == 'approved'
                ? Icons.verified_outlined
                : status == 'rejected'
                ? Icons.error_outline_rounded
                : Icons.info_outline_rounded,
            size: 16,
            color: color,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: AppColors.customerTextSecondary,
                fontSize: 8.6,
                height: 1.35,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _VerificationInformationCard extends StatelessWidget {
  const _VerificationInformationCard({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return ServlyGlassSurface(
      level: ServlyGlassLevel.customerCard,
      radius: 20,
      blur: 17,
      animateBorder: false,
      padding: const EdgeInsets.fromLTRB(11, 10, 11, 10),
      child: Column(children: _withSpacing(children)),
    );
  }

  List<Widget> _withSpacing(List<Widget> items) {
    final widgets = <Widget>[];
    for (var index = 0; index < items.length; index++) {
      widgets.add(items[index]);
      if (index != items.length - 1) {
        widgets.add(const SizedBox(height: 9));
      }
    }
    return widgets;
  }
}

class _VerificationInfoRow extends StatelessWidget {
  const _VerificationInfoRow({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        SizedBox(
          width: 31,
          height: 31,
          child: ServlyGlassSurface(
            level: ServlyGlassLevel.customerCard,
            radius: 11,
            blur: 11,
            animateBorder: false,
            padding: EdgeInsets.zero,
            child: Center(
              child: Icon(icon, size: 14, color: AppColors.customerPrimary),
            ),
          ),
        ),
        const SizedBox(width: 8),
        SizedBox(
          width: 76,
          child: Padding(
            padding: const EdgeInsets.only(top: 7),
            child: Text(
              label,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: AppColors.customerTextMuted,
                fontSize: 8.3,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              value,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: AppColors.customerTextPrimary,
                fontSize: 9.4,
                height: 1.35,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _VerificationStatusAvatar extends StatelessWidget {
  const _VerificationStatusAvatar({required this.status});

  final String status;

  @override
  Widget build(BuildContext context) {
    final color = _statusColor(status);
    final icon = switch (status) {
      'approved' => Icons.verified_rounded,
      'rejected' => Icons.error_outline_rounded,
      'suspended' => Icons.block_rounded,
      _ => Icons.hourglass_top_rounded,
    };

    return SizedBox(
      width: 48,
      height: 48,
      child: ServlyGlassSurface(
        level: ServlyGlassLevel.customerCard,
        radius: 17,
        blur: 15,
        animateBorder: false,
        padding: EdgeInsets.zero,
        child: Center(
          child: Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: color.withValues(alpha: 0.10),
              border: Border.all(color: color.withValues(alpha: 0.18)),
              boxShadow: <BoxShadow>[
                BoxShadow(color: color.withValues(alpha: 0.12), blurRadius: 11),
              ],
            ),
            child: Icon(icon, size: 17, color: color),
          ),
        ),
      ),
    );
  }
}

class _VerificationStatusPill extends StatelessWidget {
  const _VerificationStatusPill({required this.label, required this.status});

  final String label;
  final String status;

  @override
  Widget build(BuildContext context) {
    final color = _statusColor(status);

    return ServlyGlassSurface(
      level: ServlyGlassLevel.customerCard,
      radius: 999,
      blur: 11,
      animateBorder: false,
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 5),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: color,
              boxShadow: <BoxShadow>[
                BoxShadow(color: color.withValues(alpha: 0.26), blurRadius: 6),
              ],
            ),
          ),
          const SizedBox(width: 5),
          Text(
            label,
            style: TextStyle(
              color: color,
              fontSize: 7.8,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }
}

class _VerificationSoftPill extends StatelessWidget {
  const _VerificationSoftPill({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return ServlyGlassSurface(
      level: ServlyGlassLevel.customerCard,
      radius: 999,
      blur: 11,
      animateBorder: false,
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 5),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(icon, size: 10, color: AppColors.customerPrimary),
          const SizedBox(width: 4),
          Text(
            label,
            style: const TextStyle(
              color: AppColors.customerTextSecondary,
              fontSize: 7.8,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _VerificationReviewButton extends StatelessWidget {
  const _VerificationReviewButton({
    required this.label,
    required this.icon,
    required this.color,
    required this.filled,
    required this.onPressed,
  });

  final String label;
  final IconData icon;
  final Color color;
  final bool filled;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      child: GestureDetector(
        onTap: onPressed,
        child: Opacity(
          opacity: onPressed == null ? .45 : 1,
          child: Container(
            height: 48,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              gradient: filled ? AppGradients.customerButton : null,
              color: filled ? null : Colors.white.withValues(alpha: 0.40),
              border: Border.all(
                color: filled
                    ? Colors.white.withValues(alpha: 0.70)
                    : color.withValues(alpha: 0.24),
              ),
              boxShadow: filled ? AppShadows.customerGlow : null,
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Icon(icon, size: 17, color: filled ? Colors.white : color),
                const SizedBox(width: 7),
                Text(
                  label,
                  style: TextStyle(
                    color: filled ? Colors.white : color,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ============================================================================
// PRIVATE VERIFICATION DOCUMENT
// ============================================================================

String _formatAdminDate(DateTime value) =>
    '${value.day.toString().padLeft(2, '0')}/'
    '${value.month.toString().padLeft(2, '0')}/'
    '${value.year}';

class _PrivateDocumentPreview extends StatefulWidget {
  const _PrivateDocumentPreview({
    required this.label,
    required this.storagePath,
    required this.loadBytes,
    this.onLoadState,
  });

  final String label;
  final String? storagePath;
  final Future<Uint8List> Function() loadBytes;
  final ValueChanged<bool>? onLoadState;

  @override
  State<_PrivateDocumentPreview> createState() =>
      _PrivateDocumentPreviewState();
}

class _PrivateDocumentPreviewState extends State<_PrivateDocumentPreview> {
  late Future<Uint8List?> _future;
  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  @override
  void didUpdateWidget(covariant _PrivateDocumentPreview oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.storagePath != widget.storagePath ||
        oldWidget.loadBytes != widget.loadBytes) {
      _future = _load();
    }
  }

  Future<Uint8List?> _load() async {
    if (widget.storagePath == null || widget.storagePath!.isEmpty) {
      _report(false);
      return null;
    }
    try {
      final bytes = await widget.loadBytes();
      final valid = bytes.isNotEmpty;
      _report(valid);
      return valid ? bytes : null;
    } catch (_) {
      _report(false);
      rethrow;
    }
  }

  void _report(bool value) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.onLoadState?.call(value);
    });
  }

  void _retry() {
    widget.onLoadState?.call(false);
    setState(() => _future = _load());
  }

  @override
  Widget build(BuildContext context) {
    return ServlyGlassSurface(
      level: ServlyGlassLevel.customerCard,
      radius: 22,
      blur: 18,
      animateBorder: false,
      padding: const EdgeInsets.fromLTRB(10, 10, 10, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              SizedBox(
                width: 34,
                height: 34,
                child: ServlyGlassSurface(
                  level: ServlyGlassLevel.customerCard,
                  radius: 12,
                  blur: 12,
                  animateBorder: false,
                  padding: EdgeInsets.zero,
                  child: const Center(
                    child: Icon(
                      Icons.shield_outlined,
                      size: 15,
                      color: AppColors.customerPrimary,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  widget.label,
                  style: Theme.of(context).textTheme.labelLarge?.copyWith(
                    color: AppColors.customerTextPrimary,
                    fontSize: 10.2,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              const Icon(
                Icons.lock_outline_rounded,
                size: 15,
                color: AppColors.customerTextMuted,
              ),
            ],
          ),
          const SizedBox(height: 9),
          ClipRRect(
            borderRadius: BorderRadius.circular(17),
            child: Container(
              height: 190,
              width: double.infinity,
              decoration: BoxDecoration(
                color: AppColors.customerGlassWhite.withValues(alpha: 0.48),
                border: Border.all(
                  color: AppColors.customerGlassBorder.withValues(alpha: 0.78),
                ),
              ),
              child: widget.storagePath == null || widget.storagePath!.isEmpty
                  ? _VerificationDocumentUnavailable(onRetry: _retry)
                  : FutureBuilder<Uint8List?>(
                      future: _future,
                      builder: (context, snapshot) {
                        if (snapshot.hasError) {
                          return _VerificationDocumentUnavailable(
                            message: 'Unable to load private document',
                            onRetry: _retry,
                          );
                        }

                        if (!snapshot.hasData) {
                          return const Padding(
                            padding: EdgeInsets.all(10),
                            child: ServlySkeletonBox(height: 150, radius: 17),
                          );
                        }

                        return Image.memory(
                          snapshot.data!,
                          fit: BoxFit.cover,
                          errorBuilder: (context, error, stackTrace) {
                            return _VerificationDocumentUnavailable(
                              message: 'Unable to display document',
                              onRetry: _retry,
                            );
                          },
                        );
                      },
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

class _VerificationDocumentUnavailable extends StatelessWidget {
  const _VerificationDocumentUnavailable({
    this.message = 'Document unavailable',
    this.onRetry,
  });

  final String message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          SizedBox(
            width: 42,
            height: 42,
            child: ServlyGlassSurface(
              level: ServlyGlassLevel.customerCard,
              radius: 15,
              blur: 13,
              animateBorder: false,
              padding: EdgeInsets.zero,
              child: const Center(
                child: Icon(
                  Icons.image_not_supported_outlined,
                  size: 19,
                  color: AppColors.customerTextMuted,
                ),
              ),
            ),
          ),
          const SizedBox(height: 7),
          Text(
            message,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: AppColors.customerTextSecondary,
              fontSize: 8.8,
            ),
          ),
          if (onRetry != null) ...[
            const SizedBox(height: 8),
            TextButton(onPressed: onRetry, child: const Text('Retry')),
          ],
        ],
      ),
    );
  }
}

class _VerificationLoadingState extends StatelessWidget {
  const _VerificationLoadingState();

  @override
  Widget build(BuildContext context) {
    return ListView(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(18, 14, 18, 30),
      children: <Widget>[
        ServlyGlassSurface(
          level: ServlyGlassLevel.customerLiquid,
          radius: 30,
          blur: 28,
          padding: const EdgeInsets.all(14),
          child: const Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              ServlySkeletonBox(height: 62, radius: 20),
              SizedBox(height: 11),
              ServlySkeletonBox(height: 36, radius: 18),
            ],
          ),
        ),
        const SizedBox(height: 13),
        for (var index = 0; index < 3; index++) ...<Widget>[
          ServlyGlassSurface(
            level: ServlyGlassLevel.customerCard,
            radius: 24,
            blur: 18,
            padding: const EdgeInsets.all(12),
            child: const ServlySkeletonBox(height: 72, radius: 18),
          ),
          if (index != 2) const SizedBox(height: 10),
        ],
      ],
    );
  }
}

class _VerificationDialogAction extends StatelessWidget {
  const _VerificationDialogAction({
    required this.label,
    required this.onPressed,
    required this.filled,
  });

  final String label;
  final VoidCallback onPressed;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: GestureDetector(
        onTap: onPressed,
        child: Container(
          height: 47,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            gradient: filled ? AppGradients.customerButton : null,
            color: filled ? null : Colors.white.withValues(alpha: 0.40),
            border: Border.all(
              color: filled
                  ? Colors.white.withValues(alpha: 0.70)
                  : AppColors.customerBorder.withValues(alpha: 0.72),
            ),
            boxShadow: filled ? AppShadows.customerGlow : null,
          ),
          child: Text(
            label,
            style: TextStyle(
              color: filled ? Colors.white : AppColors.customerTextSecondary,
              fontSize: 10.4,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
      ),
    );
  }
}

InputDecoration _verificationDialogFieldDecoration() {
  final border = OutlineInputBorder(
    borderRadius: BorderRadius.circular(17),
    borderSide: BorderSide(
      color: AppColors.customerGlassBorder.withValues(alpha: 0.82),
    ),
  );

  return InputDecoration(
    labelText: 'Reason shown to worker',
    alignLabelWithHint: true,
    filled: true,
    fillColor: AppColors.customerGlassWhite.withValues(alpha: 0.52),
    labelStyle: const TextStyle(
      color: AppColors.customerTextSecondary,
      fontSize: 10,
      fontWeight: FontWeight.w600,
    ),
    floatingLabelStyle: const TextStyle(
      color: AppColors.customerPrimary,
      fontSize: 10,
      fontWeight: FontWeight.w700,
    ),
    counterStyle: const TextStyle(
      color: AppColors.customerTextMuted,
      fontSize: 8.2,
    ),
    enabledBorder: border,
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(17),
      borderSide: BorderSide(
        color: AppColors.customerPrimary.withValues(alpha: 0.62),
        width: 1.35,
      ),
    ),
    contentPadding: const EdgeInsets.fromLTRB(13, 14, 13, 14),
  );
}

// ============================================================================
// USERS
// ============================================================================

class _UsersTab extends StatefulWidget {
  const _UsersTab({
    required this.service,
    required this.adminId,
    required this.onSetSuspended,
  });

  final FirestoreAdminService service;
  final String adminId;
  final Future<bool> Function(String, bool, VoidCallback) onSetSuspended;

  @override
  State<_UsersTab> createState() => _UsersTabState();
}

class _UsersTabState extends State<_UsersTab> {
  static const int _pageSize = 25;

  final TextEditingController _searchController = TextEditingController();
  final List<Map<String, dynamic>> _users = <Map<String, dynamic>>[];
  final Set<String> _busyUserIds = <String>{};

  DocumentSnapshot<Map<String, dynamic>>? _cursor;
  AdminUserCounts? _counts;

  String _selectedSegment = 'all';
  bool _loading = true;
  bool _loadingMore = false;
  bool _hasMore = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadInitial();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadInitial() async {
    setState(() {
      _loading = true;
      _loadingMore = false;
      _error = null;
      _users.clear();
      _cursor = null;
      _hasMore = true;
    });

    try {
      final pageFuture = widget.service.fetchUsersPage(pageSize: _pageSize);
      final countsFuture = widget.service.fetchUserCounts();
      final page = await pageFuture;
      final counts = await countsFuture;

      if (!mounted) return;
      setState(() {
        _users.addAll(page.users);
        _cursor = page.cursor;
        _hasMore = page.hasMore;
        _counts = counts;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'Unable to load users. Check your connection and try again.';
      });
    } finally {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  Future<void> _loadMore() async {
    if (_loadingMore || !_hasMore) return;

    setState(() {
      _loadingMore = true;
      _error = null;
    });

    try {
      final page = await widget.service.fetchUsersPage(
        startAfter: _cursor,
        pageSize: _pageSize,
      );
      if (!mounted) return;

      setState(() {
        _users.addAll(page.users);
        _cursor = page.cursor;
        _hasMore = page.hasMore;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error =
            'Unable to load more users. Check your connection and try again.';
      });
    } finally {
      if (mounted) {
        setState(() => _loadingMore = false);
      }
    }
  }

  bool _matchesSegment(Map<String, dynamic> user) {
    return switch (_selectedSegment) {
      'customers' => user['role'] == 'customer',
      'workers' => user['role'] == 'worker',
      'suspended' => user['accountStatus'] == 'suspended',
      _ => true,
    };
  }

  bool _matchesSearch(Map<String, dynamic> user) {
    final query = _searchController.text.trim().toLowerCase();
    if (query.isEmpty) return true;

    final name = (user['fullName'] as String? ?? '').toLowerCase();
    final phone = (user['phoneNumber'] as String? ?? '')
        .replaceAll(RegExp(r'\s+'), '')
        .toLowerCase();
    final uid = (user['uid'] as String? ?? '').toLowerCase();
    final normalizedQuery = query.replaceAll(RegExp(r'\s+'), '');

    return name.contains(query) ||
        phone.contains(normalizedQuery) ||
        uid.contains(query);
  }

  List<Map<String, dynamic>> get _visibleUsers {
    return _users
        .where((user) => _matchesSegment(user) && _matchesSearch(user))
        .toList();
  }

  int _countForSegment(String segment) {
    final counts = _counts;
    if (counts == null) return 0;

    return switch (segment) {
      'customers' => counts.customers,
      'workers' => counts.workers,
      'suspended' => counts.suspended,
      _ => counts.total,
    };
  }

  Future<void> _setStatus(Map<String, dynamic> user) async {
    final id = user['uid'] as String;
    if (_busyUserIds.contains(id)) return;

    final accountStatus = user['accountStatus'];
    final explicitNonAdmin = user['isAdmin'] == false;
    final validStatus =
        accountStatus == 'active' || accountStatus == 'suspended';

    if (!explicitNonAdmin || !validStatus) {
      if (mounted) {
        setState(() {
          _error =
              'This account has invalid legacy status data. Repair the profile before changing account status.';
        });
      }
      return;
    }

    final suspended = accountStatus == 'suspended';
    DateTime? busyStartedAt;

    try {
      final changed = await widget.onSetSuspended(id, !suspended, () {
        if (!mounted || _busyUserIds.contains(id)) return;

        busyStartedAt = DateTime.now();

        setState(() {
          _busyUserIds.add(id);
        });
      });

      if (changed) {
        await _loadInitial();
      }
    } finally {
      final startedAt = busyStartedAt;

      if (startedAt != null) {
        const minimumBusyDuration = Duration(milliseconds: 400);
        final elapsed = DateTime.now().difference(startedAt);

        if (elapsed < minimumBusyDuration) {
          await Future<void>.delayed(minimumBusyDuration - elapsed);
        }
      }

      if (mounted && _busyUserIds.contains(id)) {
        setState(() {
          _busyUserIds.remove(id);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const _AdminLoading();
    }

    final visible = _visibleUsers;

    return RefreshIndicator(
      onRefresh: _loadInitial,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(
          parent: BouncingScrollPhysics(),
        ),
        padding: const EdgeInsets.fromLTRB(18, 14, 18, 30),
        children: <Widget>[
          _UsersControlPanel(
            selectedSegment: _selectedSegment,
            searchController: _searchController,
            countForSegment: _countForSegment,
            onSegmentChanged: (segment) {
              setState(() => _selectedSegment = segment);
            },
            onSearchChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 12),
          if (_error != null)
            _AdminInlineError(
              message: _error!,
              onRetry: _users.isEmpty ? _loadInitial : _loadMore,
            ),
          if (visible.isEmpty)
            _AdminEmpty(
              icon: Icons.people_outline_rounded,
              title: 'No matching users',
              message: _hasMore
                  ? 'No loaded users match these filters. Load more records or change the filters.'
                  : 'No users match the current filters.',
            )
          else
            for (var index = 0; index < visible.length; index++) ...<Widget>[
              _AdminUserCard(
                user: visible[index],
                adminId: widget.adminId,
                busy: _busyUserIds.contains(visible[index]['uid']),
                onSetStatus: () => _setStatus(visible[index]),
              ),
              if (index != visible.length - 1) const SizedBox(height: 9),
            ],
          if (_hasMore) ...<Widget>[
            const SizedBox(height: 14),
            SizedBox(
              height: 46,
              child: FilledButton.tonalIcon(
                onPressed: _loadingMore ? null : _loadMore,
                icon: Icon(
                  _loadingMore
                      ? Icons.hourglass_top_rounded
                      : Icons.expand_more_rounded,
                  size: 17,
                ),
                label: Text(
                  _loadingMore ? 'Loading more...' : 'Load more users',
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _UsersControlPanel extends StatelessWidget {
  const _UsersControlPanel({
    required this.selectedSegment,
    required this.searchController,
    required this.countForSegment,
    required this.onSegmentChanged,
    required this.onSearchChanged,
  });

  final String selectedSegment;
  final TextEditingController searchController;
  final int Function(String) countForSegment;
  final ValueChanged<String> onSegmentChanged;
  final ValueChanged<String> onSearchChanged;

  @override
  Widget build(BuildContext context) {
    const segments = <String, String>{
      'all': 'All',
      'customers': 'Customers',
      'workers': 'Workers',
      'suspended': 'Suspended',
    };

    return ServlyGlassSurface(
      level: ServlyGlassLevel.customerCard,
      radius: 22,
      blur: 18,
      animateBorder: false,
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(
            'Users',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              color: AppColors.customerTextPrimary,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            'Review accounts and manage suspension status. Administrator authority remains protected.',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: AppColors.customerTextSecondary,
              fontSize: 8.8,
              height: 1.35,
            ),
          ),
          const SizedBox(height: 11),
          TextField(
            controller: searchController,
            onChanged: onSearchChanged,
            decoration: InputDecoration(
              hintText: 'Search loaded users by name, phone or UID',
              prefixIcon: const Icon(Icons.search_rounded, size: 18),
              suffixIcon: searchController.text.isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'Clear search',
                      onPressed: () {
                        searchController.clear();
                        onSearchChanged('');
                      },
                      icon: const Icon(Icons.close_rounded, size: 17),
                    ),
              isDense: true,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(15),
              ),
            ),
          ),
          const SizedBox(height: 10),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: segments.entries.map((entry) {
                final selected = selectedSegment == entry.key;
                return Padding(
                  padding: const EdgeInsets.only(right: 7),
                  child: ChoiceChip(
                    selected: selected,
                    onSelected: (_) => onSegmentChanged(entry.key),
                    label: Text('${entry.value} ${countForSegment(entry.key)}'),
                  ),
                );
              }).toList(),
            ),
          ),
          const SizedBox(height: 7),
          Text(
            'Search applies to users loaded so far. Use Load more users to extend the local result set.',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: AppColors.customerTextSecondary,
              fontSize: 8.1,
            ),
          ),
        ],
      ),
    );
  }
}

class _AdminUserCard extends StatelessWidget {
  const _AdminUserCard({
    required this.user,
    required this.adminId,
    required this.busy,
    required this.onSetStatus,
  });

  final Map<String, dynamic> user;
  final String adminId;
  final bool busy;
  final VoidCallback onSetStatus;

  @override
  Widget build(BuildContext context) {
    final id = user['uid'] as String;
    final accountStatus = user['accountStatus'];
    final suspended = accountStatus == 'suspended';
    final validAccountStatus =
        accountStatus == 'active' || accountStatus == 'suspended';
    final explicitNonAdmin = user['isAdmin'] == false;
    final isSelf = id == adminId;
    final isAdmin = user['isAdmin'] == true;
    final role = user['role'] as String?;
    final services =
        (user['servicesProvided'] as List?)?.whereType<String>().toList() ??
        const <String>[];

    return ServlyGlassSurface(
      level: ServlyGlassLevel.customerCard,
      radius: 20,
      blur: 16,
      animateBorder: false,
      padding: EdgeInsets.zero,
      child: ExpansionTile(
        tilePadding: const EdgeInsets.fromLTRB(12, 7, 10, 7),
        childrenPadding: const EdgeInsets.fromLTRB(12, 0, 12, 13),
        leading: Container(
          width: 42,
          height: 42,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: (suspended ? AppColors.error : AppColors.customerPrimary)
                .withValues(alpha: 0.08),
          ),
          child: Icon(
            suspended
                ? Icons.person_off_outlined
                : role == 'worker'
                ? Icons.handyman_outlined
                : Icons.account_circle_outlined,
            color: suspended ? AppColors.error : AppColors.customerPrimary,
            size: 20,
          ),
        ),
        title: Text(
          user['fullName'] as String? ?? 'Servly user',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.titleSmall?.copyWith(
            color: AppColors.customerTextPrimary,
            fontSize: 11.3,
            fontWeight: FontWeight.w700,
          ),
        ),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Wrap(
            spacing: 5,
            runSpacing: 4,
            children: <Widget>[
              _SoftPill(
                icon: role == 'worker'
                    ? Icons.handyman_outlined
                    : Icons.person_outline_rounded,
                label: role ?? 'No role',
              ),
              _StatusPill(
                label: !validAccountStatus
                    ? 'Invalid'
                    : (suspended ? 'Suspended' : 'Active'),
                status: !validAccountStatus
                    ? 'invalid'
                    : (suspended ? 'suspended' : 'active'),
              ),
              if (isAdmin)
                _SoftPill(
                  icon: Icons.admin_panel_settings_outlined,
                  label: '${user['adminRole'] ?? 'Admin'}',
                ),
              if (isSelf)
                const _SoftPill(icon: Icons.person_pin_outlined, label: 'You'),
            ],
          ),
        ),
        children: <Widget>[
          _AdminInformationCard(
            children: <Widget>[
              _AdminInfoRow(
                icon: Icons.phone_outlined,
                label: 'Phone',
                value: user['phoneNumber'] as String? ?? 'Unavailable',
              ),
              _AdminInfoRow(
                icon: Icons.fingerprint_rounded,
                label: 'UID',
                value: id,
              ),
              _AdminInfoRow(
                icon: Icons.event_outlined,
                label: 'Created',
                value: _formatTimestamp(user['createdAt']),
              ),
              if (role == 'worker')
                _AdminInfoRow(
                  icon: Icons.verified_user_outlined,
                  label: 'Verification',
                  value: _statusLabel(
                    user['verificationStatus'] as String? ?? 'unknown',
                  ),
                ),
              if (role == 'worker' && services.isNotEmpty)
                _AdminInfoRow(
                  icon: Icons.handyman_outlined,
                  label: 'Services',
                  value: services.join(', '),
                ),
              if (suspended &&
                  (user['suspensionReason'] as String?)?.trim().isNotEmpty ==
                      true)
                _AdminInfoRow(
                  icon: Icons.info_outline_rounded,
                  label: 'Reason',
                  value: (user['suspensionReason'] as String).trim(),
                ),
            ],
          ),
          const SizedBox(height: 10),
          if (isAdmin)
            const _AdminInlineNotice(
              icon: Icons.admin_panel_settings_outlined,
              message:
                  'Administrator account status is protected. Use Admin Management for administrator authority changes.',
            )
          else
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: busy || !validAccountStatus || !explicitNonAdmin
                    ? null
                    : onSetStatus,
                icon: Icon(
                  suspended
                      ? Icons.person_add_alt_1_rounded
                      : Icons.person_off_outlined,
                  size: 17,
                ),
                label: Text(
                  busy
                      ? (suspended ? 'Reactivating...' : 'Suspending...')
                      : (!validAccountStatus || !explicitNonAdmin
                            ? 'Repair required'
                            : (suspended ? 'Reactivate' : 'Suspend')),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _AdminInlineNotice extends StatelessWidget {
  const _AdminInlineNotice({required this.icon, required this.message});

  final IconData icon;
  final String message;

  @override
  Widget build(BuildContext context) {
    return ServlyGlassSurface(
      level: ServlyGlassLevel.customerCard,
      radius: 15,
      blur: 12,
      animateBorder: false,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Icon(icon, size: 16, color: AppColors.customerPrimary),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: AppColors.customerTextSecondary,
                fontSize: 8.6,
                height: 1.35,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
// ============================================================================
// BOOKINGS
// ============================================================================

class _BookingsTab extends StatefulWidget {
  const _BookingsTab({required this.service});

  final FirestoreAdminService service;

  @override
  State<_BookingsTab> createState() => _BookingsTabState();
}

class _BookingsTabState extends State<_BookingsTab> {
  static const int _pageSize = 25;
  static const Set<String> _activeStatuses = <String>{
    'searching',
    'workerSelected',
    'workerArriving',
    'arrived',
    'inProgress',
  };
  static const Set<String> _scheduledQueueStatuses = <String>{
    'searching',
    'workerSelected',
  };
  static const List<String> _services = <String>[
    'All services',
    'Plumber',
    'Electrician',
    'Home Cleaner',
    'Cook',
    'Driver',
  ];

  final TextEditingController _searchController = TextEditingController();
  final List<Map<String, dynamic>> _bookings = <Map<String, dynamic>>[];

  DocumentSnapshot<Map<String, dynamic>>? _cursor;

  String _segment = 'active';
  String _serviceFilter = 'All services';
  String _typeFilter = 'all';
  String _dateFilter = 'all';

  bool _loading = true;
  bool _loadingMore = false;
  bool _hasMore = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadInitial();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadInitial() async {
    setState(() {
      _loading = true;
      _loadingMore = false;
      _hasMore = true;
      _cursor = null;
      _bookings.clear();
      _error = null;
    });

    try {
      final page = await widget.service.fetchBookingsPage(pageSize: _pageSize);
      if (!mounted) return;

      setState(() {
        _bookings.addAll(page.bookings);
        _cursor = page.cursor;
        _hasMore = page.hasMore;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error =
            'Unable to load bookings. Check your connection and try again.';
      });
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _loadMore() async {
    if (_loadingMore || !_hasMore) return;

    setState(() {
      _loadingMore = true;
      _error = null;
    });

    try {
      final page = await widget.service.fetchBookingsPage(
        startAfter: _cursor,
        pageSize: _pageSize,
      );
      if (!mounted) return;

      setState(() {
        _bookings.addAll(page.bookings);
        _cursor = page.cursor;
        _hasMore = page.hasMore;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error =
            'Unable to load more bookings. Check your connection and try again.';
      });
    } finally {
      if (mounted) setState(() => _loadingMore = false);
    }
  }

  bool _matchesSegment(Map<String, dynamic> booking) {
    final status = booking['status'] as String? ?? 'unknown';
    final type = booking['bookingType'] as String? ?? 'instant';

    return switch (_segment) {
      'scheduled' =>
        type == 'scheduled' && _scheduledQueueStatuses.contains(status),
      'completed' => status == 'completed',
      'cancelled' => status == 'cancelled' || status == 'expired',
      _ =>
        _activeStatuses.contains(status) &&
            !(type == 'scheduled' && _scheduledQueueStatuses.contains(status)),
    };
  }

  bool _matchesSearch(Map<String, dynamic> booking) {
    final query = _searchController.text.trim().toLowerCase();
    if (query.isEmpty) return true;

    final customer =
        booking['customerProfile'] as Map<String, dynamic>? ??
        const <String, dynamic>{};
    final worker =
        booking['workerProfile'] as Map<String, dynamic>? ??
        const <String, dynamic>{};

    final values = <String>[
      '${booking['id'] ?? ''}',
      '${booking['serviceId'] ?? ''}',
      '${booking['serviceName'] ?? ''}',
      '${booking['customerId'] ?? ''}',
      '${booking['customerName'] ?? ''}',
      '${booking['selectedWorkerId'] ?? ''}',
      '${customer['fullName'] ?? ''}',
      '${customer['phoneNumber'] ?? ''}',
      '${worker['fullName'] ?? ''}',
      '${worker['phoneNumber'] ?? ''}',
    ].map((value) => value.toLowerCase());

    final normalizedQuery = query.replaceAll(RegExp(r'\s+'), '');
    return values.any(
      (value) =>
          value.contains(query) ||
          value.replaceAll(RegExp(r'\s+'), '').contains(normalizedQuery),
    );
  }

  bool _matchesService(Map<String, dynamic> booking) {
    if (_serviceFilter == 'All services') return true;
    final serviceName = booking['serviceName'] as String? ?? '';
    return serviceName.trim().toLowerCase() ==
        _serviceFilter.trim().toLowerCase();
  }

  bool _matchesType(Map<String, dynamic> booking) {
    if (_typeFilter == 'all') return true;
    return booking['bookingType'] == _typeFilter;
  }

  bool _matchesDate(Map<String, dynamic> booking) {
    if (_dateFilter == 'all') return true;

    final candidate =
        booking['bookingType'] == 'scheduled' &&
            booking['scheduledAt'] is Timestamp
        ? booking['scheduledAt']
        : booking['createdAt'];

    if (candidate is! Timestamp) return false;

    final date = candidate.toDate().toLocal();
    final now = DateTime.now();
    final startToday = DateTime(now.year, now.month, now.day);

    return switch (_dateFilter) {
      'today' =>
        date.year == now.year && date.month == now.month && date.day == now.day,
      '7d' => !date.isBefore(startToday.subtract(const Duration(days: 6))),
      '30d' => !date.isBefore(startToday.subtract(const Duration(days: 29))),
      _ => true,
    };
  }

  List<Map<String, dynamic>> get _visibleBookings {
    return _bookings
        .where(
          (booking) =>
              _matchesSegment(booking) &&
              _matchesSearch(booking) &&
              _matchesService(booking) &&
              _matchesType(booking) &&
              _matchesDate(booking),
        )
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const _AdminLoading();

    final visible = _visibleBookings;

    return RefreshIndicator(
      onRefresh: _loadInitial,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(
          parent: BouncingScrollPhysics(),
        ),
        padding: const EdgeInsets.fromLTRB(18, 14, 18, 30),
        children: <Widget>[
          _BookingsControlPanel(
            segment: _segment,
            serviceFilter: _serviceFilter,
            typeFilter: _typeFilter,
            dateFilter: _dateFilter,
            services: _services,
            searchController: _searchController,
            onSegmentChanged: (value) => setState(() => _segment = value),
            onServiceChanged: (value) {
              if (value != null) setState(() => _serviceFilter = value);
            },
            onTypeChanged: (value) {
              if (value != null) setState(() => _typeFilter = value);
            },
            onDateChanged: (value) {
              if (value != null) setState(() => _dateFilter = value);
            },
            onSearchChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 12),
          if (_error != null)
            _AdminInlineError(
              message: _error!,
              onRetry: _bookings.isEmpty ? _loadInitial : _loadMore,
            ),
          if (visible.isEmpty)
            _AdminEmpty(
              icon: Icons.receipt_long_outlined,
              title: 'No matching bookings',
              message: _hasMore
                  ? 'No loaded bookings match these filters. Load more records or change the filters.'
                  : 'No bookings match the current filters.',
            )
          else
            for (var index = 0; index < visible.length; index++) ...<Widget>[
              _AdminBookingCard(
                booking: visible[index],
                service: widget.service,
              ),
              if (index != visible.length - 1) const SizedBox(height: 10),
            ],
          if (_hasMore) ...<Widget>[
            const SizedBox(height: 14),
            SizedBox(
              height: 46,
              child: FilledButton.tonalIcon(
                onPressed: _loadingMore ? null : _loadMore,
                icon: Icon(
                  _loadingMore
                      ? Icons.hourglass_top_rounded
                      : Icons.expand_more_rounded,
                  size: 17,
                ),
                label: Text(
                  _loadingMore ? 'Loading more...' : 'Load more bookings',
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _BookingsControlPanel extends StatelessWidget {
  const _BookingsControlPanel({
    required this.segment,
    required this.serviceFilter,
    required this.typeFilter,
    required this.dateFilter,
    required this.services,
    required this.searchController,
    required this.onSegmentChanged,
    required this.onServiceChanged,
    required this.onTypeChanged,
    required this.onDateChanged,
    required this.onSearchChanged,
  });

  final String segment;
  final String serviceFilter;
  final String typeFilter;
  final String dateFilter;
  final List<String> services;
  final TextEditingController searchController;
  final ValueChanged<String> onSegmentChanged;
  final ValueChanged<String?> onServiceChanged;
  final ValueChanged<String?> onTypeChanged;
  final ValueChanged<String?> onDateChanged;
  final ValueChanged<String> onSearchChanged;

  @override
  Widget build(BuildContext context) {
    const segments = <String, (String, IconData)>{
      'active': ('Active', Icons.pending_actions_rounded),
      'scheduled': ('Scheduled', Icons.event_available_outlined),
      'completed': ('Completed', Icons.task_alt_rounded),
      'cancelled': ('Cancelled', Icons.cancel_outlined),
    };

    return ServlyGlassSurface(
      level: ServlyGlassLevel.customerCard,
      radius: 22,
      blur: 18,
      animateBorder: false,
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(
            'Bookings',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              color: AppColors.customerTextPrimary,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            'Read-only operational view. Booking lifecycle, price and assignment cannot be changed here.',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: AppColors.customerTextSecondary,
              fontSize: 8.8,
              height: 1.35,
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: searchController,
            onChanged: onSearchChanged,
            decoration: InputDecoration(
              hintText:
                  'Search loaded bookings, customers, workers or booking ID',
              prefixIcon: const Icon(Icons.search_rounded, size: 18),
              suffixIcon: searchController.text.isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'Clear search',
                      onPressed: () {
                        searchController.clear();
                        onSearchChanged('');
                      },
                      icon: const Icon(Icons.close_rounded, size: 17),
                    ),
              isDense: true,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(15),
              ),
            ),
          ),
          const SizedBox(height: 10),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: segments.entries.map((entry) {
                return Padding(
                  padding: const EdgeInsets.only(right: 7),
                  child: ChoiceChip(
                    selected: segment == entry.key,
                    avatar: Icon(entry.value.$2, size: 14),
                    label: Text(entry.value.$1),
                    onSelected: (_) => onSegmentChanged(entry.key),
                  ),
                );
              }).toList(),
            ),
          ),
          const SizedBox(height: 10),
          LayoutBuilder(
            builder: (context, constraints) {
              final wide = constraints.maxWidth >= 620;
              final fields = <Widget>[
                _AdminBookingDropdown(
                  label: 'Service',
                  value: serviceFilter,
                  items: services,
                  onChanged: onServiceChanged,
                ),
                _AdminBookingDropdown(
                  label: 'Type',
                  value: typeFilter,
                  items: const <String>['all', 'instant', 'scheduled'],
                  labels: const <String, String>{
                    'all': 'All types',
                    'instant': 'Instant',
                    'scheduled': 'Scheduled',
                  },
                  onChanged: onTypeChanged,
                ),
                _AdminBookingDropdown(
                  label: 'Date',
                  value: dateFilter,
                  items: const <String>['all', 'today', '7d', '30d'],
                  labels: const <String, String>{
                    'all': 'All dates',
                    'today': 'Today',
                    '7d': 'Last 7 days',
                    '30d': 'Last 30 days',
                  },
                  onChanged: onDateChanged,
                ),
              ];

              if (wide) {
                return Row(
                  children: <Widget>[
                    Expanded(child: fields[0]),
                    const SizedBox(width: 8),
                    Expanded(child: fields[1]),
                    const SizedBox(width: 8),
                    Expanded(child: fields[2]),
                  ],
                );
              }

              return Column(
                children: <Widget>[
                  fields[0],
                  const SizedBox(height: 8),
                  fields[1],
                  const SizedBox(height: 8),
                  fields[2],
                ],
              );
            },
          ),
          const SizedBox(height: 7),
          Text(
            'Search and filters apply to bookings loaded so far. Use Load more bookings to extend the local result set.',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: AppColors.customerTextSecondary,
              fontSize: 8.1,
            ),
          ),
        ],
      ),
    );
  }
}

class _AdminBookingDropdown extends StatelessWidget {
  const _AdminBookingDropdown({
    required this.label,
    required this.value,
    required this.items,
    required this.onChanged,
    this.labels = const <String, String>{},
  });

  final String label;
  final String value;
  final List<String> items;
  final Map<String, String> labels;
  final ValueChanged<String?> onChanged;

  @override
  Widget build(BuildContext context) {
    return DropdownButtonFormField<String>(
      initialValue: value,
      isExpanded: true,
      decoration: InputDecoration(
        labelText: label,
        isDense: true,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
      ),
      items: items
          .map(
            (item) => DropdownMenuItem<String>(
              value: item,
              child: Text(labels[item] ?? item),
            ),
          )
          .toList(),
      onChanged: onChanged,
    );
  }
}

class _AdminBookingCard extends StatefulWidget {
  const _AdminBookingCard({required this.booking, required this.service});

  final Map<String, dynamic> booking;
  final FirestoreAdminService service;

  @override
  State<_AdminBookingCard> createState() => _AdminBookingCardState();
}

class _AdminBookingCardState extends State<_AdminBookingCard> {
  bool _complaintsLoading = false;
  bool _complaintsLoaded = false;
  String? _complaintsError;
  List<Map<String, dynamic>> _complaints = const <Map<String, dynamic>>[];

  Future<void> _loadComplaints() async {
    if (_complaintsLoading || _complaintsLoaded) return;

    setState(() {
      _complaintsLoading = true;
      _complaintsError = null;
    });

    try {
      final complaints = await widget.service.fetchBookingComplaints(
        widget.booking['id'] as String,
      );
      if (!mounted) return;
      setState(() {
        _complaints = complaints;
        _complaintsLoaded = true;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _complaintsError = 'Unable to load complaints linked to this booking.';
      });
    } finally {
      if (mounted) setState(() => _complaintsLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final booking = widget.booking;
    final status = booking['status'] as String? ?? 'unknown';
    final type = booking['bookingType'] as String? ?? 'instant';
    final serviceId = booking['serviceId'] as String? ?? '';
    final customer =
        booking['customerProfile'] as Map<String, dynamic>? ??
        const <String, dynamic>{};
    final worker =
        booking['workerProfile'] as Map<String, dynamic>? ??
        const <String, dynamic>{};

    final price =
        (booking['finalPrice'] as num?)?.toDouble() ??
        (booking['acceptedPrice'] as num?)?.toDouble();

    final customerName =
        (customer['fullName'] as String?)?.trim().isNotEmpty == true
        ? customer['fullName'] as String
        : (booking['customerName'] as String?)?.trim().isNotEmpty == true
        ? booking['customerName'] as String
        : '${booking['customerId'] ?? 'Unknown customer'}';

    final workerName =
        (worker['fullName'] as String?)?.trim().isNotEmpty == true
        ? worker['fullName'] as String
        : '${booking['selectedWorkerId'] ?? 'Unassigned'}';

    return ServlyGlassSurface(
      level: ServlyGlassLevel.customerCard,
      radius: 21,
      blur: 17,
      animateBorder: false,
      padding: EdgeInsets.zero,
      child: ExpansionTile(
        onExpansionChanged: (expanded) {
          if (expanded) _loadComplaints();
        },
        tilePadding: const EdgeInsets.fromLTRB(13, 6, 11, 6),
        childrenPadding: const EdgeInsets.fromLTRB(13, 0, 13, 14),
        leading: Container(
          width: 42,
          height: 42,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: _statusColor(status).withValues(alpha: 0.08),
          ),
          child: Icon(
            type == 'scheduled'
                ? Icons.event_available_outlined
                : Icons.home_repair_service_outlined,
            size: 19,
            color: _statusColor(status),
          ),
        ),
        title: Text(
          booking['serviceName'] as String? ?? 'Service',
          style: Theme.of(context).textTheme.titleSmall?.copyWith(
            color: AppColors.customerTextPrimary,
            fontSize: 11.5,
            fontWeight: FontWeight.w700,
          ),
        ),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Wrap(
            spacing: 6,
            runSpacing: 5,
            children: <Widget>[
              _StatusPill(label: _statusLabel(status), status: status),
              _SoftPill(
                icon: type == 'scheduled'
                    ? Icons.schedule_outlined
                    : Icons.bolt_rounded,
                label: type == 'scheduled' ? 'Scheduled' : 'Instant',
              ),
              if (type == 'scheduled' && booking['scheduledAt'] is Timestamp)
                _SoftPill(
                  icon: Icons.event_outlined,
                  label: _formatTimestamp(booking['scheduledAt']),
                ),
            ],
          ),
        ),
        trailing: price == null
            ? null
            : Text(
                'Rs ${price.toStringAsFixed(0)}',
                style: const TextStyle(
                  color: AppColors.customerPrimary,
                  fontSize: 10.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
        children: <Widget>[
          _AdminInformationCard(
            children: <Widget>[
              _AdminInfoRow(
                icon: Icons.confirmation_number_outlined,
                label: 'Booking',
                value: '${booking['id']}',
              ),
              _AdminInfoRow(
                icon: Icons.person_outline_rounded,
                label: 'Customer',
                value: customerName,
              ),
              if ((customer['phoneNumber'] as String?)?.isNotEmpty == true)
                _AdminInfoRow(
                  icon: Icons.phone_outlined,
                  label: 'Customer phone',
                  value: customer['phoneNumber'] as String,
                ),
              _AdminInfoRow(
                icon: Icons.handyman_outlined,
                label: 'Worker',
                value: workerName,
              ),
              if ((worker['phoneNumber'] as String?)?.isNotEmpty == true)
                _AdminInfoRow(
                  icon: Icons.phone_outlined,
                  label: 'Worker phone',
                  value: worker['phoneNumber'] as String,
                ),
              _AdminInfoRow(
                icon: Icons.category_outlined,
                label: 'Type',
                value: type == 'scheduled' ? 'Scheduled' : 'Instant',
              ),
              if (type == 'scheduled')
                _AdminInfoRow(
                  icon: Icons.event_outlined,
                  label: 'Scheduled',
                  value: _formatTimestamp(booking['scheduledAt']),
                ),
              if ((booking['description'] as String?)?.trim().isNotEmpty ==
                  true)
                _AdminInfoRow(
                  icon: Icons.notes_rounded,
                  label: 'Details',
                  value: (booking['description'] as String).trim(),
                ),
              _AdminInfoRow(
                icon: Icons.event_outlined,
                label: 'Created',
                value: _formatTimestamp(booking['createdAt']),
              ),
              _AdminInfoRow(
                icon: Icons.update_rounded,
                label: 'Updated',
                value: _formatTimestamp(booking['updatedAt']),
              ),
            ],
          ),
          const SizedBox(height: 10),
          _AdminBookingLocationCard(booking: booking),
          const SizedBox(height: 10),
          _AdminBookingPricingCard(booking: booking, serviceId: serviceId),
          const SizedBox(height: 10),
          _AdminBookingLifecycleCard(booking: booking),
          if (status == 'cancelled' || status == 'expired') ...<Widget>[
            const SizedBox(height: 10),
            _AdminBookingCancellationCard(booking: booking),
          ],
          const SizedBox(height: 10),
          _AdminBookingComplaintsCard(
            loading: _complaintsLoading,
            loaded: _complaintsLoaded,
            error: _complaintsError,
            complaints: _complaints,
            onRetry: _loadComplaints,
          ),
          const SizedBox(height: 10),
          const _AdminInlineNotice(
            icon: Icons.visibility_outlined,
            message:
                'Read-only support view. Admin cannot edit price, assign a worker, force completion, cancel, delete, or rewrite booking lifecycle.',
          ),
        ],
      ),
    );
  }
}

class _AdminBookingLocationCard extends StatelessWidget {
  const _AdminBookingLocationCard({required this.booking});

  final Map<String, dynamic> booking;

  @override
  Widget build(BuildContext context) {
    final complete = (booking['completeAddress'] as String?)?.trim();
    final detected = (booking['detectedAddress'] as String?)?.trim();
    final landmark = (booking['landmark'] as String?)?.trim();
    final latitude = booking['latitude'];
    final longitude = booking['longitude'];

    final address = complete?.isNotEmpty == true
        ? complete!
        : detected?.isNotEmpty == true
        ? detected!
        : 'Unavailable';

    return _AdminInformationCard(
      children: <Widget>[
        _AdminInfoRow(
          icon: Icons.location_on_outlined,
          label: 'Address',
          value: address,
        ),
        if (landmark?.isNotEmpty == true)
          _AdminInfoRow(
            icon: Icons.place_outlined,
            label: 'Landmark',
            value: landmark!,
          ),
        if (latitude is num && longitude is num)
          _AdminInfoRow(
            icon: Icons.my_location_outlined,
            label: 'Coordinates',
            value:
                '${latitude.toStringAsFixed(5)}, ${longitude.toStringAsFixed(5)}',
          ),
      ],
    );
  }
}

class _AdminBookingPricingCard extends StatelessWidget {
  const _AdminBookingPricingCard({
    required this.booking,
    required this.serviceId,
  });

  final Map<String, dynamic> booking;
  final String serviceId;

  String _money(dynamic value) {
    if (value is! num) return 'Unavailable';
    return 'Rs ${value.toDouble().toStringAsFixed(0)}';
  }

  String _driverTripLabel(String? value) => switch (value) {
    'intercity' => 'Intercity',
    'local' => 'Local',
    _ => value ?? 'Unavailable',
  };

  String _driverVehicleLabel(String? value) => switch (value) {
    'suv' => 'SUV / 4x4',
    'hatchback' => 'Hatchback',
    'van' => 'Van',
    'sedan' => 'Sedan',
    'other' => 'Other',
    _ => value ?? 'Unavailable',
  };

  @override
  Widget build(BuildContext context) {
    final rows = <Widget>[];

    final customerOffer = switch (serviceId) {
      'plumber' || 'electrician' => booking['customerTradeOffer'],
      'cleaner' => booking['customerHourlyRate'],
      'cook' => booking['customerCookOffer'],
      'driver' => booking['customerDriverOffer'],
      _ => null,
    };

    if (customerOffer is num) {
      rows.add(
        _AdminInfoRow(
          icon: Icons.sell_outlined,
          label: serviceId == 'cleaner' ? 'Customer hourly' : 'Customer offer',
          value: _money(customerOffer),
        ),
      );
    }

    if (booking['acceptedPrice'] is num) {
      rows.add(
        _AdminInfoRow(
          icon: Icons.handshake_outlined,
          label: 'Accepted price',
          value: _money(booking['acceptedPrice']),
        ),
      );
    }

    if (booking['finalPrice'] is num) {
      rows.add(
        _AdminInfoRow(
          icon: Icons.payments_outlined,
          label: 'Final price',
          value: _money(booking['finalPrice']),
        ),
      );
    }

    if (serviceId == 'cleaner' && booking['durationHours'] is num) {
      rows.add(
        _AdminInfoRow(
          icon: Icons.timer_outlined,
          label: 'Duration',
          value: '${booking['durationHours']} hour(s)',
        ),
      );
    }

    if ((serviceId == 'plumber' || serviceId == 'electrician') &&
        booking['tradeRequestType'] is String) {
      rows.add(
        _AdminInfoRow(
          icon: Icons.build_outlined,
          label: 'Request',
          value: '${booking['tradeRequestType']}',
        ),
      );
    }

    if (serviceId == 'cook') {
      if (booking['cookPeopleCount'] is num) {
        rows.add(
          _AdminInfoRow(
            icon: Icons.groups_outlined,
            label: 'People',
            value: '${booking['cookPeopleCount']}',
          ),
        );
      }
      if (booking['ingredientsProvidedByCustomer'] is bool) {
        rows.add(
          _AdminInfoRow(
            icon: Icons.shopping_basket_outlined,
            label: 'Ingredients',
            value: booking['ingredientsProvidedByCustomer'] == true
                ? 'Provided by customer'
                : 'Not provided by customer',
          ),
        );
      }
    }

    if (serviceId == 'driver') {
      rows.add(
        _AdminInfoRow(
          icon: Icons.route_outlined,
          label: 'Trip',
          value: _driverTripLabel(booking['driverTripType'] as String?),
        ),
      );
      rows.add(
        _AdminInfoRow(
          icon: Icons.directions_car_outlined,
          label: 'Vehicle',
          value: _driverVehicleLabel(booking['driverVehicleType'] as String?),
        ),
      );
      if (booking['driverTransmission'] is String) {
        rows.add(
          _AdminInfoRow(
            icon: Icons.settings_outlined,
            label: 'Transmission',
            value: '${booking['driverTransmission']}',
          ),
        );
      }
      if (booking['driverTripType'] == 'intercity' &&
          booking['driverDrivingDays'] is num) {
        rows.add(
          _AdminInfoRow(
            icon: Icons.calendar_month_outlined,
            label: 'Driving days',
            value: '${booking['driverDrivingDays']}',
          ),
        );
      } else if (booking['driverDurationHours'] is num) {
        rows.add(
          _AdminInfoRow(
            icon: Icons.timer_outlined,
            label: 'Duty',
            value: '${booking['driverDurationHours']} hour(s)',
          ),
        );
      }
    }

    if (rows.isEmpty) {
      rows.add(
        const _AdminInfoRow(
          icon: Icons.payments_outlined,
          label: 'Pricing',
          value: 'No stored pricing detail available.',
        ),
      );
    }

    return _AdminInformationCard(children: rows);
  }
}

class _AdminBookingLifecycleCard extends StatelessWidget {
  const _AdminBookingLifecycleCard({required this.booking});

  final Map<String, dynamic> booking;

  static const Map<String, String> _fields = <String, String>{
    'searchingAt': 'Search started',
    'workerSelectedAt': 'Worker selected',
    'journeyStartedAt': 'Journey started',
    'arrivedAt': 'Worker arrived',
    'serviceStartedAt': 'Service started',
    'completedAt': 'Completed',
    'cancelledAt': 'Cancelled',
    'expiredAt': 'Expired',
  };

  @override
  Widget build(BuildContext context) {
    final rows = _fields.entries
        .where((entry) => booking[entry.key] is Timestamp)
        .map(
          (entry) => _AdminInfoRow(
            icon: Icons.check_circle_outline_rounded,
            label: entry.value,
            value: _formatTimestamp(booking[entry.key]),
          ),
        )
        .toList();

    if (rows.isEmpty) {
      rows.add(
        _AdminInfoRow(
          icon: Icons.history_rounded,
          label: 'Status',
          value: _statusLabel(booking['status'] as String? ?? 'unknown'),
        ),
      );
    }

    return _AdminInformationCard(children: rows);
  }
}

class _AdminBookingCancellationCard extends StatelessWidget {
  const _AdminBookingCancellationCard({required this.booking});

  final Map<String, dynamic> booking;

  @override
  Widget build(BuildContext context) {
    final cancelledBy = (booking['cancelledBy'] as String?)?.trim();
    final reason = (booking['cancelReason'] as String?)?.trim();

    return _AdminInformationCard(
      children: <Widget>[
        _AdminInfoRow(
          icon: Icons.cancel_outlined,
          label: 'Closed as',
          value: _statusLabel(booking['status'] as String? ?? 'cancelled'),
        ),
        if (cancelledBy?.isNotEmpty == true)
          _AdminInfoRow(
            icon: Icons.person_outline_rounded,
            label: 'By',
            value: cancelledBy!,
          ),
        if (reason?.isNotEmpty == true)
          _AdminInfoRow(
            icon: Icons.notes_outlined,
            label: 'Reason',
            value: reason!,
          ),
        if (booking['cancelledAt'] is Timestamp)
          _AdminInfoRow(
            icon: Icons.schedule_outlined,
            label: 'Time',
            value: _formatTimestamp(booking['cancelledAt']),
          ),
        if (booking['expiredAt'] is Timestamp)
          _AdminInfoRow(
            icon: Icons.schedule_outlined,
            label: 'Expired',
            value: _formatTimestamp(booking['expiredAt']),
          ),
      ],
    );
  }
}

class _AdminBookingComplaintsCard extends StatelessWidget {
  const _AdminBookingComplaintsCard({
    required this.loading,
    required this.loaded,
    required this.error,
    required this.complaints,
    required this.onRetry,
  });

  final bool loading;
  final bool loaded;
  final String? error;
  final List<Map<String, dynamic>> complaints;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    if (loading) {
      return const ServlySkeletonBox(height: 72, radius: 16);
    }

    if (error != null) {
      return _AdminInlineError(message: error!, onRetry: onRetry);
    }

    if (!loaded) {
      return const _AdminInlineNotice(
        icon: Icons.report_problem_outlined,
        message: 'Open this booking to load linked complaints.',
      );
    }

    if (complaints.isEmpty) {
      return const _AdminInlineNotice(
        icon: Icons.check_circle_outline_rounded,
        message: 'No complaints are linked to this booking.',
      );
    }

    return _AdminInformationCard(
      children: complaints
          .map(
            (complaint) => TextButton.icon(
              onPressed: () {
                DefaultTabController.of(context).animateTo(4);
              },
              icon: const Icon(Icons.report_problem_outlined, size: 16),
              label: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'Complaint ${complaint['id']} - ${_statusLabel(complaint['status'] as String? ?? 'open')}',
                ),
              ),
            ),
          )
          .toList(),
    );
  }
}
// ============================================================================
// COMPLAINTS
// ============================================================================

class _ComplaintsTab extends StatefulWidget {
  const _ComplaintsTab({
    required this.service,
    required this.onUpdate,
    required this.canReopen,
  });

  final FirestoreAdminService service;
  final Future<void> Function(Map<String, dynamic>, String, String) onUpdate;
  final bool canReopen;

  @override
  State<_ComplaintsTab> createState() => _ComplaintsTabState();
}

class _ComplaintsTabState extends State<_ComplaintsTab> {
  static const int _pageSize = 25;

  final TextEditingController _searchController = TextEditingController();
  final List<Map<String, dynamic>> _complaints = <Map<String, dynamic>>[];

  DocumentSnapshot<Map<String, dynamic>>? _cursor;
  AdminComplaintCounts? _counts;

  String _statusFilter = 'all';
  String _dateFilter = 'all';
  bool _loading = true;
  bool _loadingMore = false;
  bool _hasMore = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadInitial();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadInitial() async {
    setState(() {
      _loading = true;
      _loadingMore = false;
      _hasMore = true;
      _cursor = null;
      _complaints.clear();
      _error = null;
    });

    try {
      final pageFuture = widget.service.fetchComplaintsPage(
        pageSize: _pageSize,
      );
      final countsFuture = widget.service.fetchComplaintCounts();
      final page = await pageFuture;
      final counts = await countsFuture;

      if (!mounted) return;
      setState(() {
        _complaints.addAll(page.complaints);
        _cursor = page.cursor;
        _hasMore = page.hasMore;
        _counts = counts;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error =
            'Unable to load complaints. Check your connection and try again.';
      });
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _loadMore() async {
    if (_loadingMore || !_hasMore) return;

    setState(() {
      _loadingMore = true;
      _error = null;
    });

    try {
      final page = await widget.service.fetchComplaintsPage(
        startAfter: _cursor,
        pageSize: _pageSize,
      );
      if (!mounted) return;

      setState(() {
        _complaints.addAll(page.complaints);
        _cursor = page.cursor;
        _hasMore = page.hasMore;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error =
            'Unable to load more complaints. Check your connection and try again.';
      });
    } finally {
      if (mounted) setState(() => _loadingMore = false);
    }
  }

  int _countForStatus(String status) {
    final counts = _counts;
    if (counts == null) return 0;

    return switch (status) {
      'open' => counts.open,
      'reviewing' => counts.reviewing,
      'resolved' => counts.resolved,
      'rejected' => counts.rejected,
      _ => counts.total,
    };
  }

  bool _matchesStatus(Map<String, dynamic> complaint) {
    return _statusFilter == 'all' || complaint['status'] == _statusFilter;
  }

  bool _matchesDate(Map<String, dynamic> complaint) {
    if (_dateFilter == 'all') return true;

    final value = complaint['createdAt'];
    if (value is! Timestamp) return false;

    final date = value.toDate().toLocal();
    final now = DateTime.now();
    final startToday = DateTime(now.year, now.month, now.day);

    return switch (_dateFilter) {
      'today' =>
        date.year == now.year && date.month == now.month && date.day == now.day,
      '7d' => !date.isBefore(startToday.subtract(const Duration(days: 6))),
      '30d' => !date.isBefore(startToday.subtract(const Duration(days: 29))),
      _ => true,
    };
  }

  bool _matchesSearch(Map<String, dynamic> complaint) {
    final query = _searchController.text.trim().toLowerCase();
    if (query.isEmpty) return true;

    final customer =
        complaint['customerProfile'] as Map<String, dynamic>? ??
        const <String, dynamic>{};
    final worker =
        complaint['workerProfile'] as Map<String, dynamic>? ??
        const <String, dynamic>{};
    final creator =
        complaint['creatorProfile'] as Map<String, dynamic>? ??
        const <String, dynamic>{};
    final booking =
        complaint['bookingProfile'] as Map<String, dynamic>? ??
        const <String, dynamic>{};

    final values = <String>[
      '${complaint['id'] ?? ''}',
      '${complaint['bookingId'] ?? ''}',
      '${complaint['createdBy'] ?? ''}',
      '${complaint['customerId'] ?? ''}',
      '${complaint['workerId'] ?? ''}',
      '${complaint['description'] ?? ''}',
      '${customer['fullName'] ?? ''}',
      '${customer['phoneNumber'] ?? ''}',
      '${worker['fullName'] ?? ''}',
      '${worker['phoneNumber'] ?? ''}',
      '${creator['fullName'] ?? ''}',
      '${creator['phoneNumber'] ?? ''}',
      '${booking['serviceName'] ?? ''}',
    ].map((value) => value.toLowerCase());

    final normalizedQuery = query.replaceAll(RegExp(r'\s+'), '');
    return values.any(
      (value) =>
          value.contains(query) ||
          value.replaceAll(RegExp(r'\s+'), '').contains(normalizedQuery),
    );
  }

  List<Map<String, dynamic>> get _visibleComplaints {
    return _complaints
        .where(
          (complaint) =>
              _matchesStatus(complaint) &&
              _matchesDate(complaint) &&
              _matchesSearch(complaint),
        )
        .toList();
  }

  Future<void> _openComplaint(Map<String, dynamic> complaint) async {
    final originalStatus = complaint['status'] as String? ?? 'open';
    final targetStatus = switch (originalStatus) {
      'open' => 'reviewing',
      'reviewing' => null,
      'resolved' || 'rejected' when widget.canReopen => 'reviewing',
      _ => null,
    };

    String? selectedAction;
    var notesInput = complaint['adminNotes'] as String? ?? '';
    final adminTabs = DefaultTabController.of(context);

    final result = await showDialog<(String, String)>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            final actionRequiredNotes =
                selectedAction == 'resolved' ||
                selectedAction == 'rejected' ||
                (selectedAction == 'reviewing' &&
                    (originalStatus == 'resolved' ||
                        originalStatus == 'rejected'));

            final canSubmit =
                selectedAction != null &&
                (!actionRequiredNotes || notesInput.trim().isNotEmpty);

            return AlertDialog(
              title: const Text('Complaint Detail'),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    _AdminInformationCard(
                      children: <Widget>[
                        _AdminInfoRow(
                          icon: Icons.confirmation_number_outlined,
                          label: 'Complaint',
                          value: '${complaint['id']}',
                        ),
                        _AdminInfoRow(
                          icon: Icons.receipt_long_outlined,
                          label: 'Booking',
                          value: '${complaint['bookingId']}',
                        ),
                        _AdminInfoRow(
                          icon: Icons.flag_outlined,
                          label: 'Status',
                          value: _statusLabel(originalStatus),
                        ),
                        _AdminInfoRow(
                          icon: Icons.event_outlined,
                          label: 'Created',
                          value: _formatTimestamp(complaint['createdAt']),
                        ),
                        _AdminInfoRow(
                          icon: Icons.update_rounded,
                          label: 'Updated',
                          value: _formatTimestamp(complaint['updatedAt']),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    _ComplaintParticipantContext(complaint: complaint),
                    const SizedBox(height: 10),
                    _ComplaintBookingContext(
                      complaint: complaint,
                      onOpenBookings: () {
                        Navigator.pop(dialogContext);
                        adminTabs.animateTo(3);
                      },
                    ),
                    const SizedBox(height: 10),
                    Text(
                      'Original complaint',
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(complaint['description'] as String? ?? ''),
                    if ((complaint['adminNotes'] as String?)
                            ?.trim()
                            .isNotEmpty ==
                        true) ...<Widget>[
                      const SizedBox(height: 12),
                      Text(
                        'Current Admin notes',
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 5),
                      Text((complaint['adminNotes'] as String).trim()),
                    ],
                    const SizedBox(height: 14),
                    if (originalStatus == 'open')
                      ChoiceChip(
                        selected: selectedAction == targetStatus,
                        label: const Text('Start review'),
                        onSelected: (_) {
                          setDialogState(() {
                            selectedAction = 'reviewing';
                          });
                        },
                      ),
                    if (originalStatus == 'reviewing')
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: <Widget>[
                          ChoiceChip(
                            selected: selectedAction == 'resolved',
                            label: const Text('Resolve'),
                            onSelected: (_) {
                              setDialogState(() {
                                selectedAction = 'resolved';
                              });
                            },
                          ),
                          ChoiceChip(
                            selected: selectedAction == 'rejected',
                            label: const Text('Reject'),
                            onSelected: (_) {
                              setDialogState(() {
                                selectedAction = 'rejected';
                              });
                            },
                          ),
                        ],
                      ),
                    if ((originalStatus == 'resolved' ||
                            originalStatus == 'rejected') &&
                        widget.canReopen)
                      ChoiceChip(
                        selected: selectedAction == 'reviewing',
                        label: const Text('Reopen for review'),
                        onSelected: (_) {
                          setDialogState(() {
                            selectedAction = 'reviewing';
                          });
                        },
                      ),
                    if ((originalStatus == 'resolved' ||
                            originalStatus == 'rejected') &&
                        !widget.canReopen)
                      const _AdminInlineNotice(
                        icon: Icons.lock_outline_rounded,
                        message:
                            'This complaint is finalized. Only a Super Admin or Root Super Admin can reopen it.',
                      ),
                    if (selectedAction != null) ...<Widget>[
                      const SizedBox(height: 12),
                      TextFormField(
                        initialValue: notesInput,
                        maxLines: 4,
                        maxLength: 1000,
                        onChanged: (value) {
                          setDialogState(() {
                            notesInput = value;
                          });
                        },
                        decoration: InputDecoration(
                          labelText: actionRequiredNotes
                              ? 'Admin notes / reason (required)'
                              : 'Admin notes (optional)',
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              actions: <Widget>[
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext),
                  child: const Text('Close'),
                ),
                if (selectedAction != null)
                  FilledButton(
                    onPressed: canSubmit
                        ? () {
                            Navigator.pop(dialogContext, (
                              selectedAction!,
                              notesInput,
                            ));
                          }
                        : null,
                    child: Text(
                      selectedAction == 'reviewing' && originalStatus == 'open'
                          ? 'Start review'
                          : selectedAction == 'reviewing'
                          ? 'Reopen'
                          : selectedAction == 'resolved'
                          ? 'Resolve'
                          : 'Reject',
                    ),
                  ),
              ],
            );
          },
        );
      },
    );

    notesInput = '';

    if (result == null) return;

    await widget.onUpdate(complaint, result.$1, result.$2);

    // Always refresh. If CAS rejected a stale write, this reloads the latest
    // server state immediately after the parent shows the error message.
    await _loadInitial();
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const _AdminLoading();

    final visible = _visibleComplaints;

    return RefreshIndicator(
      onRefresh: _loadInitial,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(
          parent: BouncingScrollPhysics(),
        ),
        padding: const EdgeInsets.fromLTRB(18, 14, 18, 30),
        children: <Widget>[
          _ComplaintsControlPanel(
            statusFilter: _statusFilter,
            dateFilter: _dateFilter,
            searchController: _searchController,
            countForStatus: _countForStatus,
            onStatusChanged: (value) {
              setState(() => _statusFilter = value);
            },
            onDateChanged: (value) {
              if (value != null) setState(() => _dateFilter = value);
            },
            onSearchChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 12),
          if (_error != null)
            _AdminInlineError(
              message: _error!,
              onRetry: _complaints.isEmpty ? _loadInitial : _loadMore,
            ),
          if (visible.isEmpty)
            _AdminEmpty(
              icon: Icons.report_problem_outlined,
              title: 'No matching complaints',
              message: _hasMore
                  ? 'No loaded complaints match these filters. Load more records or change the filters.'
                  : 'No complaints match the current filters.',
            )
          else
            for (var index = 0; index < visible.length; index++) ...<Widget>[
              _ComplaintListCard(
                complaint: visible[index],
                onTap: () => _openComplaint(visible[index]),
              ),
              if (index != visible.length - 1) const SizedBox(height: 10),
            ],
          if (_hasMore) ...<Widget>[
            const SizedBox(height: 14),
            SizedBox(
              height: 46,
              child: FilledButton.tonalIcon(
                onPressed: _loadingMore ? null : _loadMore,
                icon: Icon(
                  _loadingMore
                      ? Icons.hourglass_top_rounded
                      : Icons.expand_more_rounded,
                  size: 17,
                ),
                label: Text(
                  _loadingMore ? 'Loading more...' : 'Load more complaints',
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _ComplaintsControlPanel extends StatelessWidget {
  const _ComplaintsControlPanel({
    required this.statusFilter,
    required this.dateFilter,
    required this.searchController,
    required this.countForStatus,
    required this.onStatusChanged,
    required this.onDateChanged,
    required this.onSearchChanged,
  });

  final String statusFilter;
  final String dateFilter;
  final TextEditingController searchController;
  final int Function(String) countForStatus;
  final ValueChanged<String> onStatusChanged;
  final ValueChanged<String?> onDateChanged;
  final ValueChanged<String> onSearchChanged;

  @override
  Widget build(BuildContext context) {
    const statuses = <String, (String, IconData)>{
      'all': ('All', Icons.list_alt_rounded),
      'open': ('Open', Icons.report_problem_outlined),
      'reviewing': ('Reviewing', Icons.manage_search_rounded),
      'resolved': ('Resolved', Icons.task_alt_rounded),
      'rejected': ('Rejected', Icons.cancel_outlined),
    };

    return ServlyGlassSurface(
      level: ServlyGlassLevel.customerCard,
      radius: 22,
      blur: 18,
      animateBorder: false,
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(
            'Complaints',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              color: AppColors.customerTextPrimary,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            'Original complaints are immutable. Admin actions follow the protected review state machine.',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: AppColors.customerTextSecondary,
              fontSize: 8.8,
              height: 1.35,
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: searchController,
            onChanged: onSearchChanged,
            decoration: InputDecoration(
              hintText:
                  'Search loaded complaints, booking, participant or text',
              prefixIcon: const Icon(Icons.search_rounded, size: 18),
              suffixIcon: searchController.text.isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'Clear search',
                      onPressed: () {
                        searchController.clear();
                        onSearchChanged('');
                      },
                      icon: const Icon(Icons.close_rounded, size: 17),
                    ),
              isDense: true,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(15),
              ),
            ),
          ),
          const SizedBox(height: 10),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: statuses.entries.map((entry) {
                return Padding(
                  padding: const EdgeInsets.only(right: 7),
                  child: ChoiceChip(
                    selected: statusFilter == entry.key,
                    avatar: Icon(entry.value.$2, size: 14),
                    label: Text(
                      '${entry.value.$1} ${countForStatus(entry.key)}',
                    ),
                    onSelected: (_) => onStatusChanged(entry.key),
                  ),
                );
              }).toList(),
            ),
          ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            initialValue: dateFilter,
            isExpanded: true,
            decoration: InputDecoration(
              labelText: 'Created',
              isDense: true,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
            items: const <DropdownMenuItem<String>>[
              DropdownMenuItem(value: 'all', child: Text('All dates')),
              DropdownMenuItem(value: 'today', child: Text('Today')),
              DropdownMenuItem(value: '7d', child: Text('Last 7 days')),
              DropdownMenuItem(value: '30d', child: Text('Last 30 days')),
            ],
            onChanged: onDateChanged,
          ),
          const SizedBox(height: 7),
          Text(
            'Search and date filtering apply to complaints loaded so far. Use Load more complaints to extend the local result set.',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: AppColors.customerTextSecondary,
              fontSize: 8.1,
            ),
          ),
        ],
      ),
    );
  }
}

class _ComplaintListCard extends StatelessWidget {
  const _ComplaintListCard({required this.complaint, required this.onTap});

  final Map<String, dynamic> complaint;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final status = complaint['status'] as String? ?? 'open';
    final creator =
        complaint['creatorProfile'] as Map<String, dynamic>? ??
        const <String, dynamic>{};
    final booking =
        complaint['bookingProfile'] as Map<String, dynamic>? ??
        const <String, dynamic>{};

    final creatorName =
        (creator['fullName'] as String?)?.trim().isNotEmpty == true
        ? creator['fullName'] as String
        : '${complaint['createdBy'] ?? 'Unknown reporter'}';

    return ServlyGlassSurface(
      level: ServlyGlassLevel.customerCard,
      radius: 20,
      blur: 16,
      animateBorder: false,
      onTap: onTap,
      padding: const EdgeInsets.fromLTRB(12, 11, 10, 11),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: _statusColor(status).withValues(alpha: 0.08),
            ),
            child: Icon(
              Icons.report_problem_outlined,
              size: 18,
              color: _statusColor(status),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  complaint['description'] as String? ?? 'Issue',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    color: AppColors.customerTextPrimary,
                    fontSize: 10.8,
                    height: 1.3,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 5,
                  children: <Widget>[
                    _StatusPill(label: _statusLabel(status), status: status),
                    _SoftPill(
                      icon: Icons.receipt_long_outlined,
                      label: '${booking['serviceName'] ?? 'Booking'}',
                    ),
                    _SoftPill(
                      icon: Icons.person_outline_rounded,
                      label: creatorName,
                    ),
                  ],
                ),
                const SizedBox(height: 5),
                Text(
                  _formatTimestamp(complaint['createdAt']),
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: AppColors.customerTextSecondary,
                    fontSize: 8.2,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 5),
          const Icon(
            Icons.chevron_right_rounded,
            size: 19,
            color: AppColors.customerTextMuted,
          ),
        ],
      ),
    );
  }
}

class _ComplaintParticipantContext extends StatelessWidget {
  const _ComplaintParticipantContext({required this.complaint});

  final Map<String, dynamic> complaint;

  @override
  Widget build(BuildContext context) {
    final customer =
        complaint['customerProfile'] as Map<String, dynamic>? ??
        const <String, dynamic>{};
    final worker =
        complaint['workerProfile'] as Map<String, dynamic>? ??
        const <String, dynamic>{};
    final creatorId = complaint['createdBy'] as String?;

    String display(Map<String, dynamic> profile, dynamic fallbackId) {
      final name = (profile['fullName'] as String?)?.trim();
      return name?.isNotEmpty == true ? name! : '$fallbackId';
    }

    return _AdminInformationCard(
      children: <Widget>[
        _AdminInfoRow(
          icon: Icons.person_outline_rounded,
          label: 'Customer',
          value: display(customer, complaint['customerId']),
        ),
        if ((customer['phoneNumber'] as String?)?.isNotEmpty == true)
          _AdminInfoRow(
            icon: Icons.phone_outlined,
            label: 'Customer phone',
            value: customer['phoneNumber'] as String,
          ),
        _AdminInfoRow(
          icon: Icons.handyman_outlined,
          label: 'Worker',
          value: complaint['workerId'] == null
              ? 'Unassigned'
              : display(worker, complaint['workerId']),
        ),
        if ((worker['phoneNumber'] as String?)?.isNotEmpty == true)
          _AdminInfoRow(
            icon: Icons.phone_outlined,
            label: 'Worker phone',
            value: worker['phoneNumber'] as String,
          ),
        _AdminInfoRow(
          icon: Icons.campaign_outlined,
          label: 'Reported by',
          value: creatorId == complaint['customerId']
              ? 'Customer'
              : creatorId == complaint['workerId']
              ? 'Worker'
              : creatorId ?? 'Unavailable',
        ),
      ],
    );
  }
}

class _ComplaintBookingContext extends StatelessWidget {
  const _ComplaintBookingContext({
    required this.complaint,
    required this.onOpenBookings,
  });

  final Map<String, dynamic> complaint;
  final VoidCallback onOpenBookings;

  @override
  Widget build(BuildContext context) {
    final booking =
        complaint['bookingProfile'] as Map<String, dynamic>? ??
        const <String, dynamic>{};
    final price =
        (booking['finalPrice'] as num?)?.toDouble() ??
        (booking['acceptedPrice'] as num?)?.toDouble();

    return _AdminInformationCard(
      children: <Widget>[
        _AdminInfoRow(
          icon: Icons.home_repair_service_outlined,
          label: 'Service',
          value: booking['serviceName'] as String? ?? 'Unavailable',
        ),
        _AdminInfoRow(
          icon: Icons.category_outlined,
          label: 'Booking type',
          value: booking['bookingType'] == 'scheduled'
              ? 'Scheduled'
              : 'Instant',
        ),
        _AdminInfoRow(
          icon: Icons.flag_outlined,
          label: 'Booking status',
          value: _statusLabel(booking['status'] as String? ?? 'unknown'),
        ),
        if (booking['scheduledAt'] is Timestamp)
          _AdminInfoRow(
            icon: Icons.event_outlined,
            label: 'Scheduled',
            value: _formatTimestamp(booking['scheduledAt']),
          ),
        if (price != null)
          _AdminInfoRow(
            icon: Icons.payments_outlined,
            label: 'Price',
            value: 'Rs ${price.toStringAsFixed(0)}',
          ),
        TextButton.icon(
          onPressed: onOpenBookings,
          icon: const Icon(Icons.receipt_long_outlined, size: 16),
          label: const Text('Open Bookings tab'),
        ),
      ],
    );
  }
}
// ============================================================================
// ACTIVITY + ACCOUNT DELETIONS (READ ONLY)
// ============================================================================

String _auditRoleLabel(Object? value) {
  return switch (value?.toString()) {
    'rootSuperAdmin' => 'Root Super Admin',
    'superAdmin' => 'Super Admin',
    'admin' => 'Admin',
    _ => 'Administrator',
  };
}

String _auditTargetTypeLabel(Object? value) {
  final raw = value?.toString().trim() ?? '';

  return switch (raw) {
    'administrator' => 'Administrator',
    'admin' => 'Administrator',
    'user' => 'User',
    'customer' => 'Customer',
    'worker' => 'Worker',
    'booking' => 'Booking',
    'complaint' => 'Complaint',
    'deletion' => 'Deletion Request',
    'accountDeletion' => 'Deletion Request',
    _ => raw.isEmpty ? 'Target' : raw,
  };
}

String _compactAuditId(Object? value) {
  final raw = value?.toString().trim() ?? '';

  if (raw.isEmpty) {
    return '';
  }

  if (raw.length <= 14) {
    return raw;
  }

  return '${raw.substring(0, 8)}\u2026${raw.substring(raw.length - 4)}';
}

String _auditActorLabel(Map<String, dynamic> event) {
  final actor =
      event['actorProfile'] as Map<String, dynamic>? ??
      const <String, dynamic>{};

  final fullName = (actor['fullName'] as String?)?.trim();

  if (fullName != null && fullName.isNotEmpty) {
    return fullName;
  }

  final role = (actor['adminRole'] as String?)?.trim();

  if (role != null && role.isNotEmpty) {
    return _auditRoleLabel(role);
  }

  return 'Administrator';
}

String _auditTargetLabel(Map<String, dynamic> event) {
  final target =
      event['targetProfile'] as Map<String, dynamic>? ??
      const <String, dynamic>{};

  final fullName = (target['fullName'] as String?)?.trim();

  if (fullName != null && fullName.isNotEmpty) {
    return fullName;
  }

  final adminRole = (target['adminRole'] as String?)?.trim();

  if (adminRole != null && adminRole.isNotEmpty) {
    return _auditRoleLabel(adminRole);
  }

  final targetType = _auditTargetTypeLabel(event['targetType']);
  final shortId = _compactAuditId(event['targetId']);

  return shortId.isEmpty ? targetType : '$targetType $shortId';
}

class _ActivityTab extends StatefulWidget {
  const _ActivityTab({required this.service});

  final FirestoreAdminService service;

  @override
  State<_ActivityTab> createState() => _ActivityTabState();
}

class _ActivityTabState extends State<_ActivityTab> {
  static const int _pageSize = 25;

  final TextEditingController _searchController = TextEditingController();
  final List<Map<String, dynamic>> _events = <Map<String, dynamic>>[];

  DocumentSnapshot<Map<String, dynamic>>? _cursor;
  String _category = 'all';
  String _dateFilter = 'all';
  bool _loading = true;
  bool _loadingMore = false;
  bool _hasMore = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadInitial();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadInitial() async {
    setState(() {
      _loading = true;
      _loadingMore = false;
      _hasMore = true;
      _cursor = null;
      _events.clear();
      _error = null;
    });

    try {
      final page = await widget.service.fetchActivityPage(pageSize: _pageSize);
      if (!mounted) return;
      setState(() {
        _events.addAll(page.events);
        _cursor = page.cursor;
        _hasMore = page.hasMore;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error =
            'Unable to load administrative activity. Check your connection and try again.';
      });
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _loadMore() async {
    if (_loadingMore || !_hasMore) return;

    setState(() {
      _loadingMore = true;
      _error = null;
    });

    try {
      final page = await widget.service.fetchActivityPage(
        startAfter: _cursor,
        pageSize: _pageSize,
      );
      if (!mounted) return;
      setState(() {
        _events.addAll(page.events);
        _cursor = page.cursor;
        _hasMore = page.hasMore;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error =
            'Unable to load more activity. Check your connection and try again.';
      });
    } finally {
      if (mounted) setState(() => _loadingMore = false);
    }
  }

  String _categoryForAction(String action) {
    final normalized = action.toLowerCase();

    if (normalized.contains('admin') ||
        normalized.contains('role') ||
        normalized.contains('password') ||
        normalized.contains('reauth') ||
        normalized.contains('super')) {
      return 'adminManagement';
    }
    if (normalized.contains('worker') ||
        normalized.contains('verification') ||
        normalized.contains('approve') ||
        normalized.contains('reject')) {
      return 'workers';
    }
    if (normalized.contains('complaint')) return 'complaints';
    if (normalized.contains('suspend') ||
        normalized.contains('reactivat') ||
        normalized.contains('user')) {
      return 'users';
    }
    if (normalized.contains('deletion') || normalized.contains('delete')) {
      return 'deletions';
    }
    return 'other';
  }

  bool _matchesCategory(Map<String, dynamic> event) {
    if (_category == 'all') return true;
    return _categoryForAction(event['action'] as String? ?? '') == _category;
  }

  bool _matchesDate(Map<String, dynamic> event) {
    if (_dateFilter == 'all') return true;
    final value = event['createdAt'];
    if (value is! Timestamp) return false;

    final date = value.toDate().toLocal();
    final now = DateTime.now();
    final startToday = DateTime(now.year, now.month, now.day);

    return switch (_dateFilter) {
      'today' =>
        date.year == now.year && date.month == now.month && date.day == now.day,
      '7d' => !date.isBefore(startToday.subtract(const Duration(days: 6))),
      '30d' => !date.isBefore(startToday.subtract(const Duration(days: 29))),
      _ => true,
    };
  }

  bool _matchesSearch(Map<String, dynamic> event) {
    final query = _searchController.text.trim().toLowerCase();
    if (query.isEmpty) return true;

    final actor =
        event['actorProfile'] as Map<String, dynamic>? ??
        const <String, dynamic>{};
    final target =
        event['targetProfile'] as Map<String, dynamic>? ??
        const <String, dynamic>{};

    final values = <String>[
      '${event['id'] ?? ''}',
      '${event['adminId'] ?? ''}',
      '${event['action'] ?? ''}',
      '${event['targetType'] ?? ''}',
      '${event['targetId'] ?? ''}',
      '${actor['fullName'] ?? ''}',
      '${actor['phoneNumber'] ?? ''}',
      '${actor['adminRole'] ?? ''}',
      '${target['fullName'] ?? ''}',
      '${target['phoneNumber'] ?? ''}',
      '${target['adminRole'] ?? ''}',
    ].map((value) => value.toLowerCase()).toList();

    final metadata = event['metadata'];
    if (metadata is Map) {
      values.add(
        metadata.entries
            .map((entry) => '${entry.key} ${entry.value}')
            .join(' ')
            .toLowerCase(),
      );
    }

    final normalizedQuery = query.replaceAll(RegExp(r'\s+'), '');
    return values.any(
      (value) =>
          value.contains(query) ||
          value.replaceAll(RegExp(r'\s+'), '').contains(normalizedQuery),
    );
  }

  List<Map<String, dynamic>> get _visibleEvents => _events
      .where(
        (event) =>
            _matchesCategory(event) &&
            _matchesDate(event) &&
            _matchesSearch(event),
      )
      .toList();

  String _humanizeAction(String action) {
    if (action.isEmpty) return 'Administrative action';
    final buffer = StringBuffer();
    for (var index = 0; index < action.length; index++) {
      final char = action[index];
      if (index > 0 &&
          char.toUpperCase() == char &&
          char.toLowerCase() != char) {
        buffer.write(' ');
      }
      buffer.write(char);
    }

    return buffer
        .toString()
        .replaceAll('_', ' ')
        .split(' ')
        .where((word) => word.isNotEmpty)
        .map(
          (word) =>
              '${word[0].toUpperCase()}${word.substring(1).toLowerCase()}',
        )
        .join(' ');
  }

  void _openDetail(Map<String, dynamic> event) {
    final actor =
        event['actorProfile'] as Map<String, dynamic>? ??
        const <String, dynamic>{};
    final metadata = event['metadata'];

    showDialog<void>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Activity Detail'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                _AdminInformationCard(
                  children: <Widget>[
                    _AdminInfoRow(
                      icon: Icons.policy_outlined,
                      label: 'Action',
                      value: _humanizeAction(event['action'] as String? ?? ''),
                    ),
                    _AdminInfoRow(
                      icon: Icons.category_outlined,
                      label: 'Category',
                      value: _activityCategoryLabel(
                        _categoryForAction(event['action'] as String? ?? ''),
                      ),
                    ),
                    _AdminInfoRow(
                      icon: Icons.event_outlined,
                      label: 'Time',
                      value: _formatTimestamp(event['createdAt']),
                    ),
                    _AdminInfoRow(
                      icon: Icons.person_outline_rounded,
                      label: 'Actor',
                      value: _auditActorLabel(event),
                    ),
                    if ((actor['adminRole'] as String?)?.isNotEmpty == true)
                      _AdminInfoRow(
                        icon: Icons.admin_panel_settings_outlined,
                        label: 'Role',
                        value: _auditRoleLabel(actor['adminRole']),
                      ),
                    if ((actor['phoneNumber'] as String?)?.isNotEmpty == true)
                      _AdminInfoRow(
                        icon: Icons.phone_outlined,
                        label: 'Actor phone',
                        value: actor['phoneNumber'] as String,
                      ),
                    _AdminInfoRow(
                      icon: Icons.ads_click_outlined,
                      label: 'Target',
                      value: _auditTargetLabel(event),
                    ),
                    _AdminInfoRow(
                      icon: Icons.category_outlined,
                      label: 'Target type',
                      value: _auditTargetTypeLabel(event['targetType']),
                    ),
                    _AdminInfoRow(
                      icon: Icons.fingerprint_rounded,
                      label: 'Target ID',
                      value: '${event['targetId'] ?? 'Unavailable'}',
                    ),
                    _AdminInfoRow(
                      icon: Icons.fingerprint_rounded,
                      label: 'Event ID',
                      value: '${event['id'] ?? 'Unavailable'}',
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  'Metadata',
                  style: Theme.of(
                    context,
                  ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 6),
                if (metadata is Map && metadata.isNotEmpty)
                  _AdminInformationCard(
                    children: metadata.entries
                        .map(
                          (entry) => _AdminInfoRow(
                            icon: Icons.data_object_rounded,
                            label: '${entry.key}',
                            value: _auditMetadataValue(entry.value),
                          ),
                        )
                        .toList(),
                  )
                else
                  const _AdminInlineNotice(
                    icon: Icons.info_outline_rounded,
                    message: 'No additional metadata was recorded.',
                  ),
                const SizedBox(height: 10),
                const _AdminInlineNotice(
                  icon: Icons.lock_outline_rounded,
                  message:
                      'Audit events are read-only and immutable from the Admin console.',
                ),
              ],
            ),
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Close'),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const _AdminLoading();

    final visible = _visibleEvents;

    return RefreshIndicator(
      onRefresh: _loadInitial,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(
          parent: BouncingScrollPhysics(),
        ),
        padding: const EdgeInsets.fromLTRB(18, 14, 18, 30),
        children: <Widget>[
          _ActivityControlPanel(
            category: _category,
            dateFilter: _dateFilter,
            searchController: _searchController,
            onCategoryChanged: (value) => setState(() => _category = value),
            onDateChanged: (value) {
              if (value != null) setState(() => _dateFilter = value);
            },
            onSearchChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 12),
          if (_error != null)
            _AdminInlineError(
              message: _error!,
              onRetry: _events.isEmpty ? _loadInitial : _loadMore,
            ),
          if (visible.isEmpty)
            _AdminEmpty(
              icon: Icons.history_rounded,
              title: 'No audit events matching filters',
              message: _hasMore
                  ? 'No loaded events match these filters. Load more records or change the filters.'
                  : 'No administrative events match the current filters.',
            )
          else
            for (var index = 0; index < visible.length; index++) ...<Widget>[
              _ActivityEventCard(
                event: visible[index],
                category: _categoryForAction(
                  visible[index]['action'] as String? ?? '',
                ),
                actionLabel: _humanizeAction(
                  visible[index]['action'] as String? ?? '',
                ),
                onTap: () => _openDetail(visible[index]),
              ),
              if (index != visible.length - 1) const SizedBox(height: 8),
            ],
          if (_hasMore) ...<Widget>[
            const SizedBox(height: 14),
            SizedBox(
              height: 46,
              child: FilledButton.tonalIcon(
                onPressed: _loadingMore ? null : _loadMore,
                icon: Icon(
                  _loadingMore
                      ? Icons.hourglass_top_rounded
                      : Icons.expand_more_rounded,
                  size: 17,
                ),
                label: Text(
                  _loadingMore ? 'Loading more...' : 'Load more activity',
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _ActivityControlPanel extends StatelessWidget {
  const _ActivityControlPanel({
    required this.category,
    required this.dateFilter,
    required this.searchController,
    required this.onCategoryChanged,
    required this.onDateChanged,
    required this.onSearchChanged,
  });

  final String category;
  final String dateFilter;
  final TextEditingController searchController;
  final ValueChanged<String> onCategoryChanged;
  final ValueChanged<String?> onDateChanged;
  final ValueChanged<String> onSearchChanged;

  @override
  Widget build(BuildContext context) {
    const categories = <String, (String, IconData)>{
      'all': ('All', Icons.list_alt_rounded),
      'adminManagement': ('Admin', Icons.manage_accounts_outlined),
      'workers': ('Workers', Icons.handyman_outlined),
      'users': ('Users', Icons.people_outline_rounded),
      'complaints': ('Complaints', Icons.report_problem_outlined),
      'deletions': ('Deletion', Icons.person_remove_outlined),
      'other': ('Other', Icons.more_horiz_rounded),
    };

    return ServlyGlassSurface(
      level: ServlyGlassLevel.customerCard,
      radius: 22,
      blur: 18,
      animateBorder: false,
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(
            'Activity',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              color: AppColors.customerTextPrimary,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            'Immutable administrative audit history. Categories are derived from recorded action names; no audit data is rewritten.',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: AppColors.customerTextSecondary,
              fontSize: 8.8,
              height: 1.35,
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: searchController,
            onChanged: onSearchChanged,
            decoration: InputDecoration(
              hintText: 'Search actor, target, action or metadata',
              prefixIcon: const Icon(Icons.search_rounded, size: 18),
              suffixIcon: searchController.text.isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'Clear search',
                      onPressed: () {
                        searchController.clear();
                        onSearchChanged('');
                      },
                      icon: const Icon(Icons.close_rounded, size: 17),
                    ),
              isDense: true,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(15),
              ),
            ),
          ),
          const SizedBox(height: 10),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: categories.entries.map((entry) {
                return Padding(
                  padding: const EdgeInsets.only(right: 7),
                  child: ChoiceChip(
                    selected: category == entry.key,
                    avatar: Icon(entry.value.$2, size: 14),
                    label: Text(entry.value.$1),
                    onSelected: (_) => onCategoryChanged(entry.key),
                  ),
                );
              }).toList(),
            ),
          ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            initialValue: dateFilter,
            isExpanded: true,
            decoration: InputDecoration(
              labelText: 'Date',
              isDense: true,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
            items: const <DropdownMenuItem<String>>[
              DropdownMenuItem(value: 'all', child: Text('All dates')),
              DropdownMenuItem(value: 'today', child: Text('Today')),
              DropdownMenuItem(value: '7d', child: Text('Last 7 days')),
              DropdownMenuItem(value: '30d', child: Text('Last 30 days')),
            ],
            onChanged: onDateChanged,
          ),
          const SizedBox(height: 7),
          Text(
            'Search and filters apply to audit events loaded so far. Use Load more activity to extend the local result set.',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: AppColors.customerTextSecondary,
              fontSize: 8.1,
            ),
          ),
        ],
      ),
    );
  }
}

class _ActivityEventCard extends StatelessWidget {
  const _ActivityEventCard({
    required this.event,
    required this.category,
    required this.actionLabel,
    required this.onTap,
  });

  final Map<String, dynamic> event;
  final String category;
  final String actionLabel;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final actorName = _auditActorLabel(event);
    final targetLabel = _auditTargetLabel(event);

    return ServlyGlassSurface(
      level: ServlyGlassLevel.customerCard,
      radius: 18,
      blur: 14,
      animateBorder: false,
      onTap: onTap,
      padding: const EdgeInsets.all(12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: AppColors.customerPrimary.withValues(alpha: 0.08),
            ),
            child: const Icon(
              Icons.policy_outlined,
              color: AppColors.customerPrimary,
              size: 19,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  actionLabel,
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    color: AppColors.customerTextPrimary,
                    fontWeight: FontWeight.w700,
                    fontSize: 10.8,
                  ),
                ),
                const SizedBox(height: 5),
                Wrap(
                  spacing: 6,
                  runSpacing: 5,
                  children: <Widget>[
                    _SoftPill(
                      icon: Icons.category_outlined,
                      label: _activityCategoryLabel(category),
                    ),
                    _SoftPill(
                      icon: Icons.person_outline_rounded,
                      label: actorName,
                    ),
                    if ((event['targetType'] as String?)?.isNotEmpty == true)
                      _SoftPill(
                        icon: Icons.ads_click_outlined,
                        label: _auditTargetTypeLabel(event['targetType']),
                      ),
                  ],
                ),
                const SizedBox(height: 5),
                Text(
                  '$targetLabel - ${_formatTimestamp(event['createdAt'])}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: AppColors.customerTextSecondary,
                    fontSize: 8.2,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 5),
          const Icon(
            Icons.chevron_right_rounded,
            size: 19,
            color: AppColors.customerTextMuted,
          ),
        ],
      ),
    );
  }
}

String _activityCategoryLabel(String category) {
  return switch (category) {
    'adminManagement' => 'Admin Management',
    'workers' => 'Workers',
    'users' => 'Users',
    'complaints' => 'Complaints',
    'deletions' => 'Deletion',
    'other' => 'Other',
    _ => 'All',
  };
}

String _auditMetadataValue(dynamic value) {
  if (value == null) return 'null';
  if (value is Timestamp) return _formatTimestamp(value);
  if (value is Map) {
    return value.entries
        .map((entry) => '${entry.key}: ${_auditMetadataValue(entry.value)}')
        .join(', ');
  }
  if (value is Iterable) {
    return value.map(_auditMetadataValue).join(', ');
  }
  return '$value';
}

class _DeletionTab extends StatefulWidget {
  const _DeletionTab({required this.service});

  final FirestoreAdminService service;

  @override
  State<_DeletionTab> createState() => _DeletionTabState();
}

class _DeletionTabState extends State<_DeletionTab> {
  static const int _pageSize = 25;

  final TextEditingController _searchController = TextEditingController();
  final List<Map<String, dynamic>> _requests = <Map<String, dynamic>>[];

  DocumentSnapshot<Map<String, dynamic>>? _cursor;
  AdminDeletionCounts? _counts;

  String _status = 'all';
  String _dateFilter = 'all';
  bool _loading = true;
  bool _loadingMore = false;
  bool _hasMore = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadInitial();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadInitial() async {
    setState(() {
      _loading = true;
      _loadingMore = false;
      _hasMore = true;
      _cursor = null;
      _requests.clear();
      _error = null;
    });

    try {
      final pageFuture = widget.service.fetchDeletionPage(pageSize: _pageSize);
      final countsFuture = widget.service.fetchDeletionCounts();
      final page = await pageFuture;
      final counts = await countsFuture;

      if (!mounted) return;
      setState(() {
        _requests.addAll(page.requests);
        _cursor = page.cursor;
        _hasMore = page.hasMore;
        _counts = counts;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error =
            'Unable to load account deletion requests. Check your connection and try again.';
      });
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _loadMore() async {
    if (_loadingMore || !_hasMore) return;

    setState(() {
      _loadingMore = true;
      _error = null;
    });

    try {
      final page = await widget.service.fetchDeletionPage(
        startAfter: _cursor,
        pageSize: _pageSize,
      );

      if (!mounted) return;
      setState(() {
        _requests.addAll(page.requests);
        _cursor = page.cursor;
        _hasMore = page.hasMore;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error =
            'Unable to load more deletion requests. Check your connection and try again.';
      });
    } finally {
      if (mounted) setState(() => _loadingMore = false);
    }
  }

  int _countForStatus(String status) {
    final counts = _counts;
    if (counts == null) return 0;

    return switch (status) {
      'pending' => counts.pending,
      'processing' => counts.processing,
      'completed' => counts.completed,
      'failed' => counts.failed,
      _ => counts.total,
    };
  }

  bool _matchesStatus(Map<String, dynamic> request) {
    return _status == 'all' || request['status'] == _status;
  }

  bool _matchesDate(Map<String, dynamic> request) {
    if (_dateFilter == 'all') return true;

    final value = request['requestedAt'];
    if (value is! Timestamp) return false;

    final date = value.toDate().toLocal();
    final now = DateTime.now();
    final startToday = DateTime(now.year, now.month, now.day);

    return switch (_dateFilter) {
      'today' =>
        date.year == now.year && date.month == now.month && date.day == now.day,
      '7d' => !date.isBefore(startToday.subtract(const Duration(days: 6))),
      '30d' => !date.isBefore(startToday.subtract(const Duration(days: 29))),
      _ => true,
    };
  }

  bool _matchesSearch(Map<String, dynamic> request) {
    final query = _searchController.text.trim().toLowerCase();
    if (query.isEmpty) return true;

    final profile =
        request['userProfile'] as Map<String, dynamic>? ??
        const <String, dynamic>{};

    final values = <String>[
      '${request['id'] ?? ''}',
      '${request['userId'] ?? ''}',
      '${request['status'] ?? ''}',
      '${request['errorCode'] ?? ''}',
      '${profile['fullName'] ?? ''}',
      '${profile['phoneNumber'] ?? ''}',
      '${profile['role'] ?? ''}',
    ].map((value) => value.toLowerCase());

    final normalizedQuery = query.replaceAll(RegExp(r'\s+'), '');
    return values.any(
      (value) =>
          value.contains(query) ||
          value.replaceAll(RegExp(r'\s+'), '').contains(normalizedQuery),
    );
  }

  List<Map<String, dynamic>> get _visibleRequests {
    return _requests
        .where(
          (request) =>
              _matchesStatus(request) &&
              _matchesDate(request) &&
              _matchesSearch(request),
        )
        .toList();
  }

  void _openDetail(Map<String, dynamic> request) {
    final profile =
        request['userProfile'] as Map<String, dynamic>? ??
        const <String, dynamic>{};

    final name = (profile['fullName'] as String?)?.trim();
    final userDisplay = name?.isNotEmpty == true
        ? name!
        : '${request['userId'] ?? request['id']}';

    showDialog<void>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Deletion Request Detail'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                _AdminInformationCard(
                  children: <Widget>[
                    _AdminInfoRow(
                      icon: Icons.person_outline_rounded,
                      label: 'User',
                      value: userDisplay,
                    ),
                    _AdminInfoRow(
                      icon: Icons.fingerprint_rounded,
                      label: 'UID',
                      value: '${request['userId'] ?? request['id']}',
                    ),
                    if ((profile['phoneNumber'] as String?)?.isNotEmpty == true)
                      _AdminInfoRow(
                        icon: Icons.phone_outlined,
                        label: 'Phone',
                        value: profile['phoneNumber'] as String,
                      ),
                    if ((profile['role'] as String?)?.isNotEmpty == true)
                      _AdminInfoRow(
                        icon: Icons.badge_outlined,
                        label: 'Role',
                        value: '${profile['role']}',
                      ),
                    _AdminInfoRow(
                      icon: Icons.flag_outlined,
                      label: 'Status',
                      value: _statusLabel(
                        request['status'] as String? ?? 'pending',
                      ),
                    ),
                    _AdminInfoRow(
                      icon: Icons.event_outlined,
                      label: 'Requested',
                      value: _formatTimestamp(request['requestedAt']),
                    ),
                    _AdminInfoRow(
                      icon: Icons.update_rounded,
                      label: 'Updated',
                      value: _formatTimestamp(request['updatedAt']),
                    ),
                    if (request['attemptCount'] is num)
                      _AdminInfoRow(
                        icon: Icons.replay_rounded,
                        label: 'Attempts',
                        value: '${request['attemptCount']}',
                      ),
                    if (request['processingAt'] is Timestamp)
                      _AdminInfoRow(
                        icon: Icons.hourglass_top_rounded,
                        label: 'Processing',
                        value: _formatTimestamp(request['processingAt']),
                      ),
                    if (request['completedAt'] is Timestamp)
                      _AdminInfoRow(
                        icon: Icons.task_alt_rounded,
                        label: 'Completed',
                        value: _formatTimestamp(request['completedAt']),
                      ),
                    if (request['failedAt'] is Timestamp)
                      _AdminInfoRow(
                        icon: Icons.error_outline_rounded,
                        label: 'Failed',
                        value: _formatTimestamp(request['failedAt']),
                      ),
                  ],
                ),
                if ((request['errorCode'] as String?)?.isNotEmpty ==
                    true) ...<Widget>[
                  const SizedBox(height: 10),
                  _AdminInformationCard(
                    children: <Widget>[
                      _AdminInfoRow(
                        icon: Icons.error_outline_rounded,
                        label: 'Error code',
                        value: '${request['errorCode']}',
                      ),
                      _AdminInfoRow(
                        icon: Icons.info_outline_rounded,
                        label: 'Meaning',
                        value: _deletionErrorLabel(
                          request['errorCode'] as String,
                        ),
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 10),
                const _AdminInlineNotice(
                  icon: Icons.settings_suggest_outlined,
                  message:
                      'Processor-managed lifecycle. Admin can observe this request but cannot manually execute, retry, complete, fail, or delete it.',
                ),
              ],
            ),
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Close'),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const _AdminLoading();

    final visible = _visibleRequests;

    return RefreshIndicator(
      onRefresh: _loadInitial,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(
          parent: BouncingScrollPhysics(),
        ),
        padding: const EdgeInsets.fromLTRB(18, 14, 18, 30),
        children: <Widget>[
          _DeletionControlPanel(
            status: _status,
            dateFilter: _dateFilter,
            searchController: _searchController,
            countForStatus: _countForStatus,
            onStatusChanged: (value) => setState(() => _status = value),
            onDateChanged: (value) {
              if (value != null) setState(() => _dateFilter = value);
            },
            onSearchChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 12),
          if (_error != null)
            _AdminInlineError(
              message: _error!,
              onRetry: _requests.isEmpty ? _loadInitial : _loadMore,
            ),
          if (visible.isEmpty)
            _AdminEmpty(
              icon: Icons.person_remove_outlined,
              title: 'No deletion requests matching filters',
              message: _hasMore
                  ? 'No loaded requests match these filters. Load more records or change the filters.'
                  : 'No deletion requests match the current filters.',
            )
          else
            for (var index = 0; index < visible.length; index++) ...<Widget>[
              _DeletionRequestCard(
                request: visible[index],
                onTap: () => _openDetail(visible[index]),
              ),
              if (index != visible.length - 1) const SizedBox(height: 8),
            ],
          if (_hasMore) ...<Widget>[
            const SizedBox(height: 14),
            SizedBox(
              height: 46,
              child: FilledButton.tonalIcon(
                onPressed: _loadingMore ? null : _loadMore,
                icon: Icon(
                  _loadingMore
                      ? Icons.hourglass_top_rounded
                      : Icons.expand_more_rounded,
                  size: 17,
                ),
                label: Text(
                  _loadingMore
                      ? 'Loading more...'
                      : 'Load more deletion requests',
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _DeletionControlPanel extends StatelessWidget {
  const _DeletionControlPanel({
    required this.status,
    required this.dateFilter,
    required this.searchController,
    required this.countForStatus,
    required this.onStatusChanged,
    required this.onDateChanged,
    required this.onSearchChanged,
  });

  final String status;
  final String dateFilter;
  final TextEditingController searchController;
  final int Function(String) countForStatus;
  final ValueChanged<String> onStatusChanged;
  final ValueChanged<String?> onDateChanged;
  final ValueChanged<String> onSearchChanged;

  @override
  Widget build(BuildContext context) {
    const statuses = <String, (String, IconData)>{
      'all': ('All', Icons.list_alt_rounded),
      'pending': ('Pending', Icons.schedule_outlined),
      'processing': ('Processing', Icons.settings_suggest_outlined),
      'completed': ('Completed', Icons.task_alt_rounded),
      'failed': ('Failed', Icons.error_outline_rounded),
    };

    return ServlyGlassSurface(
      level: ServlyGlassLevel.customerCard,
      radius: 22,
      blur: 18,
      animateBorder: false,
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(
            'Account Deletion',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              color: AppColors.customerTextPrimary,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            'Read-only processor visibility. Automatic retries and deletion execution remain server controlled.',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: AppColors.customerTextSecondary,
              fontSize: 8.8,
              height: 1.35,
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: searchController,
            onChanged: onSearchChanged,
            decoration: InputDecoration(
              hintText: 'Search loaded UID, user, phone or error code',
              prefixIcon: const Icon(Icons.search_rounded, size: 18),
              suffixIcon: searchController.text.isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'Clear search',
                      onPressed: () {
                        searchController.clear();
                        onSearchChanged('');
                      },
                      icon: const Icon(Icons.close_rounded, size: 17),
                    ),
              isDense: true,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(15),
              ),
            ),
          ),
          const SizedBox(height: 10),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: statuses.entries.map((entry) {
                return Padding(
                  padding: const EdgeInsets.only(right: 7),
                  child: ChoiceChip(
                    selected: status == entry.key,
                    avatar: Icon(entry.value.$2, size: 14),
                    label: Text(
                      '${entry.value.$1} ${countForStatus(entry.key)}',
                    ),
                    onSelected: (_) => onStatusChanged(entry.key),
                  ),
                );
              }).toList(),
            ),
          ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            initialValue: dateFilter,
            isExpanded: true,
            decoration: InputDecoration(
              labelText: 'Requested',
              isDense: true,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
            items: const <DropdownMenuItem<String>>[
              DropdownMenuItem(value: 'all', child: Text('All dates')),
              DropdownMenuItem(value: 'today', child: Text('Today')),
              DropdownMenuItem(value: '7d', child: Text('Last 7 days')),
              DropdownMenuItem(value: '30d', child: Text('Last 30 days')),
            ],
            onChanged: onDateChanged,
          ),
          const SizedBox(height: 7),
          Text(
            'Search and date filtering apply to requests loaded so far. Use Load more deletion requests to extend the local result set.',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: AppColors.customerTextSecondary,
              fontSize: 8.1,
            ),
          ),
        ],
      ),
    );
  }
}

class _DeletionRequestCard extends StatelessWidget {
  const _DeletionRequestCard({required this.request, required this.onTap});

  final Map<String, dynamic> request;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final status = request['status'] as String? ?? 'pending';
    final profile =
        request['userProfile'] as Map<String, dynamic>? ??
        const <String, dynamic>{};
    final name = (profile['fullName'] as String?)?.trim();
    final title = name?.isNotEmpty == true
        ? name!
        : '${request['userId'] ?? request['id']}';

    return ServlyGlassSurface(
      level: ServlyGlassLevel.customerCard,
      radius: 18,
      blur: 14,
      animateBorder: false,
      onTap: onTap,
      padding: const EdgeInsets.all(12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: _statusColor(status).withValues(alpha: 0.08),
            ),
            child: Icon(
              status == 'completed'
                  ? Icons.person_remove_rounded
                  : status == 'failed'
                  ? Icons.error_outline_rounded
                  : Icons.person_remove_outlined,
              color: _statusColor(status),
              size: 19,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    color: AppColors.customerTextPrimary,
                    fontWeight: FontWeight.w700,
                    fontSize: 10.8,
                  ),
                ),
                const SizedBox(height: 5),
                Wrap(
                  spacing: 6,
                  runSpacing: 5,
                  children: <Widget>[
                    _StatusPill(label: _statusLabel(status), status: status),
                    if (request['attemptCount'] is num)
                      _SoftPill(
                        icon: Icons.replay_rounded,
                        label: 'Attempt ${request['attemptCount']}',
                      ),
                    if ((request['errorCode'] as String?)?.isNotEmpty == true)
                      _SoftPill(
                        icon: Icons.error_outline_rounded,
                        label: '${request['errorCode']}',
                      ),
                  ],
                ),
                const SizedBox(height: 5),
                Text(
                  '${request['userId'] ?? request['id']} - ${_formatTimestamp(request['requestedAt'])}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: AppColors.customerTextSecondary,
                    fontSize: 8.2,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 5),
          const Icon(
            Icons.chevron_right_rounded,
            size: 19,
            color: AppColors.customerTextMuted,
          ),
        ],
      ),
    );
  }
}

String _deletionErrorLabel(String code) {
  return switch (code) {
    'invalid_request' =>
      'The processor quarantined an invalid or inconsistent deletion request.',
    'processing_failed' =>
      'Deletion processing failed. The processor retries automatically until its attempt limit is exhausted.',
    'processing_interrupted' =>
      'A processing lease was interrupted and the request was returned to the automatic retry queue.',
    'processing_lease_exhausted' =>
      'Repeated processing lease recovery reached the processor attempt limit.',
    _ => code,
  };
}
// ============================================================================
// INFORMATION CARD
// ============================================================================

class _AdminInformationCard extends StatelessWidget {
  const _AdminInformationCard({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return ServlyGlassSurface(
      level: ServlyGlassLevel.customerCard,
      radius: 17,
      blur: 14,
      animateBorder: false,
      padding: const EdgeInsets.fromLTRB(11, 10, 11, 10),
      child: Column(children: _withSpacing(children)),
    );
  }

  List<Widget> _withSpacing(List<Widget> items) {
    final widgets = <Widget>[];

    for (var index = 0; index < items.length; index++) {
      widgets.add(items[index]);

      if (index != items.length - 1) {
        widgets.add(const SizedBox(height: 9));
      }
    }

    return widgets;
  }
}

// ============================================================================
// INFO ROW
// ============================================================================

class _AdminInfoRow extends StatelessWidget {
  const _AdminInfoRow({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Icon(icon, size: 15, color: AppColors.customerPrimary),

        const SizedBox(width: 7),

        SizedBox(
          width: 76,
          child: Text(
            label,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: AppColors.customerTextMuted,
              fontSize: 8.4,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),

        Expanded(
          child: Text(
            value,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: AppColors.customerTextPrimary,
              fontSize: 9.5,
              height: 1.35,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }
}

// ============================================================================
// PILLS
// ============================================================================

class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.label, required this.status});

  final String label;
  final String status;

  @override
  Widget build(BuildContext context) {
    final color = _statusColor(status);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(999),
        color: color.withValues(alpha: 0.08),
        border: Border.all(color: color.withValues(alpha: 0.14)),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontSize: 7.8,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _SoftPill extends StatelessWidget {
  const _SoftPill({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(999),
        color: AppColors.customerPrimary.withValues(alpha: 0.06),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          const SizedBox(width: 1),

          Icon(icon, size: 10, color: AppColors.customerPrimary),

          const SizedBox(width: 4),

          Text(
            label,
            style: const TextStyle(
              color: AppColors.customerTextSecondary,
              fontSize: 7.8,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================================
// LOADING / EMPTY / ERROR
// ============================================================================

class _AdminLoadingScreen extends StatelessWidget {
  const _AdminLoadingScreen();

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      backgroundColor: AppColors.customerBackground,
      body: ServlyBackground(customerStyle: true, child: _AdminLoading()),
    );
  }
}

class _AdminLoading extends StatelessWidget {
  const _AdminLoading();

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.fromLTRB(16, 14, 16, 24),
      child: ServlySkeletonList(itemCount: 5, padding: EdgeInsets.zero),
    );
  }
}

class _AdminRestrictedScreen extends StatelessWidget {
  const _AdminRestrictedScreen();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.customerBackground,

      body: ServlyBackground(
        customerStyle: true,
        child: SafeArea(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(28),
              child: ServlyGlassSurface(
                level: ServlyGlassLevel.customerLiquid,
                radius: 25,
                blur: 24,
                padding: const EdgeInsets.all(22),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Container(
                      width: 62,
                      height: 62,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: AppColors.error.withValues(alpha: 0.08),
                      ),
                      child: const Icon(
                        Icons.admin_panel_settings_outlined,
                        size: 28,
                        color: AppColors.error,
                      ),
                    ),

                    const SizedBox(height: 14),

                    Text(
                      'Administrator access required',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        color: AppColors.customerTextPrimary,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _AdminEmpty extends StatelessWidget {
  const _AdminEmpty({
    required this.icon,
    required this.title,
    required this.message,
  });

  final IconData icon;

  final String title;
  final String message;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            SizedBox(
              width: 76,
              height: 76,
              child: ServlyGlassSurface(
                level: ServlyGlassLevel.customerLiquid,
                radius: 999,
                blur: 22,
                child: Center(
                  child: Icon(icon, size: 31, color: AppColors.customerPrimary),
                ),
              ),
            ),

            const SizedBox(height: 14),

            Text(
              title,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                color: AppColors.customerTextPrimary,
                fontWeight: FontWeight.w800,
              ),
            ),

            const SizedBox(height: 5),

            Text(
              message,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: AppColors.customerTextSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ============================================================================
// HELPERS
// ============================================================================

String _formatAddress(dynamic value) {
  if (value is! Map) {
    return 'Unavailable';
  }

  final parts = value.values
      .whereType<String>()
      .where((part) => part.trim().isNotEmpty)
      .toList();

  return parts.isEmpty ? 'Unavailable' : parts.join(', ');
}

String _formatTimestamp(dynamic value) {
  if (value is! Timestamp) {
    return 'Unavailable';
  }

  final local = value.toDate().toLocal();

  final day = local.day.toString().padLeft(2, '0');

  final month = local.month.toString().padLeft(2, '0');

  final hour = local.hour.toString().padLeft(2, '0');

  final minute = local.minute.toString().padLeft(2, '0');
  return '$day/$month/${local.year} at $hour:$minute';
}

String _statusLabel(String status) {
  return switch (status) {
    'pending' => 'Pending',
    'approved' => 'Approved',
    'rejected' => 'Rejected',
    'active' => 'Active',
    'suspended' => 'Suspended',
    'searching' => 'Searching',
    'workerSelected' => 'Worker Selected',
    'workerArriving' => 'Worker Arriving',
    'arrived' => 'Arrived',
    'inProgress' => 'In Progress',
    'completed' => 'Completed',
    'cancelled' => 'Cancelled',
    'expired' => 'Expired',
    'open' => 'Open',
    'reviewing' => 'Reviewing',
    'resolved' => 'Resolved',
    _ => status,
  };
}

Color _statusColor(String status) {
  return switch (status) {
    'approved' || 'active' || 'completed' || 'resolved' => AppColors.success,

    'rejected' || 'suspended' || 'cancelled' => AppColors.error,

    'pending' || 'reviewing' || 'workerArriving' => AppColors.warning,

    _ => AppColors.customerPrimary,
  };
}
