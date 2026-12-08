import 'package:material_ui/material_ui.dart';

import '../api/models.dart';
import '../app.dart';
import '../util/format.dart';
import '../widgets/common.dart';
import 'child_screen.dart';
import 'home_shell.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final repo = scope.repo;
    return Scaffold(
      appBar: AppBar(title: Text('Hello, ${scope.session.user?.name.split(' ').first ?? ''}')),
      body: AsyncView<(List<Child>, InvoiceSummary)>(
        load: () async => (await repo.children(), await repo.invoices()),
        builder: (context, data, reload) {
          final (children, fees) = data;
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
            children: [
              _FeesBanner(fees: fees),
              SectionTitle(children.length == 1 ? 'Your child' : 'Your children'),
              if (children.isEmpty)
                const Card(child: Padding(padding: EdgeInsets.all(20), child: Text('No children are linked to your account yet. Please contact the school office.'))),
              for (final c in children) ...[
                _ChildCard(child: c, onChanged: reload),
                const SizedBox(height: 12),
              ],
            ],
          );
        },
      ),
    );
  }
}

class _FeesBanner extends StatelessWidget {
  const _FeesBanner({required this.fees});
  final InvoiceSummary fees;

  @override
  Widget build(BuildContext context) {
    final due = fees.outstandingMinor > 0;
    final saved = fees.invoices.where((i) => i.isOpen).fold<int>(0, (t, i) => t + i.siblingDiscountMinor);
    return Card(
      color: due ? const Color(0xFF0F3D5E) : Colors.white,
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => context.findAncestorStateOfType<HomeShellState>()?.goTo(1),
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: due
              ? Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Text('Fees due', style: TextStyle(color: Color(0xFFB9CCDB))),
                  const SizedBox(height: 4),
                  Text(money(fees.outstandingMinor), style: const TextStyle(color: Colors.white, fontSize: 28, fontWeight: FontWeight.w700)),
                  if (fees.nextDueDate != null)
                    Text('${fees.open.length} voucher${fees.open.length == 1 ? '' : 's'} · due ${dateLabel(fees.nextDueDate!)}', style: const TextStyle(color: Color(0xFFD6E2EC))),
                  if (saved > 0) ...[
                    const SizedBox(height: 6),
                    Text('Sibling discount saves you ${money(saved)}', style: const TextStyle(color: Color(0xFF8FE0D2), fontWeight: FontWeight.w600)),
                  ],
                  const SizedBox(height: 14),
                  const Row(children: [
                    Text('View and pay', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
                    SizedBox(width: 4),
                    Icon(Icons.arrow_forward, color: Colors.white, size: 18),
                  ]),
                ])
              : const Row(children: [
                  Icon(Icons.check_circle, color: kGood, size: 28),
                  SizedBox(width: 12),
                  Expanded(child: Text('All fees are paid. Thank you!', style: TextStyle(fontWeight: FontWeight.w600))),
                ]),
        ),
      ),
    );
  }
}

class _ChildCard extends StatelessWidget {
  const _ChildCard({required this.child, required this.onChanged});
  final Child child;
  final Future<void> Function() onChanged;

  @override
  Widget build(BuildContext context) {
    final arrived = child.lastScanKind != null;
    final lowBalance = child.walletBalanceMinor < 10000; // under Rs 100
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () async {
          await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => ChildScreen(childId: child.id, name: child.name)));
          await onChanged();
        },
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(children: [
            Row(children: [
              ChildAvatar(initials: child.initials),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(child.name, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                  Text('${child.className ?? ''} · ${child.admissionNo}', style: const TextStyle(color: kMuted)),
                ]),
              ),
              const Icon(Icons.chevron_right, color: kMuted),
            ]),
            const Divider(height: 24),
            Row(children: [
              Expanded(
                child: _Info(
                  icon: arrived ? Icons.how_to_reg : Icons.schedule,
                  color: arrived ? kGood : kMuted,
                  label: 'Today',
                  value: arrived ? '${scanText[child.lastScanKind] ?? child.lastScanKind} · ${timeLabel(child.lastScanAt!)}' : 'Not scanned yet',
                ),
              ),
              Expanded(
                child: _Info(
                  icon: Icons.account_balance_wallet_outlined,
                  color: lowBalance ? kWarn : kGood,
                  label: 'Canteen wallet',
                  value: money(child.walletBalanceMinor),
                ),
              ),
            ]),
            if (child.activeCardId == null) ...[
              const SizedBox(height: 10),
              const Row(children: [
                Icon(Icons.credit_card_off, size: 18, color: kBad),
                SizedBox(width: 6),
                Expanded(child: Text('No active ID card. Ask the school office for a new one.', style: TextStyle(color: kBad, fontSize: 13))),
              ]),
            ],
          ]),
        ),
      ),
    );
  }
}

class _Info extends StatelessWidget {
  const _Info({required this.icon, required this.color, required this.label, required this.value});
  final IconData icon;
  final Color color;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(icon, size: 20, color: color),
        const SizedBox(width: 8),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label, style: const TextStyle(color: kMuted, fontSize: 12)),
            Text(value, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5)),
          ]),
        ),
      ]);
}
