import 'package:material_ui/material_ui.dart';

import '../app.dart';
import '../widgets/common.dart';
import 'device_screen.dart';
import 'gate_screen.dart';
import 'pos_screen.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final user = scope.session.user!;
    final st = scope.station;
    void open(Widget w) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => w));
    return Scaffold(
      appBar: AppBar(
        title: const Text('School Staff'),
        actions: [
          IconButton(tooltip: 'This device', icon: const Icon(Icons.settings_outlined), onPressed: () => open(const DeviceScreen())),
        ],
      ),
      body: Column(children: [
        const StatusStrip(),
        Expanded(
          child: ListView(padding: const EdgeInsets.all(16), children: [
            Text('Hello, ${user.name}', style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            Text(
              st.ready
                  ? '${st.roster.length} student cards on this device · updated ${clock(st.lastRefresh)}'
                  : 'Downloading the card list…',
              style: const TextStyle(color: Colors.black54),
            ),
            const SizedBox(height: 20),
            if (user.canScanAttendance)
              _ModeCard(
                icon: Icons.directions_walk,
                title: 'Gate & bus attendance',
                text: 'Scan cards as children arrive, leave, or get on and off the bus. Parents are told straight away.',
                onTap: () => open(const GateScreen()),
              ),
            if (user.canScanAttendance && user.canSell) const SizedBox(height: 12),
            if (user.canSell)
              _ModeCard(
                icon: Icons.storefront_outlined,
                title: 'Canteen till',
                text: 'Sell with the student card. Parent limits, blocked items and allergies are checked on every sale.',
                onTap: () => open(const PosScreen()),
              ),
            if (st.problems.isNotEmpty) ...[
              const SizedBox(height: 20),
              Card(
                color: const Color(0xFFFFF5F5),
                child: ListTile(
                  leading: const Icon(Icons.report_problem_outlined, color: badRed),
                  title: Text('${st.problems.length} offline ${st.problems.length == 1 ? 'record needs' : 'records need'} checking'),
                  subtitle: Text(st.problems.first.error),
                  onTap: () => open(const DeviceScreen()),
                ),
              ),
            ],
          ]),
        ),
      ]),
    );
  }
}

class _ModeCard extends StatelessWidget {
  const _ModeCard({required this.icon, required this.title, required this.text, required this.onTap});
  final IconData icon;
  final String title;
  final String text;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Row(children: [
            CircleAvatar(radius: 28, backgroundColor: accent.withValues(alpha: 0.12), child: Icon(icon, color: accent, size: 30)),
            const SizedBox(width: 16),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                const SizedBox(height: 4),
                Text(text, style: const TextStyle(color: Colors.black54)),
              ]),
            ),
            const Icon(Icons.chevron_right),
          ]),
        ),
      ),
    );
  }
}
