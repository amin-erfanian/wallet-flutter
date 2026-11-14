import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:poolato/index_db/index_db.dart';

void main() {
  final txSpec = specByStore['transactions']!;

  group('row codec', () {
    test('round-trips a normal record', () {
      final record = {
        'id': '6800000000000000000000a1',
        'type': 'expense',
        'amount': 12500.0,
        'category': 'transfer',
        'resource': 'r1',
        'hasCommission': false,
        'contacts': ['c1'],
        'isDeleted': false,
        'lastModified': 1731300000000,
      };
      final values = encodeRow(txSpec, record);
      final names = [...txSpec.columns.keys, 'extras'];
      final row = {for (var i = 0; i < names.length; i++) names[i]: values[i]};
      expect(decodeRow(txSpec, row), record);
    });

    test('keeps nulls, wrong types and unknown fields in extras', () {
      final record = {
        'id': 'x',
        'amount': '12500', // legacy string amount
        'destination': null,
        'someNewField': {'a': 1},
      };
      final values = encodeRow(txSpec, record);
      final names = [...txSpec.columns.keys, 'extras'];
      final row = {for (var i = 0; i < names.length; i++) names[i]: values[i]};
      expect(row['amount'], isNull);
      expect(decodeRow(txSpec, row), record);
    });
  });

  group('database', () {
    late PoolatoDatabase db;
    setUp(() => db = PoolatoDatabase(NativeDatabase.memory()));
    tearDown(() => db.close());

    test('seeds default categories once', () async {
      final categories = await db.getAllRecords('categories');
      expect(categories, isNotEmpty);
      expect(categories.where((c) => c['canDelete'] == false).length, greaterThanOrEqualTo(4));
    });

    test('put / get / delete like an object store', () async {
      await db.putRecord('notes', {'id': 'n1', 'text': 'سلام', 'due': '1405/08/20', 'isDeleted': false});
      expect((await db.getRecord('notes', 'n1'))!['text'], 'سلام');
      await db.deleteRecord('notes', 'n1');
      expect(await db.getRecord('notes', 'n1'), isNull);
    });

    test('processed-sms keyed by hash', () async {
      await db.putRecord('processed-sms', {'hash': 'h', 'timestamp': 5});
      expect((await db.getRecord('processed-sms', 'h'))!['timestamp'], 5);
    });
  });
}
