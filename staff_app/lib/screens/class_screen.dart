import 'package:material_ui/material_ui.dart';

import '../api/api_client.dart';
import '../app.dart';
import '../core/format.dart';
import '../core/teaching.dart';
import '../widgets/common.dart';
import 'marks_screen.dart';
import 'student_profile.dart';
import 'help_screen.dart';
import '../l10n/l10n.dart';

const _statuses = ['present', 'late', 'absent', 'leave'];
Map<String, String> get _long => {'present': tr('Present'), 'late': tr('Late'), 'absent': tr('Absent'), 'leave': tr('Leave')};
const _colors = {'present': okGreen, 'late': warnAmber, 'absent': badRed, 'leave': offlineBlue};

String _err(Object e) => e is ApiException ? tr(e.message) : tr('Something went wrong. Please try again.');

/// One class: the daily register, homework, exam marks and the syllabus.
class ClassScreen extends StatelessWidget {
  const ClassScreen({super.key, required this.teaching, required this.cls});
  final Teaching teaching;
  final TeacherClass cls;

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 4,
      child: Scaffold(
        appBar: AppBar(
          title: Text(cls.name),
          actions: [
            IconButton(tooltip: tr('Help'), icon: const Icon(Icons.help_outline), onPressed: () => openHelp(context)),
            IconButton(
              tooltip: tr('Health notes'),
              icon: const Icon(Icons.health_and_safety_outlined),
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => ClassHealthScreen(classId: cls.id, className: cls.name)),
              ),
            ),
            IconButton(
              tooltip: tr('Send a notice to parents'),
              icon: const Icon(Icons.campaign_outlined),
              onPressed: () => showModalBottomSheet<void>(
                context: context,
                isScrollControlled: true,
                builder: (_) => _NoticeSheet(teaching: teaching, cls: cls),
              ),
            ),
          ],
          bottom: TabBar(
            labelColor: Colors.white,
            unselectedLabelColor: Colors.white70,
            indicatorColor: Colors.white,
            indicatorWeight: 3,
            labelPadding: EdgeInsets.symmetric(horizontal: 4),
            labelStyle: TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
            tabs: [Tab(text: tr('Register')), Tab(text: tr('Homework')), Tab(text: tr('Marks')), Tab(text: tr('Syllabus'))],
          ),
        ),
        body: TabBarView(children: [
          _RegisterTab(teaching: teaching, cls: cls),
          _HomeworkTab(teaching: teaching, cls: cls),
          MarksTab(teaching: teaching, cls: cls),
          SyllabusTab(teaching: teaching, cls: cls),
        ]),
      ),
    );
  }
}

// ------------------------------------------------------------------ register

class _RegisterTab extends StatefulWidget {
  const _RegisterTab({required this.teaching, required this.cls});
  final Teaching teaching;
  final TeacherClass cls;

  @override
  State<_RegisterTab> createState() => _RegisterTabState();
}

class _RegisterTabState extends State<_RegisterTab> with AutomaticKeepAliveClientMixin {
  String? _date; // null = today (server's day)
  Register? _reg;
  Object? _error;
  bool _saving = false;
  final Map<String, String> _status = {};
  final Map<String, String> _notes = {};

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _error = null;
      _reg = null;
    });
    try {
      final r = await widget.teaching.register(widget.cls.id, date: _date);
      if (!mounted) return;
      setState(() {
        _reg = r;
        _status
          ..clear()
          ..addAll({
            for (final s in r.students)
              if ((s.status ?? s.suggested) != null) s.id: (s.status ?? s.suggested)!,
          });
        _notes
          ..clear()
          ..addAll({for (final s in r.students) if (s.note != null) s.id: s.note!});
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _pickDate() async {
    final r = _reg;
    if (r == null) return;
    final current = DateTime.parse(r.date);
    final today = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: current,
      firstDate: today.subtract(const Duration(days: 60)),
      lastDate: today,
      helpText: tr('Register for which day?'),
    );
    if (picked == null) return;
    _date = isoDay(picked);
    await _load();
  }

  Future<void> _note(RegisterStudent s) async {
    final c = TextEditingController(text: _notes[s.id]);
    final v = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('Note for {0}', [s.name.split(' ').first])),
        content: TextField(
          controller: c,
          autofocus: true,
          maxLength: 200,
          decoration: InputDecoration(hintText: tr('e.g. Fever, family wedding')),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr('Cancel'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, c.text.trim()), child: Text(tr('Done'))),
        ],
      ),
    );
    if (v != null) setState(() => _notes[s.id] = v);
  }

  Future<void> _save() async {
    final r = _reg!;
    setState(() => _saving = true);
    try {
      final notes = {for (final e in _notes.entries) if (_status[e.key] != 'present') e.key: e.value};
      final told = await widget.teaching.saveRegister(widget.cls.id, r.date, _status, notes);
      if (!mounted) return;
      showSnack(context, told == 0 ? tr('Register saved.') : plural(told, 'Register saved. {0} family was told.', 'Register saved. {0} families were told.'));
      await _load();
    } catch (e) {
      if (mounted) showSnack(context, _err(e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final r = _reg;
    if (_error != null) {
      return _Problem(text: _err(_error!), onRetry: _load);
    }
    if (r == null) return const Center(child: CircularProgressIndicator());
    if (r.students.isEmpty) {
      return _Problem(text: tr('No students in this class yet.'));
    }
    final count = {for (final s in _statuses) s: _status.values.where((v) => v == s).length};
    final unmarked = r.students.where((s) => !_status.containsKey(s.id)).length;
    final fromGate = r.students.where((s) => s.status == null && s.suggested != null).length;

    return Column(children: [
      Expanded(
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 24), children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  const Icon(Icons.event_note_outlined, color: brand),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      r.date == isoDay(DateTime.now()) ? tr('Today, {0}', [dayLabel(r.date)]) : dayLabel(r.date),
                      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                    ),
                  ),
                  TextButton.icon(onPressed: _pickDate, icon: const Icon(Icons.edit_calendar_outlined), label: Text(tr('Change day'))),
                ]),
                const SizedBox(height: 10),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  for (final s in _statuses) _CountChip(label: _long[s]!, n: count[s]!, color: _colors[s]!),
                  if (unmarked > 0) _CountChip(label: tr('Not marked'), n: unmarked, color: Colors.black54),
                ]),
                if (r.holiday != null) ...[
                  const SizedBox(height: 12),
                  _Banner(icon: Icons.celebration_outlined, color: warnAmber, text: tr('This day is a holiday: {0}.', [r.holiday])),
                ],
                if (r.taken) ...[
                  const SizedBox(height: 12),
                  _Banner(icon: Icons.check_circle_outline, color: okGreen, text: tr('Register already saved. You can still correct it.')),
                ] else if (fromGate > 0) ...[
                  const SizedBox(height: 12),
                  _Banner(
                    icon: Icons.qr_code_scanner,
                    color: offlineBlue,
                    text: plural(fromGate, '{0} child scanned in at the gate, so already marked present. Check the rest.', '{0} children scanned in at the gate, so already marked present. Check the rest.'),
                  ),
                ],
                if (unmarked > 0) ...[
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: () => setState(() {
                      for (final s in r.students) {
                        _status.putIfAbsent(s.id, () => 'present');
                      }
                    }),
                    icon: const Icon(Icons.done_all),
                    label: Text(tr('Mark the other {0} present', [unmarked])),
                  ),
                ],
              ]),
            ),
          ),
          const SizedBox(height: 12),
          Card(
            child: Column(children: [
              for (final (i, s) in r.students.indexed) ...[
                if (i > 0) const Divider(height: 1, indent: 72),
                _StudentRow(
                  s: s,
                  status: _status[s.id],
                  note: _notes[s.id],
                  onStatus: (v) => setState(() => _status[s.id] = v),
                  onNote: () => _note(s),
                ),
              ],
            ]),
          ),
        ]),
      ),
      SafeArea(
        top: false,
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
          decoration: const BoxDecoration(color: Colors.white, boxShadow: [BoxShadow(color: Color(0x14000000), blurRadius: 12, offset: Offset(0, -2))]),
          child: SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: unmarked > 0 || _saving ? null : _save,
              icon: _saving
                  ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white))
                  : const Icon(Icons.save_outlined),
              label: Text(unmarked > 0 ? tr('Mark {0} more to save', [unmarked]) : (r.taken ? tr('Save changes') : tr('Save register'))),
            ),
          ),
        ),
      ),
    ]);
  }
}

class _StudentRow extends StatelessWidget {
  const _StudentRow({required this.s, required this.status, required this.note, required this.onStatus, required this.onNote});
  final RegisterStudent s;
  final String? status;
  final String? note;
  final ValueChanged<String> onStatus;
  final VoidCallback onNote;

  @override
  Widget build(BuildContext context) {
    final color = status == null ? Colors.black26 : _colors[status]!;
    final sub = [
      if (s.arrivedAt != null) tr('Gate {0}', [timeLabel(s.arrivedAt!)]) else tr('Not scanned at the gate'),
      if (note != null && note!.isNotEmpty) note!,
    ].join(' · ');
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(14, 10, 10, 10),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(
            child: InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: () => showStudentProfile(context, s.id),
              child: Row(children: [
                CircleAvatar(
                  radius: 22,
                  backgroundColor: color.withValues(alpha: 0.14),
                  child: Text(s.initials, style: TextStyle(color: color, fontWeight: FontWeight.w800)),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(s.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                    Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.black54, fontSize: 13)),
                  ]),
                ),
              ]),
            ),
          ),
          if (status != null && status != 'present')
            IconButton(tooltip: tr('Add a note'), onPressed: onNote, icon: const Icon(Icons.sticky_note_2_outlined, size: 22)),
        ]),
        const SizedBox(height: 8),
        Row(children: [
          const SizedBox(width: 56),
          for (final v in _statuses)
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 3),
                child: _StatusButton(value: v, selected: status == v, onTap: () => onStatus(v)),
              ),
            ),
        ]),
      ]),
    );
  }
}

class _StatusButton extends StatelessWidget {
  const _StatusButton({required this.value, required this.selected, required this.onTap});
  final String value;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = _colors[value]!;
    return Semantics(
      button: true,
      selected: selected,
      label: _long[value],
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          height: 40,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected ? c : c.withValues(alpha: 0.06),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: selected ? c : c.withValues(alpha: 0.25)),
          ),
          child: FittedBox(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Text(
                _long[value]!,
                style: TextStyle(color: selected ? Colors.white : c, fontWeight: FontWeight.w800, fontSize: 13),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _CountChip extends StatelessWidget {
  const _CountChip({required this.label, required this.n, required this.color});
  final String label;
  final int n;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(color: color.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(20)),
        child: Text('$n $label', style: TextStyle(color: color, fontWeight: FontWeight.w700, fontSize: 13)),
      );
}

class _Banner extends StatelessWidget {
  const _Banner({required this.icon, required this.color, required this.text});
  final IconData icon;
  final Color color;
  final String text;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: color.withValues(alpha: 0.08), borderRadius: BorderRadius.circular(10)),
        child: Row(children: [
          Icon(icon, color: color, size: 20),
          const SizedBox(width: 10),
          Expanded(child: Text(text, style: TextStyle(color: color, fontWeight: FontWeight.w600))),
        ]),
      );
}

class _Problem extends StatelessWidget {
  const _Problem({required this.text, this.onRetry});
  final String text;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(text, textAlign: TextAlign.center, style: const TextStyle(fontSize: 16)),
            if (onRetry != null) ...[
              const SizedBox(height: 12),
              FilledButton.tonal(onPressed: onRetry, child: Text(tr('Try again'))),
            ],
          ]),
        ),
      );
}

// ------------------------------------------------------------------ homework

class _HomeworkTab extends StatefulWidget {
  const _HomeworkTab({required this.teaching, required this.cls});
  final Teaching teaching;
  final TeacherClass cls;

  @override
  State<_HomeworkTab> createState() => _HomeworkTabState();
}

class _HomeworkTabState extends State<_HomeworkTab> with AutomaticKeepAliveClientMixin {
  late Future<List<ClassHomework>> _list = widget.teaching.homework(widget.cls.id);

  @override
  bool get wantKeepAlive => true;

  void _reload() {
    setState(() {
      _list = widget.teaching.homework(widget.cls.id);
    });
  }

  Future<void> _add() async {
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _HomeworkSheet(teaching: widget.teaching, cls: widget.cls),
    );
    if (saved == true) {
      if (mounted) showSnack(context, tr('Homework set. Parents have been told.'));
      _reload();
    }
  }

  Future<void> _delete(ClassHomework h) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('Remove this homework?')),
        content: Text(h.title),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('Keep'))),
          FilledButton(style: FilledButton.styleFrom(backgroundColor: badRed), onPressed: () => Navigator.pop(ctx, true), child: Text(tr('Remove'))),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await widget.teaching.deleteHomework(h.id);
      _reload();
    } catch (e) {
      if (mounted) showSnack(context, _err(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _add,
        icon: const Icon(Icons.add),
        label: Text(tr('Set homework')),
      ),
      body: FutureBuilder<List<ClassHomework>>(
        future: _list,
        builder: (context, snap) {
          if (snap.hasError) return _Problem(text: _err(snap.error!), onRetry: _reload);
          final list = snap.data;
          if (list == null) return const Center(child: CircularProgressIndicator());
          if (list.isEmpty) return _Problem(text: tr('No homework set in the last month.\nTap "Set homework" to add some.'));
          final today = isoDay(DateTime.now());
          return ListView.separated(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
            itemCount: list.length,
            separatorBuilder: (_, _) => const SizedBox(height: 10),
            itemBuilder: (context, i) {
              final h = list[i];
              final past = h.dueOn.compareTo(today) < 0;
              return Opacity(
                opacity: past ? 0.6 : 1,
                child: Card(
                  child: ListTile(
                    contentPadding: const EdgeInsetsDirectional.fromSTEB(16, 8, 8, 8),
                    title: Text(h.title, style: const TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: Text([h.subject, 'due ${dayLabel(h.dueOn)}', if (!h.mine && h.teacherName != null) h.teacherName!].join(' · ')),
                    trailing: h.mine ? IconButton(tooltip: tr('Remove'), icon: const Icon(Icons.delete_outline), onPressed: () => _delete(h)) : null,
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}

const _subjects = ['Mathematics', 'English', 'Urdu', 'Science', 'Islamiat', 'Social Studies', 'Computer'];

class _HomeworkSheet extends StatefulWidget {
  const _HomeworkSheet({required this.teaching, required this.cls});
  final Teaching teaching;
  final TeacherClass cls;

  @override
  State<_HomeworkSheet> createState() => _HomeworkSheetState();
}

class _HomeworkSheetState extends State<_HomeworkSheet> {
  final _subject = TextEditingController();
  final _title = TextEditingController();
  final _details = TextEditingController();
  late DateTime _due = _nextSchoolDay(DateTime.now());
  bool _busy = false;
  String? _error;

  static DateTime _nextSchoolDay(DateTime d) {
    var n = DateTime(d.year, d.month, d.day + 1);
    while (n.weekday >= 6) {
      n = n.add(const Duration(days: 1));
    }
    return n;
  }

  Future<void> _save() async {
    if (_subject.text.trim().isEmpty || _title.text.trim().isEmpty) {
      setState(() => _error = tr('Choose a subject and write what to do.'));
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.teaching.addHomework(widget.cls.id,
          subject: _subject.text.trim(), title: _title.text.trim(), details: _details.text.trim(), dueOn: isoDay(_due));
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) setState(() => _error = _err(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final tomorrow = _nextSchoolDay(now);
    final after = _nextSchoolDay(tomorrow);
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 20),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
            Text(tr('Set homework for {0}', [widget.cls.name]), style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            Text(tr('Parents get an alert straight away.'), style: TextStyle(color: Colors.black54)),
            const SizedBox(height: 16),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final s in _subjects)
                ChoiceChip(
                  label: Text(s),
                  selected: _subject.text == s,
                  onSelected: (_) => setState(() => _subject.text = s),
                ),
            ]),
            const SizedBox(height: 12),
            TextField(controller: _subject, decoration: InputDecoration(labelText: tr('Subject')), onChanged: (_) => setState(() {})),
            const SizedBox(height: 12),
            TextField(controller: _title, decoration: InputDecoration(labelText: tr('What to do'), hintText: tr('e.g. Exercise 4.2, questions 1–10'))),
            const SizedBox(height: 12),
            TextField(controller: _details, minLines: 2, maxLines: 4, decoration: InputDecoration(labelText: tr('Details for parents (optional)'))),
            const SizedBox(height: 16),
            Text(tr('Due'), style: TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final (label, d) in [(tr('Next school day'), tomorrow), (weekdays[after.weekday - 1], after)])
                ChoiceChip(label: Text(label), selected: isoDay(_due) == isoDay(d), onSelected: (_) => setState(() => _due = d)),
              ActionChip(
                avatar: const Icon(Icons.calendar_today_outlined, size: 18),
                label: Text(isoDay(_due) == isoDay(tomorrow) || isoDay(_due) == isoDay(after) ? tr('Other day') : dayLabel(isoDay(_due))),
                onPressed: () async {
                  final p = await showDatePicker(context: context, initialDate: _due, firstDate: now, lastDate: now.add(const Duration(days: 60)));
                  if (p != null) setState(() => _due = p);
                },
              ),
            ]),
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(_error!, style: const TextStyle(color: badRed, fontWeight: FontWeight.w600)),
            ],
            const SizedBox(height: 20),
            FilledButton(
              onPressed: _busy ? null : _save,
              child: _busy
                  ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white))
                  : Text(tr('Send to parents · due {0}', [dayLabel(isoDay(_due))])),
            ),
          ]),
        ),
      ),
    );
  }
}

// ------------------------------------------------------------------ notice

class _NoticeSheet extends StatefulWidget {
  const _NoticeSheet({required this.teaching, required this.cls});
  final Teaching teaching;
  final TeacherClass cls;

  @override
  State<_NoticeSheet> createState() => _NoticeSheetState();
}

class _NoticeSheetState extends State<_NoticeSheet> {
  final _title = TextEditingController();
  final _body = TextEditingController();
  bool _busy = false;
  String? _error;

  Future<void> _send() async {
    if (_title.text.trim().isEmpty || _body.text.trim().isEmpty) {
      setState(() => _error = tr('Write a title and the message.'));
      return;
    }
    setState(() => _busy = true);
    try {
      await widget.teaching.sendNotice(widget.cls.id, _title.text.trim(), _body.text.trim());
      if (!mounted) return;
      Navigator.pop(context);
      showSnack(context, tr('Notice sent to {0} parents.', [widget.cls.name]));
    } catch (e) {
      if (mounted) setState(() => _error = _err(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
        child: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
              Text(tr('Notice to {0} parents', [widget.cls.name]), style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
              const SizedBox(height: 4),
              Text(tr('It goes on their notice board and they get an alert.'), style: TextStyle(color: Colors.black54)),
              const SizedBox(height: 16),
              TextField(controller: _title, decoration: InputDecoration(labelText: tr('Title'), hintText: tr('e.g. Museum trip on Friday'))),
              const SizedBox(height: 12),
              TextField(controller: _body, minLines: 3, maxLines: 6, decoration: InputDecoration(labelText: tr('Message'))),
              if (_error != null) ...[
                const SizedBox(height: 12),
                Text(_error!, style: const TextStyle(color: badRed, fontWeight: FontWeight.w600)),
              ],
              const SizedBox(height: 20),
              FilledButton.icon(onPressed: _busy ? null : _send, icon: const Icon(Icons.send_outlined), label: Text(tr('Send notice'))),
            ]),
          ),
        ),
      );
}
