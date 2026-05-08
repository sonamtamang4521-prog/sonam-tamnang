import 'package:sembast/sembast.dart';
import 'package:sembast_web/sembast_web.dart';

class DatabaseHelper {
  static final DatabaseHelper instance = DatabaseHelper._init();
  static Database? _database;

  DatabaseHelper._init();

  // Store = like a table in SQLite
  final _store = intMapStoreFactory.store('emails');

  Future<Database> get database async {
    if (_database != null) return _database!;
    _database = await _initDB();
    return _database!;
  }

  Future<Database> _initDB() async {
    // sembast_web stores data in browser IndexedDB
    final factory = databaseFactoryWeb;
    return await factory.openDatabase('emails.db');
  }

  // ── CREATE ──────────────────────────────────────────────────────────────────
  Future<int> insertEmail(Map<String, dynamic> email) async {
    final db = await database;
    return await _store.add(db, email);
  }

  // Bulk insert
  Future<void> insertAll(List<Map<String, dynamic>> emails) async {
    final db = await database;
    await db.transaction((txn) async {
      for (final email in emails) {
        await _store.add(txn, email);
      }
    });
  }

  // ── READ ────────────────────────────────────────────────────────────────────
  Future<List<Map<String, dynamic>>> getAllEmails() async {
    final db = await database;
    final records = await _store.find(db,
        finder: Finder(sortOrders: [SortOrder(Field.key, false)]));
    return records.map((r) => {
      'id':      r.key,
      'sender':  r.value['sender']  ?? '',
      'subject': r.value['subject'] ?? '',
      'preview': r.value['preview'] ?? '',
      'time':    r.value['time']    ?? '',
      'isRead':  r.value['isRead']  ?? 0,
    }).toList();
  }

  // ── UPDATE ──────────────────────────────────────────────────────────────────
  Future<void> updateEmail(int id, Map<String, dynamic> data) async {
    final db = await database;
    await _store.record(id).update(db, data);
  }

  // ── DELETE ──────────────────────────────────────────────────────────────────
  Future<void> deleteEmail(int id) async {
    final db = await database;
    await _store.record(id).delete(db);
  }

  // Delete everything
  Future<void> clearAll() async {
    final db = await database;
    await _store.delete(db);
  }
}