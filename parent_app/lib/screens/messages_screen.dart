import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../api/models.dart';
import '../app.dart';
import '../ui/kit.dart';
import '../ui/tokens.dart';
import '../util/format.dart';
import '../widgets/common.dart';
import 'flows.dart';
import 'home_shell.dart';
import 'help_screen.dart';
import '../l10n/l10n.dart';

String _initials(String name) => name
    .split(' ')
    .where((w) => w.isNotEmpty)
    .take(2)
    .map((w) => w[0].toUpperCase())
    .join();

/// Messages tab: one conversation per teacher and child, newest first.
class MessagesScreen extends StatelessWidget {
  const MessagesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final repo = AppScope.of(context).repo;
    return Scaffold(
      appBar: AppBar(title: Text(tr('Messages')), actions: const [HelpButton('message-teacher')]),
      body: AsyncView<(List<Conversation>, List<Child>)>(
        load: () async {
          final r = await Future.wait([repo.conversations(), repo.children()]);
          final list = r[0] as List<Conversation>;
          if (context.mounted) {
            context.findAncestorStateOfType<HomeShellState>()?.setUnreadMessages(
              list.fold(0, (a, c) => a + c.unread),
            );
          }
          return (list, r[1] as List<Child>);
        },
        builder: (context, d, reload) {
          final (list, children) = d;
          Future<void> open(String id) async {
            await Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => ChatScreen(conversationId: id)),
            );
            await reload();
          }

          Future<void> newMessage() async {
            final id = await Navigator.of(context).push<String>(
              MaterialPageRoute(builder: (_) => const NewMessageScreen()),
            );
            if (id != null) await open(id);
          }

          return Stack(
            children: [
              ListView(
                  padding: const EdgeInsets.fromLTRB(Gap.page, Gap.sm, Gap.page, 110),
                  children: [
                    if (list.isEmpty)
                      Surface(
                        child: EmptyState(
                          icon: Icons.forum_rounded,
                          title: tr('Talk to your children\'s teachers'),
                          message: tr('Ask about homework, tell the class teacher your child will be away, or ask for a meeting.'),
                          action: FilledButton.icon(
                            onPressed: newMessage,
                            icon: const Icon(Icons.edit_rounded),
                            label: Text(tr('Write to a teacher')),
                          ),
                        ),
                      )
                    else
                      Surface(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Column(
                          children: [
                            for (final (i, c) in list.indexed) ...[
                              if (i > 0) const Divider(indent: 78, endIndent: 16),
                              _ConversationTile(
                                c: c,
                                color: kidColor(children, c.studentId),
                                onTap: () => open(c.id),
                              ),
                            ],
                          ],
                        ),
                      ),
                    const SizedBox(height: Gap.lg),
                    const _PrivacyNote(),
                  ],
              ),
              if (list.isNotEmpty)
                PositionedDirectional(
                  end: Gap.page,
                  bottom: Gap.page,
                  child: FloatingActionButton.extended(
                    onPressed: newMessage,
                    icon: const Icon(Icons.edit_rounded),
                    label: Text(tr('New message')),
                  ),),
            ],
          );
        },
      ),
    );
  }
}

class _PrivacyNote extends StatelessWidget {
  const _PrivacyNote();

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.symmetric(horizontal: 8),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(Icons.schedule_rounded, size: 18, color: AppColors.faint),
        SizedBox(width: 8),
        Expanded(
          child: Text(
            tr('Teachers usually reply during school hours. Messages are kept by the school, and the school office can read them.'),
            style: TextStyle(color: AppColors.muted, fontSize: 12.5, height: 1.4),
          ),
        ),
      ],
    ),
  );
}

class _ConversationTile extends StatelessWidget {
  const _ConversationTile({required this.c, required this.color, required this.onTap});
  final Conversation c;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final unread = c.unread > 0;
    final first = c.studentName.split(' ').first;
    return Semantics(
      button: true,
      label: tr('{0}, about {1}{2}', [c.teacherName, first, unread ? ', ${c.unread} new' : '']),
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Stack(
                clipBehavior: Clip.none,
                children: [
                  KidAvatar(initials: _initials(c.teacherName), color: const Color(0xFF475569), size: 48),
                  PositionedDirectional(
                    end: -7,
                    bottom: -7,
                    child: KidAvatar(initials: first[0], color: color, size: 22, ring: true),),
                ],
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            c.teacherName,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontWeight: unread ? FontWeight.w800 : FontWeight.w700,
                              fontSize: 15.5,
                              color: AppColors.ink,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          shortWhen(c.lastAt),
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: unread ? FontWeight.w800 : FontWeight.w500,
                            color: unread ? Theme.of(context).colorScheme.primary : AppColors.muted,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      [
                        tr('About {0}', [first]),
                        if (c.isClassTeacher) tr('class teacher') else if (c.className != null) c.className!,
                      ].join(' · '),
                      style: TextStyle(color: color, fontSize: 12.5, fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Text(
                            '${c.lastMine ? tr('You: ') : ''}${c.lastBody}',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 13.5,
                              height: 1.35,
                              color: unread ? AppColors.ink : AppColors.ink2,
                              fontWeight: unread ? FontWeight.w600 : FontWeight.w400,
                            ),
                          ),
                        ),
                        if (unread) ...[
                          const SizedBox(width: 8),
                          Badge(
                            label: Text('${c.unread}'),
                            backgroundColor: Theme.of(context).colorScheme.primary,
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// "9:40 AM" today, "Yesterday", or "3 Dec".
String shortWhen(DateTime t, {DateTime? now}) {
  final n = now ?? DateTime.now();
  final diff = DateTime(n.year, n.month, n.day).difference(DateTime(t.year, t.month, t.day)).inDays;
  if (diff == 0) return timeLabel(t);
  if (diff == 1) return tr('Yesterday');
  return '${t.day} ${monthShort(t.month)}';
}

/// Pick a child, then one of that child's teachers.
class NewMessageScreen extends StatelessWidget {
  const NewMessageScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final repo = AppScope.of(context).repo;
    return Scaffold(
      appBar: AppBar(title: Text(tr('Write to a teacher'))),
      body: AsyncView<(List<ChildTeachers>, List<Child>)>(
        load: () async {
          final r = await Future.wait([repo.teacherContacts(), repo.children()]);
          return (r[0] as List<ChildTeachers>, r[1] as List<Child>);
        },
        builder: (context, d, reload) {
          final (groups, children) = d;
          Future<void> pick(ChildTeachers g, TeacherContact t) async {
            try {
              final id = t.conversationId ?? await repo.openConversation(g.studentId, t.id);
              if (context.mounted) Navigator.of(context).pop(id);
            } catch (e) {
              if (context.mounted) showSnack(context, errorText(e), error: true);
            }
          }

          return ListView(
            padding: const EdgeInsets.fromLTRB(Gap.page, Gap.sm, Gap.page, 40),
            children: [
              for (final g in groups) ...[
                Padding(
                  padding: const EdgeInsets.fromLTRB(4, Gap.lg, 4, Gap.md),
                  child: Row(
                    children: [
                      KidAvatar(
                        initials: _initials(g.studentName),
                        color: kidColor(children, g.studentId),
                        photoPath: children.where((c) => c.id == g.studentId).firstOrNull?.photoPath,
                        size: 36,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          tr('{0}\'s teachers{1}', [g.studentName.split(' ').first, g.className == null ? '' : ' · ${g.className}']),
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                      ),
                    ],
                  ),
                ),
                Surface(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: g.teachers.isEmpty
                      ? Padding(
                          padding: EdgeInsets.all(16),
                          child: Text(
                            tr('No teacher has been assigned to this class yet. Please contact the school office.'),
                            style: TextStyle(color: AppColors.muted),
                          ),
                        )
                      : Column(
                          children: [
                            for (final (i, t) in g.teachers.indexed) ...[
                              if (i > 0) const Divider(indent: 72, endIndent: 16),
                              ListTile(
                                contentPadding: const EdgeInsetsDirectional.fromSTEB(16, 6, 12, 6),
                                leading: KidAvatar(initials: _initials(t.name), color: const Color(0xFF475569), size: 42),
                                title: Text(t.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                                subtitle: t.isClassTeacher ? Text(tr('Class teacher')) : null,
                                trailing: const Icon(Icons.chevron_right_rounded),
                                onTap: () => pick(g, t),
                              ),
                            ],
                          ],
                        ),
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}

/// One conversation: bubbles, day headings, "Seen", and the reply box.
class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key, required this.conversationId});
  final String conversationId;

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final _text = TextEditingController();
  final _scroll = ScrollController();
  ChatThread? _t;
  Object? _error;
  bool _sending = false;
  Timer? _poll;

  static List<String> get _starters => [
    tr('My child will be absent tomorrow.'),
    tr('Could you explain today\'s homework?'),
    tr('Could we meet to talk about my child\'s progress?'),
  ];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_t == null && _error == null && _poll == null) _start();
  }

  void _start() {
    _load();
    // New replies show while the conversation is open.
    _poll = Timer.periodic(const Duration(seconds: 20), (_) => _load(quiet: true));
  }

  @override
  void initState() {
    super.initState();
    _text.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _poll?.cancel();
    _text.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _load({bool quiet = false}) async {
    try {
      final t = await AppScope.of(context).repo.thread(widget.conversationId);
      if (!mounted) return;
      final grew = _t == null || t.messages.length != _t!.messages.length;
      setState(() {
        _t = t;
        _error = null;
      });
      if (grew) _toBottom();
    } catch (e) {
      if (mounted && !quiet) setState(() => _error = e);
    }
  }

  void _toBottom() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (_scroll.hasClients) _scroll.jumpTo(_scroll.position.maxScrollExtent);
  });

  Future<void> _send() async {
    final body = _text.text.trim();
    if (body.isEmpty || _sending) return;
    setState(() => _sending = true);
    try {
      await AppScope.of(context).repo.sendMessage(widget.conversationId, body);
      _text.clear();
      await _load();
    } catch (e) {
      if (mounted) showSnack(context, errorText(e), error: true);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = _t;
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: t == null
            ? Text(tr('Message'))
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(t.teacherName, overflow: TextOverflow.ellipsis),
                  Text(
                    [
                      tr('About {0}', [t.studentFirstName]),
                      if (t.isClassTeacher) tr('class teacher'),
                      if (t.className != null) t.className!,
                    ].join(' · '),
                    style: const TextStyle(fontSize: 12.5, color: AppColors.muted, fontWeight: FontWeight.w600),
                  ),
                ],
              ),
      ),
      body: t == null
          ? (_error == null
                ? const Center(child: CircularProgressIndicator())
                : Center(
                    child: EmptyState(
                      icon: Icons.wifi_off_rounded,
                      title: tr('Could not load'),
                      message: errorText(_error!),
                      action: FilledButton.tonal(onPressed: _load, child: Text(tr('Try again'))),
                    ),
                  ))
          : Column(
              children: [
                Expanded(child: _messages(t)),
                if (t.canReply) _composer(t) else _blocked(t.blockedReason),
              ],
            ),
    );
  }

  Widget _messages(ChatThread t) {
    if (t.messages.isEmpty) {
      return ListView(
        padding: const EdgeInsets.all(Gap.page),
        children: [
          const SizedBox(height: Gap.xl),
          EmptyState(
            icon: Icons.waving_hand_rounded,
            title: tr('Write to {0}', [t.teacherName]),
            message: tr('Start with one of these, or write your own message below.'),
          ),
          for (final s in _starters)
            Padding(
              padding: const EdgeInsets.only(bottom: Gap.sm),
              child: OutlinedButton(
                style: OutlinedButton.styleFrom(alignment: AlignmentDirectional.centerStart, padding: const EdgeInsets.all(14)),
                onPressed: () => _text.text = s,
                child: Text(s),
              ),
            ),
        ],
      );
    }
    final lastMine = t.messages.lastIndexWhere((m) => m.mine);
    final seen = lastMine >= 0 && t.seenAt != null && !t.seenAt!.isBefore(t.messages[lastMine].createdAt);
    final items = <Widget>[];
    DateTime? day;
    for (final (i, m) in t.messages.indexed) {
      final d = DateTime(m.createdAt.year, m.createdAt.month, m.createdAt.day);
      if (day != d) {
        day = d;
        items.add(_DayChip(d));
      }
      final nextSameSide = i + 1 < t.messages.length && t.messages[i + 1].mine == m.mine;
      items.add(_Bubble(m: m, tail: !nextSameSide));
      if (i == lastMine && lastMine == t.messages.length - 1) {
        items.add(
          Padding(
            padding: const EdgeInsetsDirectional.only(end: 6, top: 2),
            child: Align(
              alignment: AlignmentDirectional.centerEnd,
              child: Text(
                seen ? tr('Seen') : tr('Sent'),
                style: const TextStyle(fontSize: 12, color: AppColors.muted, fontWeight: FontWeight.w600),
              ),
            ),
          ),
        );
      }
    }
    // Long-press selects text, so parents can copy a date or a phone number.
    return RefreshIndicator(
      onRefresh: _load,
      child: SelectionArea(
        child: ListView(
          controller: _scroll,
          padding: const EdgeInsets.fromLTRB(14, 8, 14, 16),
          children: items,
        ),
      ),
    );
  }

  Widget _composer(ChatThread t) {
    final ready = _text.text.trim().isNotEmpty && !_sending;
    return Material(
      color: Colors.white,
      elevation: 8,
      shadowColor: const Color(0x330F172A),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(12, 8, 8, 8),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: TextField(
                  controller: _text,
                  minLines: 1,
                  maxLines: 5,
                  maxLength: 2000,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: InputDecoration(
                    hintText: tr('Message {0}', [t.teacherName]),
                    counterText: '',
                    isDense: true,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              IconButton.filled(
                tooltip: tr('Send'),
                onPressed: ready ? _send : null,
                icon: _sending
                    ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                    : const Icon(Icons.send_rounded),
                iconSize: 22,
                style: IconButton.styleFrom(minimumSize: const Size(48, 48)),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _blocked(String? reason) => SafeArea(
    top: false,
    child: Container(
      width: double.infinity,
      margin: const EdgeInsets.all(12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: AppColors.warningSoft, borderRadius: BorderRadius.circular(Radii.tile)),
      child: Text(
        tr('{0} You can still read the messages. For anything new, please contact the school office.', [reason ?? tr('Replies are closed.')]),
        style: const TextStyle(color: AppColors.warning, fontWeight: FontWeight.w600),
      ),
    ),
  );
}

class _DayChip extends StatelessWidget {
  const _DayChip(this.d);
  final DateTime d;

  @override
  Widget build(BuildContext context) {
    final n = DateTime.now();
    final diff = DateTime(n.year, n.month, n.day).difference(d).inDays;
    final label = diff == 0 ? tr('Today') : diff == 1 ? tr('Yesterday') : dateLabel(d.toIso8601String());
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Center(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
          decoration: BoxDecoration(color: const Color(0xFFE7EBF0), borderRadius: BorderRadius.circular(Radii.pill)),
          child: Text(label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.ink2)),
        ),
      ),
    );
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble({required this.m, required this.tail});
  final ChatMessage m;
  final bool tail;

  @override
  Widget build(BuildContext context) {
    final brand = Theme.of(context).colorScheme.primary;
    final mine = m.mine;
    const r = Radius.circular(18);
    const small = Radius.circular(6);
    return Padding(
      padding: EdgeInsets.only(bottom: tail ? 10 : 3),
      child: Align(
        alignment: mine ? AlignmentDirectional.centerEnd : AlignmentDirectional.centerStart,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.8),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: mine ? brand : Colors.white,
              borderRadius: BorderRadiusDirectional.only(
                topStart: r,
                topEnd: r,
                bottomStart: mine || !tail ? r : small,
                bottomEnd: mine && tail ? small : r,
              ),
              boxShadow: mine ? null : softShadow,
            ),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    m.body,
                    style: TextStyle(color: mine ? Colors.white : AppColors.ink, fontSize: 15, height: 1.4),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    timeLabel(m.createdAt),
                    style: TextStyle(fontSize: 11, color: mine ? Colors.white70 : AppColors.muted),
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
