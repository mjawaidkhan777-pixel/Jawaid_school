import 'package:material_ui/material_ui.dart';

import '../api/api_client.dart';
import '../app.dart';
import '../core/format.dart';
import '../core/models.dart';
import '../l10n/l10n.dart';

String errorText(Object e) => e is ApiException ? tr(e.message) : tr('Something went wrong. Please try again.');

void showSnack(BuildContext context, String text) =>
    ScaffoldMessenger.of(context)..hideCurrentSnackBar()..showSnackBar(SnackBar(content: Text(text)));

/// Online / offline and how much is waiting to upload. Tap to sync now.
class StatusStrip extends StatelessWidget {
  const StatusStrip({super.key});

  @override
  Widget build(BuildContext context) {
    final st = AppScope.of(context).station;
    final color = st.online ? okGreen : offlineBlue;
    final text = st.online
        ? (st.pendingCount == 0 ? tr('Online · everything uploaded') : tr('Online · {0} waiting to upload', [st.pendingCount]))
        : tr('Offline · {0} saved on this device, will upload when back online', [st.pendingCount]);
    return Material(
      color: color.withValues(alpha: 0.1),
      child: InkWell(
        onTap: st.syncing ? null : () => st.sync(),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Row(children: [
            Icon(st.online ? Icons.cloud_done_outlined : Icons.cloud_off_outlined, size: 18, color: color),
            const SizedBox(width: 8),
            Expanded(child: Text(text, style: TextStyle(color: color, fontWeight: FontWeight.w600, fontSize: 13))),
            if (st.syncing)
              const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
            else if (st.pendingCount > 0)
              Text(tr('Sync now'), style: TextStyle(color: color, fontWeight: FontWeight.w700, fontSize: 13)),
          ]),
        ),
      ),
    );
  }
}

({Color color, IconData icon, String label}) outcomeStyle(Outcome o) => switch (o) {
      Outcome.ok => (color: okGreen, icon: Icons.check_circle, label: tr('OK')),
      Outcome.duplicate => (color: warnAmber, icon: Icons.history, label: tr('Already scanned')),
      Outcome.savedOffline => (color: offlineBlue, icon: Icons.cloud_upload_outlined, label: tr('Saved offline')),
      Outcome.refused => (color: badRed, icon: Icons.block, label: tr('Refused')),
    };

/// The big coloured box staff glance at after each scan.
class ResultPanel extends StatelessWidget {
  const ResultPanel({super.key, required this.outcome, required this.title, this.lines = const [], this.compact = false});
  final Outcome outcome;
  final String title;
  final List<String> lines;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final s = outcomeStyle(outcome);
    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(compact ? 14 : 20),
      decoration: BoxDecoration(color: s.color, borderRadius: BorderRadius.circular(16)),
      child: Row(children: [
        Icon(s.icon, color: Colors.white, size: compact ? 36 : 56),
        const SizedBox(width: 16),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(s.label.toUpperCase(), style: TextStyle(color: Colors.white70, fontWeight: FontWeight.w700, letterSpacing: spaced(1), fontSize: 12)),
            const SizedBox(height: 2),
            Text(title, style: TextStyle(color: Colors.white, fontSize: compact ? 20 : 26, fontWeight: FontWeight.w800)),
            for (final l in lines) Text(l, style: const TextStyle(color: Colors.white, fontSize: 15)),
          ]),
        ),
      ]),
    );
  }
}

String clock(DateTime? t) => t == null ? '' : timeLabel(t);
