import 'package:flutter_test/flutter_test.dart';
import 'package:staff_app/core/card_verifier.dart';

import 'fake_server.dart';

void main() {
  setUpAll(Cards.make);

  test('accepts genuine cards and rejects forged or altered ones', () async {
    final v = CardVerifier.fromPem(Cards.publicKeyPem);
    expect(await v.verify(Cards.ahmed), ahmedCard);
    expect(await v.verify(Cards.forged), isNull, reason: 'signed with another key');
    final swapped = Cards.ahmed.replaceFirst(ahmedCard, bilalCard);
    expect(await v.verify(swapped), isNull, reason: 'signature does not cover another card id');
    expect(await v.verify('SC1.not-a-uuid.abc'), isNull);
    expect(await v.verify('https://example.com'), isNull);
  });

  test('parseCardId reads the id without checking the signature', () {
    expect(CardVerifier.parseCardId(' ${Cards.ahmed} '), ahmedCard);
    expect(CardVerifier.parseCardId('SC2.$ahmedCard.x'), isNull);
  });
}
