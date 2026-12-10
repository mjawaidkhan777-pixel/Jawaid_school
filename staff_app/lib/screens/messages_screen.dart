import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../app.dart';
import '../core/format.dart';
import '../core/messaging.dart';
import '../widgets/common.dart';
import 'help_screen.dart';
import '../l10n/l10n.dart';

List<String> get _months => [tr('Jan'), tr('Feb'), tr('Mar'), tr('Apr'), tr('May'), tr('Jun'), tr('Jul'), tr('Aug'), tr('Sep'), tr('Oct'), tr('Nov'), tr('Dec')];

String _initials(String name) => name.split(' ').where((w) => w.isNotEmpty).take(2).map((w) => w[0].toUpperCase()).join();

int _daysAgo(DateTime t) {
  final n = DateTime.now();
  return DateTime(n.year, n.month, n.day).difference(DateTime(t.year, t.month, t.day)).inDays;
}

String _short(DateTime t) => switch (_daysAgo(t)) {
      0 => timeLabel(t),
      1 => tr('Yesterday'),
      _ => '${t.day} ${_months[t.month - 1]}',
    };

/// The teacher's conversations with families, newest first.
class MessagesScreen extends StatefulWidget {
  const MessagesScreen({super.key});

  @override
  State<MessagesScreen> createState() => _MessagesScreenState();
}

class _MessagesScreenState extends State<MessagesScreen> {
  late final Messaging _m = Messaging(AppScope.of(context).session.api);
  Future<List<FamilyConversation>>? _data;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _data ??= _m.conversations();
  }

  Future<void> _reload() async {
    final f = _m.conversations();
    setState(() {
      _data = f;
    });
    await f.catchError((_) => <FamilyConversation>[]);
  }

  Future<void> _open(String id) async {
    await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => ChatScreen(messaging: _m, conversationId: id)));
    await _reload();
  }

  Future<void> _new() async {
    final id = await Navigator.of(context).push<String>(MaterialPageRoute(builder: (_) => PickFamilyScreen(messaging: _m)));
    if (id != null) await _open(id);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(tr('Messages')), actions: const [HelpButton('reply-parents')]),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _new,
        icon: const Icon(Icons.edit_outlined),
        label: Text(tr('Message a family')),
      ),
      body: FutureBuilder(
        future: _data,
        builder: (context, snap) {
          if (snap.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  const Icon(Icons.wifi_off, color: badRed, size: 40),
                  const SizedBox(height: 8),
                  Text(errorText(snap.error!), textAlign: TextAlign.center),
                  TextButton(onPressed: _reload, child: Text(tr('Retry'))),
                ]),
              ),
            );
          }
          final list = snap.data;
          if (list == null) return const Center(child: CircularProgressIndicator());
          return RefreshIndicator(
            onRefresh: _reload,
            child: ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 100), children: [
              if (list.isEmpty)
                Card(
                  child: Padding(
                    padding: EdgeInsets.all(20),
                    child: Column(children: [
                      Icon(Icons.forum_outlined, size: 44, color: accent),
                      SizedBox(height: 10),
                      Text(tr('No messages yet'), style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                      SizedBox(height: 4),
                      Text(
                        tr('Parents of your classes can write to you here, and you can write to any family in your classes.'),
                        textAlign: TextAlign.center,
                        style: TextStyle(color: Colors.black54),
                      ),
                    ]),
                  ),
                )
              else
                Card(
                  clipBehavior: Clip.antiAlias,
                  child: Column(children: [
                    for (final (i, c) in list.indexed) ...[
                      if (i > 0) const Divider(height: 1, indent: 76),
                      _ConversationTile(c: c, onTap: () => _open(c.id)),
                    ],
                  ]),
                ),
              const SizedBox(height: 14),
              Padding(
                padding: EdgeInsets.symmetric(horizontal: 6),
                child: Text(
                  tr('Messages are kept by the school and the office can read them. Please keep to school matters and reply during school hours.'),
                  style: TextStyle(color: Colors.black54, fontSize: 13),
                ),
              ),
            ]),
          );
        },
      ),
    );
  }
}

class _ConversationTile extends StatelessWidget {
  const _ConversationTile({required this.c, required this.onTap});
  final FamilyConversation c;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final unread = c.unread > 0;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          CircleAvatar(
            radius: 24,
            backgroundColor: accent.withValues(alpha: 0.12),
            child: Text(_initials(c.studentName), style: const TextStyle(color: accent, fontWeight: FontWeight.w800)),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(
                  child: Text(
                    c.studentName,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 16, fontWeight: unread ? FontWeight.w800 : FontWeight.w700),
                  ),
                ),
                Text(
                  _short(c.lastAt),
                  style: TextStyle(fontSize: 12, color: unread ? accent : Colors.black54, fontWeight: unread ? FontWeight.w800 : FontWeight.w500),
                ),
              ]),
              Text(
                [c.guardianName, if (c.className != null) c.className!].join(' · '),
                style: const TextStyle(fontSize: 12.5, color: Colors.black54, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 4),
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(
                  child: Text(
                    '${c.lastMine ? 'You: ' : ''}${c.lastBody}',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: unread ? Colors.black87 : Colors.black54, fontWeight: unread ? FontWeight.w600 : FontWeight.w400),
                  ),
                ),
                if (unread) ...[
                  const SizedBox(width: 8),
                  Badge(label: Text('${c.unread}'), backgroundColor: accent),
                ],
              ]),
            ]),
          ),
        ]),
      ),
    );
  }
}

/// Choose a student from one of the teacher's classes.
class PickFamilyScreen extends StatefulWidget {
  const PickFamilyScreen({super.key, required this.messaging});
  final Messaging messaging;

  @override
  State<PickFamilyScreen> createState() => _PickFamilyScreenState();
}

class _PickFamilyScreenState extends State<PickFamilyScreen> {
  late final Future<List<ClassContacts>> _data = widget.messaging.contacts();
  String _q = '';

  Future<void> _pick(StudentContact s) async {
    try {
      final id = s.conversationId ?? await widget.messaging.open(s.id);
      if (mounted) Navigator.of(context).pop(id);
    } catch (e) {
      if (mounted) showSnack(context, errorText(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(tr('Message a family'))),
      body: FutureBuilder(
        future: _data,
        builder: (context, snap) {
          if (snap.hasError) return Center(child: Text(errorText(snap.error!)));
          final classes = snap.data;
          if (classes == null) return const Center(child: CircularProgressIndicator());
          final q = _q.trim().toLowerCase();
          return ListView(padding: const EdgeInsets.all(16), children: [
            TextField(
              decoration: InputDecoration(prefixIcon: Icon(Icons.search), hintText: tr('Search a student or parent')),
              onChanged: (v) => setState(() => _q = v),
            ),
            if (classes.isEmpty)
              Padding(
                padding: EdgeInsets.all(24),
                child: Text(tr('You have no classes yet. The school office assigns teachers to classes.'), textAlign: TextAlign.center),
              ),
            for (final c in classes) ...[
              Builder(builder: (context) {
                final students = [
                  for (final s in c.students)
                    if (q.isEmpty || s.name.toLowerCase().contains(q) || s.guardianName.toLowerCase().contains(q)) s,
                ];
                if (students.isEmpty) return const SizedBox.shrink();
                return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(4, 18, 4, 8),
                    child: Text(c.className, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                  ),
                  Card(
                    clipBehavior: Clip.antiAlias,
                    child: Column(children: [
                      for (final (i, s) in students.indexed) ...[
                        if (i > 0) const Divider(height: 1, indent: 72),
                        ListTile(
                          leading: CircleAvatar(
                            backgroundColor: accent.withValues(alpha: 0.12),
                            child: Text(_initials(s.name), style: const TextStyle(color: accent, fontWeight: FontWeight.w800)),
                          ),
                          title: Text(s.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                          subtitle: Text(s.guardianName),
                          trailing: Icon(s.conversationId == null ? Icons.chevron_right : Icons.forum_outlined, color: Colors.black45),
                          onTap: () => _pick(s),
                        ),
                      ],
                    ]),
                  ),
                ]);
              }),
            ],
          ]);
        },
      ),
    );
  }
}

/// One conversation with a family, with quick replies for busy teachers.
class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key, required this.messaging, required this.conversationId});
  final Messaging messaging;
  final String conversationId;

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final _text = TextEditingController();
  final _scroll = ScrollController();
  Thread? _t;
  Object? _error;
  bool _sending = false;
  Timer? _poll;

  static List<String> get quickReplies => [
    tr('Thank you, noted.'),
    tr('I will check and get back to you.'),
    tr('Please see me after school.'),
    tr('Well done, keep it up!'),
  ];

  @override
  void initState() {
    super.initState();
    _text.addListener(() => setState(() {}));
    _load();
    _poll = Timer.periodic(const Duration(seconds: 20), (_) => _load(quiet: true));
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
      final t = await widget.messaging.thread(widget.conversationId);
      if (!mounted) return;
      final grew = _t == null || t.messages.length != _t!.messages.length;
      setState(() {
        _t = t;
        _error = null;
      });
      if (grew) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (_scroll.hasClients) _scroll.jumpTo(_scroll.position.maxScrollExtent);
        });
      }
    } catch (e) {
      if (mounted && !quiet) setState(() => _error = e);
    }
  }

  Future<void> _send([String? text]) async {
    final body = (text ?? _text.text).trim();
    if (body.isEmpty || _sending) return;
    setState(() => _sending = true);
    try {
      await widget.messaging.send(widget.conversationId, body);
      if (text == null) _text.clear();
      await _load();
    } catch (e) {
      if (mounted) showSnack(context, errorText(e));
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
            : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(t.studentName, overflow: TextOverflow.ellipsis),
                Text(
                  [t.guardians.join(', '), if (t.className != null) t.className!].where((s) => s.isNotEmpty).join(' · '),
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12.5, color: Colors.white70),
                ),
              ]),
      ),
      body: t == null
          ? Center(
              child: _error == null
                  ? const CircularProgressIndicator()
                  : Column(mainAxisSize: MainAxisSize.min, children: [
                      Text(errorText(_error!)),
                      TextButton(onPressed: _load, child: Text(tr('Retry'))),
                    ]),
            )
          : Column(children: [
              Expanded(child: _list(t)),
              if (t.canReply) _composer(t) else _blocked(t.blockedReason),
            ]),
    );
  }

  Widget _list(Thread t) {
    if (t.messages.isEmpty) {
      return ListView(padding: const EdgeInsets.all(24), children: [
        const SizedBox(height: 30),
        const Icon(Icons.forum_outlined, size: 48, color: accent),
        const SizedBox(height: 10),
        Text(tr('Write to {0}\'s family', [t.studentFirstName]), textAlign: TextAlign.center, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
        const SizedBox(height: 4),
        Text(
          t.guardians.isEmpty ? tr('No parent account is linked to this student yet.') : tr('Your message goes to {0}.', [t.guardians.join(' and ')]),
          textAlign: TextAlign.center,
          style: const TextStyle(color: Colors.black54),
        ),
      ]);
    }
    final lastMine = t.messages.lastIndexWhere((m) => m.mine);
    final seen = lastMine >= 0 && t.seenAt != null && !t.seenAt!.isBefore(t.messages[lastMine].createdAt);
    final items = <Widget>[];
    int? day;
    for (final (i, m) in t.messages.indexed) {
      final d = _daysAgo(m.createdAt);
      if (d != day) {
        day = d;
        final label = d == 0 ? tr('Today') : d == 1 ? tr('Yesterday') : '${m.createdAt.day} ${_months[m.createdAt.month - 1]} ${m.createdAt.year}';
        items.add(Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Center(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              decoration: BoxDecoration(color: const Color(0xFFE3E7EE), borderRadius: BorderRadius.circular(99)),
              child: Text(label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
            ),
          ),
        ));
      }
      items.add(_Bubble(m: m));
      if (i == lastMine && i == t.messages.length - 1) {
        items.add(Align(
          alignment: AlignmentDirectional.centerEnd,
          child: Padding(
            padding: const EdgeInsetsDirectional.only(end: 4),
            child: Text(seen ? tr('Seen') : tr('Sent'), style: const TextStyle(fontSize: 12, color: Colors.black54, fontWeight: FontWeight.w600)),
          ),
        ));
      }
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: SelectionArea(
        child: ListView(controller: _scroll, padding: const EdgeInsets.fromLTRB(12, 6, 12, 12), children: items),
      ),
    );
  }

  Widget _composer(Thread t) {
    final ready = _text.text.trim().isNotEmpty && !_sending;
    return Material(
      color: Colors.white,
      elevation: 8,
      child: SafeArea(
        top: false,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          SizedBox(
            height: 48,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(10, 8, 10, 0),
              children: [
                for (final r in quickReplies)
                  Padding(
                    padding: const EdgeInsetsDirectional.only(end: 8),
                    child: ActionChip(label: Text(r), onPressed: _sending ? null : () => _send(r)),
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(10, 6, 6, 8),
            child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Expanded(
                child: TextField(
                  controller: _text,
                  minLines: 1,
                  maxLines: 5,
                  maxLength: 2000,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: InputDecoration(hintText: tr('Message {0}\'s family', [t.studentFirstName]), counterText: '', isDense: true),
                ),
              ),
              const SizedBox(width: 6),
              IconButton.filled(
                tooltip: tr('Send'),
                onPressed: ready ? () => _send() : null,
                icon: const Icon(Icons.send),
                style: IconButton.styleFrom(minimumSize: const Size(50, 50)),
              ),
            ]),
          ),
        ]),
      ),
    );
  }

  Widget _blocked(String? reason) => SafeArea(
        top: false,
        child: Container(
          width: double.infinity,
          margin: const EdgeInsets.all(12),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: const Color(0xFFFFF8E6), borderRadius: BorderRadius.circular(12)),
          child: Text(tr('{0} You can still read the messages.', [reason ?? tr('Replies are closed.')]), style: const TextStyle(color: warnAmber, fontWeight: FontWeight.w600)),
        ),
      );
}

class _Bubble extends StatelessWidget {
  const _Bubble({required this.m});
  final Message m;

  @override
  Widget build(BuildContext context) {
    final mine = m.mine;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Align(
        alignment: mine ? AlignmentDirectional.centerEnd : AlignmentDirectional.centerStart,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.8),
          child: Container(
            padding: const EdgeInsets.fromLTRB(14, 9, 14, 7),
            decoration: BoxDecoration(
              color: mine ? accent : Colors.white,
              border: mine ? null : Border.all(color: const Color(0xFFE3E7EE)),
              borderRadius: BorderRadius.only(
                topLeft: const Radius.circular(16),
                topRight: const Radius.circular(16),
                bottomLeft: Radius.circular(mine ? 16 : 4),
                bottomRight: Radius.circular(mine ? 4 : 16),
              ),
            ),
            child: Column(crossAxisAlignment: mine ? CrossAxisAlignment.end : CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              if (!mine)
                Text(m.senderName, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: brand)),
              Text(m.body, style: TextStyle(fontSize: 15, height: 1.35, color: mine ? Colors.white : Colors.black87)),
              const SizedBox(height: 2),
              Text(timeLabel(m.createdAt), style: TextStyle(fontSize: 11, color: mine ? Colors.white70 : Colors.black45)),
            ]),
          ),
        ),
      ),
    );
  }
}
