import 'package:material_ui/material_ui.dart';

import '../app.dart';
import '../widgets/common.dart';
import '../core/teaching.dart';
import 'class_screen.dart';
import 'device_screen.dart';
import 'gate_screen.dart';
import 'messages_screen.dart';
import '../core/messaging.dart';
import 'pos_screen.dart';
import 'help_screen.dart';
import 'timetable_screen.dart';
import '../l10n/l10n.dart';
import '../widgets/language_switch.dart';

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
        title: Text(tr('School Staff')),
        actions: [
          const LanguageToggle(),
          IconButton(tooltip: tr('Help & guides'), icon: const Icon(Icons.help_outline), onPressed: () => openHelp(context)),
          IconButton(tooltip: tr('This device'), icon: const Icon(Icons.settings_outlined), onPressed: () => open(const DeviceScreen())),
        ],
      ),
      body: Column(children: [
        const StatusStrip(),
        Expanded(
          child: ListView(padding: const EdgeInsets.all(16), children: [
            Text(tr('Hello, {0}', [user.name]), style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            Text(
              st.ready
                  ? tr('{0} student cards on this device · updated {1}', [st.roster.length, clock(st.lastRefresh)])
                  : tr('Downloading the card list…'),
              style: const TextStyle(color: Colors.black54),
            ),
            const SizedBox(height: 20),
            if (user.canTeach) ...[
              TodayLessonsCard(teaching: Teaching(scope.session.api)),
              const _MyClasses(),
              const SizedBox(height: 12),
              const _MessagesCard(),
              const SizedBox(height: 20),
              Text(tr('Scanning'), style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
              const SizedBox(height: 10),
            ],
            if (user.canScanAttendance)
              _ModeCard(
                icon: Icons.directions_walk,
                title: tr('Gate & bus attendance'),
                text: tr('Scan cards as children arrive, leave, or get on and off the bus. Parents are told straight away.'),
                onTap: () => open(const GateScreen()),
              ),
            if (user.canScanAttendance && user.canSell) const SizedBox(height: 12),
            if (user.canSell)
              _ModeCard(
                icon: Icons.storefront_outlined,
                title: tr('Canteen till'),
                text: tr('Sell with the student card. Parent limits, blocked items and allergies are checked on every sale.'),
                onTap: () => open(const PosScreen()),
              ),
            if (st.problems.isNotEmpty) ...[
              const SizedBox(height: 20),
              Card(
                color: const Color(0xFFFFF5F5),
                child: ListTile(
                  leading: const Icon(Icons.report_problem_outlined, color: badRed),
                  title: Text(plural(st.problems.length, '{0} offline record needs checking', '{0} offline records need checking')),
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
  const _ModeCard({required this.icon, required this.title, required this.text, required this.onTap, this.badge = 0});
  final int badge;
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
            Badge(
              isLabelVisible: badge > 0,
              label: Text('$badge'),
              backgroundColor: badRed,
              child: CircleAvatar(radius: 28, backgroundColor: accent.withValues(alpha: 0.12), child: Icon(icon, color: accent, size: 30)),
            ),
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
      Text(tr('My classes'), style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
      const SizedBox(height: 10),
      FutureBuilder(
        future: _data,
        builder: (context, snap) {
          if (snap.hasError) {
            return Card(
              child: ListTile(
                leading: const Icon(Icons.wifi_off, color: badRed),
                title: Text(tr('Could not load your classes')),
                subtitle: Text(tr('Classes need an internet connection.')),
                trailing: TextButton(onPressed: _reload, child: Text(tr('Retry'))),
              ),
            );
          }
          final d = snap.data;
          if (d == null) return const Padding(padding: EdgeInsets.all(16), child: Center(child: CircularProgressIndicator()));
          if (d.classes.isEmpty) {
            return Card(
              child: ListTile(
                leading: Icon(Icons.info_outline),
                title: Text(tr('No classes assigned yet')),
                subtitle: Text(tr('The school office assigns teachers to classes.')),
              ),
            );
          }
          return Card(
            clipBehavior: Clip.antiAlias,
            child: Column(children: [
              for (final (i, c) in d.classes.indexed) ...[
                if (i > 0) const Divider(height: 1, indent: 72),
                ListTile(
                  contentPadding: const EdgeInsetsDirectional.fromSTEB(16, 8, 12, 8),
                  leading: CircleAvatar(
                    radius: 24,
                    backgroundColor: (c.registerDone ? okGreen : warnAmber).withValues(alpha: 0.12),
                    child: Icon(c.registerDone ? Icons.fact_check_outlined : Icons.pending_actions_outlined, color: c.registerDone ? okGreen : warnAmber),
                  ),
                  title: Text(c.name, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17)),
                  subtitle: Text(
                    [
                      plural(c.studentCount, '{0} student', '{0} students'),
                      if (c.isClassTeacher) tr('class teacher'),
                      c.registerDone
                          ? (c.absentToday == 0 ? tr('register done, all in') : tr('register done, {0} absent', [c.absentToday]))
                          : tr('register not taken'),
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

/// Messages from parents, with the unread count.
class _MessagesCard extends StatefulWidget {
  const _MessagesCard();

  @override
  State<_MessagesCard> createState() => _MessagesCardState();
}

class _MessagesCardState extends State<_MessagesCard> {
  late final Messaging _m = Messaging(AppScope.of(context).session.api);
  int? _unread;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_unread == null) _refresh();
  }

  Future<void> _refresh() async {
    try {
      final n = await _m.unread();
      if (mounted) setState(() => _unread = n);
    } catch (_) {
      if (mounted) setState(() => _unread = 0);
    }
  }

  @override
  Widget build(BuildContext context) {
    final n = _unread ?? 0;
    return _ModeCard(
      icon: Icons.forum_outlined,
      title: n == 0 ? tr('Messages') : tr('Messages · {0} new', [n]),
      text: n == 0 ? tr('Talk to the parents of your classes.') : tr('Parents are waiting for a reply.'),
      badge: n,
      onTap: () async {
        await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const MessagesScreen()));
        _refresh();
      },
    );
  }
}
