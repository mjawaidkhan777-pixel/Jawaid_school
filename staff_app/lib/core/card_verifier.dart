import 'dart:convert';

import 'package:cryptography/cryptography.dart';

final _uuid = RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$', caseSensitive: false);

/// Checks that a QR student card was issued by the school, without the server.
///
/// Card QR format: `SC1.<cardId>.<base64url Ed25519 signature over "SC1.<cardId>">`.
/// The scanner only holds the school's PUBLIC key, so it can check cards but never make one.
class CardVerifier {
  CardVerifier(this.publicKeyBytes);

  /// Raw 32-byte Ed25519 public key.
  final List<int> publicKeyBytes;
  final _ed = Ed25519();

  /// Reads the key from the PEM the server publishes at `/cards/public-key`.
  factory CardVerifier.fromPem(String pem) {
    final body = pem.split('\n').where((l) => l.isNotEmpty && !l.startsWith('-----')).join();
    final der = base64.decode(body);
    if (der.length < 32) throw const FormatException('Bad public key');
    return CardVerifier(der.sublist(der.length - 32)); // SPKI for Ed25519 ends with the raw key
  }

  /// The card id if [token] is a genuine school card, otherwise null.
  /// Does not check whether the card was blocked; see [StaffStation].
  Future<String?> verify(String token) async {
    final cardId = parseCardId(token);
    if (cardId == null) return null;
    final parts = token.trim().split('.');
    try {
      final sig = base64Url.decode(base64.normalize(parts[2]));
      final ok = await _ed.verify(
        utf8.encode('${parts[0]}.${parts[1]}'),
        signature: Signature(sig, publicKey: SimplePublicKey(publicKeyBytes, type: KeyPairType.ed25519)),
      );
      return ok ? cardId : null;
    } catch (_) {
      return null;
    }
  }

  /// The card id in a token that looks like a school card (signature not checked).
  static String? parseCardId(String token) {
    final parts = token.trim().split('.');
    if (parts.length != 3 || parts[0] != 'SC1' || !_uuid.hasMatch(parts[1])) return null;
    return parts[1].toLowerCase();
  }
}
