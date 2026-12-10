import 'package:material_ui/material_ui.dart';

import '../api/models.dart';
import '../app.dart';
import '../ui/kit.dart';
import '../ui/tokens.dart';
import '../util/format.dart';
import '../widgets/common.dart';
import '../l10n/l10n.dart';

/// The school's notice board: whole-school notices and those for the children's classes.
class NoticeBoardScreen extends StatelessWidget {
  const NoticeBoardScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final repo = AppScope.of(context).repo;
    return Scaffold(
      appBar: AppBar(title: Text(tr('Notice board'))),
      body: AsyncView<List<Notice>>(
        load: repo.notices,
        builder: (context, notices, reload) => ListView(
          padding: const EdgeInsets.fromLTRB(Gap.page, Gap.sm, Gap.page, 40),
          children: [
            if (notices.isEmpty)
              Padding(
                padding: EdgeInsets.only(top: Gap.xl),
                child: Surface(
                  child: EmptyState(
                    icon: Icons.campaign_rounded,
                    title: tr('No notices'),
                    message: tr('Announcements from the school and your children\'s teachers will show here.'),
                  ),
                ),
              ),
            for (final n in notices) ...[
              NoticeCard(n: n),
              const SizedBox(height: 12),
            ],
          ],
        ),
      ),
    );
  }
}

class NoticeCard extends StatelessWidget {
  const NoticeCard({super.key, required this.n, this.maxLines, this.onTap});
  final Notice n;

  /// Limit the body (home screen preview). Null = full text.
  final int? maxLines;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Surface(
      onTap: onTap,
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              IconBadge(
                n.pinned ? Icons.push_pin_rounded : Icons.campaign_rounded,
                color: n.pinned
                    ? const Color(0xFFF59E0B)
                    : const Color(0xFF6366F1),
                size: 40,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    if (n.pinned) Pill(tr('Important'), tone: Tone.warning),
                    Pill(
                      n.className ?? tr('Whole school'),
                      tone: n.className == null ? Tone.brand : Tone.info,
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(n.title, style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 6),
          Text(
            n.body,
            maxLines: maxLines,
            overflow: maxLines == null ? null : TextOverflow.ellipsis,
            style: const TextStyle(
              color: AppColors.ink2,
              height: 1.45,
              fontSize: 14.5,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            [
              if (n.author != null) n.author!,
              whenLabel(n.createdAt),
            ].join(' · '),
            style: const TextStyle(
              color: AppColors.muted,
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}
