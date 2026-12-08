import 'package:material_ui/material_ui.dart';

import '../api/models.dart';
import '../app.dart';
import '../util/format.dart';
import '../widgets/common.dart';

class NotificationsScreen extends StatelessWidget {
  const NotificationsScreen({super.key});

  static (IconData, Color) _style(String category) => switch (category) {
        'attendance' => (Icons.how_to_reg, const Color(0xFF1D5FA8)),
        'fees' => (Icons.receipt_long, const Color(0xFF0F3D5E)),
        'wallet' => (Icons.account_balance_wallet_outlined, kGood),
        _ => (Icons.notifications_none, kMuted),
      };

  @override
  Widget build(BuildContext context) {
    final repo = AppScope.of(context).repo;
    return Scaffold(
      appBar: AppBar(title: const Text('Alerts')),
      body: AsyncView<List<AppNotification>>(
        load: () async {
          final list = await repo.notifications();
          // Opening the tab marks everything read; the list still shows what was new.
          if (list.any((n) => !n.read)) await repo.markAllRead().catchError((_) {});
          return list;
        },
        builder: (context, list, reload) {
          if (list.isEmpty) {
            return ListView(children: const [
              SizedBox(height: 120),
              Icon(Icons.notifications_none, size: 48, color: kMuted),
              SizedBox(height: 12),
              Text('No alerts yet', textAlign: TextAlign.center, style: TextStyle(color: kMuted)),
            ]);
          }
          return ListView.separated(
            padding: const EdgeInsets.symmetric(vertical: 8),
            itemCount: list.length,
            separatorBuilder: (_, _) => const Divider(height: 1, indent: 72),
            itemBuilder: (context, i) {
              final n = list[i];
              final (icon, color) = _style(n.category);
              return Container(
                color: n.read ? null : const Color(0xFFEFF8F6),
                child: ListTile(
                  leading: CircleAvatar(backgroundColor: color.withValues(alpha: 0.1), child: Icon(icon, color: color, size: 22)),
                  title: Text(n.title, style: TextStyle(fontWeight: n.read ? FontWeight.w500 : FontWeight.w700)),
                  subtitle: Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(n.body),
                      const SizedBox(height: 4),
                      Text(whenLabel(n.createdAt), style: const TextStyle(color: kMuted, fontSize: 12)),
                    ]),
                  ),
                  isThreeLine: true,
                ),
              );
            },
          );
        },
      ),
    );
  }
}
