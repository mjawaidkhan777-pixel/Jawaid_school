import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../app.dart';
import '../core/profiles.dart';
import '../widgets/common.dart';
import '../l10n/l10n.dart';

String _cap(String s) => s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);

Future<void> _call(BuildContext context, String phone) async {
  final ok = await launchUrl(Uri(scheme: 'tel', path: phone.replaceAll(' ', ''))).catchError((_) => false);
  if (!ok && context.mounted) showSnack(context, tr('Could not start a call. The number is {0}.', [phone]));
}

/// Opens a child's profile as a sheet: health first, then who to call and who may collect them.
Future<void> showStudentProfile(BuildContext context, String studentId) => showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.75,
        maxChildSize: 0.95,
        builder: (context, scroll) => _ProfileBody(studentId: studentId, scroll: scroll),
      ),
    );

class _ProfileBody extends StatefulWidget {
  const _ProfileBody({required this.studentId, required this.scroll});
  final String studentId;
  final ScrollController scroll;

  @override
  State<_ProfileBody> createState() => _ProfileBodyState();
}

class _ProfileBodyState extends State<_ProfileBody> {
  Future<ProfileView>? _data;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _data ??= Profiles(AppScope.of(context).session.api).profile(widget.studentId);
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder(
      future: _data,
      builder: (context, snap) {
        if (snap.hasError) return Center(child: Padding(padding: const EdgeInsets.all(24), child: Text(errorText(snap.error!))));
        final p = snap.data;
        if (p == null) return const Center(child: CircularProgressIndicator());
        final label = TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: Colors.black54, letterSpacing: spaced(0.6));
        Widget section(String title) => Padding(padding: const EdgeInsets.fromLTRB(4, 18, 4, 8), child: Text(title.toUpperCase(), style: label));
        Widget fact(IconData icon, Color color, String title, String value) => ListTile(
              contentPadding: EdgeInsets.zero,
              leading: CircleAvatar(backgroundColor: color.withValues(alpha: 0.12), child: Icon(icon, color: color)),
              title: Text(title, style: const TextStyle(fontSize: 13, color: Colors.black54)),
              subtitle: Text(value, style: const TextStyle(fontSize: 16, color: Colors.black87, fontWeight: FontWeight.w600)),
            );
        return ListView(controller: widget.scroll, padding: const EdgeInsets.fromLTRB(20, 0, 20, 32), children: [
          Text(p.name, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800)),
          Text([if (p.className != null) p.className!, tr('Adm. no. {0}', [p.admissionNo])].join(' · '), style: const TextStyle(color: Colors.black54)),
          if (p.allergies.isNotEmpty) ...[
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(color: const Color(0xFFFFF0F0), borderRadius: BorderRadius.circular(12), border: Border.all(color: const Color(0xFFF5C2C2))),
              child: Row(children: [
                const Icon(Icons.warning_amber_rounded, color: badRed, size: 30),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    tr('Allergic to {0}', [p.allergies.join(', ')]),
                    style: const TextStyle(color: badRed, fontSize: 17, fontWeight: FontWeight.w800),
                  ),
                ),
              ]),
            ),
          ],
          section(tr('Health')),
          if (!p.hasHealthNotes && p.bloodGroup == null && p.doctor == null)
            Text(tr('No health notes from the family.'), style: TextStyle(color: Colors.black54)),
          if (p.conditions != null) fact(Icons.monitor_heart_outlined, badRed, tr('Conditions'), p.conditions!),
          if (p.medications != null) fact(Icons.medication_outlined, const Color(0xFF7C3AED), tr('Medicines'), p.medications!),
          if (p.bloodGroup != null) fact(Icons.bloodtype_outlined, badRed, tr('Blood group'), p.bloodGroup!),
          if (p.doctor != null) fact(Icons.local_hospital_outlined, offlineBlue, tr('Family doctor'), p.doctor!),
          section(tr('Who to call')),
          if (p.contacts.isEmpty && p.guardians.isEmpty)
            Text(tr('No contacts yet. Please ask the school office.'), style: TextStyle(color: Colors.black54)),
          for (final (i, c) in p.contacts.indexed)
            Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                leading: CircleAvatar(backgroundColor: accent.withValues(alpha: 0.12), child: Text('${i + 1}', style: const TextStyle(color: accent, fontWeight: FontWeight.w800))),
                title: Text('${c.name} · ${c.relation}', style: const TextStyle(fontWeight: FontWeight.w700)),
                subtitle: Text([c.phone, if (c.canCollect) tr('can collect')].join(' · ')),
                trailing: IconButton.filledTonal(tooltip: tr('Call {0}', [c.name]), icon: const Icon(Icons.call), onPressed: () => _call(context, c.phone)),
              ),
            ),
          if (p.contacts.isEmpty)
            for (final g in p.guardians)
              Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: ListTile(
                  title: Text('${g.name} · ${_cap(g.relation)}', style: const TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: Text(g.phone ?? tr('No phone number')),
                  trailing: g.phone == null ? null : IconButton.filledTonal(tooltip: tr('Call {0}', [g.name]), icon: const Icon(Icons.call), onPressed: () => _call(context, g.phone!)),
                ),
              ),
          if (p.contacts.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              p.contacts.any((c) => c.canCollect)
                  ? tr('Only {0} may take {1} home.', [p.contacts.where((c) => c.canCollect).map((c) => c.name).join(', '), p.name.split(' ').first])
                  : tr('No one is marked as allowed to collect. Check with the office before letting {0} go.', [p.name.split(' ').first]),
              style: const TextStyle(color: Colors.black54),
            ),
          ],
        ]);
      },
    );
  }
}

/// Every child in the class with allergies, conditions or medicines, for trips and sports day.
class ClassHealthScreen extends StatelessWidget {
  const ClassHealthScreen({super.key, required this.classId, required this.className});
  final String classId;
  final String className;

  @override
  Widget build(BuildContext context) {
    final api = Profiles(AppScope.of(context).session.api);
    return Scaffold(
      appBar: AppBar(title: Text(tr('Health notes · {0}', [className]))),
      body: FutureBuilder(
        future: api.classHealth(classId),
        builder: (context, snap) {
          if (snap.hasError) return Center(child: Text(errorText(snap.error!)));
          final list = snap.data;
          if (list == null) return const Center(child: CircularProgressIndicator());
          return ListView(padding: const EdgeInsets.all(16), children: [
            Text(
              list.isEmpty
                  ? tr('No child in {0} has allergies, conditions or medicines on record.', [className])
                  : plural(list.length, '{0} child needs care. Tap a name for their emergency contacts.', '{0} children need care. Tap a name for their emergency contacts.'),
              style: const TextStyle(color: Colors.black54),
            ),
            const SizedBox(height: 12),
            for (final n in list)
              Card(
                margin: const EdgeInsets.only(bottom: 10),
                child: Semantics(
                  button: true,
                  child: InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: () => showStudentProfile(context, n.id),
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Row(children: [
                        Expanded(child: Text(n.name, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800))),
                        const Icon(Icons.chevron_right),
                      ]),
                      if (n.allergies.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Wrap(spacing: 6, runSpacing: 6, children: [
                          for (final a in n.allergies)
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                              decoration: BoxDecoration(
                                color: const Color(0xFFFFF0F0),
                                border: Border.all(color: const Color(0xFFF5C2C2)),
                                borderRadius: BorderRadius.circular(99),
                              ),
                              child: Text(_cap(a), style: const TextStyle(color: badRed, fontWeight: FontWeight.w700)),
                            ),
                        ]),
                      ],
                      if (n.conditions != null) Padding(padding: const EdgeInsets.only(top: 6), child: Text(n.conditions!)),
                      if (n.medications != null)
                        Padding(padding: const EdgeInsets.only(top: 4), child: Text(tr('Medicine: {0}', [n.medications!]), style: const TextStyle(color: Colors.black54))),
                    ]),
                  ),
                ),
                ),
              ),
          ]);
        },
      ),
    );
  }
}
