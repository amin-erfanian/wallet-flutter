import 'package:flutter_test/flutter_test.dart';
import 'package:poolato/libs/cipher.dart';

// Vector produced by the Vue app's crypto-js:
// CryptoJS.AES.encrypt(JSON.stringify(data), key).toString()
const _key = '3d953812-824c-4fcc-95cf-e4136e771eb3';
const _enc =
    'U2FsdGVkX1862st7m3U2zUz7za4RHClhuLKVOyIhdc7a2i/cackMkhhp4bg8cRm1Rn5oCCldg+bSgFmqiD6i82fMFuTHbafHlJC9R7ufteNzX+Rm3+rqI+RXVFtusKPd1QNSOLc4u1ZrbkpxFsoumg==';

void main() {
  final c = Cipher(_key);

  test('decrypts a crypto-js payload', () {
    final data = c.decrypt(_enc);
    expect(data['transactions'][0]['amount'], 12500);
    expect(data['transactions'][0]['description'], 'خرید نان');
    expect(data['notes'], isEmpty);
  });

  test('round-trips and keeps the OpenSSL "Salted__" format', () {
    final enc = c.encrypt({'a': 1, 'b': 'ب'});
    expect(enc.startsWith('U2FsdGVkX1'), isTrue);
    expect(c.decrypt(enc), {'a': 1, 'b': 'ب'});
  });

  test('wrong key fails', () {
    expect(() => Cipher('nope').decrypt(_enc), throwsFormatException);
  });
}
