import 'package:material_ui/material_ui.dart';

import '../api/models.dart';
import '../app.dart';
import '../ui/kit.dart';
import '../ui/tokens.dart';
import '../util/format.dart';
import '../widgets/common.dart';
import 'pay_sheet.dart';
import '../l10n/l10n.dart';

/// Today's status of a child in plain words, with a colour.
({String label, Tone tone, IconData icon}) todayStatus(Child c) {
  final t = c.lastScanAt == null ? '' : timeLabel(c.lastScanAt!);
  return switch (c.lastScanKind) {
    'gate_in' => (
      label: tr('In school since {0}', [t]),
      tone: Tone.success,
      icon: Icons.check_circle_rounded,
    ),
    'gate_out' => (
      label: tr('Left school at {0}', [t]),
      tone: Tone.info,
      icon: Icons.logout_rounded,
    ),
    'bus_board' => (
      label: tr('On the bus since {0}', [t]),
      tone: Tone.warning,
      icon: Icons.directions_bus_rounded,
    ),
    'bus_alight' => (
      label: tr('Off the bus at {0}', [t]),
      tone: Tone.success,
      icon: Icons.directions_bus_rounded,
    ),
    null => (
      label: tr('Not arrived yet'),
      tone: Tone.neutral,
      icon: Icons.schedule_rounded,
    ),
    final k => (
      label: '${scanText[k] ?? k} · $t',
      tone: Tone.info,
      icon: Icons.place_rounded,
    ),
  };
}

/// Each child's colour, by birth order (eldest first, as the server sends them).
Color kidColor(List<Child> all, String childId) {
  final i = all.indexWhere((c) => c.id == childId);
  return AppColors.kid(i < 0 ? 0 : i);
}

/// "Which child?" sheet. Skipped when there is only one child.
Future<Child?> pickChild(
  BuildContext context,
  List<Child> children, {
  required String title,
}) async {
  if (children.isEmpty) return null;
  if (children.length == 1) return children.first;
  return showModalBottomSheet<Child>(
    context: context,
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(title, style: Theme.of(ctx).textTheme.titleLarge),
            const SizedBox(height: 12),
            for (final (i, c) in children.indexed)
              ListTile(
                contentPadding: const EdgeInsets.symmetric(vertical: 4),
                leading: KidAvatar(
                  initials: c.initials,
                  color: AppColors.kid(i),
                  photoPath: c.photoPath,
                  size: 46,
                ),
                title: Text(
                  c.name,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: Text(c.className ?? ''),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => Navigator.pop(ctx, c),
              ),
          ],
        ),
      ),
    ),
  );
}

/// Pay every open voucher in one payment. Returns true when paid.
///
/// [onLoading] is told while the payment is being created, so the button
/// that started it can show a spinner (but not while the sheet is open).
Future<bool> payAllFlow(
  BuildContext context, {
  ValueChanged<bool>? onLoading,
}) async {
  try {
    onLoading?.call(true);
    final repo = AppScope.of(context).repo;
    final payment = await repo.payAll().whenComplete(
      () => onLoading?.call(false),
    );
    if (!context.mounted) return false;
    final paid = await showPaySheet(context, payment, title: tr('Pay all fees'));
    if (paid && context.mounted) {
      showSnack(context, tr('Payment received. Thank you!'));
    }
    return paid;
  } catch (e) {
    if (context.mounted) showSnack(context, errorText(e), error: true);
    return false;
  }
}

/// Add money to a child's canteen wallet. Returns true when paid.
Future<bool> topUpFlow(BuildContext context, Child child) async {
  final amount = await showModalBottomSheet<int>(
    context: context,
    isScrollControlled: true,
    builder: (_) => TopUpAmountSheet(child: child),
  );
  if (amount == null || !context.mounted) return false;
  try {
    final payment = await AppScope.of(context).repo
        .startTopup(child.id, amount);
    if (!context.mounted) return false;
    final paid = await showPaySheet(
      context,
      payment,
      title: tr('Top up {0}\'s wallet', [child.firstName]),
    );
    if (paid && context.mounted) {
      showSnack(
        context,
        tr('{0} added to {1}\'s wallet.', [money(amount), child.firstName]),
      );
    }
    return paid;
  } catch (e) {
    if (context.mounted) showSnack(context, errorText(e), error: true);
    return false;
  }
}

/// Block a lost card straight away. Returns true when blocked.
Future<bool> blockCardFlow(BuildContext context, Child child) async {
  if (child.activeCardId == null) {
    showSnack(
      context,
      tr('{0} has no active card. The school office can print a new one.', [child.firstName]),
      error: true,
    );
    return false;
  }
  final ok = await confirm(
    context,
    title: tr('Block {0}\'s card?', [child.firstName]),
    message:
        tr('The card stops working straight away at the gate, on the bus and in the canteen. The school office will print a new one.'),
    action: tr('Block card'),
    destructive: true,
  );
  if (!ok || !context.mounted) return false;
  try {
    await AppScope.of(context).repo
        .blockCard(child.activeCardId!, 'reported lost by parent');
    if (context.mounted) {
      showSnack(
        context,
        tr('Card blocked. Please ask the school office for a new one.'),
      );
    }
    return true;
  } catch (e) {
    if (context.mounted) showSnack(context, errorText(e), error: true);
    return false;
  }
}

class TopUpAmountSheet extends StatefulWidget {
  const TopUpAmountSheet({super.key, required this.child});
  final Child child;

  @override
  State<TopUpAmountSheet> createState() => _TopUpAmountSheetState();
}

class _TopUpAmountSheetState extends State<TopUpAmountSheet> {
  final _ctrl = TextEditingController();
  String? _error;
  int? _selected = 100000;
  static const _presets = [
    50000,
    100000,
    200000,
    500000,
  ]; // Rs 500, 1,000, 2,000, 5,000

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  int? get _amount =>
      _ctrl.text.trim().isNotEmpty ? parseRupees(_ctrl.text) : _selected;

  void _submit() {
    final minor = _amount;
    if (minor == null || minor < 10000 || minor > 10000000) {
      setState(() => _error = tr('Enter an amount between Rs 100 and Rs 100,000'));
      return;
    }
    Navigator.pop(context, minor);
  }

  @override
  Widget build(BuildContext context) {
    final brand = Theme.of(context).colorScheme.primary;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        0,
        20,
        20 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            tr('Top up {0}\'s wallet', [widget.child.firstName]),
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 4),
          Text(
            tr('Choose an amount'),
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 16),
          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            childAspectRatio: 2.8,
            children: [
              for (final p in _presets)
                _AmountTile(
                  label: money(p),
                  selected: _selected == p && _ctrl.text.isEmpty,
                  brand: brand,
                  onTap: () => setState(() {
                    _selected = p;
                    _ctrl.clear();
                    _error = null;
                  }),
                ),
            ],
          ),
          const SizedBox(height: 14),
          TextField(
            // Emails, passwords, phone numbers and amounts read left to right, even in Urdu.
            textDirection: TextDirection.ltr,
            textAlign: latinAlign,
            controller: _ctrl,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(
              labelText: tr('Other amount'),
              prefixText: 'Rs  ',
              errorText: _error,
            ),
            onChanged: (_) => setState(() => _error = null),
            onSubmitted: (_) => _submit(),
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: _submit,
            child: Text(
              _amount == null ? tr('Continue') : tr('Continue with {0}', [money(_amount!)]),
            ),
          ),
        ],
      ),
    );
  }
}

class _AmountTile extends StatelessWidget {
  const _AmountTile({
    required this.label,
    required this.selected,
    required this.brand,
    required this.onTap,
  });
  final String label;
  final bool selected;
  final Color brand;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: selected ? tint(brand, 0.1) : const Color(0xFFF8FAFC),
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(Radii.button),
      side: BorderSide(
        color: selected ? brand : AppColors.line,
        width: selected ? 2 : 1.5,
      ),
    ),
    child: InkWell(
      borderRadius: BorderRadius.circular(Radii.button),
      onTap: onTap,
      child: Center(
        child: Text(
          label,
          style: TextStyle(
            fontWeight: FontWeight.w800,
            fontSize: 16,
            color: selected ? brand : AppColors.ink,
          ),
        ),
      ),
    ),
  );
}
