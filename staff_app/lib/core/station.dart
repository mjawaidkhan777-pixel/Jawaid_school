import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../api/api_client.dart';
import 'card_verifier.dart';
import 'format.dart';
import 'models.dart';
import 'storage.dart';
import '../l10n/l10n.dart';

/// Largest single sale the till accepts without internet. The balance cannot be checked
/// offline, so this caps what a child can overspend before the server sees the sale.
const offlineSaleLimitMinor = 50000; // Rs 500

/// Same card, same kind of scan, within this time: treated as one scan.
const _dedupe = Duration(seconds: 120);

/// Everything a scanner device needs to keep working with or without internet:
/// the school's public key, the card roster, blocked cards, the canteen menu and
/// the queue of scans and sales waiting to be uploaded.
class StaffStation extends ChangeNotifier {
  StaffStation({required this.api, required this.store, DateTime Function()? clock, Random? random})
      : _clock = clock ?? DateTime.now,
        _random = random ?? Random.secure();

  final ApiClient api;
  final KeyValueStore store;
  final DateTime Function() _clock;
  final Random _random;

  String deviceId = '';
  String location = 'Main gate';
  CardVerifier? _verifier;
  String? _publicKeyPem;
  Map<String, RosterEntry> roster = {};
  Set<String> revoked = {};
  List<PosItem> items = [];
  List<Map<String, dynamic>> pendingScans = [];
  List<Map<String, dynamic>> pendingSales = [];
  List<SyncProblem> problems = [];
  DateTime? lastRefresh;
  bool online = true;
  bool syncing = false;
  Timer? _timer;

  bool get ready => _verifier != null;
  int get pendingCount => pendingScans.length + pendingSales.length;

  String newId() => List.generate(16, (_) => _random.nextInt(256).toRadixString(16).padLeft(2, '0')).join();

  // ------------------------------------------------------------------ storage
  Future<void> load() async {
    deviceId = await store.read('device_id') ?? '';
    if (deviceId.isEmpty) {
      deviceId = 'dev-${newId().substring(0, 12)}';
      await store.write('device_id', deviceId);
    }
    location = await store.read('location') ?? location;
    final cache = await store.read('cache');
    if (cache != null) {
      try {
        final j = jsonDecode(cache) as Map<String, dynamic>;
        _setKey(j['publicKeyPem'] as String?);
        roster = {for (final r in (j['roster'] as List)) r['card_id'] as String: RosterEntry.fromJson(r as Map<String, dynamic>)};
        revoked = {for (final r in (j['revoked'] as List)) r as String};
        items = [for (final i in (j['items'] as List)) PosItem.fromJson(i as Map<String, dynamic>)];
        lastRefresh = DateTime.tryParse(j['lastRefresh'] as String? ?? '');
      } catch (_) {
        // A bad cache is replaced on the next refresh.
      }
    }
    final q = await store.read('queue');
    if (q != null) {
      final j = jsonDecode(q) as Map<String, dynamic>;
      pendingScans = [for (final s in j['scans'] as List) Map<String, dynamic>.from(s as Map)];
      pendingSales = [for (final s in j['sales'] as List) Map<String, dynamic>.from(s as Map)];
    }
    notifyListeners();
  }

  void _setKey(String? pem) {
    _publicKeyPem = pem;
    _verifier = pem == null ? null : CardVerifier.fromPem(pem);
  }

  Future<void> _saveCache() => store.write(
        'cache',
        jsonEncode({
          'publicKeyPem': _publicKeyPem,
          'roster': [for (final r in roster.values) r.toJson()],
          'revoked': revoked.toList(),
          'items': [for (final i in items) i.toJson()],
          'lastRefresh': lastRefresh?.toIso8601String(),
        }),
      );

  Future<void> _saveQueue() => store.write('queue', jsonEncode({'scans': pendingScans, 'sales': pendingSales}));

  Future<void> setLocation(String value) async {
    location = value.trim().isEmpty ? 'Main gate' : value.trim();
    await store.write('location', location);
    notifyListeners();
  }

  /// Wipes this device's data (on sign-out), except anything still waiting to upload.
  Future<void> clearCache() async {
    _setKey(null);
    roster = {};
    revoked = {};
    items = [];
    lastRefresh = null;
    await store.delete('cache');
    notifyListeners();
  }

  // ------------------------------------------------------------------ server
  void start(StaffUser user) {
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(minutes: 1), (t) async {
      if (pendingCount > 0) await sync();
      if (lastRefresh == null || _clock().difference(lastRefresh!) > const Duration(minutes: 10)) await refresh(user);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _setOnline(bool value) {
    if (online != value) {
      online = value;
      notifyListeners();
    }
  }

  /// Downloads the key, roster, blocked cards and (for the canteen) the menu. Returns false when offline.
  Future<bool> refresh(StaffUser user) async {
    try {
      final key = await api.get('/cards/public-key') as Map<String, dynamic>;
      final r = await api.get('/scanner/roster') as Map<String, dynamic>;
      final rev = await api.get('/cards/revoked') as Map<String, dynamic>;
      _setKey(key['publicKeyPem'] as String);
      roster = {for (final c in r['cards'] as List) c['card_id'] as String: RosterEntry.fromJson(c as Map<String, dynamic>)};
      revoked = {for (final c in rev['revoked'] as List) c['id'] as String};
      if (user.canSell) items = [for (final i in await api.get('/pos/items') as List) PosItem.fromJson(i as Map<String, dynamic>)];
      lastRefresh = _clock();
      online = true;
      await _saveCache();
      notifyListeners();
      if (pendingCount > 0) await sync();
      return true;
    } on ApiException catch (e) {
      if (e.status == 0) {
        _setOnline(false);
        return false;
      }
      rethrow;
    }
  }

  /// Uploads offline scans and sales. Each one the server answers is removed from the queue;
  /// refused ones are listed in [problems] for staff to follow up.
  Future<void> sync() async {
    if (syncing || pendingCount == 0) return;
    syncing = true;
    notifyListeners();
    try {
      if (pendingScans.isNotEmpty) {
        final batch = List.of(pendingScans);
        final res = await api.post('/scan/sync', {'scans': batch}) as Map<String, dynamic>;
        _settle(batch, res['results'] as List, 'clientScanId', pendingScans, (s) => tr('{0} scan', [scanKinds[s['kind']] ?? s['kind']]));
      }
      if (pendingSales.isNotEmpty) {
        final batch = List.of(pendingSales);
        final res = await api.post('/pos/sync', {'purchases': batch}) as Map<String, dynamic>;
        _settle(batch, res['results'] as List, 'clientTxnId', pendingSales, (s) => tr('Sale of {0}', [money(s['totalMinor'] as int? ?? 0)]));
      }
      online = true;
    } on ApiException catch (e) {
      if (e.status == 0) online = false;
    } finally {
      syncing = false;
      await _saveQueue();
      notifyListeners();
    }
  }

  void _settle(List<Map<String, dynamic>> batch, List results, String idKey, List<Map<String, dynamic>> queue, String Function(Map<String, dynamic>) describe) {
    final byId = {for (final b in batch) b[idKey]: b};
    for (final r in results.cast<Map<String, dynamic>>()) {
      final sent = byId[r[idKey]];
      if (sent == null) continue;
      queue.removeWhere((q) => q[idKey] == r[idKey]);
      if (r['ok'] != true) problems.insert(0, SyncProblem(describe(sent), declineText(r['error'] as String? ?? 'error'), _clock()));
      final flags = (r['flags'] as List?)?.cast<String>() ?? const [];
      if (r['ok'] == true && flags.isNotEmpty) {
        problems.insert(0, SyncProblem(tr('{0} for {1}', [describe(sent), r['studentName'] ?? tr('a student')]), tr('Recorded, but flagged: {0}', [flags.map(declineText).join(Lang.isUrdu ? '، ' : ', ')]), _clock()));
      }
    }
  }

  // ------------------------------------------------------------------ gate and bus
  Future<ScanResult> scan(String token, String kind) async {
    token = token.trim();
    if (CardVerifier.parseCardId(token) == null) return ScanResult(Outcome.refused, message: tr('Not a school card'));
    final clientScanId = 'scan-${newId()}';
    try {
      final r = await api.post('/scan', {'cardToken': token, 'kind': kind, 'location': location, 'deviceId': deviceId, 'clientScanId': clientScanId}) as Map<String, dynamic>;
      _setOnline(true);
      final s = r['student'] as Map<String, dynamic>?;
      return ScanResult(r['duplicate'] == true ? Outcome.duplicate : Outcome.ok, name: s?['name'] as String?, className: s?['className'] as String?, at: _clock());
    } on ApiException catch (e) {
      if (e.status != 0) return ScanResult(Outcome.refused, message: declineText(e.code, fallback: tr(e.message)));
      _setOnline(false);
    }
    // No internet: check the card on the device and queue the scan.
    final check = await _checkOffline(token);
    if (check.error != null) return ScanResult(Outcome.refused, message: check.error);
    final now = _clock();
    final earlier = pendingScans.any((p) =>
        CardVerifier.parseCardId(p['cardToken'] as String) == check.cardId &&
        p['kind'] == kind &&
        now.difference(DateTime.parse(p['occurredAt'] as String)).abs() < _dedupe);
    final who = check.entry;
    if (earlier) return ScanResult(Outcome.duplicate, name: who?.name, className: who?.className, at: now);
    pendingScans.add({'cardToken': token, 'kind': kind, 'location': location, 'deviceId': deviceId, 'clientScanId': clientScanId, 'occurredAt': now.toUtc().toIso8601String()});
    await _saveQueue();
    notifyListeners();
    return ScanResult(Outcome.savedOffline, name: who?.name ?? tr('New card (name after sync)'), className: who?.className, at: now);
  }

  Future<({String? cardId, RosterEntry? entry, String? error})> _checkOffline(String token) async {
    final v = _verifier;
    if (v == null) return (cardId: null, entry: null, error: tr('No internet, and this device has not downloaded the card list yet. Connect once to set it up.'));
    final cardId = await v.verify(token);
    if (cardId == null) return (cardId: null, entry: null, error: tr('Not a genuine school card'));
    if (revoked.contains(cardId)) return (cardId: cardId, entry: null, error: tr('This card has been blocked'));
    return (cardId: cardId, entry: roster[cardId], error: null);
  }

  // ------------------------------------------------------------------ canteen
  /// Charges a card. Keep the same [clientTxnId] when retrying (e.g. after asking for a PIN)
  /// so a sale is never taken twice.
  Future<SaleResult> sell(String token, Map<PosItem, int> cart, {required String clientTxnId, String? pin}) async {
    token = token.trim();
    final total = cart.entries.fold<int>(0, (s, e) => s + e.key.priceMinor * e.value);
    if (CardVerifier.parseCardId(token) == null) return SaleResult(Outcome.refused, message: tr('Not a school card'), code: 'card_invalid', totalMinor: total);
    final lines = [for (final e in cart.entries) {'itemId': e.key.id, 'qty': e.value}];
    try {
      final r = await api.post('/pos/purchase', {'cardToken': token, 'items': lines, 'clientTxnId': clientTxnId, 'deviceId': deviceId, 'pin': ?pin}) as Map<String, dynamic>;
      _setOnline(true);
      return SaleResult(
        r['duplicate'] == true ? Outcome.duplicate : Outcome.ok,
        name: r['studentName'] as String?,
        totalMinor: (r['totalMinor'] as num).toInt(),
        balanceAfterMinor: (r['balanceAfter'] as num?)?.toInt(),
        flags: (r['flags'] as List?)?.cast<String>() ?? const [],
      );
    } on ApiException catch (e) {
      if (e.status != 0) return SaleResult(Outcome.refused, message: _declineMessage(e), code: e.code, totalMinor: total);
      _setOnline(false);
    }
    final check = await _checkOffline(token);
    if (check.error != null) return SaleResult(Outcome.refused, message: check.error, totalMinor: total);
    final allergic = [
      for (final i in cart.keys)
        if (i.allergens.any((a) => check.entry?.allergies.contains(a) ?? false)) i.name,
    ];
    if (allergic.isNotEmpty) {
      return SaleResult(Outcome.refused, name: check.entry?.name, code: 'allergy', totalMinor: total, message: tr('Allergy: {0} must not have {1}', [check.entry!.name, allergic.join(', ')]));
    }
    if (total > offlineSaleLimitMinor) {
      return SaleResult(Outcome.refused, code: 'offline_limit', totalMinor: total, message: tr('No internet: sales above {0} need a connection', [money(offlineSaleLimitMinor)]));
    }
    pendingSales.add({'cardToken': token, 'items': lines, 'clientTxnId': clientTxnId, 'deviceId': deviceId, 'occurredAt': _clock().toUtc().toIso8601String(), 'totalMinor': total});
    await _saveQueue();
    notifyListeners();
    return SaleResult(Outcome.savedOffline, name: check.entry?.name ?? tr('New card'), totalMinor: total);
  }

  String _declineMessage(ApiException e) {
    final d = e.details;
    final base = declineText(e.code, fallback: tr(e.message));
    if (d is List && d.isNotEmpty) {
      if (e.code == 'allergy') return tr('Allergy: this child must not have {0}', [d.join(', ')]);
      return '$base: ${d.join(', ')}';
    }
    if (e.code == 'insufficient_balance' && d is Map && d['balanceMinor'] != null) return tr('{0} (balance {1})', [base, money((d['balanceMinor'] as num).toInt())]);
    if (e.code == 'daily_limit' && d is Map && d['limitMinor'] != null) {
      final limit = (d['limitMinor'] as num).toInt();
      final left = limit - ((d['spentMinor'] as num?)?.toInt() ?? 0);
      return tr('{0} (limit {1}, {2} left today)', [base, money(limit), money(left < 0 ? 0 : left)]);
    }
    return base;
  }
}

/// Plain words for the server's decline codes.
String declineText(String code, {String? fallback}) => switch (code) {
      'card_invalid' => tr('Not a genuine school card'),
      'card_unknown' => tr('Card not recognised'),
      'card_revoked' => tr('This card has been blocked'),
      'item_blocked' => tr('Blocked by parent'),
      'allergy' => tr('Allergy'),
      'daily_limit' => tr('Daily spending limit reached'),
      'pin_required' => tr('PIN needed for this amount'),
      'pin_incorrect' => tr('Wrong PIN'),
      'insufficient_balance' => tr('Not enough balance'),
      'future_timestamp' => tr('Device clock is wrong'),
      'revoked_card' => tr('card was blocked'),
      'offline_limit' => tr('Too large for an offline sale'),
      _ => fallback ?? code.replaceAll('_', ' '),
    };
