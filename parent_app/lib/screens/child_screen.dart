import 'package:material_ui/material_ui.dart';

import '../api/models.dart';
import '../app.dart';
import '../util/format.dart';
import '../widgets/common.dart';
import 'pay_sheet.dart';
import 'wallet_controls_screen.dart';

class _ChildData {
  _ChildData(this.child, this.wallet, this.scans);
  final Child child;
  final Wallet wallet;
  final List<ScanEvent> scans;
}

class ChildScreen extends StatelessWidget {
  const ChildScreen({super.key, required this.childId, required this.name});
  final String childId;
  final String name;

  @override
  Widget build(BuildContext context) {
    final repo = AppScope.of(context).repo;
    return Scaffold(
      appBar: AppBar(title: Text(name)),
      body: AsyncView<_ChildData>(
        load: () async {
          final results = await Future.wait([repo.children(), repo.wallet(childId), repo.scans(childId)]);
          final child = (results[0] as List<Child>).firstWhere((c) => c.id == childId);
          return _ChildData(child, results[1] as Wallet, results[2] as List<ScanEvent>);
        },
        builder: (context, d, reload) => ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          children: [
            _WalletCard(child: d.child, wallet: d.wallet, onChanged: reload),
            const SectionTitle('Recent purchases and top-ups'),
            _Transactions(wallet: d.wallet),
            const SectionTitle('Attendance'),
            _Attendance(scans: d.scans),
            const SectionTitle('ID card'),
            _CardSection(child: d.child, onChanged: reload),
          ],
        ),
      ),
    );
  }
}

class _WalletCard extends StatelessWidget {
  const _WalletCard({required this.child, required this.wallet, required this.onChanged});
  final Child child;
  final Wallet wallet;
  final Future<void> Function() onChanged;

  @override
  Widget build(BuildContext context) {
    final rules = <String>[
      if (wallet.dailyLimitMinor != null) 'Daily limit ${money(wallet.dailyLimitMinor!)}',
      if (wallet.pinSet && wallet.pinThresholdMinor != null) 'PIN above ${money(wallet.pinThresholdMinor!)}',
      if (wallet.blockedCategories.isNotEmpty || wallet.blockedItemIds.isNotEmpty)
        '${wallet.blockedCategories.length + wallet.blockedItemIds.length} blocked',
      if (child.allergies.isNotEmpty) 'Allergy: ${child.allergies.join(', ')}',
    ];
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            ChildAvatar(initials: child.initials, size: 48),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('Canteen wallet', style: TextStyle(color: kMuted)),
                Text(money(wallet.balanceMinor), style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w700)),
              ]),
            ),
          ]),
          if (rules.isNotEmpty) ...[
            const SizedBox(height: 12),
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final r in rules) Chip(label: Text(r, style: const TextStyle(fontSize: 12)), visualDensity: VisualDensity.compact),
            ]),
          ],
          const SizedBox(height: 14),
          Row(children: [
            Expanded(child: FilledButton.icon(onPressed: () => _topUp(context), icon: const Icon(Icons.add), label: const Text('Top up'))),
            const SizedBox(width: 10),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () async {
                  await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => WalletControlsScreen(child: child, wallet: wallet)));
                  await onChanged();
                },
                icon: const Icon(Icons.tune),
                label: const Text('Controls'),
              ),
            ),
          ]),
        ]),
      ),
    );
  }

  Future<void> _topUp(BuildContext context) async {
    final amount = await showModalBottomSheet<int>(context: context, isScrollControlled: true, showDragHandle: true, builder: (_) => const _TopUpAmount());
    if (amount == null || !context.mounted) return;
    try {
      final payment = await AppScope.of(context).repo.startTopup(child.id, amount);
      if (!context.mounted) return;
      final paid = await showPaySheet(context, payment, title: 'Top up ${child.firstName}\'s wallet');
      if (paid && context.mounted) {
        showSnack(context, '${money(amount)} added to ${child.firstName}\'s wallet.');
        await onChanged();
      }
    } catch (e) {
      if (context.mounted) showSnack(context, errorText(e), error: true);
    }
  }
}

class _TopUpAmount extends StatefulWidget {
  const _TopUpAmount();

  @override
  State<_TopUpAmount> createState() => _TopUpAmountState();
}

class _TopUpAmountState extends State<_TopUpAmount> {
  final _ctrl = TextEditingController();
  String? _error;
  static const _presets = [50000, 100000, 200000, 500000]; // Rs 500, 1,000, 2,000, 5,000

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _submit(int? minor) {
    if (minor == null || minor < 10000 || minor > 10000000) {
      setState(() => _error = 'Enter an amount between Rs 100 and Rs 100,000');
      return;
    }
    Navigator.pop(context, minor);
  }

  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('Top-up amount', style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
          const SizedBox(height: 14),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final p in _presets) ActionChip(label: Text(money(p)), onPressed: () => _submit(p)),
          ]),
          const SizedBox(height: 14),
          TextField(
            controller: _ctrl,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(labelText: 'Other amount (Rs)', errorText: _error),
            onSubmitted: (v) => _submit(parseRupees(v)),
          ),
          const SizedBox(height: 14),
          FilledButton(onPressed: () => _submit(parseRupees(_ctrl.text)), child: const Text('Continue')),
        ]),
      );
}

class _Transactions extends StatelessWidget {
  const _Transactions({required this.wallet});
  final Wallet wallet;

  @override
  Widget build(BuildContext context) {
    final txns = wallet.transactions.take(15).toList();
    if (txns.isEmpty) {
      return const Card(child: Padding(padding: EdgeInsets.all(18), child: Text('No purchases yet.', style: TextStyle(color: kMuted))));
    }
    return Card(
      child: Column(children: [
        for (final (i, t) in txns.indexed) ...[
          if (i > 0) const Divider(height: 1, indent: 16, endIndent: 16),
          ListTile(
            leading: Icon(
              t.type == 'topup' ? Icons.add_circle_outline : (t.flagged != null ? Icons.warning_amber_rounded : Icons.restaurant),
              color: t.type == 'topup' ? kGood : (t.flagged != null ? kWarn : kMuted),
            ),
            title: Text(t.title, maxLines: 2, overflow: TextOverflow.ellipsis),
            subtitle: Text(
              [whenLabel(t.occurredAt), if (t.offline) 'offline sale', if (t.flagged != null) 'flagged: ${t.flagged!.replaceAll('_', ' ')}'].join(' · '),
              style: TextStyle(color: t.flagged != null ? kWarn : kMuted, fontSize: 12.5),
            ),
            trailing: Text(
              t.amountMinor > 0 ? '+${money(t.amountMinor)}' : money(t.amountMinor),
              style: TextStyle(fontWeight: FontWeight.w600, color: t.amountMinor > 0 ? kGood : null),
            ),
          ),
        ],
      ]),
    );
  }
}

class _Attendance extends StatelessWidget {
  const _Attendance({required this.scans});
  final List<ScanEvent> scans;

  @override
  Widget build(BuildContext context) {
    if (scans.isEmpty) {
      return const Card(child: Padding(padding: EdgeInsets.all(18), child: Text('No gate or bus scans yet.', style: TextStyle(color: kMuted))));
    }
    return Card(
      child: Column(children: [
        for (final (i, s) in scans.take(10).indexed) ...[
          if (i > 0) const Divider(height: 1, indent: 16, endIndent: 16),
          ListTile(
            dense: true,
            leading: Icon(s.kind.startsWith('bus') ? Icons.directions_bus_outlined : Icons.door_front_door_outlined, color: kMuted),
            title: Text(scanText[s.kind] ?? s.kind),
            subtitle: s.location != null ? Text(s.location!) : null,
            trailing: Text(whenLabel(s.scannedAt), style: const TextStyle(color: kMuted, fontSize: 12.5)),
          ),
        ],
      ]),
    );
  }
}

class _CardSection extends StatelessWidget {
  const _CardSection({required this.child, required this.onChanged});
  final Child child;
  final Future<void> Function() onChanged;

  @override
  Widget build(BuildContext context) {
    final active = child.activeCardId != null;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Icon(active ? Icons.badge_outlined : Icons.credit_card_off, color: active ? kGood : kBad),
            const SizedBox(width: 10),
            Expanded(child: Text(active ? 'Card is active' : 'No active card', style: const TextStyle(fontWeight: FontWeight.w600))),
          ]),
          const SizedBox(height: 6),
          Text(
            active
                ? 'Used at the school gate, on the bus and to pay in the canteen. If it is lost or stolen, block it straight away.'
                : 'The school office can print a new card.',
            style: const TextStyle(color: kMuted),
          ),
          if (active) ...[
            const SizedBox(height: 12),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(foregroundColor: kBad, side: const BorderSide(color: kBad)),
              onPressed: () => _block(context),
              icon: const Icon(Icons.block),
              label: const Text('Block lost card'),
            ),
          ],
        ]),
      ),
    );
  }

  Future<void> _block(BuildContext context) async {
    final ok = await confirm(
      context,
      title: 'Block ${child.firstName}\'s card?',
      message: 'The card will stop working immediately at the gate, on the bus and in the canteen. '
          'The school office will need to print a new card.',
      action: 'Block card',
      destructive: true,
    );
    if (!ok || !context.mounted) return;
    try {
      await AppScope.of(context).repo.blockCard(child.activeCardId!, 'reported lost by parent');
      if (context.mounted) showSnack(context, 'Card blocked. Please ask the school office for a new one.');
      await onChanged();
    } catch (e) {
      if (context.mounted) showSnack(context, errorText(e), error: true);
    }
  }
}
