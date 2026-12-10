import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../api/models.dart';
import '../app.dart';
import '../ui/kit.dart';
import '../ui/tokens.dart';
import '../util/format.dart';
import '../widgets/common.dart';
import 'pay_sheet.dart';
import '../l10n/l10n.dart';

/// One fee voucher, laid out like a printed receipt.
class VoucherScreen extends StatelessWidget {
  const VoucherScreen({
    super.key,
    required this.invoiceId,
    this.color = AppColors.defaultBrand,
  });
  final String invoiceId;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final repo = AppScope.of(context).repo;
    final school = AppScope.of(context).session.school;
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: Text(tr('Fee voucher'))),
      body: AsyncView<InvoiceDetail>(
        load: () => repo.invoice(invoiceId),
        builder: (context, v, reload) {
          final saved = -v.lines
              .where((l) => l.isDiscount)
              .fold<int>(0, (t, l) => t + l.amountMinor);
          final open = v.outstandingMinor > 0 && v.status != 'void';
          return ListView(
            padding: const EdgeInsets.fromLTRB(Gap.page, 4, Gap.page, 32),
            children: [
              Surface(
                padding: EdgeInsets.zero,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // School strip
                    Container(
                      padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
                      decoration: BoxDecoration(
                        color: tint(
                          Theme.of(context).colorScheme.primary,
                          0.07,
                        ),
                        borderRadius: const BorderRadius.vertical(
                          top: Radius.circular(Radii.card),
                        ),
                      ),
                      child: Row(
                        children: [
                          const SchoolLogo(size: 38),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  school?.name ?? '',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w800,
                                    color: AppColors.ink,
                                  ),
                                ),
                                Text(
                                  tr('Fee voucher {0}', [v.voucherNo]),
                                  style: text.bodySmall,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.all(18),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  monthLabel(v.period),
                                  style: text.headlineSmall,
                                ),
                              ),
                              StatusChip(v.status),
                            ],
                          ),
                          const SizedBox(height: 16),
                          Row(
                            children: [
                              Expanded(
                                child: LabelValue(tr('Student'), v.studentName),
                              ),
                              Expanded(
                                child: LabelValue(
                                  tr('Admission no.'),
                                  v.admissionNo,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          Row(
                            children: [
                              Expanded(
                                child: LabelValue(
                                  tr('Due date'),
                                  dateLabel(v.dueDate),
                                ),
                              ),
                              Expanded(
                                child: LabelValue(
                                  tr('Child'),
                                  v.siblingPosition == 1
                                      ? tr('Eldest')
                                      : ordinal(v.siblingPosition),
                                ),
                              ),
                            ],
                          ),
                          const _Dashed(),
                          for (final l in v.lines)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 6),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  if (l.isDiscount)
                                    const Padding(
                                      padding: EdgeInsetsDirectional.only(
                                        end: 8,
                                        top: 1,),
                                      child: Icon(
                                        Icons.local_offer_rounded,
                                        size: 16,
                                        color: AppColors.success,
                                      ),
                                    ),
                                  Expanded(
                                    child: Text(
                                      l.description,
                                      style: TextStyle(
                                        color: l.isDiscount
                                            ? AppColors.success
                                            : AppColors.ink2,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Text(
                                    money(l.amountMinor),
                                    style: TextStyle(
                                      color: l.isDiscount
                                          ? AppColors.success
                                          : AppColors.ink,
                                      fontWeight: FontWeight.w700,
                                      fontFeatures: tabular,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          const _Dashed(),
                          _row(
                            context,
                            tr('Total'),
                            money(v.totalMinor),
                            big: true,
                          ),
                          if (v.paidMinor > 0) ...[
                            _row(context, tr('Paid'), money(-v.paidMinor)),
                            _row(
                              context,
                              tr('Balance due'),
                              money(v.outstandingMinor),
                              big: true,
                            ),
                          ],
                          if (saved > 0) ...[
                            const SizedBox(height: 12),
                            Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: AppColors.successSoft,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Row(
                                children: [
                                  const Icon(
                                    Icons.savings_rounded,
                                    color: AppColors.success,
                                    size: 20,
                                  ),
                                  const SizedBox(width: 10),
                                  Text(
                                    tr('You save {0} this month', [money(saved)]),
                                    style: const TextStyle(
                                      color: AppColors.success,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              if (open) ...[
                const SizedBox(height: 18),
                FilledButton(
                  onPressed: () => _pay(context, v, reload),
                  child: Text(tr('Pay {0}', [money(v.outstandingMinor)])),
                ),
                const SizedBox(height: 18),
                Surface(
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(6),
                        decoration: BoxDecoration(
                          border: Border.all(color: AppColors.line, width: 1.5),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: _QrImage(load: () => repo.invoiceQr(v.id)),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              tr('Paying somewhere else?'),
                              style: TextStyle(
                                fontWeight: FontWeight.w800,
                                color: AppColors.ink,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              tr('Show this code at the bank, scan it from another phone, or quote voucher {0} at the school office.', [v.voucherNo]),
                              style: text.bodySmall,
                            ),
                          ],
                        ),
                      ),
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

  Widget _row(
    BuildContext context,
    String label,
    String value, {
    bool big = false,
  }) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: TextStyle(
              fontWeight: big ? FontWeight.w800 : FontWeight.w600,
              color: AppColors.ink,
              fontSize: big ? 17 : 14.5,
            ),
          ),
        ),
        Text(
          value,
          style: TextStyle(
            fontWeight: big ? FontWeight.w800 : FontWeight.w600,
            color: AppColors.ink,
            fontSize: big ? 20 : 14.5,
            fontFeatures: tabular,
          ),
        ),
      ],
    ),
  );

  Future<void> _pay(
    BuildContext context,
    InvoiceDetail v,
    Future<void> Function() reload,
  ) async {
    try {
      final payment = await AppScope.of(context).repo
          .payAll(invoiceIds: [v.id]);
      if (!context.mounted) return;
      final paid = await showPaySheet(
        context,
        payment,
        title: tr('Pay {0} voucher', [monthLabel(v.period)]),
      );
      if (paid && context.mounted) {
        showSnack(context, tr('Payment received. Thank you!'));
        await reload();
      }
    } catch (e) {
      if (context.mounted) showSnack(context, errorText(e), error: true);
    }
  }
}

/// Receipt-style dashed separator.
class _Dashed extends StatelessWidget {
  const _Dashed();

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 14),
    child: LayoutBuilder(
      builder: (context, c) => Row(
        children: List.generate(
          (c.maxWidth / 9).floor(),
          (_) => Container(
            width: 5,
            height: 1.5,
            margin: const EdgeInsetsDirectional.only(end: 4),
            color: AppColors.line,
          ),
        ),
      ),
    ),
  );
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
    width: 104,
    height: 104,
    child: FutureBuilder<Uint8List>(
      future: _future,
      builder: (context, snap) {
        if (snap.hasData) {
          return Image.memory(
            snap.data!,
            filterQuality: FilterQuality.none,
            semanticLabel: tr('Payment QR code'),
          );
        }
        if (snap.hasError) {
          return const Icon(Icons.qr_code_2, size: 60, color: AppColors.muted);
        }
        return const Center(child: CircularProgressIndicator(strokeWidth: 2));
      },
    ),
  );
}
