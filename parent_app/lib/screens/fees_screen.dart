import 'package:material_ui/material_ui.dart';

import '../api/models.dart';
import '../app.dart';
import '../util/format.dart';
import '../widgets/common.dart';
import 'home_shell.dart';
import 'pay_sheet.dart';
import 'voucher_screen.dart';

class FeesScreen extends StatelessWidget {
  const FeesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final repo = AppScope.of(context).repo;
    return Scaffold(
      appBar: AppBar(title: const Text('Fees')),
      body: AsyncView<InvoiceSummary>(
        load: repo.invoices,
        builder: (context, fees, reload) {
          final byMonth = <String, List<Invoice>>{};
          for (final i in fees.invoices) {
            byMonth.putIfAbsent(i.period, () => []).add(i);
          }
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
            children: [
              _PayAllCard(fees: fees, onPaid: reload),
              if (fees.invoices.isEmpty)
                const Padding(padding: EdgeInsets.all(32), child: Text('No fee vouchers yet.', textAlign: TextAlign.center, style: TextStyle(color: kMuted))),
              for (final entry in byMonth.entries) ...[
                SectionTitle(monthLabel(entry.key)),
                Card(
                  child: Column(children: [
                    for (final (index, inv) in entry.value.indexed) ...[
                      if (index > 0) const Divider(height: 1, indent: 16, endIndent: 16),
                      _InvoiceTile(invoice: inv, onChanged: reload),
                    ],
                  ]),
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}

class _PayAllCard extends StatefulWidget {
  const _PayAllCard({required this.fees, required this.onPaid});
  final InvoiceSummary fees;
  final Future<void> Function() onPaid;

  @override
  State<_PayAllCard> createState() => _PayAllCardState();
}

class _PayAllCardState extends State<_PayAllCard> {
  bool _busy = false;

  Future<void> _payAll() async {
    setState(() => _busy = true);
    try {
      final payment = await AppScope.of(context).repo.payAll();
      if (!mounted) return;
      setState(() => _busy = false);
      final paid = await showPaySheet(context, payment, title: 'Pay all fees');
      if (paid && mounted) {
        showSnack(context, 'Payment received. Thank you!');
        context.findAncestorStateOfType<HomeShellState>()?.refreshAll();
        await widget.onPaid();
      }
    } catch (e) {
      if (mounted) showSnack(context, errorText(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final f = widget.fees;
    if (f.outstandingMinor <= 0) {
      return const Card(
        child: ListTile(
          leading: Icon(Icons.check_circle, color: kGood),
          title: Text('Nothing to pay'),
          subtitle: Text('All vouchers are paid.'),
        ),
      );
    }
    final children = f.open.map((i) => i.studentName.split(' ').first).toSet().join(', ');
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Total due', style: TextStyle(color: kMuted)),
          Text(money(f.outstandingMinor), style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w700)),
          Text('${f.open.length} voucher${f.open.length == 1 ? '' : 's'} for $children${f.nextDueDate != null ? ' · due ${dateLabel(f.nextDueDate!)}' : ''}',
              style: const TextStyle(color: kMuted)),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: _busy ? null : _payAll,
              child: _busy ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.5)) : const Text('Pay all in one payment'),
            ),
          ),
        ]),
      ),
    );
  }
}

class _InvoiceTile extends StatelessWidget {
  const _InvoiceTile({required this.invoice, required this.onChanged});
  final Invoice invoice;
  final Future<void> Function() onChanged;

  @override
  Widget build(BuildContext context) {
    final i = invoice;
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      title: Text(i.studentName, style: const TextStyle(fontWeight: FontWeight.w600)),
      subtitle: Text(
        i.siblingDiscountMinor > 0 ? '${ordinal(i.siblingPosition)} child · saved ${money(i.siblingDiscountMinor)}' : (i.siblingPosition == 1 ? 'Full fee' : 'Voucher ${i.voucherNo}'),
        style: TextStyle(color: i.siblingDiscountMinor > 0 ? kGood : kMuted),
      ),
      trailing: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
        Text(money(i.totalMinor), style: const TextStyle(fontWeight: FontWeight.w700)),
        const SizedBox(height: 4),
        StatusChip(i.status),
      ]),
      onTap: () async {
        await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => VoucherScreen(invoiceId: i.id)));
        await onChanged();
      },
    );
  }
}
