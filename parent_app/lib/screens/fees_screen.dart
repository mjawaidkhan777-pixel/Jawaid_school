import 'package:material_ui/material_ui.dart';

import '../api/models.dart';
import '../app.dart';
import '../ui/kit.dart';
import '../ui/tokens.dart';
import '../util/format.dart';
import '../widgets/common.dart';
import 'flows.dart';
import 'home_shell.dart';
import 'voucher_screen.dart';
import 'help_screen.dart';
import '../l10n/l10n.dart';

class FeesScreen extends StatelessWidget {
  const FeesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final repo = AppScope.of(context).repo;
    return Scaffold(
      appBar: AppBar(
        title: Text(tr('Fees')),
        actions: const [HelpButton('pay-fees')],
      ),
      body: AsyncView<(InvoiceSummary, List<Child>)>(
        load: () async => (await repo.invoices(), await repo.children()),
        builder: (context, data, reload) {
          final (fees, children) = data;
          final byMonth = <String, List<Invoice>>{};
          for (final i in fees.invoices) {
            byMonth.putIfAbsent(i.period, () => []).add(i);
          }
          return ListView(
            padding: const EdgeInsets.fromLTRB(Gap.page, 4, Gap.page, Gap.xxl),
            children: [
              _PayAllCard(fees: fees, onPaid: reload),
              if (fees.invoices.isEmpty)
                Padding(
                  padding: EdgeInsets.only(top: 24),
                  child: EmptyState(
                    icon: Icons.receipt_long_rounded,
                    title: tr('No vouchers yet'),
                    message:
                        tr('Fee vouchers appear here at the start of each month.'),
                  ),
                ),
              for (final entry in byMonth.entries) ...[
                SectionHeader(monthLabel(entry.key)),
                Surface(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Column(
                    children: [
                      for (final (index, inv) in entry.value.indexed) ...[
                        if (index > 0) const Divider(indent: 76, endIndent: 16),
                        _InvoiceTile(
                          invoice: inv,
                          children: children,
                          onChanged: reload,
                        ),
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
    final paid = await payAllFlow(
      context,
      onLoading: (v) {
        if (mounted) setState(() => _busy = v);
      },
    );
    if (!mounted) return;
    if (paid) {
      context.findAncestorStateOfType<HomeShellState>()?.refreshAll();
      await widget.onPaid();
    }
  }

  @override
  Widget build(BuildContext context) {
    final f = widget.fees;
    final brand = Theme.of(context).colorScheme.primary;
    final text = Theme.of(context).textTheme;
    if (f.outstandingMinor <= 0) {
      return Surface(
        child: Row(
          children: [
            IconBadge(
              Icons.verified_rounded,
              color: AppColors.success,
              size: 52,
            ),
            SizedBox(width: 14),
            Expanded(
              child: Text(
                tr('Nothing to pay. All vouchers are paid.'),
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  color: AppColors.ink,
                ),
              ),
            ),
          ],
        ),
      );
    }
    final saved = f.open.fold<int>(0, (t, i) => t + i.siblingDiscountMinor);
    return Surface(
      padding: const EdgeInsets.all(20),
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [shade(brand, 0.03), shade(brand, -0.14)],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            tr('Total due'),
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.8),
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            money(f.outstandingMinor),
            style: text.displaySmall?.copyWith(
              color: Colors.white,
              fontFeatures: tabular,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            [plural(f.open.length, '{0} voucher', '{0} vouchers'), if (f.nextDueDate != null) tr('due {0}', [dateLabel(f.nextDueDate!)])].join(' · '),
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.8),
              fontWeight: FontWeight.w500,
            ),
          ),
          if (saved > 0) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                const Icon(
                  Icons.savings_rounded,
                  color: AppColors.gold,
                  size: 20,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    tr('Sibling discount saves you {0}', [money(saved)]),
                    style: const TextStyle(
                      color: AppColors.gold,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(height: 18),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Colors.white,
              foregroundColor: brand,
            ),
            onPressed: _busy ? null : _payAll,
            child: _busy
                ? SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.5,
                      color: brand,
                    ),
                  )
                : Text(tr('Pay all in one payment')),
          ),
        ],
      ),
    );
  }
}

class _InvoiceTile extends StatelessWidget {
  const _InvoiceTile({
    required this.invoice,
    required this.children,
    required this.onChanged,
  });
  final Invoice invoice;
  final List<Child> children;
  final Future<void> Function() onChanged;

  @override
  Widget build(BuildContext context) {
    final i = invoice;
    final child = children.where((c) => c.id == i.studentId).firstOrNull;
    final note = i.siblingDiscountMinor > 0
        ? tr('{0} child · saves {1}', [ordinal(i.siblingPosition), money(i.siblingDiscountMinor)])
        : (i.siblingPosition == 1 && children.length > 1
              ? tr('Eldest · full fee')
              : tr('Voucher {0}', [i.voucherNo]));
    return InkWell(
      onTap: () async {
        await Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => VoucherScreen(
              invoiceId: i.id,
              color: kidColor(children, i.studentId),
            ),
          ),
        );
        await onChanged();
      },
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
        child: Row(
          children: [
            KidAvatar(
              initials:
                  child?.initials ??
                  i.studentName
                      .split(' ')
                      .map((p) => p.isEmpty ? '' : p[0])
                      .take(2)
                      .join(),
              color: kidColor(children, i.studentId),
              photoPath: child?.photoPath,
              size: 46,
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    i.studentName,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    note,
                    style: TextStyle(
                      color: i.siblingDiscountMinor > 0
                          ? AppColors.success
                          : AppColors.muted,
                      fontWeight: FontWeight.w600,
                      fontSize: 13,
                    ),
                  ),
                ],
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  money(i.totalMinor),
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 15.5,
                    color: AppColors.ink,
                    fontFeatures: tabular,
                  ),
                ),
                const SizedBox(height: 6),
                StatusChip(i.status),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
