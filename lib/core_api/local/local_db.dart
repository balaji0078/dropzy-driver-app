import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

/// On-device SQLite for the offline cache and the outbox
/// (CLIENT_CONTRACTS.md §3.6). Columns beyond the contract's minimum are
/// additive bookkeeping (ordering, backoff, dependency results, UI).
class LocalDb {
  LocalDb(this.db);

  final Database db;

  static const int schemaVersion = 1;
  static const String fileName = 'dropzy_driver_core.db';

  /// Opens (and creates) the database. Tests pass `databaseFactoryFfi` and
  /// `inMemoryDatabasePath`.
  static Future<LocalDb> open({DatabaseFactory? factory, String? path}) async {
    final f = factory ?? databaseFactory;
    final dbPath = path ?? p.join(await f.getDatabasesPath(), fileName);
    final db = await f.openDatabase(
      dbPath,
      options: OpenDatabaseOptions(version: schemaVersion, onCreate: (db, _) => create(db)),
    );
    return LocalDb(db);
  }

  static Future<void> create(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE manifest_cache(
        trip_id TEXT PRIMARY KEY,
        json TEXT NOT NULL,
        server_time TEXT NOT NULL,
        fetched_at TEXT NOT NULL
      )''');
    await db.execute('''
      CREATE TABLE shipment_cache(
        shipment_id TEXT PRIMARY KEY,
        json TEXT NOT NULL,
        server_time TEXT NOT NULL,
        fetched_at TEXT NOT NULL,
        dcn TEXT,
        trip_id TEXT
      )''');
    await db.execute('CREATE INDEX ix_shipment_cache_dcn ON shipment_cache(dcn)');
    await db.execute('''
      CREATE TABLE outbox(
        id TEXT PRIMARY KEY,
        seq INTEGER NOT NULL,
        idempotency_key TEXT NOT NULL,
        method TEXT NOT NULL,
        path TEXT NOT NULL,
        body_json TEXT,
        depends_on TEXT NULL,
        shipment_id TEXT,
        trip_id TEXT,
        kind TEXT NOT NULL,
        created_at_device TEXT NOT NULL,
        status TEXT NOT NULL CHECK (status IN ('PENDING','SENDING','SYNCED','REJECTED')),
        attempts INT NOT NULL DEFAULT 0,
        last_error_code TEXT,
        last_error_message TEXT,
        synced_at TEXT,
        next_attempt_at TEXT,
        server_ref TEXT,
        file_path TEXT,
        confirmed_old INT NOT NULL DEFAULT 0,
        dismissed INT NOT NULL DEFAULT 0,
        title TEXT,
        dcn TEXT
      )''');
    await db.execute('CREATE UNIQUE INDEX ix_outbox_seq ON outbox(seq)');
  }

  /// Removes every cached row and queued record (different driver logged in,
  /// or the driver chose to discard unsynced records on logout).
  Future<void> wipe() async {
    await db.delete('manifest_cache');
    await db.delete('shipment_cache');
    await db.delete('outbox');
  }

  Future<void> close() => db.close();
}
