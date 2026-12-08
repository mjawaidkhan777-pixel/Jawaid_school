import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../api/models.dart';
import '../app.dart';
import '../util/format.dart';
import '../widgets/common.dart';
import 'pay_sheet.dart';

class VoucherScreen extends StatelessWidget {
  const VoucherScreen({super.key, required this.invoiceId});
  final String invoiceId;

  @override
  Widget build(BuildContext context) {
    final repo = AppScope.of(context).repo;
    return Scaffold(
      appBar: AppBar(title: const Text('Fee voucher')),
      body: AsyncView<InvoiceDetail>(
        load: () => repo.invoice(invoiceId),
        builder: (context, v, reload) {
          final saved = -v.lines.where((l) => l.isDiscount).fold<int>(0, (t, l) => t + l.amountMinor);
          final open = v.outstandingMinor > 0 && v.status != 'void';
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      Expanded(child: Text(monthLabel(v.period), style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700))),
                      StatusChip(v.status),
                    ]),
                    const SizedBox(height: 4),
                    Text('${v.studentName} · ${v.admissionNo}', style: const TextStyle(color: kMuted)),
                    const SizedBox(height: 4),
                    Text('Voucher ${v.voucherNo} · due ${dateLabel(v.dueDate)}', style: const TextStyle(color: kMuted)),
                    const Divider(height: 28),
                    for (final l in v.lines)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 5),
                        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Expanded(child: Text(l.description, style: TextStyle(color: l.isDiscount ? kGood : null))),
                          const SizedBox(width: 12),
                          Text(money(l.amountMinor), style: TextStyle(color: l.isDiscount ? kGood : null, fontWeight: FontWeight.w500)),
                        ]),
                      ),
                    const Divider(height: 24),
                    _row('Total', money(v.totalMinor), bold: true),
                    if (v.paidMinor > 0) ...[
                      _row('Paid', money(-v.paidMinor)),
                      _row('Balance due', money(v.outstandingMinor), bold: true),
                    ],
                    if (saved > 0) ...[
                      const SizedBox(height: 10),
                      Text('You save ${money(saved)} this month', style: const TextStyle(color: kGood, fontWeight: FontWeight.w600)),
                    ],
                  ]),
                ),
              ),
              if (open) ...[
                const SizedBox(height: 16),
                FilledButton(onPressed: () => _pay(context, v, reload), child: Text('Pay ${money(v.outstandingMinor)}')),
                const SizedBox(height: 16),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Row(children: [
                      _QrImage(load: () => repo.invoiceQr(v.id)),
                      const SizedBox(width: 14),
                      const Expanded(
                        child: Text('Paying at a bank or from another phone? Scan this code, or quote the voucher number at the school accounts office.',
                            style: TextStyle(color: kMuted, fontSize: 13)),
                      ),
                    ]),
                  ),
                ),
              ],
            ],
          );
        },
      ),
    );
  }

  Widget _row(String label, String value, {bool bold = false}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(children: [
          Expanded(child: Text(label, style: TextStyle(fontWeight: bold ? FontWeight.w700 : null))),
          Text(value, style: TextStyle(fontWeight: bold ? FontWeight.w700 : null)),
        ]),
      );

  Future<void> _pay(BuildContext context, InvoiceDetail v, Future<void> Function() reload) async {
    try {
      final payment = await AppScope.of(context).repo.payAll(invoiceIds: [v.id]);
      if (!context.mounted) return;
      final paid = await showPaySheet(context, payment, title: 'Pay ${monthLabel(v.period)} voucher');
      if (paid && context.mounted) {
        showSnack(context, 'Payment received. Thank you!');
        await reload();
      }
    } catch (e) {
      if (context.mounted) showSnack(context, errorText(e), error: true);
    }
  }
}

class _QrImage extends StatefulWidget {
  const _QrImage({required this.load});
  final Future<Uint8List> Function() load;

  @override
  State<_QrImage> createState() => _QrImageState();
}

class _QrImageState extends State<_QrImage> {
  late final Future<Uint8List> _future = widget.load();

  @override
  Widget build(BuildContext context) => SizedBox(
        width: 110,
        height: 110,
        child: FutureBuilder<Uint8List>(
          future: _future,
          builder: (context, snap) {
            if (snap.hasData) return Image.memory(snap.data!, filterQuality: FilterQuality.none, semanticLabel: 'Payment QR code');
            if (snap.hasError) return const Icon(Icons.qr_code_2, size: 60, color: kMuted);
            return const Center(child: CircularProgressIndicator(strokeWidth: 2));
          },
        ),
      );
}
