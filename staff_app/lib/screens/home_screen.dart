import 'package:material_ui/material_ui.dart';

import '../app.dart';
import '../widgets/common.dart';
import '../core/teaching.dart';
import 'class_screen.dart';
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
            if (user.canTeach) ...[
              const _MyClasses(),
              const SizedBox(height: 20),
              const Text('Scanning', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
              const SizedBox(height: 10),
            ],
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

/// The teacher's classes, with today's register at a glance.
class _MyClasses extends StatefulWidget {
  const _MyClasses();

  @override
  State<_MyClasses> createState() => _MyClassesState();
}

class _MyClassesState extends State<_MyClasses> {
  late final Teaching _teaching = Teaching(AppScope.of(context).session.api);
  Future<({String today, List<TeacherClass> classes})>? _data;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _data ??= _teaching.classes();
  }

  void _reload() {
    setState(() {
      _data = _teaching.classes();
    });
  }

  @override
  Widget build(BuildContext context) {
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const Text('My classes', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
      const SizedBox(height: 10),
      FutureBuilder(
        future: _data,
        builder: (context, snap) {
          if (snap.hasError) {
            return Card(
              child: ListTile(
                leading: const Icon(Icons.wifi_off, color: badRed),
                title: const Text('Could not load your classes'),
                subtitle: const Text('Classes need an internet connection.'),
                trailing: TextButton(onPressed: _reload, child: const Text('Retry')),
              ),
            );
          }
          final d = snap.data;
          if (d == null) return const Padding(padding: EdgeInsets.all(16), child: Center(child: CircularProgressIndicator()));
          if (d.classes.isEmpty) {
            return const Card(
              child: ListTile(
                leading: Icon(Icons.info_outline),
                title: Text('No classes assigned yet'),
                subtitle: Text('The school office assigns teachers to classes.'),
              ),
            );
          }
          return Card(
            clipBehavior: Clip.antiAlias,
            child: Column(children: [
              for (final (i, c) in d.classes.indexed) ...[
                if (i > 0) const Divider(height: 1, indent: 72),
                ListTile(
                  contentPadding: const EdgeInsets.fromLTRB(16, 8, 12, 8),
                  leading: CircleAvatar(
                    radius: 24,
                    backgroundColor: (c.registerDone ? okGreen : warnAmber).withValues(alpha: 0.12),
                    child: Icon(c.registerDone ? Icons.fact_check_outlined : Icons.pending_actions_outlined, color: c.registerDone ? okGreen : warnAmber),
                  ),
                  title: Text(c.name, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17)),
                  subtitle: Text(
                    [
                      '${c.studentCount} ${c.studentCount == 1 ? 'student' : 'students'}',
                      if (c.isClassTeacher) 'class teacher',
                      c.registerDone
                          ? (c.absentToday == 0 ? 'register done, all in' : 'register done, ${c.absentToday} absent')
                          : 'register not taken',
                    ].join(' · '),
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () async {
                    await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => ClassScreen(teaching: _teaching, cls: c)));
                    _reload();
                  },
                ),
              ],
            ]),
          );
        },
      ),
    ]);
  }
}
