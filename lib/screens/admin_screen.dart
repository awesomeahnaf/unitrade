import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../models.dart';
import '../services/admin_service.dart';
import '../services/auth_service.dart';
import '../services/report_service.dart';
import '../theme.dart';
import '../widgets.dart';
import 'chat_screen.dart';

/// Opened from Profile for accounts listed in the `admins` collection
/// (Firestore rules enforce this; hiding the button is only cosmetic).
class AdminScreen extends StatelessWidget {
  const AdminScreen({super.key});

  @override
  Widget build(BuildContext context) => DefaultTabController(
        length: 3,
        child: Scaffold(
          appBar: AppBar(
            title: const Text('Admin'),
            bottom: const TabBar(tabs: [Tab(text: 'Reports'), Tab(text: 'Users'), Tab(text: 'Tools')]),
          ),
          body: const TabBarView(children: [_ReportsTab(), _UsersTab(), _ToolsTab()]),
        ),
      );
}

/// Confirmation dialog; with [typed] the admin must type CLEAR to continue.
Future<bool> _confirm(BuildContext context, String title, String body, {bool typed = false, String yes = 'Confirm'}) async {
  final ctl = TextEditingController();
  final ok = await showDialog<bool>(
    context: context,
    builder: (d) => StatefulBuilder(
      builder: (d, setS) => AlertDialog(
        title: Text(title),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(body),
          if (typed) ...[
            const SizedBox(height: 12),
            TextField(controller: ctl, onChanged: (_) => setS(() {}), decoration: const InputDecoration(labelText: 'Type CLEAR to confirm')),
          ],
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Cancel')),
          TextButton(
              onPressed: (!typed || ctl.text.trim() == 'CLEAR') ? () => Navigator.pop(d, true) : null,
              child: Text(yes)),
        ],
      ),
    ),
  );
  return ok == true;
}

// ---------------------------------------------------------------- Reports

class _ReportsTab extends StatefulWidget {
  const _ReportsTab();
  @override
  State<_ReportsTab> createState() => _ReportsTabState();
}

class _ReportsTabState extends State<_ReportsTab> {
  final _reports = ReportService.all().asBroadcastStream();

  Future<void> _act(ReportRec r, String label, Future<void> Function() job, {String? warn, String status = 'resolved'}) async {
    if (warn != null && !await _confirm(context, label, warn, yes: 'Do it')) return;
    try {
      await job();
      await ReportService.resolve(r.id, status, label);
      if (mounted) snack(context, 'Done: $label');
    } catch (_) {
      if (mounted) snack(context, 'That didn’t work. Check your admin permissions and try again.');
    }
  }

  @override
  Widget build(BuildContext context) => StreamBuilder<List<ReportRec>>(
        stream: _reports,
        builder: (context, snap) {
          if (snap.hasError) return const Center(child: Text('Couldn’t load reports. Is this account an admin?'));
          if (!snap.hasData) return const Center(child: CircularProgressIndicator());
          final list = snap.data!;
          if (list.isEmpty) {
            return const Center(child: Text('No reports. All quiet.', style: TextStyle(color: kMuted)));
          }
          return ListView(padding: const EdgeInsets.all(12), children: [
            for (final r in list)
              Card(
                color: Colors.white,
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      Chip(
                        visualDensity: VisualDensity.compact,
                        label: Text(r.status == 'open' ? 'Open' : r.status == 'dismissed' ? 'Dismissed' : 'Resolved'),
                        backgroundColor: r.status == 'open' ? kLime : kLine,
                      ),
                      const SizedBox(width: 8),
                      Expanded(child: Text(r.reason, style: const TextStyle(fontWeight: FontWeight.w800))),
                      if (r.createdAt != null)
                        Text(DateFormat('d MMM').format(r.createdAt!), style: const TextStyle(color: kMuted, fontSize: 12)),
                    ]),
                    const SizedBox(height: 6),
                    Text('${r.reporterName} reported ${r.reportedName} (${r.reportedRole})',
                        style: const TextStyle(fontWeight: FontWeight.w600)),
                    if (r.productTitle != null) Text('Item: ${r.productTitle}', style: const TextStyle(color: kMuted)),
                    const SizedBox(height: 6),
                    Text(r.details),
                    if (r.status != 'open' && r.resolution != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Text('Outcome: ${r.resolution}', style: const TextStyle(color: kGreen, fontSize: 12.5)),
                      ),
                    if (r.chatId != null)
                      TextButton.icon(
                        onPressed: () => Navigator.push(context,
                            MaterialPageRoute(builder: (_) => ChatScreen(chatId: r.chatId!, readOnly: true))),
                        icon: const Icon(Icons.forum_outlined, size: 18),
                        label: const Text('View conversation'),
                      ),
                    if (r.status == 'open')
                      Wrap(spacing: 4, children: [
                        if (r.productId != null)
                          TextButton(
                              onPressed: () => _act(r, 'Listing removed', () => AdminService.removeListing(r.productId!),
                                  warn: 'Delete “${r.productTitle ?? 'this listing'}” for everyone?'),
                              child: const Text('Remove listing')),
                        TextButton(
                            onPressed: () => _act(r, 'User removed', () => AdminService.removeUser(r.reportedId),
                                warn: 'Suspend ${r.reportedName} and delete all their listings?'),
                            child: Text('Remove ${r.reportedRole}')),
                        TextButton(onPressed: () => _act(r, 'Marked resolved', () async {}), child: const Text('Resolve')),
                        TextButton(
                            onPressed: () => _act(r, 'Dismissed', () async {}, status: 'dismissed'),
                            child: const Text('Dismiss')),
                      ]),
                  ]),
                ),
              ),
          ]);
        },
      );
}

// ------------------------------------------------------------------ Users

class _UsersTab extends StatefulWidget {
  const _UsersTab();
  @override
  State<_UsersTab> createState() => _UsersTabState();
}

class _UsersTabState extends State<_UsersTab> {
  final _users = AdminService.users().asBroadcastStream();

  Future<void> _toggle(AppUser u) async {
    final remove = !u.banned;
    final ok = await _confirm(
        context,
        remove ? 'Remove ${u.name}?' : 'Restore ${u.name}?',
        remove
            ? 'Their account will be suspended and all their listings deleted. '
                'To delete the login itself, use the Firebase console.'
            : 'They will be able to use UniTrade again (their deleted listings stay deleted).',
        yes: remove ? 'Remove' : 'Restore');
    if (!ok) return;
    try {
      if (remove) {
        final n = await AdminService.removeUser(u.uid);
        if (mounted) snack(context, '${u.name} removed. $n listing${n == 1 ? '' : 's'} deleted.');
      } else {
        await AdminService.restoreUser(u.uid);
        if (mounted) snack(context, '${u.name} restored.');
      }
    } catch (_) {
      if (mounted) snack(context, 'That didn’t work. Try again.');
    }
  }

  @override
  Widget build(BuildContext context) => StreamBuilder<List<AppUser>>(
        stream: _users,
        builder: (context, snap) {
          if (snap.hasError) return const Center(child: Text('Couldn’t load users.'));
          if (!snap.hasData) return const Center(child: CircularProgressIndicator());
          final me = AuthService.uid;
          return ListView(padding: const EdgeInsets.all(12), children: [
            for (final u in snap.data!)
              Card(
                color: Colors.white,
                child: ListTile(
                  leading: CircleAvatar(
                      backgroundColor: u.banned ? kLine : kLime,
                      child: Text(u.name.isEmpty ? '?' : u.name[0].toUpperCase(),
                          style: const TextStyle(color: kGreen, fontWeight: FontWeight.w800))),
                  title: Text('${u.name}${u.uid == me ? ' (you)' : ''}', style: const TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: Text('${u.email}\n${u.university}${u.isDemo ? ' · demo' : ''}${u.banned ? ' · suspended' : ''}'),
                  isThreeLine: true,
                  trailing: (u.uid == me || u.email.toLowerCase() == kAdminEmail)
                      ? null
                      : TextButton(onPressed: () => _toggle(u), child: Text(u.banned ? 'Restore' : 'Remove')),
                ),
              ),
          ]);
        },
      );
}

// ------------------------------------------------------------------ Tools

class _ToolsTab extends StatefulWidget {
  const _ToolsTab();
  @override
  State<_ToolsTab> createState() => _ToolsTabState();
}

class _ToolsTabState extends State<_ToolsTab> {
  late Future<Map<String, int>> _counts = AdminService.counts();
  bool _busy = false;

  Future<void> _run(String title, String body, Future<void> Function() job, {bool typed = false}) async {
    if (!await _confirm(context, title, body, typed: typed)) return;
    setState(() => _busy = true);
    try {
      await job();
      if (mounted) snack(context, '$title: done');
    } catch (_) {
      if (mounted) snack(context, '$title failed. Check your connection and admin permissions.');
    }
    if (mounted) setState(() { _busy = false; _counts = AdminService.counts(); });
  }

  Widget _tool(IconData icon, String title, String sub, VoidCallback onTap, {bool danger = false}) => Card(
        color: Colors.white,
        child: ListTile(
          leading: Icon(icon, color: danger ? Theme.of(context).colorScheme.error : kGreen),
          title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
          subtitle: Text(sub),
          onTap: _busy ? null : onTap,
        ),
      );

  @override
  Widget build(BuildContext context) => ListView(padding: const EdgeInsets.all(12), children: [
        FutureBuilder<Map<String, int>>(
          future: _counts,
          builder: (context, s) => Wrap(spacing: 8, runSpacing: 4, children: [
            for (final e in (s.data ?? {}).entries) Chip(label: Text('${e.key}: ${e.value}')),
            if (s.data == null) const Padding(padding: EdgeInsets.all(8), child: Text('Counting…', style: TextStyle(color: kMuted))),
          ]),
        ),
        if (_busy) const Padding(padding: EdgeInsets.symmetric(vertical: 8), child: LinearProgressIndicator()),
        const SizedBox(height: 8),
        _tool(Icons.cleaning_services_outlined, 'Delete all sold listings', 'Permanently delete every sold item for everyone.',
            () => _run('Delete all sold listings', 'Every sold listing is deleted for all users, including sales still in progress.', () async {
                  await AdminService.cleanAllSold();
                })),
        _tool(Icons.refresh, 'Reload demo data', 'Re-create the demo sellers, buyers and products.',
            () => _run('Reload demo data', 'Replaces the demo listings and orders with fresh copies.', AdminService.reloadDemoData)),
        _tool(Icons.science_outlined, 'Remove demo data', 'Delete demo users, listings and orders only.',
            () => _run('Remove demo data', 'Real users and their listings are not touched.', AdminService.removeDemoData)),
        _tool(Icons.forum_outlined, 'Clear orders and chats', 'Delete every order and conversation.',
            () => _run('Clear orders and chats', 'All orders, chats and messages will be permanently deleted.', AdminService.clearOrdersAndChats),
            danger: true),
        _tool(Icons.delete_forever_outlined, 'Clear the whole marketplace',
            'Delete all listings, orders, chats, reports and demo accounts. Real user accounts stay.',
            () => _run('Clear the whole marketplace', 'This permanently deletes every listing, order, chat and report. It cannot be undone.',
                AdminService.clearMarketplace, typed: true),
            danger: true),
      ]);
}
