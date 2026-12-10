import 'package:material_ui/material_ui.dart';

import '../app.dart';
import '../core/format.dart';
import '../core/models.dart';
import '../widgets/card_input.dart';
import '../widgets/common.dart';
import 'help_screen.dart';

class PosScreen extends StatefulWidget {
  const PosScreen({super.key});

  @override
  State<PosScreen> createState() => _PosScreenState();
}

class _PosScreenState extends State<PosScreen> {
  final Map<PosItem, int> _cart = {};
  String? _category;

  int get _total => _cart.entries.fold(0, (s, e) => s + e.key.priceMinor * e.value);
  int get _count => _cart.values.fold(0, (s, q) => s + q);

  void _add(PosItem i, [int by = 1]) => setState(() {
        final q = (_cart[i] ?? 0) + by;
        if (q <= 0) {
          _cart.remove(i);
        } else {
          _cart[i] = q;
        }
      });

  Future<void> _charge() async {
    final done = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _ChargeSheet(cart: Map.of(_cart), total: _total),
    );
    if (done == true) setState(_cart.clear);
  }

  @override
  Widget build(BuildContext context) {
    final st = AppScope.of(context).station;
    final cats = {for (final i in st.items) i.category}.toList();
    final shown = st.items.where((i) => _category == null || i.category == _category).toList();

    final menu = Column(children: [
      SizedBox(
        height: 56,
        child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.fromLTRB(12, 10, 12, 6), children: [
          Padding(padding: const EdgeInsets.only(right: 6), child: ChoiceChip(label: const Text('All'), selected: _category == null, onSelected: (_) => setState(() => _category = null))),
          for (final c in cats)
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: ChoiceChip(label: Text(categoryLabel(c)), selected: _category == c, onSelected: (_) => setState(() => _category = c)),
            ),
        ]),
      ),
      Expanded(
        child: st.items.isEmpty
            ? const Center(child: Text('No menu on this device yet. Connect to the internet to download it.', textAlign: TextAlign.center))
            : GridView.extent(
                maxCrossAxisExtent: 180,
                childAspectRatio: 1.35,
                padding: const EdgeInsets.all(12),
                mainAxisSpacing: 10,
                crossAxisSpacing: 10,
                children: [
                  for (final i in shown)
                    Card(
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: () => _add(i),
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(i.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                            const Spacer(),
                            Row(children: [
                              Text(money(i.priceMinor), style: const TextStyle(color: accent, fontWeight: FontWeight.w800)),
                              const Spacer(),
                              if (_cart[i] != null)
                                CircleAvatar(radius: 12, backgroundColor: accent, child: Text('${_cart[i]}', style: const TextStyle(color: Colors.white, fontSize: 12))),
                            ]),
                            if (i.allergens.isNotEmpty) Text('Contains ${i.allergens.join(', ')}', style: const TextStyle(fontSize: 11, color: badRed)),
                          ]),
                        ),
                      ),
                    ),
                ],
              ),
      ),
    ]);

    final cart = Container(
      color: Colors.white,
      padding: const EdgeInsets.all(12),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 180),
          child: ListView(shrinkWrap: true, children: [
            for (final e in _cart.entries)
              Row(children: [
                Expanded(child: Text(e.key.name)),
                IconButton(tooltip: 'Remove one ${e.key.name}', icon: const Icon(Icons.remove_circle_outline), onPressed: () => _add(e.key, -1)),
                Text('${e.value}'),
                IconButton(tooltip: 'Add one ${e.key.name}', icon: const Icon(Icons.add_circle_outline), onPressed: () => _add(e.key)),
                SizedBox(width: 80, child: Text(money(e.key.priceMinor * e.value), textAlign: TextAlign.right)),
              ]),
          ]),
        ),
        Row(children: [
          if (_cart.isNotEmpty) TextButton(onPressed: () => setState(_cart.clear), child: const Text('Clear')),
          const Spacer(),
          Text(_count == 0 ? 'Tap items to add them' : '$_count item${_count == 1 ? '' : 's'}', style: const TextStyle(color: Colors.black54)),
        ]),
        const SizedBox(height: 6),
        FilledButton.icon(
          onPressed: _cart.isEmpty ? null : _charge,
          icon: const Icon(Icons.qr_code_scanner),
          label: Text(_cart.isEmpty ? 'Charge' : 'Charge ${money(_total)}', style: const TextStyle(fontSize: 18)),
        ),
      ]),
    );

    return Scaffold(
      appBar: AppBar(title: const Text('Canteen till'), actions: const [HelpButton('canteen-till')]),
      body: Column(children: [
        const StatusStrip(),
        Expanded(
          child: LayoutBuilder(
            builder: (context, c) => c.maxWidth > 760
                ? Row(children: [
                    Expanded(child: menu),
                    SizedBox(width: 360, child: Column(children: [const Spacer(), cart])),
                  ])
                : Column(children: [Expanded(child: menu), const Divider(height: 1), cart]),
          ),
        ),
      ]),
    );
  }
}

/// Takes the card, asks for the PIN if the parent set one, and shows the result.
class _ChargeSheet extends StatefulWidget {
  const _ChargeSheet({required this.cart, required this.total});
  final Map<PosItem, int> cart;
  final int total;

  @override
  State<_ChargeSheet> createState() => _ChargeSheetState();
}

class _ChargeSheetState extends State<_ChargeSheet> {
  late String _txnId;
  bool _busy = false;
  SaleResult? _result;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _txnId = 'pos-${AppScope.of(context).station.newId()}';
  }

  Future<void> _card(String token, {String? pin}) async {
    setState(() => _busy = true);
    final st = AppScope.of(context).station;
    final r = await st.sell(token, widget.cart, clientTxnId: _txnId, pin: pin);
    if (!mounted) return;
    if (r.needsPin) {
      setState(() => _busy = false);
      final p = await _askPin(r.code == 'pin_incorrect');
      if (p != null && p.isNotEmpty && mounted) return _card(token, pin: p);
    }
    if (r.outcome == Outcome.refused && r.code != 'pin_required' && r.code != 'pin_incorrect') {
      // A refused sale can be retried with another card; give it a new id.
      _txnId = 'pos-${st.newId()}';
    }
    setState(() {
      _busy = false;
      _result = r;
    });
  }

  Future<String?> _askPin(bool wrong) {
    final c = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(wrong ? 'Wrong PIN, try again' : 'Student PIN'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          const Text("This amount needs the student's PIN (set by the parent). Let the child type it."),
          const SizedBox(height: 12),
          TextField(
            controller: c,
            autofocus: true,
            obscureText: true,
            keyboardType: TextInputType.number,
            maxLength: 6,
            decoration: const InputDecoration(labelText: 'PIN'),
            onSubmitted: (v) => Navigator.pop(ctx, v),
          ),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, c.text), child: const Text('OK')),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final r = _result;
    final success = r != null && r.outcome != Outcome.refused;
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + MediaQuery.of(context).viewInsets.bottom),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('Charge ${money(widget.total)}', style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
        Text([for (final e in widget.cart.entries) '${e.value} × ${e.key.name}'].join(', '), style: const TextStyle(color: Colors.black54)),
        const SizedBox(height: 16),
        if (r != null) ...[
          ResultPanel(
            outcome: r.outcome == Outcome.duplicate ? Outcome.ok : r.outcome,
            compact: true,
            title: success ? (r.name ?? '') : (r.message ?? 'Refused'),
            lines: [
              if (r.outcome == Outcome.ok || r.outcome == Outcome.duplicate) 'Paid ${money(r.totalMinor)}${r.balanceAfterMinor != null ? ' · balance ${money(r.balanceAfterMinor!)}' : ''}',
              if (r.outcome == Outcome.duplicate) 'This sale was already recorded',
              if (r.outcome == Outcome.savedOffline) '${money(r.totalMinor)} saved · balance is checked when back online',
              if (!success && r.name != null) r.name!,
            ],
          ),
          const SizedBox(height: 12),
        ],
        if (success)
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Next customer'))
        else ...[
          if (_busy) const LinearProgressIndicator(),
          const SizedBox(height: 8),
          CardInput(busy: _busy, onCard: (t) => _card(t)),
          const SizedBox(height: 8),
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Back to order')),
        ],
      ]),
    );
  }
}
