// Replacement for the `bson-objectid` npm package: `new ObjectID().toHexString()`.
// 12 bytes = 4-byte big-endian seconds timestamp + 5 random bytes (fixed per
// process) + 3-byte counter (random start), as 24 lowercase hex chars. The
// server (Mongoose) stores these as the record `id`s.
import 'dart:math';

final Random _random = Random.secure();
final List<int> _processUnique = List<int>.generate(5, (_) => _random.nextInt(256));
int _counter = _random.nextInt(0xFFFFFF);

class ObjectId {
  ObjectId._(this.bytes);

  factory ObjectId([DateTime? time]) {
    final seconds =
        (time ?? DateTime.now()).millisecondsSinceEpoch ~/ 1000 & 0xFFFFFFFF;
    _counter = (_counter + 1) % 0x1000000;
    return ObjectId._([
      (seconds >> 24) & 0xFF,
      (seconds >> 16) & 0xFF,
      (seconds >> 8) & 0xFF,
      seconds & 0xFF,
      ..._processUnique,
      (_counter >> 16) & 0xFF,
      (_counter >> 8) & 0xFF,
      _counter & 0xFF,
    ]);
  }

  final List<int> bytes;

  String toHexString() =>
      bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();

  @override
  String toString() => toHexString();

  static bool isValid(String? id) =>
      id != null && RegExp(r'^[0-9a-fA-F]{24}$').hasMatch(id);
}
