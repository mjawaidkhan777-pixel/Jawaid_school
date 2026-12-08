import 'dart:convert';

import 'package:cryptography/cryptography.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

const ahmedCard = '11111111-1111-4111-8111-111111111111';
const bilalCard = '22222222-2222-4222-8222-222222222222';
const lostCard = '33333333-3333-4333-8333-333333333333';
const newCard = '44444444-4444-4444-8444-444444444444';

/// Real Ed25519 keys and signed card codes, made once per test run.
class Cards {
  static late String publicKeyPem;
  static late String ahmed, bilal, lost, fresh, forged;

  static Future<void> make() async {
    final ed = Ed25519();
    final kp = await ed.newKeyPair();
    final pk = (await kp.extractPublicKey()).bytes;
    publicKeyPem = '-----BEGIN PUBLIC KEY-----\n${base64.encode([0x30, 0x2a, 0x30, 0x05, 0x06, 0x03, 0x2b, 0x65, 0x70, 0x03, 0x21, 0x00, ...pk])}\n-----END PUBLIC KEY-----\n';
    Future<String> sign(String id, SimpleKeyPair k) async {
      final payload = 'SC1.$id';
      final sig = await ed.sign(utf8.encode(payload), keyPair: k);
      return '$payload.${base64Url.encode(sig.bytes).replaceAll('=', '')}';
    }

    ahmed = await sign(ahmedCard, kp);
    bilal = await sign(bilalCard, kp);
    lost = await sign(lostCard, kp);
    fresh = await sign(newCard, kp);
    forged = await sign(ahmedCard, await ed.newKeyPair());
  }
}

/// An in-memory stand-in for the school API.
class FakeServer {
  final List<http.Request> requests = [];
  String role = 'gate';
  bool offline = false;
  int bilalBalance = 20000;
  final Set<String> scanned = {};
  final List<Map<String, dynamic>> syncedScans = [];
  final List<Map<String, dynamic>> syncedSales = [];

  List<http.Request> calls(String method, String path) => requests.where((r) => r.method == method && r.url.path == '/api$path').toList();

  static const items = [
    {'id': 'i-sand', 'name': 'Sandwich', 'category': 'meals', 'price_minor': 15000, 'allergens': []},
    {'id': 'i-juice', 'name': 'Juice', 'category': 'drinks', 'price_minor': 8000, 'allergens': []},
    {'id': 'i-cookie', 'name': 'Peanut cookie', 'category': 'snacks', 'price_minor': 5000, 'allergens': ['peanuts']},
    {'id': 'i-tray', 'name': 'Party tray', 'category': 'meals', 'price_minor': 60000, 'allergens': []},
  ];

  late final MockClient client = MockClient((req) async {
    if (offline) throw http.ClientException('no network');
    requests.add(req);
    final path = req.url.path.replaceFirst('/api', '');
    final body = req.body.isEmpty ? <String, dynamic>{} : jsonDecode(req.body) as Map<String, dynamic>;
    http.Response json(Object data, [int status = 200]) => http.Response(jsonEncode(data), status, headers: {'content-type': 'application/json; charset=utf-8'});
    http.Response decline(String code, String msg, [Object? details]) => json({'error': code, 'message': msg, 'details': details}, 422);
    String? card(String? token) => token == Cards.ahmed ? ahmedCard : token == Cards.bilal ? bilalCard : token == Cards.lost ? lostCard : null;

    switch ((req.method, path)) {
      case ('GET', '/auth/config'):
        return json({'schoolId': 'school-1'});
      case ('POST', '/auth/login'):
        if (body['password'] != 'Password123!') return json({'error': 'unauthorized', 'message': 'Invalid email or password'}, 401);
        return json({'token': 'tok', 'user': {'id': 'u-$role', 'name': 'Rashid Ali', 'role': role}});
      case ('GET', '/cards/public-key'):
        return json({'alg': 'Ed25519', 'publicKeyPem': Cards.publicKeyPem});
      case ('GET', '/scanner/roster'):
        return json({
          'cards': [
            {'card_id': ahmedCard, 'student_id': 's1', 'name': 'Ahmed Khan', 'class_name': 'Grade 9', 'allergies': []},
            {'card_id': bilalCard, 'student_id': 's3', 'name': 'Bilal Khan', 'class_name': 'Grade 2', 'allergies': ['peanuts']},
          ],
        });
      case ('GET', '/cards/revoked'):
        return json({'revoked': [{'id': lostCard}]});
      case ('GET', '/pos/items'):
        return json(items);
      case ('POST', '/scan'):
        final id = card(body['cardToken'] as String?);
        if (id == null) return decline('card_invalid', 'Card is not genuine');
        if (id == lostCard) return decline('card_revoked', 'This card has been blocked');
        final key = '$id/${body['kind']}';
        final dup = !scanned.add(key);
        return json({'duplicate': dup, 'student': {'name': id == ahmedCard ? 'Ahmed Khan' : 'Bilal Khan', 'className': id == ahmedCard ? 'Grade 9' : 'Grade 2'}});
      case ('POST', '/scan/sync'):
        final scans = (body['scans'] as List).cast<Map<String, dynamic>>();
        syncedScans.addAll(scans);
        return json({
          'results': [
            for (final s in scans)
              s['cardToken'] == Cards.fresh
                  ? {'clientScanId': s['clientScanId'], 'ok': false, 'error': 'card_unknown'}
                  : {'clientScanId': s['clientScanId'], 'ok': true, 'duplicate': false},
          ],
        });
      case ('POST', '/pos/purchase'):
        final id = card(body['cardToken'] as String?);
        if (id == null) return decline('card_invalid', 'Card is not genuine');
        final lines = (body['items'] as List).cast<Map<String, dynamic>>();
        final total = lines.fold<int>(0, (s, l) => s + (items.firstWhere((i) => i['id'] == l['itemId'])['price_minor'] as int) * (l['qty'] as int));
        if (lines.any((l) => l['itemId'] == 'i-cookie') && id == bilalCard) return decline('allergy', 'Contains an allergen for this student', ['Peanut cookie']);
        if (total > 10000 && id == bilalCard) {
          if (body['pin'] == null) return decline('pin_required', 'PIN required for this amount');
          if (body['pin'] != '4321') return decline('pin_incorrect', 'Incorrect PIN');
        }
        if (id == ahmedCard && total > 30000) return decline('daily_limit', 'Daily spending limit reached', {'limitMinor': 30000, 'spentMinor': 22000});
        if (total > bilalBalance) return decline('insufficient_balance', 'Not enough balance', {'balanceMinor': bilalBalance});
        bilalBalance -= total;
        return json({'transactionId': 't1', 'studentName': id == ahmedCard ? 'Ahmed Khan' : 'Bilal Khan', 'totalMinor': total, 'balanceAfter': bilalBalance, 'duplicate': false, 'flags': []});
      case ('POST', '/pos/sync'):
        final sales = (body['purchases'] as List).cast<Map<String, dynamic>>();
        syncedSales.addAll(sales);
        return json({
          'results': [for (final s in sales) {'clientTxnId': s['clientTxnId'], 'ok': true, 'studentName': 'Ahmed Khan', 'flags': ['insufficient_balance']}],
        });
    }
    return json({'error': 'not_found', 'message': 'No route ${req.method} $path'}, 404);
  });
}
