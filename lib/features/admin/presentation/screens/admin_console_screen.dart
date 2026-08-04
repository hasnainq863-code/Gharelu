import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/material.dart';

import '../../../../core/di/service_locator.dart';
import '../../../../core/routes/app_routes.dart';
import '../../../auth/presentation/controllers/auth_controller.dart';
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

  @override
  void initState() {
    super.initState();
    _authController = serviceLocator<AuthController>();
    _adminService = serviceLocator<FirestoreAdminService>();
    _refreshAccess();
  }

  Future<void> _refreshAccess() async {
    await _authController.refreshUserProfile();
    if (!mounted) return;
    final user = _authController.currentUser;
    if (user?.isAdmin != true || user?.accountStatus != 'active') {
      Navigator.pushReplacementNamed(
        context,
        user == null ? AppRoutes.phoneLogin : AppRoutes.settings,
      );
      return;
    }
    setState(() => _isRefreshingAccess = false);
  }

  void _showMessage(String message) {
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    if (_isRefreshingAccess) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    final user = _authController.currentUser;
    if (user?.isAdmin != true || user?.accountStatus == 'suspended') {
      return Scaffold(
        appBar: AppBar(title: const Text('Admin Console')),
        body: const Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Text(
              'Administrator access is required.',
              textAlign: TextAlign.center,
            ),
          ),
        ),
      );
    }
    return DefaultTabController(
      length: 5,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Admin Console'),
          bottom: const TabBar(
            isScrollable: true,
            tabs: [
              Tab(text: 'Dashboard'),
              Tab(text: 'Verification'),
              Tab(text: 'Users'),
              Tab(text: 'Bookings'),
              Tab(text: 'Complaints'),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            _DashboardTab(stream: _adminService.watchDashboardStatistics()),
            _WorkerVerificationTab(
              stream: _adminService.watchWorkers(),
              onReview: _reviewWorker,
            ),
            _UsersTab(
              stream: _adminService.watchUsers(),
              adminId: user!.uid,
              onSetSuspended: _setSuspended,
            ),
            _BookingsTab(stream: _adminService.watchBookings()),
            _ComplaintsTab(
              stream: _adminService.watchComplaints(),
              onUpdate: _updateComplaint,
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _reviewWorker(Map<String, dynamic> worker, bool approved) async {
    String? reason;
    if (!approved) {
      final controller = TextEditingController();
      reason = await showDialog<String>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Reject Verification'),
          content: TextField(
            controller: controller,
            maxLines: 3,
            maxLength: 300,
            decoration: const InputDecoration(
              labelText: 'Reason shown to worker',
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, controller.text),
              child: const Text('Reject'),
            ),
          ],
        ),
      );
      controller.dispose();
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

  Future<void> _setSuspended(String userId, bool suspended) async {
    String? reason;
    if (suspended) {
      final controller = TextEditingController();
      reason = await showDialog<String>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Suspend account'),
          content: TextField(
            controller: controller,
            maxLength: 300,
            maxLines: 3,
            decoration: const InputDecoration(labelText: 'Suspension reason'),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, controller.text),
              child: const Text('Suspend'),
            ),
          ],
        ),
      );
      controller.dispose();
      if (reason == null) return;
    }
    try {
      await _adminService.setAccountSuspended(
        adminId: _authController.currentUser!.uid,
        userId: userId,
        suspended: suspended,
        suspensionReason: reason,
      );
      _showMessage(suspended ? 'Account suspended.' : 'Account reactivated.');
    } on AdminServiceException catch (error) {
      _showMessage(error.message);
    } catch (_) {
      _showMessage('Unable to update this account. Try again.');
    }
  }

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
      );
      _showMessage('Complaint updated.');
    } on AdminServiceException catch (error) {
      _showMessage(error.message);
    } catch (_) {
      _showMessage('Unable to update this complaint. Try again.');
    }
  }
}

class _DashboardTab extends StatelessWidget {
  const _DashboardTab({required this.stream});

  final Stream<AdminDashboardStatistics> stream;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<AdminDashboardStatistics>(
      stream: stream,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return const _AdminError();
        }
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final stats = snapshot.data!;
        final values = <(String, int, IconData)>[
          ('Total users', stats.totalUsers, Icons.people_outline_rounded),
          ('Workers', stats.totalWorkers, Icons.handyman_outlined),
          (
            'Pending workers',
            stats.pendingWorkers,
            Icons.hourglass_top_rounded,
          ),
          (
            'Active bookings',
            stats.activeBookings,
            Icons.pending_actions_rounded,
          ),
          ('Completed', stats.completedBookings, Icons.task_alt_rounded),
          ('Cancelled', stats.cancelledBookings, Icons.cancel_outlined),
          (
            'Open complaints',
            stats.openComplaints,
            Icons.report_problem_outlined,
          ),
        ];
        return GridView.builder(
          padding: const EdgeInsets.all(16),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            mainAxisSpacing: 12,
            crossAxisSpacing: 12,
            childAspectRatio: 1.35,
          ),
          itemCount: values.length,
          itemBuilder: (context, index) {
            final value = values[index];
            return Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(value.$3),
                    const SizedBox(height: 8),
                    Text(
                      '${value.$2}',
                      style: Theme.of(context).textTheme.headlineSmall
                          ?.copyWith(fontWeight: FontWeight.w800),
                    ),
                    Text(value.$1),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }
}

class _WorkerVerificationTab extends StatelessWidget {
  const _WorkerVerificationTab({required this.stream, required this.onReview});

  final Stream<List<Map<String, dynamic>>> stream;
  final Future<void> Function(Map<String, dynamic>, bool) onReview;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<Map<String, dynamic>>>(
      stream: stream,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return const _AdminError();
        }
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final workers = snapshot.data!;
        if (workers.isEmpty) {
          return const Center(child: Text('No worker profiles found.'));
        }
        return ListView.separated(
          padding: const EdgeInsets.all(16),
          itemCount: workers.length,
          separatorBuilder: (_, _) => const SizedBox(height: 10),
          itemBuilder: (context, index) {
            final worker = workers[index];
            final status = worker['verificationStatus'] as String? ?? 'none';
            final services =
                (worker['servicesProvided'] as List?)?.whereType<String>().join(
                  ', ',
                ) ??
                'No services';
            return Card(
              child: ExpansionTile(
                leading: Icon(
                  status == 'approved'
                      ? Icons.verified_rounded
                      : status == 'rejected'
                      ? Icons.error_outline_rounded
                      : Icons.hourglass_top_rounded,
                ),
                title: Text(worker['fullName'] as String? ?? 'Worker'),
                subtitle: Text('$status • $services'),
                childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                children: [
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      'Phone: ${worker['phoneNumber'] ?? 'unavailable'}\n'
                      'Experience: ${worker['yearsExperience'] ?? 0} years\n'
                      'Address: ${_formatAddress(worker['permanentAddress'])}',
                    ),
                  ),
                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      ((worker['reviewCount'] as num?)?.toInt() ?? 0) == 0
                          ? 'Rating: New'
                          : 'Rating: ${((worker['ratingAverage'] as num?)?.toDouble() ?? 0).toStringAsFixed(1)} '
                                '(${(worker['reviewCount'] as num?)?.toInt() ?? 0})',
                    ),
                  ),
                  const SizedBox(height: 10),
                  _PrivateDocumentPreview(
                    label: 'CNIC',
                    storagePath: worker['cnicStoragePath'] as String?,
                  ),
                  const SizedBox(height: 8),
                  _PrivateDocumentPreview(
                    label: 'Selfie',
                    storagePath: worker['selfieStoragePath'] as String?,
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () => onReview(worker, false),
                          child: const Text('Reject'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: FilledButton(
                          onPressed: () => onReview(worker, true),
                          child: const Text('Approve'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  static String _formatAddress(dynamic value) {
    if (value is! Map) {
      return 'unavailable';
    }
    final parts = value.values
        .whereType<String>()
        .where((part) => part.trim().isNotEmpty)
        .toList();
    return parts.isEmpty ? 'unavailable' : parts.join(', ');
  }
}

class _PrivateDocumentPreview extends StatelessWidget {
  const _PrivateDocumentPreview({
    required this.label,
    required this.storagePath,
  });

  final String label;
  final String? storagePath;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(fontWeight: FontWeight.w700)),
        const SizedBox(height: 5),
        Container(
          height: 150,
          width: double.infinity,
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(12),
          ),
          clipBehavior: Clip.antiAlias,
          child: storagePath == null || storagePath!.isEmpty
              ? const Center(child: Text('Document unavailable'))
              : FutureBuilder<String>(
                  future: FirebaseStorage.instance
                      .ref(storagePath!)
                      .getDownloadURL(),
                  builder: (context, snapshot) {
                    if (snapshot.hasError) {
                      return const Center(
                        child: Text('Unable to load private document'),
                      );
                    }
                    if (!snapshot.hasData) {
                      return const Center(child: CircularProgressIndicator());
                    }
                    return Image.network(snapshot.data!, fit: BoxFit.cover);
                  },
                ),
        ),
      ],
    );
  }
}

class _UsersTab extends StatelessWidget {
  const _UsersTab({
    required this.stream,
    required this.adminId,
    required this.onSetSuspended,
  });

  final Stream<List<Map<String, dynamic>>> stream;
  final String adminId;
  final Future<void> Function(String, bool) onSetSuspended;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<Map<String, dynamic>>>(
      stream: stream,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return const _AdminError();
        }
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        return ListView.builder(
          padding: const EdgeInsets.all(16),
          itemCount: snapshot.data!.length,
          itemBuilder: (context, index) {
            final user = snapshot.data![index];
            final id = user['uid'] as String;
            final suspended = user['accountStatus'] == 'suspended';
            return ListTile(
              leading: const Icon(Icons.account_circle_outlined),
              title: Text(user['fullName'] as String? ?? 'Servly user'),
              subtitle: Text(
                '${user['role'] ?? 'no role'} • ${suspended ? 'suspended' : 'active'}\n'
                '${user['phoneNumber'] ?? 'phone unavailable'}',
              ),
              trailing: id == adminId
                  ? const Chip(label: Text('You'))
                  : TextButton(
                      onPressed: () => onSetSuspended(id, !suspended),
                      child: Text(suspended ? 'Reactivate' : 'Suspend'),
                    ),
            );
          },
        );
      },
    );
  }
}

class _BookingsTab extends StatelessWidget {
  const _BookingsTab({required this.stream});

  final Stream<List<Map<String, dynamic>>> stream;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<Map<String, dynamic>>>(
      stream: stream,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return const _AdminError();
        }
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        return ListView.builder(
          padding: const EdgeInsets.all(16),
          itemCount: snapshot.data!.length,
          itemBuilder: (context, index) {
            final booking = snapshot.data![index];
            return Card(
              child: ExpansionTile(
                leading: const Icon(Icons.receipt_long_outlined),
                title: Text(booking['serviceName'] as String? ?? 'Service'),
                subtitle: Text('${booking['status'] ?? 'unknown'}'),
                trailing: booking['finalPrice'] == null
                    ? null
                    : Text('Rs ${booking['finalPrice']}'),
                childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                children: [
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      'Booking: ${booking['id']}\n'
                      'Customer: ${booking['customerId'] ?? 'unassigned'}\n'
                      'Worker: ${booking['selectedWorkerId'] ?? 'unassigned'}\n'
                      'Created: ${_formatTimestamp(booking['createdAt'])}\n'
                      'Updated: ${_formatTimestamp(booking['updatedAt'])}',
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  static String _formatTimestamp(dynamic value) {
    return value is Timestamp
        ? value.toDate().toLocal().toString()
        : 'unavailable';
  }
}

class _ComplaintsTab extends StatelessWidget {
  const _ComplaintsTab({required this.stream, required this.onUpdate});

  final Stream<List<Map<String, dynamic>>> stream;
  final Future<void> Function(Map<String, dynamic>, String, String) onUpdate;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<Map<String, dynamic>>>(
      stream: stream,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return const _AdminError();
        }
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final complaints = snapshot.data!;
        if (complaints.isEmpty) {
          return const Center(child: Text('No complaints found.'));
        }
        return ListView.separated(
          padding: const EdgeInsets.all(16),
          itemCount: complaints.length,
          separatorBuilder: (_, _) => const SizedBox(height: 10),
          itemBuilder: (context, index) {
            final complaint = complaints[index];
            return Card(
              child: ListTile(
                leading: const Icon(Icons.report_problem_outlined),
                title: Text(complaint['description'] as String? ?? 'Issue'),
                subtitle: Text(
                  '${complaint['status'] ?? 'open'} • booking ${complaint['bookingId'] ?? ''}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => _openComplaint(context, complaint),
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _openComplaint(
    BuildContext context,
    Map<String, dynamic> complaint,
  ) async {
    var status = complaint['status'] as String? ?? 'open';
    const statuses = ['open', 'reviewing', 'resolved', 'rejected'];
    if (!statuses.contains(status)) {
      status = 'open';
    }
    final notesController = TextEditingController(
      text: complaint['adminNotes'] as String? ?? '',
    );
    final result = await showDialog<(String, String)>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Complaint Detail'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(complaint['description'] as String? ?? ''),
                const SizedBox(height: 14),
                DropdownButtonFormField<String>(
                  initialValue: status,
                  decoration: const InputDecoration(labelText: 'Status'),
                  items: statuses
                      .map(
                        (value) =>
                            DropdownMenuItem(value: value, child: Text(value)),
                      )
                      .toList(),
                  onChanged: (value) {
                    if (value != null) {
                      setDialogState(() => status = value);
                    }
                  },
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: notesController,
                  maxLines: 4,
                  maxLength: 1000,
                  decoration: const InputDecoration(labelText: 'Admin notes'),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () =>
                  Navigator.pop(dialogContext, (status, notesController.text)),
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    notesController.dispose();
    if (result != null) {
      await onUpdate(complaint, result.$1, result.$2);
    }
  }
}

class _AdminError extends StatelessWidget {
  const _AdminError();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Padding(
        padding: EdgeInsets.all(24),
        child: Text(
          'Admin data is temporarily unavailable. Check permissions and connectivity.',
          textAlign: TextAlign.center,
        ),
      ),
    );
  }
}
