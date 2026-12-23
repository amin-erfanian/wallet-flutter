// Port of indexDB/index-db.js: the local-first database (was IndexedDB 'walletDB' v15).
//
// Each IndexedDB object store is a SQLite table with:
//  - one real column per known field (same name as the JS field),
//  - an `extras` JSON column for anything else.
// Rows convert to/from the same Map the JS code used, losslessly: a value that is
// null, or whose type differs from its column (old data may hold "12500" instead
// of 12500), is kept in `extras` as-is. Reading merges extras over the columns.
import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

import '../constants/adjustment_categories.dart';
import '../constants/default_categories.dart';

enum ColType { text, real, integer, boolean, json }

class TableSpec {
  const TableSpec(this.storeName, this.table, this.key, this.columns, {this.indexes = const []});

  /// IndexedDB object store name (used by backups and the legacy importer).
  final String storeName;
  final String table;

  /// keyPath of the object store.
  final String key;
  final Map<String, ColType> columns;
  final List<String> indexes;
}

const _common = {
  'isDeleted': ColType.boolean,
  'lastModified': ColType.integer,
};

/// Same 18 object stores as walletDB v15.
final List<TableSpec> tableSpecs = [
  TableSpec('transactions', 'transactions', 'id', {
    'id': ColType.text,
    'type': ColType.text,
    'amount': ColType.real,
    'category': ColType.text,
    'resource': ColType.text,
    'resourceType': ColType.text,
    'destination': ColType.text,
    'destinationType': ColType.text,
    'currency': ColType.text,
    'date': ColType.text,
    'createdAt': ColType.text,
    'description': ColType.text,
    'remainingResourceBalance': ColType.real,
    'hasCommission': ColType.boolean,
    'commissionAmount': ColType.text,
    'contacts': ColType.json,
    'tags': ColType.json,
    ..._common,
  }, indexes: ['date', 'resource', 'category', 'lastModified']),
  TableSpec('resources', 'resources', 'id', {
    'id': ColType.text,
    'name': ColType.text,
    'currentBalance': ColType.real,
    'currency': ColType.text,
    'type': ColType.text,
    'cardNumber': ColType.text,
    'accountNumber': ColType.text,
    'bankKey': ColType.text,
    'smsReadingEnabled': ColType.boolean,
    'smsPhoneNumbers': ColType.json,
    'icon': ColType.text,
    'color': ColType.text,
    'index': ColType.integer,
    ..._common,
  }),
  TableSpec('categories', 'categories', 'id', {
    'id': ColType.text,
    'parentId': ColType.text,
    'name': ColType.text,
    'type': ColType.text,
    'icon': ColType.text,
    'color': ColType.text,
    'canDelete': ColType.boolean,
    'index': ColType.integer,
    ..._common,
  }),
  TableSpec('loans', 'loans', 'id', {
    'id': ColType.text,
    'title': ColType.text,
    'amount': ColType.text,
    'currency': ColType.text,
    'firstPayDate': ColType.text,
    'paidPayments': ColType.json,
    'paymentPeriod': ColType.json,
    'totalPaymentsCount': ColType.integer,
    'icon': ColType.text,
    'color': ColType.text,
    ..._common,
  }),
  TableSpec('budgets', 'budgets', 'id', {
    'id': ColType.text,
    'category': ColType.text,
    'isAllCategories': ColType.boolean,
    'amount': ColType.text,
    'currency': ColType.text,
    'type': ColType.text,
    'description': ColType.text,
    'date': ColType.json,
    'index': ColType.integer,
    ..._common,
  }),
  TableSpec('assets-value', 'assets_value', 'key', {
    'key': ColType.text,
    'keyFa': ColType.text,
    'name': ColType.text,
    'unit': ColType.text,
    'priceInUSDT': ColType.real,
    'priceInIRT': ColType.real,
    'category': ColType.text,
    'order': ColType.integer,
    'change24h': ColType.real,
    'lastPriceUpdate': ColType.integer,
  }),
  TableSpec('assets', 'assets', 'id', {
    'id': ColType.text,
    'title': ColType.text,
    'key': ColType.text,
    'count': ColType.real,
    'index': ColType.integer,
    ..._common,
  }),
  TableSpec('contacts', 'contacts', 'id', {
    'id': ColType.text,
    'name': ColType.text,
    'phone': ColType.text,
    'note': ColType.text,
    'icon': ColType.text,
    'color': ColType.text,
    'presence': ColType.text,
    'isPinned': ColType.boolean,
    'sharedTransactionIds': ColType.json,
    'sharedBudgetIds': ColType.json,
    'balance': ColType.json,
    'dues': ColType.json,
    'index': ColType.integer,
    ..._common,
  }),
  TableSpec('debts', 'debts', 'id', {
    'id': ColType.text,
    'contact': ColType.text,
    'type': ColType.text,
    'amount': ColType.real,
    'isPaid': ColType.boolean,
    'due': ColType.text,
    'description': ColType.text,
    'currency': ColType.text,
    'createdAt': ColType.text,
    ..._common,
  }),
  TableSpec('draft-transactions', 'draft_transactions', 'id', {
    'id': ColType.text,
    'createdAt': ColType.text,
    'rawText': ColType.text,
    'status': ColType.text,
    'source': ColType.text,
  }),
  TableSpec('processed-sms', 'processed_sms', 'hash', {
    'hash': ColType.text,
    'timestamp': ColType.integer,
  }, indexes: ['timestamp']),
  TableSpec('custom-assets-value', 'custom_assets_value', 'key', {
    'key': ColType.text,
    'name': ColType.text,
    'priceInUSDT': ColType.real,
    'priceInIRT': ColType.real,
    'lastPriceUpdate': ColType.integer,
    ..._common,
  }),
  TableSpec('currency', 'currency', 'key', {
    'key': ColType.text,
    'name': ColType.text,
  }),
  TableSpec('asset-transactions', 'asset_transactions', 'id', {
    'id': ColType.text,
    'assetValueKey': ColType.text,
    'type': ColType.text,
    'size': ColType.real,
    'priceAt': ColType.real,
    'description': ColType.text,
    'date': ColType.text,
    'createdAt': ColType.text,
    ..._common,
  }),
  TableSpec('notes', 'notes', 'id', {
    'id': ColType.text,
    'text': ColType.text,
    'due': ColType.text,
    'index': ColType.integer,
    ..._common,
  }),
  TableSpec('checks', 'checks', 'id', {
    'id': ColType.text,
    'type': ColType.text,
    'amount': ColType.real,
    'idNumber': ColType.text,
    'contacts': ColType.json,
    'tags': ColType.json,
    'bank': ColType.text,
    'due': ColType.text,
    'currency': ColType.text,
    'status': ColType.text,
    'description': ColType.text,
    'isArchived': ColType.boolean,
    'index': ColType.integer,
    ..._common,
  }),
  // walletDB v14 / v15 (financial goals)
  TableSpec('goals', 'goals', 'id', {
    'id': ColType.text,
    'title': ColType.text,
    'targetAmount': ColType.real,
    'savedAmount': ColType.real,
    'currency': ColType.text,
    'date': ColType.text,
    ..._common,
  }),
  TableSpec('goalEntries', 'goal_entries', 'id', {
    'id': ColType.text,
    'goal': ColType.text,
    'type': ColType.text,
    'sourceType': ColType.text,
    'source': ColType.text,
    'amount': ColType.real,
    'date': ColType.text,
    ..._common,
  }, indexes: ['goal']),
  // walletDB v16: reminders of items with a due date (loans first); target.id
  // indexes them by the item they belong to (extracted into a column here)
  TableSpec('reminders', 'reminders', 'id', {
    'id': ColType.text,
    'target': ColType.json,
    ..._common,
  }),
];

final Map<String, TableSpec> specByStore = {for (final s in tableSpecs) s.storeName: s};

String _q(String identifier) => '"$identifier"';

String _sqlType(ColType t) => switch (t) {
      ColType.text || ColType.json => 'TEXT',
      ColType.real => 'REAL',
      ColType.integer || ColType.boolean => 'INTEGER',
    };

bool _matches(ColType t, Object value) => switch (t) {
      ColType.text => value is String,
      ColType.real => value is num,
      ColType.integer => value is int || (value is double && value == value.truncateToDouble()),
      ColType.boolean => value is bool,
      ColType.json => value is List || value is Map,
    };

/// Map (JS object) -> SQL row values, ordered like [spec.columns] + extras.
List<Object?> encodeRow(TableSpec spec, Map<String, dynamic> record) {
  final extras = <String, dynamic>{};
  final values = <Object?>[];
  for (final entry in spec.columns.entries) {
    final name = entry.key;
    if (!record.containsKey(name)) {
      values.add(null);
      continue;
    }
    final value = record[name];
    if (value != null && _matches(entry.value, value)) {
      values.add(switch (entry.value) {
        ColType.json => jsonEncode(value),
        ColType.boolean => (value as bool) ? 1 : 0,
        ColType.integer => (value as num).toInt(),
        _ => value,
      });
    } else {
      values.add(null);
      extras[name] = value;
    }
  }
  for (final entry in record.entries) {
    if (!spec.columns.containsKey(entry.key)) extras[entry.key] = entry.value;
  }
  values.add(extras.isEmpty ? null : jsonEncode(extras));
  return values;
}

/// SQL row -> Map (JS object).
Map<String, dynamic> decodeRow(TableSpec spec, Map<String, Object?> row) {
  final record = <String, dynamic>{};
  for (final entry in spec.columns.entries) {
    final value = row[entry.key];
    if (value == null) continue;
    record[entry.key] = switch (entry.value) {
      ColType.json => jsonDecode(value as String),
      ColType.boolean => value == 1,
      // JS has one number type; REAL keeps it as a double.
      ColType.real => (value as num).toDouble(),
      _ => value,
    };
  }
  final extras = row['extras'];
  if (extras is String) record.addAll(jsonDecode(extras) as Map<String, dynamic>);
  return record;
}

/// The app database. No drift code generation: tables come from [tableSpecs].
class PoolatoDatabase extends GeneratedDatabase {
  PoolatoDatabase([QueryExecutor? executor])
      : super(executor ?? driftDatabase(name: 'walletDB'));

  @override
  // 2: goals + goalEntries (walletDB v14/v15), 3: reminders (v16)
  int get schemaVersion => 3;

  @override
  Iterable<TableInfo<Table, Object?>> get allTables => const [];

  @override
  List<DatabaseSchemaEntity> get allSchemaEntities => const [];

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (m) => _createMissingTables(),
        // like the idb upgrade: only stores that don't exist yet are created
        onUpgrade: (m, from, to) => _createMissingTables(),
        beforeOpen: (details) async {
          await customStatement('PRAGMA foreign_keys = OFF');
          await insertDefaultCategories();
        },
      );

  Future<void> _createMissingTables() async {
    for (final spec in tableSpecs) {
      final cols = [
        for (final e in spec.columns.entries)
          '${_q(e.key)} ${_sqlType(e.value)}${e.key == spec.key ? ' PRIMARY KEY NOT NULL' : ''}',
        '"extras" TEXT',
      ];
      await customStatement('CREATE TABLE IF NOT EXISTS ${_q(spec.table)} (${cols.join(', ')})');
      for (final index in spec.indexes) {
        await customStatement(
          'CREATE INDEX IF NOT EXISTS ${_q('idx_${spec.table}_$index')} ON ${_q(spec.table)} (${_q(index)})',
        );
      }
    }
  }

  // ---- generic object-store API (what idb's store.get/getAll/put/delete did) ----

  TableSpec _spec(String storeName) {
    final spec = specByStore[storeName];
    if (spec == null) throw ArgumentError('Unknown store $storeName');
    return spec;
  }

  Future<Map<String, dynamic>?> getRecord(String storeName, Object? key) async {
    if (key == null) return null;
    final spec = _spec(storeName);
    final rows = await customSelect(
      'SELECT * FROM ${_q(spec.table)} WHERE ${_q(spec.key)} = ?',
      variables: [Variable(key)],
    ).get();
    return rows.isEmpty ? null : decodeRow(spec, rows.first.data);
  }

  Future<List<Map<String, dynamic>>> getAllRecords(String storeName) async {
    final spec = _spec(storeName);
    final rows = await customSelect('SELECT * FROM ${_q(spec.table)}').get();
    return [for (final r in rows) decodeRow(spec, r.data)];
  }

  Future<int> countRecords(String storeName) async {
    final spec = _spec(storeName);
    final row = await customSelect('SELECT COUNT(*) AS c FROM ${_q(spec.table)}').getSingle();
    return row.read<int>('c');
  }

  Future<void> putRecord(String storeName, Map<String, dynamic> record) async {
    final spec = _spec(storeName);
    if (record[spec.key] == null) {
      throw ArgumentError('$storeName record requires "${spec.key}"');
    }
    final names = [...spec.columns.keys.map(_q), '"extras"'];
    final placeholders = List.filled(names.length, '?').join(', ');
    await customInsert(
      'INSERT OR REPLACE INTO ${_q(spec.table)} (${names.join(', ')}) VALUES ($placeholders)',
      variables: [for (final v in encodeRow(spec, record)) Variable(v)],
    );
  }

  Future<void> putRecords(String storeName, Iterable<Map<String, dynamic>> records) =>
      transaction(() async {
        for (final r in records) {
          await putRecord(storeName, r);
        }
      });

  Future<void> deleteRecord(String storeName, Object key) async {
    final spec = _spec(storeName);
    await customStatement('DELETE FROM ${_q(spec.table)} WHERE ${_q(spec.key)} = ?', [key]);
  }

  Future<void> clearStore(String storeName) async {
    await customStatement('DELETE FROM ${_q(_spec(storeName).table)}');
  }

  /// deleteDatabase('walletDB'): wipes every table.
  Future<void> deleteAllData() => transaction(() async {
        for (final spec in tableSpecs) {
          await clearStore(spec.storeName);
        }
        await insertDefaultCategories();
      });

  /// Same rules as insertDefaultCategories() in index-db.js.
  Future<void> insertDefaultCategories() async {
    final count = await countRecords('categories');
    if (count > 0) {
      for (final category in permanentCategories) {
        final existing = await getRecord('categories', category['id']);
        if (existing != null) {
          await putRecord('categories', {...existing, 'canDelete': false});
        } else {
          await putRecord('categories', Map<String, dynamic>.from(category));
        }
      }
      return;
    }
    await putRecords('categories', [
      for (final c in defaultCategories) Map<String, dynamic>.from(c),
    ]);
  }
}

const List<Map<String, Object?>> permanentCategories = [
  {
    'name': 'اقساط',
    'type': 'expense',
    'icon': 'clipboard',
    'color': 'tomato',
    'canDelete': false,
    'index': 8,
    'id': '680298af63628334c8873d3b',
    'lastModified': 0,
  },
  {
    'name': 'انتقال وجه به دیگران',
    'type': 'expense',
    'icon': 'money-receive',
    'color': 'flamingo',
    'canDelete': false,
    'index': 14,
    'id': '680298af63628334c8873d56',
    'lastModified': 0,
  },
  {
    'name': 'حقوق',
    'type': 'income',
    'icon': 'cash',
    'color': 'basil',
    'canDelete': false,
    'index': 1,
    'id': '680298af63628334c8873d43',
    'lastModified': 0,
  },
  {
    'name': 'دریافت وجه از دیگران',
    'type': 'income',
    'icon': 'money-receive',
    'color': 'powder-blue',
    'canDelete': false,
    'index': 2,
    'id': '680298af63628334c8873d44',
    'lastModified': 0,
  },
  ...adjustmentCategories,
];
