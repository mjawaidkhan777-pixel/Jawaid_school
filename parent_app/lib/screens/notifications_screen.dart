import 'package:material_ui/material_ui.dart';

import '../api/models.dart';
import '../app.dart';
import '../ui/kit.dart';
import '../ui/tokens.dart';
import '../util/format.dart';
import '../widgets/common.dart';
import 'messages_screen.dart';
import '../l10n/l10n.dart';

({IconData icon, Color color}) alertStyle(
  String category,
) => switch (category) {
  'attendance' => (
    icon: Icons.how_to_reg_rounded,
    color: const Color(0xFF6366F1),
  ),
  'fees' => (icon: Icons.receipt_long_rounded, color: const Color(0xFF0EA5E9)),
  'wallet' => (icon: Icons.restaurant_rounded, color: const Color(0xFF10B981)),
  'homework' => (icon: Icons.menu_book_rounded, color: const Color(0xFF8B5CF6)),
  'message' => (icon: Icons.forum_rounded, color: const Color(0xFF0D9488)),
  'results' => (
    icon: Icons.workspace_premium_rounded,
    color: const Color(0xFFE11D48),
  ),
  _ => (icon: Icons.campaign_rounded, color: const Color(0xFFF59E0B)),
};

/// One alert: coloured icon, title, message, time. A dot marks new ones.
class AlertTile extends StatelessWidget {
  const AlertTile({super.key, required this.n, this.compact = false});
  final AppNotification n;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final s = alertStyle(n.category);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          IconBadge(s.icon, color: s.color, size: 44),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Text(
                        n.title,
                        style: TextStyle(
                          fontWeight: n.read
                              ? FontWeight.w600
                              : FontWeight.w800,
                          fontSize: 15,
                          color: AppColors.ink,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      compact ? whenLabel(n.createdAt) : timeLabel(n.createdAt),
                      style: Theme.of(context).textTheme.bodySmall
                          ?.copyWith(fontSize: 12),
                    ),
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  n.body,
                  maxLines: compact ? 2 : 4,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodyMedium
                      ?.copyWith(fontSize: 13.5),
                ),
              ],
            ),
          ),
          if (!n.read) ...[
            const SizedBox(width: 8),
            Container(
              margin: const EdgeInsets.only(top: 6),
              width: 9,
              height: 9,
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.primary,
                shape: BoxShape.circle,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

String _dayHeading(DateTime t) {
  final now = DateTime.now();
  final d = DateTime(t.year, t.month, t.day);
  final diff = DateTime(now.year, now.month, now.day).difference(d).inDays;
  if (diff == 0) return tr('Today');
  if (diff == 1) return tr('Yesterday');
  return dateLabel(d.toIso8601String());
}

class NotificationsScreen extends StatelessWidget {
  const NotificationsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final repo = AppScope.of(context).repo;
    return Scaffold(
      appBar: AppBar(title: Text(tr('Alerts'))),
      body: AsyncView<List<AppNotification>>(
        load: () async {
          final list = await repo.notifications();
          // Opening the tab marks everything read; the list still shows what was new.
          if (list.any((n) => !n.read)) {
            await repo.markAllRead().catchError((_) {});
          }
          return list;
        },
        builder: (context, list, reload) {
          if (list.isEmpty) {
            return ListView(
              children: [
                SizedBox(height: 80),
                EmptyState(
                  icon: Icons.notifications_none_rounded,
                  title: tr('No alerts yet'),
                  message: tr('You will be told here when your child arrives, when fees are due and when payments go through.'),
                ),
              ],
            );
          }
          final groups = <String, List<AppNotification>>{};
          for (final n in list) {
            groups.putIfAbsent(_dayHeading(n.createdAt), () => []).add(n);
          }
          return ListView(
            padding: const EdgeInsets.fromLTRB(Gap.page, 0, Gap.page, Gap.xxl),
            children: [
              for (final (gi, g) in groups.entries.indexed) ...[
                SectionHeader(
                  g.key,
                  padding: EdgeInsets.fromLTRB(
                    4,
                    gi == 0 ? 4 : Gap.xl,
                    4,
                    Gap.md,
                  ),
                ),
                Surface(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Column(
                    children: [
                      for (final (i, n) in g.value.indexed) ...[
                        if (i > 0) const Divider(indent: 74, endIndent: 16),
                        if (n.conversationId != null)
                          InkWell(
                            onTap: () => Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) => ChatScreen(conversationId: n.conversationId!),
                              ),
                            ),
                            child: AlertTile(n: n),
                          )
                        else
                          AlertTile(n: n),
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
