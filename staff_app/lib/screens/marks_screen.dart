import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../api/api_client.dart';
import '../app.dart';
import '../core/teaching.dart';
import '../widgets/common.dart';
import '../l10n/l10n.dart';

String _err(Object e) => e is ApiException ? tr(e.message) : tr('Something went wrong. Please try again.');

const _subjects = ['English', 'Urdu', 'Mathematics', 'Science', 'Physics', 'Chemistry', 'Biology', 'Islamiyat', 'Social Studies', 'Computer'];

/// Grade colour; a school's own grade names are coloured by the score behind them.
Color gradeColor(String? g, [double? percent]) => switch (g) {
      'A1' || 'A*' || 'A+' || 'A' => okGreen,
      'B' || 'C' => const Color(0xFF2563EB),
      'D' || 'E' => warnAmber,
      'F' || 'U' => badRed,
      _ when percent != null => percent >= 70
          ? okGreen
          : percent >= 50
              ? const Color(0xFF2563EB)
              : percent >= 33
                  ? warnAmber
                  : badRed,
      _ => Colors.black45,
    };

class _Message extends StatelessWidget {
  const _Message({required this.text, this.onRetry});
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

// ================================================================== marks tab

/// Exams for one class: subject papers, how far marking has got, and the class result list.
class MarksTab extends StatefulWidget {
  const MarksTab({super.key, required this.teaching, required this.cls});
  final Teaching teaching;
  final TeacherClass cls;

  @override
  State<MarksTab> createState() => _MarksTabState();
}

class _MarksTabState extends State<MarksTab> with AutomaticKeepAliveClientMixin {
  List<Exam>? _exams;
  Exam? _exam;
  Future<ClassExam>? _sheet;
  Object? _error;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _loadExams();
  }

  Future<void> _loadExams() async {
    try {
      final exams = await widget.teaching.exams();
      if (!mounted) return;
      setState(() {
        _error = null;
        _exams = exams;
        // The exam being marked now: the latest one not yet published.
        _exam = exams.where((e) => !e.published).firstOrNull ?? exams.firstOrNull;
        _loadSheet();
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  void _loadSheet() {
    final e = _exam;
    _sheet = e == null ? null : widget.teaching.classExam(widget.cls.id, e.id);
  }

  void _reload() {
    setState(_loadSheet);
  }

  Future<void> _addPaper() async {
    final e = _exam;
    if (e == null) return;
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _PaperSheet(teaching: widget.teaching, cls: widget.cls, exam: e),
    );
    if (saved == true) _reload();
  }

  Future<void> _openPaper(ExamPaper p, bool locked) async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => MarksEntryScreen(teaching: widget.teaching, paperId: p.id, className: widget.cls.name, locked: locked)),
    );
    if (saved == true) {
      if (mounted) showSnack(context, tr('{0} marks saved.', [p.subject]));
      _reload();
    }
  }

  Future<void> _deletePaper(ExamPaper p) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('Remove {0}?', [p.subject])),
        content: Text(p.entered > 0 ? tr('The {0} marks already entered will be deleted too.', [p.entered]) : tr('No marks have been entered yet.')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('Keep'))),
          FilledButton(style: FilledButton.styleFrom(backgroundColor: badRed), onPressed: () => Navigator.pop(ctx, true), child: Text(tr('Remove'))),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await widget.teaching.deletePaper(p.id);
      _reload();
    } catch (e) {
      if (mounted) showSnack(context, _err(e));
    }
  }

  Future<void> _remark(ClassExam ce, ExamStudent s) async {
    final ctrl = TextEditingController(text: s.remark ?? '');
    final text = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('Remark for {0}', [s.name.split(' ').first])),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(tr('Shown on the report card.'), style: TextStyle(color: Colors.black54)),
          const SizedBox(height: 12),
          TextField(
            controller: ctrl,
            autofocus: true,
            minLines: 3,
            maxLines: 6,
            maxLength: 500,
            decoration: InputDecoration(hintText: tr('e.g. Works hard and helps others. Should read more at home.')),
          ),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr('Cancel'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, ctrl.text.trim()), child: Text(tr('Save remark'))),
        ],
      ),
    );
    if (text == null) return;
    try {
      await widget.teaching.saveRemark(ce.exam.id, s.id, text);
      if (mounted) showSnack(context, tr('Remark saved.'));
      _reload();
    } catch (e) {
      if (mounted) showSnack(context, _err(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    if (_error != null) return _Message(text: _err(_error!), onRetry: _loadExams);
    final exams = _exams;
    if (exams == null) return const Center(child: CircularProgressIndicator());
    if (exams.isEmpty) {
      return _Message(text: tr('No exams yet.\nThe school office adds exams (e.g. "First term"); then you can enter marks here.'));
    }
    return FutureBuilder<ClassExam>(
      future: _sheet,
      builder: (context, snap) {
        final ce = snap.data;
        final locked = _exam?.published ?? false;
        return Scaffold(
          backgroundColor: Colors.transparent,
          floatingActionButton: locked || ce == null
              ? null
              : FloatingActionButton.extended(onPressed: _addPaper, icon: const Icon(Icons.add), label: Text(tr('Add subject'))),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
            children: [
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(children: [
                  for (final e in exams)
                    Padding(
                      padding: const EdgeInsetsDirectional.only(end: 8),
                      child: ChoiceChip(
                        label: Text(e.name),
                        avatar: e.published ? const Icon(Icons.lock_outline, size: 16) : null,
                        selected: _exam?.id == e.id,
                        onSelected: (_) => setState(() {
                          _exam = e;
                          _loadSheet();
                        }),
                      ),
                    ),
                ]),
              ),
              const SizedBox(height: 12),
              if (snap.hasError)
                _Message(text: _err(snap.error!), onRetry: _reload)
              else if (ce == null)
                const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator()))
              else ...[
                _ExamBanner(ce: ce),
                const SizedBox(height: 16),
                Text(tr('Subjects'), style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                const SizedBox(height: 8),
                if (ce.papers.isEmpty)
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Text(
                        locked ? tr('No subjects in this exam.') : tr('No subjects yet. Tap "Add subject" for each paper (e.g. English out of 100).'),
                        style: const TextStyle(fontSize: 15),
                      ),
                    ),
                  ),
                for (final p in ce.papers)
                  _PaperCard(
                    paper: p,
                    students: ce.students.length,
                    locked: locked,
                    onTap: () => _openPaper(p, locked),
                    onDelete: locked ? null : () => _deletePaper(p),
                  ),
                if (ce.papers.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  Row(children: [
                    Text(tr('Class results'), style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                    const SizedBox(width: 12),
                    if (ce.isClassTeacher && !locked)
                      Expanded(
                        child: Text(tr('Tap a name to write a remark'),
                            textAlign: TextAlign.end, style: TextStyle(color: Colors.black54, fontSize: 13)),
                      ),
                  ]),
                  const SizedBox(height: 8),
                  Card(
                    child: Column(children: [
                      for (final (i, s) in _ranked(ce.students).indexed) ...[
                        if (i > 0) const Divider(height: 1, indent: 64),
                        _ResultRow(s: s, onTap: ce.isClassTeacher && !locked ? () => _remark(ce, s) : null),
                      ],
                    ]),
                  ),
                ],
              ],
            ],
          ),
        );
      },
    );
  }

  /// Best first; unfinished results after, by name.
  List<ExamStudent> _ranked(List<ExamStudent> list) => [...list]
    ..sort((a, b) {
      if (a.position != null && b.position != null) return a.position!.compareTo(b.position!);
      if (a.position != null) return -1;
      if (b.position != null) return 1;
      return a.name.compareTo(b.name);
    });
}

class _ExamBanner extends StatelessWidget {
  const _ExamBanner({required this.ce});
  final ClassExam ce;

  @override
  Widget build(BuildContext context) {
    final expected = ce.papers.length * ce.students.length;
    final entered = ce.papers.fold<int>(0, (t, p) => t + p.entered);
    final published = ce.exam.published;
    final done = expected > 0 && entered >= expected;
    final (color, icon, text) = published
        ? (okGreen, Icons.lock_outline, tr('Results are published. Parents can see them. Marks are locked; ask the office to unpublish if something needs correcting.'))
        : done
            ? (okGreen, Icons.check_circle_outline, tr('All marks are in for this class. The office will publish the results.'))
            : (const Color(0xFF2563EB), Icons.edit_note, expected == 0 ? tr('Add each subject, then enter the marks.') : tr('{0} of {1} marks entered.', [entered, expected]));
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: color.withValues(alpha: 0.09), borderRadius: BorderRadius.circular(14), border: Border.all(color: color.withValues(alpha: 0.3))),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(icon, color: color),
        const SizedBox(width: 10),
        Expanded(child: Text(text, style: TextStyle(color: color, fontWeight: FontWeight.w600, height: 1.35))),
      ]),
    );
  }
}

class _PaperCard extends StatelessWidget {
  const _PaperCard({required this.paper, required this.students, required this.locked, required this.onTap, this.onDelete});
  final ExamPaper paper;
  final int students;
  final bool locked;
  final VoidCallback onTap;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final done = students > 0 && paper.entered >= students;
    return Card(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(16, 12, 4, 12),
          child: Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(paper.subject, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                const SizedBox(height: 2),
                Text(tr('Out of {0}', [marksText(paper.maxMarks)]), style: const TextStyle(color: Colors.black54)),
                const SizedBox(height: 8),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: students == 0 ? 0 : paper.entered / students,
                    minHeight: 6,
                    color: done ? okGreen : accent,
                    backgroundColor: Colors.black12,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  done ? tr('All {0} marked', [students]) : tr('{0} of {1} marked', [paper.entered, students]),
                  style: TextStyle(color: done ? okGreen : Colors.black54, fontWeight: FontWeight.w600, fontSize: 13),
                ),
              ]),
            ),
            const SizedBox(width: 8),
            if (!locked)
              FilledButton.tonal(onPressed: onTap, child: Text(done ? tr('Edit') : tr('Enter marks')))
            else
              const Icon(Icons.chevron_right),
            if (onDelete != null)
              IconButton(tooltip: tr('Remove {0}', [paper.subject]), icon: const Icon(Icons.delete_outline), onPressed: onDelete)
            else
              const SizedBox(width: 8),
          ]),
        ),
      ),
    );
  }
}

class _ResultRow extends StatelessWidget {
  const _ResultRow({required this.s, this.onTap});
  final ExamStudent s;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = gradeColor(s.grade, s.percent);
    return ListTile(
      onTap: onTap,
      leading: CircleAvatar(
        backgroundColor: s.position == null ? Colors.black12 : brand.withValues(alpha: 0.1),
        child: Text(s.position == null ? '–' : '${s.position}', style: const TextStyle(fontWeight: FontWeight.w800, color: brand)),
      ),
      title: Text(s.name, style: const TextStyle(fontWeight: FontWeight.w600)),
      subtitle: Text(
        [
          if (s.percent != null) '${s.percent!.toStringAsFixed(1)}%' else tr('No marks yet'),
          if (!s.complete && s.percent != null) tr('not all subjects marked'),
          if (s.passed == false) tr('failed a subject'),
          if (s.remark != null) tr('remark written'),
        ].join(' · '),
      ),
      trailing: s.grade == null
          ? null
          : Container(
              width: 44,
              padding: const EdgeInsets.symmetric(vertical: 6),
              alignment: Alignment.center,
              decoration: BoxDecoration(color: c.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(10)),
              child: Text(s.grade!, style: TextStyle(color: c, fontWeight: FontWeight.w800)),
            ),
    );
  }
}

class _PaperSheet extends StatefulWidget {
  const _PaperSheet({required this.teaching, required this.cls, required this.exam});
  final Teaching teaching;
  final TeacherClass cls;
  final Exam exam;

  @override
  State<_PaperSheet> createState() => _PaperSheetState();
}

class _PaperSheetState extends State<_PaperSheet> {
  final _subject = TextEditingController();
  final _max = TextEditingController(text: '100');
  bool _busy = false;
  String? _error;

  Future<void> _save() async {
    final max = double.tryParse(_max.text.trim());
    if (_subject.text.trim().isEmpty) return setState(() => _error = tr('Choose or type the subject.'));
    if (max == null || max <= 0) return setState(() => _error = tr('Enter the total marks for the paper.'));
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.teaching.addPaper(widget.cls.id, widget.exam.id, subject: _subject.text.trim(), maxMarks: max);
      if (mounted) Navigator.pop(context, true);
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
              Text(tr('Add a subject to {0}', [widget.exam.name]), style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
              const SizedBox(height: 4),
              Text(widget.cls.name, style: const TextStyle(color: Colors.black54)),
              const SizedBox(height: 16),
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final s in _subjects)
                  ChoiceChip(label: Text(s), selected: _subject.text == s, onSelected: (_) => setState(() => _subject.text = s)),
              ]),
              const SizedBox(height: 12),
              TextField(controller: _subject, decoration: InputDecoration(labelText: tr('Subject')), onChanged: (_) => setState(() {})),
              const SizedBox(height: 16),
              Text(tr('Total marks'), style: TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 8),
              Wrap(spacing: 8, children: [
                for (final m in ['25', '50', '75', '100'])
                  ChoiceChip(label: Text(m), selected: _max.text == m, onSelected: (_) => setState(() => _max.text = m)),
              ]),
              const SizedBox(height: 12),
              TextField(
                controller: _max,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                textDirection: TextDirection.ltr,
                textAlign: latinAlign,
                inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))],
                decoration: InputDecoration(labelText: tr('Out of'), helperText: tr('Pass mark is 33% unless the office sets another.')),
                onChanged: (_) => setState(() {}),
              ),
              if (_error != null) ...[
                const SizedBox(height: 12),
                Text(_error!, style: const TextStyle(color: badRed, fontWeight: FontWeight.w600)),
              ],
              const SizedBox(height: 20),
              FilledButton(
                onPressed: _busy ? null : _save,
                child: _busy
                    ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white))
                    : Text(tr('Add subject')),
              ),
            ]),
          ),
        ),
      );
}

// ================================================================== marks entry

/// One paper: a mark box for every student, with "Absent".
class MarksEntryScreen extends StatefulWidget {
  const MarksEntryScreen({super.key, required this.teaching, required this.paperId, required this.className, this.locked = false});
  final Teaching teaching;
  final String paperId;
  final String className;
  final bool locked;

  @override
  State<MarksEntryScreen> createState() => _MarksEntryScreenState();
}

class _MarksEntryScreenState extends State<MarksEntryScreen> {
  PaperMarks? _paper;
  Object? _error;
  final Map<String, TextEditingController> _ctrl = {};
  final Map<String, FocusNode> _focus = {};
  bool _busy = false;
  bool _dirty = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    for (final c in _ctrl.values) {
      c.dispose();
    }
    for (final f in _focus.values) {
      f.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final p = await widget.teaching.paperMarks(widget.paperId);
      if (!mounted) return;
      setState(() {
        _paper = p;
        for (final s in p.students) {
          _ctrl[s.studentId] = TextEditingController(text: s.obtained == null ? '' : marksText(s.obtained!));
          _focus[s.studentId] = FocusNode();
        }
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  bool get _locked => widget.locked || (_paper?.published ?? false);

  String? _problem(MarkEntry s) {
    final p = _paper!;
    if (s.absent) return null;
    final t = _ctrl[s.studentId]!.text.trim();
    if (t.isEmpty) return null;
    final v = double.tryParse(t);
    if (v == null) return tr('Not a number');
    if (v > p.maxMarks) return tr('More than {0}', [marksText(p.maxMarks)]);
    if ((v * 2) != (v * 2).roundToDouble()) return tr('Use whole or half marks');
    return null;
  }

  Future<void> _save() async {
    final p = _paper!;
    for (final s in p.students) {
      if (_problem(s) != null) {
        _focus[s.studentId]!.requestFocus();
        showSnack(context, tr('Please check {0}\'s marks.', [s.name.split(' ').first]));
        return;
      }
      s.obtained = s.absent ? null : double.tryParse(_ctrl[s.studentId]!.text.trim());
    }
    setState(() => _busy = true);
    try {
      await widget.teaching.saveMarks(p.id, p.students);
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) showSnack(context, _err(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<bool> _confirmLeave() async {
    if (!_dirty) return true;
    final leave = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('Leave without saving?')),
        content: Text(tr('The marks you typed will be lost.')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('Stay'))),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: Text(tr('Leave'))),
        ],
      ),
    );
    return leave == true;
  }

  @override
  Widget build(BuildContext context) {
    final p = _paper;
    final entered = p == null ? 0 : p.students.where((s) => s.absent || _ctrl[s.studentId]!.text.trim().isNotEmpty).length;
    return PopScope(
      canPop: !_dirty,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        if (await _confirmLeave() && context.mounted) {
          setState(() => _dirty = false);
          Navigator.pop(context);
        }
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(p == null ? tr('Marks') : '${p.subject} · ${widget.className}'),
          actions: [
            // Also up here, so it stays in reach while the phone keyboard is open.
            if (p != null && !_locked)
              TextButton(
                onPressed: _busy ? null : _save,
                style: TextButton.styleFrom(foregroundColor: Colors.white),
                child: Text(tr('Save'), style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
              ),
          ],
        ),
        bottomNavigationBar: p == null || _locked
            ? null
            : SafeArea(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                  child: FilledButton(
                    style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
                    onPressed: _busy ? null : _save,
                    child: _busy
                        ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white))
                        : Text(tr('Save marks · {0} of {1} entered', [entered, p.students.length])),
                  ),
                ),
              ),
        body: _error != null
            ? _Message(text: _err(_error!), onRetry: () {
                setState(() => _error = null);
                _load();
              })
            : p == null
                ? const Center(child: CircularProgressIndicator())
                : ListView(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                    children: [
                      Text(
                        _locked
                            ? tr('Results are published, so these marks are locked.')
                            : tr('Out of {0}. Leave a box empty if the paper is not marked yet.', [marksText(p.maxMarks)]),
                        style: const TextStyle(color: Colors.black54),
                      ),
                      const SizedBox(height: 12),
                      Card(
                        child: Column(children: [
                          for (final (i, s) in p.students.indexed) ...[
                            if (i > 0) const Divider(height: 1, indent: 64),
                            _markRow(p, s, i),
                          ],
                        ]),
                      ),
                    ],
                  ),
      ),
    );
  }

  Widget _markRow(PaperMarks p, MarkEntry s, int i) {
    final problem = _problem(s);
    final last = i == p.students.length - 1;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      child: Row(children: [
        CircleAvatar(backgroundColor: brand.withValues(alpha: 0.1), child: Text(s.initials, style: const TextStyle(color: brand, fontWeight: FontWeight.w700))),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(s.name, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15)),
            Text(problem ?? s.admissionNo, style: TextStyle(color: problem == null ? Colors.black45 : badRed, fontSize: 12.5, fontWeight: problem == null ? null : FontWeight.w700)),
          ]),
        ),
        const SizedBox(width: 8),
        SizedBox(
          width: 76,
          child: Semantics(
            label: tr('{0} marks', [s.name]),
            child: TextField(
              controller: _ctrl[s.studentId],
              focusNode: _focus[s.studentId],
              enabled: !_locked && !s.absent,
              textAlign: TextAlign.center,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              textDirection: TextDirection.ltr,
              textInputAction: last ? TextInputAction.done : TextInputAction.next,
              inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')), LengthLimitingTextInputFormatter(6)],
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
              decoration: InputDecoration(
                isDense: true,
                hintText: s.absent ? '—' : '',
                contentPadding: const EdgeInsets.symmetric(vertical: 10),
                errorText: problem == null ? null : '',
                errorStyle: const TextStyle(height: 0, fontSize: 0),
              ),
              onChanged: (_) => setState(() => _dirty = true),
              onSubmitted: (_) {
                if (!last) _focus[p.students[i + 1].studentId]!.requestFocus();
              },
            ),
          ),
        ),
        const SizedBox(width: 6),
        FilterChip(
          label: Text(tr('Absent')),
          selected: s.absent,
          showCheckmark: false,
          selectedColor: badRed.withValues(alpha: 0.15),
          labelStyle: TextStyle(color: s.absent ? badRed : Colors.black54, fontWeight: FontWeight.w600),
          onSelected: _locked
              ? null
              : (v) => setState(() {
                    s.absent = v;
                    _dirty = true;
                    if (v) _ctrl[s.studentId]!.clear();
                  }),
        ),
      ]),
    );
  }
}

// ================================================================== syllabus tab

/// The class syllabus: tick topics off as they are taught; parents see the progress.
class SyllabusTab extends StatefulWidget {
  const SyllabusTab({super.key, required this.teaching, required this.cls});
  final Teaching teaching;
  final TeacherClass cls;

  @override
  State<SyllabusTab> createState() => _SyllabusTabState();
}

class _SyllabusTabState extends State<SyllabusTab> with AutomaticKeepAliveClientMixin {
  late Future<List<SyllabusSubject>> _list = widget.teaching.syllabus(widget.cls.id);
  final Set<String> _busy = {};
  final Map<String, bool> _local = {}; // optimistic ticks

  @override
  bool get wantKeepAlive => true;

  void _reload() {
    setState(() {
      _list = widget.teaching.syllabus(widget.cls.id);
    });
  }

  Future<void> _toggle(SyllabusTopic t, bool done) async {
    setState(() {
      _busy.add(t.id);
      _local[t.id] = done;
    });
    try {
      await widget.teaching.setTopicDone(t.id, done);
    } catch (e) {
      if (mounted) {
        showSnack(context, _err(e));
        setState(() => _local.remove(t.id));
      }
    } finally {
      if (mounted) setState(() => _busy.remove(t.id));
    }
  }

  Future<void> _add(List<SyllabusSubject> existing) async {
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _TopicSheet(teaching: widget.teaching, cls: widget.cls, subjects: existing.map((s) => s.subject).toList()),
    );
    if (saved == true) {
      _local.clear();
      _reload();
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return FutureBuilder<List<SyllabusSubject>>(
      future: _list,
      builder: (context, snap) {
        if (snap.hasError) return _Message(text: _err(snap.error!), onRetry: _reload);
        final list = snap.data;
        if (list == null) return const Center(child: CircularProgressIndicator());
        return Scaffold(
          backgroundColor: Colors.transparent,
          floatingActionButton: FloatingActionButton.extended(onPressed: () => _add(list), icon: const Icon(Icons.add), label: Text(tr('Add topic'))),
          body: list.isEmpty
              ? _Message(text: tr('No syllabus yet.\nTap "Add topic" to list what each subject covers this year.'))
              : ListView(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
                  children: [
                    Text(tr('Tick a topic when you have taught it. Parents see how far each subject has got.'), style: TextStyle(color: Colors.black54)),
                    const SizedBox(height: 12),
                    for (final s in list) _subjectCard(s),
                  ],
                ),
        );
      },
    );
  }

  Widget _subjectCard(SyllabusSubject s) {
    bool isDone(SyllabusTopic t) => _local[t.id] ?? (t.doneOn != null);
    final done = s.topics.where(isDone).length;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: ExpansionTile(
        shape: const Border(),
        collapsedShape: const Border(),
        title: Text(s.subject, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: s.topics.isEmpty ? 0 : done / s.topics.length,
                minHeight: 6,
                color: done == s.topics.length ? okGreen : accent,
                backgroundColor: Colors.black12,
              ),
            ),
            const SizedBox(height: 4),
            Text(tr('{0} of {1} topics taught', [done, s.topics.length])),
          ]),
        ),
        children: [
          for (final t in s.topics)
            CheckboxListTile(
              value: isDone(t),
              onChanged: _busy.contains(t.id) ? null : (v) => _toggle(t, v ?? false),
              controlAffinity: ListTileControlAffinity.leading,
              activeColor: okGreen,
              title: Text(t.title),
              subtitle: t.term == null ? null : Text(t.term!),
              dense: true,
            ),
        ],
      ),
    );
  }
}

class _TopicSheet extends StatefulWidget {
  const _TopicSheet({required this.teaching, required this.cls, required this.subjects});
  final Teaching teaching;
  final TeacherClass cls;
  final List<String> subjects;

  @override
  State<_TopicSheet> createState() => _TopicSheetState();
}

class _TopicSheetState extends State<_TopicSheet> {
  late final _subject = TextEditingController(text: widget.subjects.firstOrNull ?? '');
  final _title = TextEditingController();
  String? _term;
  bool _busy = false;
  String? _error;
  int _added = 0;

  Future<void> _save({required bool another}) async {
    if (_subject.text.trim().isEmpty || _title.text.trim().isEmpty) {
      return setState(() => _error = tr('Choose a subject and write the topic.'));
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.teaching.addTopic(widget.cls.id, subject: _subject.text.trim(), title: _title.text.trim(), term: _term);
      _added++;
      if (!mounted) return;
      if (another) {
        setState(() => _title.clear());
        showSnack(context, tr('Topic added. Add the next one.'));
      } else {
        Navigator.pop(context, true);
      }
    } catch (e) {
      if (mounted) setState(() => _error = _err(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final chips = {...widget.subjects, ..._subjects};
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) Navigator.pop(context, _added > 0);
      },
      child: Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
        child: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
              Text(tr('Add to the {0} syllabus', [widget.cls.name]), style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
              const SizedBox(height: 16),
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final s in chips)
                  ChoiceChip(label: Text(s), selected: _subject.text == s, onSelected: (_) => setState(() => _subject.text = s)),
              ]),
              const SizedBox(height: 12),
              TextField(controller: _subject, decoration: InputDecoration(labelText: tr('Subject')), onChanged: (_) => setState(() {})),
              const SizedBox(height: 12),
              TextField(controller: _title, decoration: InputDecoration(labelText: tr('Topic'), hintText: tr('e.g. Chapter 3: Logarithms'))),
              const SizedBox(height: 16),
              Text(tr('Term (optional)'), style: TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 8),
              Wrap(spacing: 8, children: [
                for (final t in ['First term', 'Mid-term', 'Final'])
                  ChoiceChip(label: Text(t), selected: _term == t, onSelected: (v) => setState(() => _term = v ? t : null)),
              ]),
              if (_error != null) ...[
                const SizedBox(height: 12),
                Text(_error!, style: const TextStyle(color: badRed, fontWeight: FontWeight.w600)),
              ],
              const SizedBox(height: 20),
              Row(children: [
                Expanded(child: OutlinedButton(onPressed: _busy ? null : () => _save(another: true), child: Text(tr('Save & add another')))),
                const SizedBox(width: 12),
                Expanded(child: FilledButton(onPressed: _busy ? null : () => _save(another: false), child: Text(tr('Save')))),
              ]),
            ]),
          ),
        ),
      ),
    );
  }
}
