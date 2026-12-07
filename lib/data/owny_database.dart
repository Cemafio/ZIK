import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

class AppDatabase {
  AppDatabase._();
  static final AppDatabase instance = AppDatabase._();

  static const _version = 1;
  static const _fileName = 'aura.db';

  Database? _db;
  Future<Database>? _opening;

  Future<Database> get database {
    final ready = _db;
    if (ready != null) return Future.value(ready);
    return _opening ??= _open();
  }

  Future<Database> _open() async {
    try {
      final path = p.join(await getDatabasesPath(), _fileName);
      final db = await openDatabase(
        path,
        version: _version,
        onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
        onCreate: (db, version) => _createSchema(db),
        onUpgrade: (db, oldVersion, newVersion) => _createSchema(db),
      );
      _db = db;
      return db;
    } catch (_) {
      _opening = null; // permet de réessayer après une erreur
      rethrow;
    }
  }

  /// Toutes les tables de l'app. Chaque ajout futur : augmente _version
  /// et ajoute ici un CREATE TABLE IF NOT EXISTS.
  Future<void> _createSchema(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS artist_profiles (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        normalized_name TEXT NOT NULL UNIQUE,
        aliases TEXT NOT NULL DEFAULT '',
        photo_path TEXT,
        created_at INTEGER NOT NULL
      )
    ''');
  }
}