import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../api/models.dart';
import '../app.dart';
import '../util/format.dart';
import '../widgets/common.dart';
import '../ui/tokens.dart';
import '../l10n/l10n.dart';

/// Bottom sheet that completes a payment (pay-all or wallet top-up).
/// Opens the gateway's checkout and waits for the server to confirm. Returns true when paid.
Future<bool> showPaySheet(
  BuildContext context,
  PendingPayment payment, {
  required String title,
}) async {
  final paid = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => _PaySheet(payment: payment, title: title),
  );
  return paid ?? false;
}

class _PaySheet extends StatefulWidget {
  const _PaySheet({required this.payment, required this.title});
  final PendingPayment payment;
  final String title;

  @override
  State<_PaySheet> createState() => _PaySheetState();
}

class _PaySheetState extends State<_PaySheet> {
  bool _busy = false;
  bool _waiting = false;
  String? _error;
  Timer? _poll;

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }

  Future<void> _openCheckout() async {
    final url = widget.payment.checkoutUrl;
    if (url == null) return;
    final ok = await launchUrl(
      Uri.parse(url),
      mode: LaunchMode.externalApplication,
    );
    if (!ok) {
      setState(() => _error = tr('Could not open the payment page.'));
      return;
    }
    // Check every few seconds whether the gateway has confirmed the payment.
    setState(() => _waiting = true);
    _poll?.cancel();
    _poll = Timer.periodic(const Duration(seconds: 4), (_) => _check());
  }

  Future<void> _check() async {
    try {
      final status = await AppScope.of(context).repo
          .paymentStatus(widget.payment.reference);
      if (status == 'completed' && mounted) {
        _poll?.cancel();
        Navigator.pop(context, true);
      }
    } catch (_) {
      // Keep waiting; network blips are expected on mobile.
    }
  }

  Future<void> _simulate() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await AppScope.of(context).repo.simulatePayment(widget.payment.reference);
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) setState(() => _error = errorText(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.payment;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(widget.title, style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
              decoration: BoxDecoration(
                color: tint(Theme.of(context).colorScheme.primary, 0.07),
                borderRadius: BorderRadius.circular(Radii.tile),
              ),
              child: Column(
                children: [
                  Text(
                    tr('Amount to pay'),
                    style: Theme.of(context).textTheme.labelMedium,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    money(p.amountMinor),
                    style: Theme.of(context).textTheme.displaySmall
                        ?.copyWith(fontFeatures: tabular),
                  ),
                  if (p.voucherCount != null)
                    Text(
                      plural(p.voucherCount!, '{0} voucher', '{0} vouchers'),
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  const SizedBox(height: 10),
                  SelectableText(
                    tr('Ref. {0}', [p.reference]),
                    style: const TextStyle(
                      color: kMuted,
                      fontWeight: FontWeight.w600,
                      fontSize: 12.5,
                      letterSpacing: 0.5,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  Icons.verified_user_rounded,
                  size: 16,
                  color: AppColors.success,
                ),
                SizedBox(width: 6),
                Flexible(
                  child: Text(
                    tr('Secure payment · receipt sent to your alerts'),
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: AppColors.muted,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            if (_error != null) ...[
              Text(_error!, style: const TextStyle(color: kBad)),
              const SizedBox(height: 12),
            ],
            if (p.checkoutUrl != null) ...[
              FilledButton.icon(
                onPressed: _openCheckout,
                icon: const Icon(Icons.lock_rounded),
                label: Text(tr('Pay now')),
              ),
              const SizedBox(height: 8),
              Text(
                tr('JazzCash · Easypaisa · Raast · bank card'),
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: AppColors.muted,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
              if (_waiting) ...[
                const SizedBox(height: 14),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                    SizedBox(width: 10),
                    Text(tr('Waiting for the payment to be confirmed…')),
                  ],
                ),
              ],
            ],
            if (p.demoPayments) ...[
              const SizedBox(height: 10),
              OutlinedButton.icon(
                onPressed: _busy ? null : _simulate,
                icon: const Icon(Icons.science_outlined),
                label: Text(tr('Demo: mark as paid')),
              ),
              const SizedBox(height: 6),
              Text(
                tr('Demo mode only. Real payments go through the payment provider.'),
                textAlign: TextAlign.center,
                style: TextStyle(color: kMuted, fontSize: 12),
              ),
            ],
            const SizedBox(height: 6),
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(tr('Pay later')),
            ),
          ],
        ),
      ),
    );
  }
}
