import 'package:flutter/material.dart';

import '../../../../core/di/service_locator.dart';
import '../../../auth/presentation/controllers/auth_controller.dart';
import '../../data/services/admin_management_service.dart';

class AdminManagementScreen extends StatefulWidget {
  const AdminManagementScreen({super.key});
  @override
  State<AdminManagementScreen> createState() => _AdminManagementScreenState();
}

class _AdminManagementScreenState extends State<AdminManagementScreen> {
  final _service = AdminManagementService();
  late Future<List<AdministratorSummary>> _load;
  String? _busyUid;
  String? _message;

  @override
  void initState() {
    super.initState();
    _load = _loadAuthorized();
  }

  Future<List<AdministratorSummary>> _loadAuthorized() async {
    await serviceLocator<AuthController>().refreshUserProfile();
    if (serviceLocator<AuthController>().currentUser?.canManageAdministrators !=
        true) {
      throw const AdminManagementException(
        'Administrative management access denied.',
      );
    }
    return _service.listAdministrators();
  }

  void _refresh() {
    final nextLoad = _loadAuthorized();
    setState(() {
      _load = nextLoad;
    });
  }

  @override
  Widget build(BuildContext context) {
    final actor = serviceLocator<AuthController>().currentUser;
    if (actor?.canManageAdministrators != true) {
      return const Scaffold(
        body: Center(child: Text('Administrative management access denied.')),
      );
    }
    return Scaffold(
      appBar: AppBar(
        title: const Text('Admin Management'),
        actions: [
          IconButton(
            onPressed: _refresh,
            icon: const Icon(Icons.refresh_rounded),
            tooltip: 'Refresh',
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _busyUid == null ? _add : null,
        icon: const Icon(Icons.person_add_alt_1_rounded),
        label: const Text('Add Administrator'),
      ),
      body: SafeArea(
        child: FutureBuilder<List<AdministratorSummary>>(
          future: _load,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const _ManagementSkeleton();
            }
            if (snapshot.hasError) {
              return _StatePanel(
                message:
                    'Unable to load administrators.\nCheck your connection and try again.',
                onRetry: _refresh,
              );
            }
            final all = snapshot.data ?? const [];
            final root = all.where((a) => a.isRoot).toList();
            final supers = all.where((a) => a.role == 'superAdmin').toList();
            final admins = all.where((a) => a.role == 'admin').toList();
            return RefreshIndicator(
              onRefresh: () async {
                _refresh();
                await _load;
              },
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 100),
                children: [
                  if (_message != null)
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Text(_message!),
                      ),
                    ),
                  _Section(
                    title: 'ROOT SUPER ADMIN',
                    children: root
                        .map(
                          (a) => _AdministratorTile(item: a, protected: true),
                        )
                        .toList(),
                  ),
                  _Section(
                    title: 'SUPER ADMINS',
                    children: supers
                        .map(
                          (a) => _AdministratorTile(
                            item: a,
                            busy: _busyUid == a.uid,
                            onAction: (v) => _act(a, v),
                          ),
                        )
                        .toList(),
                  ),
                  _Section(
                    title: 'ADMINS',
                    children: admins
                        .map(
                          (a) => _AdministratorTile(
                            item: a,
                            busy: _busyUid == a.uid,
                            onAction: (v) => _act(a, v),
                          ),
                        )
                        .toList(),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  Future<String?> _passwordPrompt(
    String title, {
    String label = 'Your current password',
  }) async {
    var passwordInput = '';

    final value = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(title),
        content: TextField(
          obscureText: true,
          autofocus: true,
          onChanged: (value) => passwordInput = value,
          onSubmitted: (value) {
            Navigator.pop(dialogContext, value);
          },
          decoration: InputDecoration(labelText: label),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, passwordInput),
            child: const Text('Verify'),
          ),
        ],
      ),
    );

    passwordInput = '';

    return value;
  }

  Future<void> _act(AdministratorSummary target, String action) async {
    if (target.isRoot || _busyUid != null) return;
    final intended = action == 'reset'
        ? 'resetPassword'
        : action == 'remove'
        ? 'removeRole'
        : 'changeRole';
    final confirmed =
        await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: Text(
              action == 'promote'
                  ? 'Promote Administrator?'
                  : action == 'demote'
                  ? 'Demote Super Admin?'
                  : action == 'remove'
                  ? 'Remove Admin Privilege?'
                  : 'Reset Admin Password?',
            ),
            content: Text(
              action == 'remove'
                  ? 'The Servly account remains active, but all administrative authority is removed.'
                  : 'This security action is audited and refreshes the target authorization.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Continue'),
              ),
            ],
          ),
        ) ??
        false;
    if (!confirmed || !mounted) return;
    final password = await _passwordPrompt('Verify your identity');
    if (password == null || password.isEmpty) return;
    String? temporary;
    if (action == 'reset' && mounted) {
      temporary = await _passwordPrompt(
        'New temporary password',
        label: 'Temporary password',
      );
    }
    if (action == 'reset' && (temporary == null || temporary.length < 8)) {
      return;
    }
    setState(() {
      _busyUid = target.uid;
      _message = null;
    });
    try {
      final ticket = await _service.issueReauthTicket(
        password: password,
        action: intended,
        targetUid: target.uid,
      );
      if (action == 'promote') {
        await _service.changeRole(
          uid: target.uid,
          role: 'superAdmin',
          ticket: ticket,
        );
      }
      if (action == 'demote') {
        await _service.changeRole(
          uid: target.uid,
          role: 'admin',
          ticket: ticket,
        );
      }
      if (action == 'remove') {
        await _service.removeRole(uid: target.uid, ticket: ticket);
      }
      if (action == 'reset') {
        await _service.resetPassword(
          uid: target.uid,
          temporaryPassword: temporary!,
          ticket: ticket,
        );
      }
      temporary = null;
      if (mounted) {
        setState(() => _message = 'Administrator security state updated.');
        _refresh();
      }
    } catch (error) {
      if (mounted) setState(() => _message = error.toString());
    } finally {
      if (mounted) setState(() => _busyUid = null);
    }
  }

  Future<void> _add() async {
    var phoneInput = '';
    String role = 'admin';
    final input = await showDialog<Map<String, String>>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Add Administrator'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                keyboardType: TextInputType.phone,
                onChanged: (value) => phoneInput = value,
                decoration: const InputDecoration(labelText: 'Phone number'),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: role,
                items: const [
                  DropdownMenuItem(value: 'admin', child: Text('Admin')),
                  DropdownMenuItem(
                    value: 'superAdmin',
                    child: Text('Super Admin'),
                  ),
                ],
                onChanged: (v) => setDialogState(() => role = v ?? 'admin'),
                decoration: const InputDecoration(labelText: 'Role'),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () =>
                  Navigator.pop(context, {'phone': phoneInput, 'role': role}),
              child: const Text('Check phone'),
            ),
          ],
        ),
      ),
    );
    phoneInput = '';
    if (input == null || !mounted) return;
    setState(() {
      _busyUid = 'add';
      _message = 'Checking...';
    });
    try {
      debugPrint('SERVLY_ADMIN_LOOKUP screen:start');

      final lookup = await _service.lookupAccount(input['phone']!);

      debugPrint('SERVLY_ADMIN_LOOKUP screen:complete exists=${lookup.exists}');

      if (!mounted) {
        debugPrint('SERVLY_ADMIN_LOOKUP postlookup:not-mounted');
        return;
      }

      // "Checking..." belongs only to the network lookup phase.
      // The lookup has completed, so clear it before presenting
      // any password/reauthentication dialog.
      setState(() {
        _message = null;
      });

      debugPrint('SERVLY_ADMIN_LOOKUP postlookup:ready');

      String? temporary;

      if (!lookup.exists) {
        debugPrint('SERVLY_ADMIN_LOOKUP temp-prompt:opening');

        temporary = await _passwordPrompt(
          'Temporary password',
          label: 'Temporary password',
        );

        debugPrint(
          'SERVLY_ADMIN_LOOKUP temp-prompt:closed '
          'hasValue=${temporary != null} '
          'validLength=${temporary != null && temporary.length >= 8} '
          'mounted=$mounted',
        );

        if (temporary == null || temporary.length < 8) {
          debugPrint('SERVLY_ADMIN_LOOKUP return:temporary-cancelled-or-short');
          return;
        }
      }

      if (!mounted) {
        debugPrint('SERVLY_ADMIN_LOOKUP return:not-mounted-before-reauth');
        return;
      }

      debugPrint('SERVLY_ADMIN_LOOKUP actor-prompt:opening');

      final actorPassword = await _passwordPrompt('Verify your identity');

      debugPrint(
        'SERVLY_ADMIN_LOOKUP actor-prompt:closed '
        'hasValue=${actorPassword != null && actorPassword.isNotEmpty} '
        'mounted=$mounted',
      );
      if (actorPassword == null || actorPassword.isEmpty) return;
      final action = lookup.exists ? 'grantRole' : 'createAdministrator';
      final ticket = await _service.issueReauthTicket(
        password: actorPassword,
        action: action,
        targetUid: lookup.account?.uid,
      );
      if (lookup.exists) {
        await _service.grantRole(
          uid: lookup.account!.uid,
          role: input['role']!,
          ticket: ticket,
        );
      } else {
        await _service.createAdministrator(
          phone: lookup.phone,
          role: input['role']!,
          temporaryPassword: temporary!,
          ticket: ticket,
        );
      }
      temporary = null;
      if (mounted) {
        setState(
          () => _message =
              'Administrator created. Share temporary credentials securely; they must be changed within 24 hours.',
        );
        _refresh();
      }
    } catch (error) {
      if (mounted) setState(() => _message = error.toString());
    } finally {
      if (mounted) setState(() => _busyUid = null);
    }
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.children});
  final String title;
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 22),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: Theme.of(context).textTheme.labelLarge),
        const SizedBox(height: 8),
        if (children.isEmpty)
          const Card(
            child: Padding(
              padding: EdgeInsets.all(16),
              child: Text('No administrators in this section.'),
            ),
          )
        else
          ...children,
      ],
    ),
  );
}

class _AdministratorTile extends StatelessWidget {
  const _AdministratorTile({
    required this.item,
    this.protected = false,
    this.busy = false,
    this.onAction,
  });
  final AdministratorSummary item;
  final bool protected;
  final bool busy;
  final ValueChanged<String>? onAction;
  @override
  Widget build(BuildContext context) => Card(
    child: ListTile(
      leading: CircleAvatar(
        child: Icon(
          protected
              ? Icons.shield_rounded
              : Icons.admin_panel_settings_outlined,
        ),
      ),
      title: Text(
        item.name?.isNotEmpty == true ? item.name! : item.phone ?? item.uid,
      ),
      subtitle: Text(
        '${item.phone ?? item.uid}\n${item.role} - ${item.status}',
      ),
      isThreeLine: true,
      trailing: protected
          ? const Chip(label: Text('Protected'))
          : PopupMenuButton<String>(
              enabled: !busy,
              onSelected: onAction,
              itemBuilder: (_) => [
                if (item.role == 'admin')
                  const PopupMenuItem(
                    value: 'promote',
                    child: Text('Promote to Super Admin'),
                  ),
                if (item.role == 'superAdmin')
                  const PopupMenuItem(
                    value: 'demote',
                    child: Text('Demote to Admin'),
                  ),
                const PopupMenuItem(
                  value: 'reset',
                  child: Text('Reset Password'),
                ),
                const PopupMenuItem(
                  value: 'remove',
                  child: Text('Remove Admin Privilege'),
                ),
              ],
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: Text(busy ? 'Updating...' : 'Actions'),
              ),
            ),
    ),
  );
}

class _ManagementSkeleton extends StatelessWidget {
  const _ManagementSkeleton();
  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.all(16),
    children: List.generate(
      5,
      (_) => Container(
        height: 82,
        margin: const EdgeInsets.only(bottom: 12),
        decoration: BoxDecoration(
          color: Colors.blueGrey.withValues(alpha: .08),
          borderRadius: BorderRadius.circular(18),
        ),
      ),
    ),
  );
}

class _StatePanel extends StatelessWidget {
  const _StatePanel({required this.message, required this.onRetry});
  final String message;
  final VoidCallback onRetry;
  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(message, textAlign: TextAlign.center),
          const SizedBox(height: 12),
          FilledButton(onPressed: onRetry, child: const Text('Retry')),
        ],
      ),
    ),
  );
}
