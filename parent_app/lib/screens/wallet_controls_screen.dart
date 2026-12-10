import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../api/models.dart';
import '../app.dart';
import '../util/format.dart';
import '../widgets/common.dart';
import '../ui/kit.dart';
import '../ui/tokens.dart';
import 'help_screen.dart';
import '../l10n/l10n.dart';

/// Parent controls for the canteen wallet: daily limit, PIN, blocked categories and items.
class WalletControlsScreen extends StatefulWidget {
  const WalletControlsScreen({
    super.key,
    required this.child,
    required this.wallet,
  });
  final Child child;
  final Wallet wallet;

  @override
  State<WalletControlsScreen> createState() => _WalletControlsScreenState();
}

class _WalletControlsScreenState extends State<WalletControlsScreen> {
  late bool _limitOn = widget.wallet.dailyLimitMinor != null;
  late final _limit = TextEditingController(
    text: widget.wallet.dailyLimitMinor == null
        ? '300'
        : (widget.wallet.dailyLimitMinor! ~/ 100).toString(),
  );
  late bool _pinOn = widget.wallet.pinSet;
  final _pin = TextEditingController();
  late final _threshold = TextEditingController(
    text: widget.wallet.pinThresholdMinor == null
        ? '200'
        : (widget.wallet.pinThresholdMinor! ~/ 100).toString(),
  );
  late final Set<String> _blockedCats = {...widget.wallet.blockedCategories};
  late final Set<String> _blockedItems = {...widget.wallet.blockedItemIds};
  late final Future<List<CanteenItem>> _items = AppScope.of(context).repo
      .canteenItems();
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _limit.dispose();
    _pin.dispose();
    _threshold.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final changes = <String, Object?>{
      'blockedCategories': _blockedCats.toList(),
      'blockedItemIds': _blockedItems.toList(),
    };
    if (_limitOn) {
      final v = parseRupees(_limit.text);
      if (v == null || v <= 0) {
        return setState(() => _error = tr('Enter a daily limit in rupees'));
      }
      changes['dailyLimitMinor'] = v;
    } else {
      changes['dailyLimitMinor'] = null;
    }
    if (_pinOn) {
      final t = parseRupees(_threshold.text);
      if (t == null) {
        return setState(
          () => _error = tr('Enter the amount above which the PIN is needed'),
        );
      }
      changes['pinThresholdMinor'] = t;
      if (_pin.text.isNotEmpty) {
        if (!RegExp(r'^\d{4,6}$').hasMatch(_pin.text)) {
          return setState(() => _error = tr('PIN must be 4 to 6 digits'));
        }
        changes['pin'] = _pin.text;
      } else if (!widget.wallet.pinSet) {
        return setState(
          () => _error = tr('Choose a PIN for {0}', [widget.child.firstName]),
        );
      }
    } else if (widget.wallet.pinSet) {
      changes['pin'] = null;
      changes['pinThresholdMinor'] = null;
    }

    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await AppScope.of(context).repo
          .updateWalletControls(widget.child.id, changes);
      if (!mounted) return;
      showSnack(context, tr('Canteen rules saved.'));
      Navigator.pop(context);
    } catch (e) {
      if (mounted) setState(() => _error = errorText(e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final digits = [FilteringTextInputFormatter.digitsOnly];
    return Scaffold(
      appBar: AppBar(
        title: Text(tr('{0}\'s canteen rules', [widget.child.firstName])),
        actions: const [HelpButton('canteen')],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(Gap.page, 4, Gap.page, 100),
        children: [
          Padding(
            padding: const EdgeInsetsDirectional.only(bottom: 16, start: 4),
            child: Text(
              tr('You decide what {0} can buy. The canteen checks these on every sale.', [widget.child.firstName]),
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(_error!, style: const TextStyle(color: kBad)),
            ),
          Surface(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Column(
              children: [
                SwitchListTile(
                  secondary: const IconBadge(
                    Icons.speed_rounded,
                    color: Color(0xFF0EA5E9),
                    size: 42,
                  ),
                  title: Text(tr('Daily spending limit')),
                  subtitle: Text(
                    tr('Purchases stop once the limit for the day is reached'),
                  ),
                  value: _limitOn,
                  onChanged: (v) => setState(() => _limitOn = v),
                ),
                if (_limitOn)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                    child: TextField(
                      // Emails, passwords, phone numbers and amounts read left to right, even in Urdu.
                      textDirection: TextDirection.ltr,
                      textAlign: latinAlign,
                      controller: _limit,
                      inputFormatters: digits,
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(
                        labelText: tr('Limit per day'),
                        prefixText: 'Rs ',
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Surface(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Column(
              children: [
                SwitchListTile(
                  secondary: const IconBadge(
                    Icons.pin_rounded,
                    color: Color(0xFF6366F1),
                    size: 42,
                  ),
                  title: Text(tr('PIN for bigger purchases')),
                  subtitle: Text(
                    tr('{0} types the PIN at the counter', [widget.child.firstName]),
                  ),
                  value: _pinOn,
                  onChanged: (v) => setState(() => _pinOn = v),
                ),
                if (_pinOn)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                    child: Row(
                      children: [
                        Expanded(
                          child: TextField(
                            textDirection: TextDirection.ltr,
                            textAlign: latinAlign,
                            controller: _threshold,
                            inputFormatters: digits,
                            keyboardType: TextInputType.number,
                            decoration: InputDecoration(
                              labelText: tr('Above'),
                              prefixText: 'Rs ',
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: TextField(
                            textDirection: TextDirection.ltr,
                            textAlign: latinAlign,
                            controller: _pin,
                            inputFormatters: [
                              ...digits,
                              LengthLimitingTextInputFormatter(6),
                            ],
                            keyboardType: TextInputType.number,
                            obscureText: true,
                            decoration: InputDecoration(
                              labelText: widget.wallet.pinSet
                                  ? tr('New PIN (optional)')
                                  : tr('PIN (4–6 digits)'),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          if (widget.child.allergies.isNotEmpty) ...[
            const SizedBox(height: 12),
            Surface(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: ListTile(
                leading: const IconBadge(
                  Icons.health_and_safety_rounded,
                  color: AppColors.danger,
                  size: 42,
                ),
                title: Text(
                  tr('Allergy protection: {0}', [widget.child.allergies.join(', ')]),
                ),
                subtitle: Text(
                  tr('Items containing these are always refused. The school office can update allergies.'),
                ),
              ),
            ),
          ],
          SectionHeader(tr('Block items')),
          FutureBuilder<List<CanteenItem>>(
            future: _items,
            builder: (context, snap) {
              if (snap.hasError) {
                return Text(
                  errorText(snap.error!),
                  style: const TextStyle(color: kBad),
                );
              }
              if (!snap.hasData) {
                return const Center(
                  child: Padding(
                    padding: EdgeInsets.all(16),
                    child: CircularProgressIndicator(),
                  ),
                );
              }
              final byCat = <String, List<CanteenItem>>{};
              for (final i in snap.data!) {
                byCat.putIfAbsent(i.category, () => []).add(i);
              }
              return Surface(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Column(
                  children: [
                    for (final entry in byCat.entries) ...[
                      CheckboxListTile(
                        title: Text(
                          categoryLabel(entry.key),
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        subtitle: Text(
                          _blockedCats.contains(entry.key)
                              ? tr('Whole category blocked')
                              : plural(entry.value.length, '{0} item', '{0} items'),
                        ),
                        value: _blockedCats.contains(entry.key),
                        activeColor: kBad,
                        onChanged: (v) => setState(
                          () => v!
                              ? _blockedCats.add(entry.key)
                              : _blockedCats.remove(entry.key),
                        ),
                      ),
                      if (!_blockedCats.contains(entry.key))
                        for (final item in entry.value)
                          CheckboxListTile(
                            contentPadding: const EdgeInsetsDirectional.only(
                              start: 40,
                              end: 16,),
                            dense: true,
                            title: Text(item.name),
                            subtitle: Text(
                              [
                                money(item.priceMinor),
                                if (item.allergens.isNotEmpty)
                                  'contains ${item.allergens.join(', ')}',
                              ].join(' · '),
                            ),
                            value: _blockedItems.contains(item.id),
                            activeColor: kBad,
                            onChanged: (v) => setState(
                              () => v!
                                  ? _blockedItems.add(item.id)
                                  : _blockedItems.remove(item.id),
                            ),
                          ),
                      if (entry.key != byCat.keys.last) const Divider(),
                    ],
                  ],
                ),
              );
            },
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: FilledButton(
            onPressed: _saving ? null : _save,
            child: _saving
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2.5),
                  )
                : Text(tr('Save rules')),
          ),
        ),
      ),
    );
  }
}
