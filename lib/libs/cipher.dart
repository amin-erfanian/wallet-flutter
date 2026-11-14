// Port of libs/cipher.libs.js.
// Byte-compatible with `CryptoJS.AES.encrypt(JSON.stringify(data), passphrase)`:
// OpenSSL format base64("Salted__" + salt8 + ciphertext), key/iv from
// EVP_BytesToKey(MD5), AES-256-CBC, PKCS7. Old Poolato backups depend on this.
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' as crypto;
import 'package:pointycastle/export.dart';

import '../config/env.dart';

class Cipher {
  Cipher(this.secretKey);

  final String secretKey;
  static final _salted = utf8.encode('Salted__');

  String encrypt(Object? data, {Uint8List? salt}) {
    final payload = utf8.encode(jsonEncode(data));
    salt ??= _randomBytes(8);
    final (key, iv) = _evpBytesToKey(utf8.encode(secretKey), salt);
    final cipherText = _process(true, key, iv, Uint8List.fromList(payload));
    return base64.encode([..._salted, ...salt, ...cipherText]);
  }

  /// Throws [FormatException] when the content can't be decrypted.
  dynamic decrypt(String encryptedData) {
    try {
      final raw = base64.decode(encryptedData);
      if (raw.length < 16 || utf8.decode(raw.sublist(0, 8)) != 'Salted__') {
        throw const FormatException('Data is not encrypted');
      }
      final salt = Uint8List.fromList(raw.sublist(8, 16));
      final (key, iv) = _evpBytesToKey(utf8.encode(secretKey), salt);
      final plain = _process(false, key, iv, Uint8List.fromList(raw.sublist(16)));
      return jsonDecode(utf8.decode(plain));
    } catch (_) {
      throw const FormatException('Data is not encrypted');
    }
  }

  static Uint8List _process(bool forEncryption, Uint8List key, Uint8List iv, Uint8List input) {
    final cipher = PaddedBlockCipherImpl(PKCS7Padding(), CBCBlockCipher(AESEngine()))
      ..init(
        forEncryption,
        PaddedBlockCipherParameters<CipherParameters, CipherParameters>(
          ParametersWithIV<KeyParameter>(KeyParameter(key), iv),
          null,
        ),
      );
    return cipher.process(input);
  }

  /// OpenSSL EVP_BytesToKey with MD5, 1 iteration: 32-byte key + 16-byte IV.
  static (Uint8List, Uint8List) _evpBytesToKey(List<int> password, List<int> salt) {
    final out = <int>[];
    var prev = <int>[];
    while (out.length < 48) {
      prev = crypto.md5.convert([...prev, ...password, ...salt]).bytes;
      out.addAll(prev);
    }
    return (Uint8List.fromList(out.sublist(0, 32)), Uint8List.fromList(out.sublist(32, 48)));
  }

  static Uint8List _randomBytes(int n) {
    final r = Random.secure();
    return Uint8List.fromList(List.generate(n, (_) => r.nextInt(256)));
  }
}

final Cipher cipher = Cipher(Env.backupSecret);
