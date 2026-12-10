import 'package:material_ui/material_ui.dart';

import '../app.dart';
import '../core/format.dart';
import '../core/models.dart';
import '../widgets/card_input.dart';
import '../widgets/common.dart';
import 'help_screen.dart';
import '../l10n/l10n.dart';

class GateScreen extends StatefulWidget {
  const GateScreen({super.key});

  @override
  State<GateScreen> createState() => _GateScreenState();
}

class _GateScreenState extends State<GateScreen> {
  String _kind = 'gate_in';
  bool _busy = false;
  final List<ScanResult> _recent = [];

  Future<ScanResult> _scan(String token) async {
    setState(() => _busy = true);
    try {
      final r = await AppScope.of(context).station.scan(token, _kind);
      if (mounted) setState(() => _recent.insert(0, r));
      return r;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _panel(ScanResult r, {bool compact = false}) => ResultPanel(
        outcome: r.outcome,
        compact: compact,
        title: r.name ?? r.message ?? '',
        lines: [
          if (r.className != null) r.className!,
          if (r.name != null && r.outcome != Outcome.refused) '${scanKinds[_kind]} · ${clock(r.at)}',
          if (r.name != null && r.message != null) r.message!,
        ],
      );

  Future<void> _editLocation() async {
    final st = AppScope.of(context).station;
    final c = TextEditingController(text: st.location);
    final v = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('Where is this scanner?')),
        content: TextField(controller: c, autofocus: true, decoration: InputDecoration(hintText: tr('e.g. Main gate, Bus 4'))),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr('Cancel'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, c.text), child: Text(tr('Save'))),
        ],
      ),
    );
    if (v != null) await st.setLocation(v);
  }

  @override
  Widget build(BuildContext context) {
    final st = AppScope.of(context).station;
    final counts = {for (final o in Outcome.values) o: _recent.where((r) => r.outcome == o).length};
    return Scaffold(
      appBar: AppBar(title: Text(tr('Gate & bus')), actions: const [HelpButton('gate-scan')]),
      body: Column(children: [
        const StatusStrip(),
        Expanded(
          child: ListView(padding: const EdgeInsets.all(16), children: [
            SegmentedButton<String>(
              segments: [for (final e in scanKinds.entries) ButtonSegment(value: e.key, label: Text(e.value))],
              selected: {_kind},
              showSelectedIcon: false,
              onSelectionChanged: (s) => setState(() => _kind = s.first),
            ),
            const SizedBox(height: 8),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton.icon(onPressed: _editLocation, icon: const Icon(Icons.place_outlined, size: 18), label: Text(tr(st.location))),
            ),
            CardInput(busy: _busy, onCard: (t) => _scan(t), onCameraCard: (t) async => _panel(await _scan(t), compact: true)),
            const SizedBox(height: 16),
            if (_recent.isEmpty)
              Container(
                padding: const EdgeInsets.all(28),
                decoration: BoxDecoration(border: Border.all(color: const Color(0xFFD5DBE5)), borderRadius: BorderRadius.circular(16)),
                child: Column(children: [
                  Icon(Icons.qr_code_scanner, size: 56, color: Colors.black26),
                  SizedBox(height: 8),
                  Text(tr('Ready. Scan a student card.'), style: TextStyle(color: Colors.black54, fontSize: 16)),
                ]),
              )
            else
              _panel(_recent.first),
            if (_recent.isNotEmpty) ...[
              const SizedBox(height: 20),
              Text(
                [
                  tr('This session: {0} recorded', [counts[Outcome.ok]! + counts[Outcome.savedOffline]!]),
                  if (counts[Outcome.duplicate]! > 0) tr('{0} repeats', [counts[Outcome.duplicate]]),
                  if (counts[Outcome.refused]! > 0) tr('{0} refused', [counts[Outcome.refused]]),
                ].join(' · '),
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 6),
              for (final r in _recent.skip(1).take(20))
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(outcomeStyle(r.outcome).icon, color: outcomeStyle(r.outcome).color),
                  title: Text(r.name ?? r.message ?? ''),
                  subtitle: Text([outcomeStyle(r.outcome).label, if (r.at != null) clock(r.at)].join(' · ')),
                ),
            ],
          ]),
        ),
      ]),
    );
  }
}
