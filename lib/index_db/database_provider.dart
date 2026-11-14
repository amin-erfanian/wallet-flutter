import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'index_db.dart';

PoolatoDatabase? _db;

/// `dbPromise` in index-db.js. Opened lazily; tests call [setDatabaseForTesting].
PoolatoDatabase get dbPromise => _db ??= PoolatoDatabase();

void setDatabaseForTesting(PoolatoDatabase db) => _db = db;

/// The same instance for Riverpod consumers.
final databaseProvider = Provider<PoolatoDatabase>((ref) => dbPromise);
