import 'package:material_ui/material_ui.dart';

import '../app.dart';
import '../core/format.dart';
import '../core/station.dart';
import '../widgets/common.dart';

/// This device: connection, data on it, uploads waiting or refused, sign out.
class DeviceScreen extends StatelessWidget {
  const DeviceScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final st = scope.station;
    final user = scope.session.user;
    return Scaffold(
      appBar: AppBar(title: const Text('This device')),
      body: Column(children: [
        const StatusStrip(),
        Expanded(
          child: ListView(padding: const EdgeInsets.all(16), children: [
            Card(
              child: Column(children: [
                ListTile(leading: const Icon(Icons.person_outline), title: Text(user?.name ?? ''), subtitle: Text('Signed in as ${user?.role ?? ''}')),
                ListTile(leading: const Icon(Icons.badge_outlined), title: Text('${st.roster.length} student cards · ${st.revoked.length} blocked cards'), subtitle: Text(st.lastRefresh == null ? 'Not downloaded yet' : 'Updated ${clock(st.lastRefresh)}')),
                if (user?.canSell ?? false) ListTile(leading: const Icon(Icons.restaurant_menu), title: Text('${st.items.length} canteen items'), subtitle: Text('Offline sales up to ${money(offlineSaleLimitMinor)} each')),
                ListTile(leading: const Icon(Icons.devices_other), title: const Text('Device ID'), subtitle: Text(st.deviceId)),
              ]),
            ),
            const SizedBox(height: 12),
            Row(children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: user == null
                      ? null
                      : () async {
                          final ok = await st.refresh(user).catchError((_) => false);
                          if (context.mounted) showSnack(context, ok ? 'Card list and menu updated' : 'No internet. Using the list already on this device.');
                        },
                  icon: const Icon(Icons.refresh),
                  label: const Text('Update card list'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton.icon(
                  onPressed: st.pendingCount == 0 || st.syncing ? null : () => st.sync(),
                  icon: const Icon(Icons.cloud_upload_outlined),
                  label: Text('Upload ${st.pendingCount}'),
                ),
              ),
            ]),
            const SizedBox(height: 20),
            if (st.pendingCount > 0) ...[
              const Text('Waiting to upload', style: TextStyle(fontWeight: FontWeight.w800)),
              for (final s in st.pendingScans)
                ListTile(dense: true, contentPadding: EdgeInsets.zero, leading: const Icon(Icons.directions_walk), title: Text(scanKinds[s['kind']] ?? '${s['kind']}'), subtitle: Text(clock(DateTime.parse(s['occurredAt'] as String)))),
              for (final s in st.pendingSales)
                ListTile(dense: true, contentPadding: EdgeInsets.zero, leading: const Icon(Icons.shopping_bag_outlined), title: Text('Sale ${money(s['totalMinor'] as int)}'), subtitle: Text(clock(DateTime.parse(s['occurredAt'] as String)))),
              const SizedBox(height: 12),
            ],
            if (st.problems.isNotEmpty) ...[
              const Text('Needs checking', style: TextStyle(fontWeight: FontWeight.w800, color: badRed)),
              const Text('The server did not accept these offline records, or accepted them with a warning. Tell the office.', style: TextStyle(color: Colors.black54)),
              for (final p in st.problems)
                ListTile(dense: true, contentPadding: EdgeInsets.zero, leading: const Icon(Icons.report_problem_outlined, color: badRed), title: Text(p.what), subtitle: Text('${p.error} · ${clock(p.at)}')),
              const SizedBox(height: 12),
            ],
            const SizedBox(height: 12),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(foregroundColor: badRed),
              onPressed: () async {
                if (st.pendingCount > 0) {
                  showSnack(context, 'Upload the ${st.pendingCount} saved records before signing out.');
                  return;
                }
                await st.clearCache();
                await scope.session.signOut();
                if (context.mounted) Navigator.of(context).popUntil((r) => r.isFirst);
              },
              icon: const Icon(Icons.logout),
              label: const Text('Sign out'),
            ),
          ]),
        ),
      ]),
    );
  }
}
