import 'dart:convert';

import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import 'models.dart';

/// ذخیره‌سازی محلی (SQLite). همه داده‌ها روی گوشی می‌مانند و اینترنت لازم نیست.
class Storage {
  Database? _db;

  Future<Database> _open() async {
    final existing = _db;
    if (existing != null) return existing;
    final dir = await getDatabasesPath();
    final db = await openDatabase(
      p.join(dir, 'baghneshan.db'),
      version: 1,
      onCreate: (db, v) async {
        await db.execute(
            'CREATE TABLE projects (id TEXT PRIMARY KEY, name TEXT, updated INTEGER, json TEXT NOT NULL)');
        await db.execute(
            'CREATE TABLE prefs (k TEXT PRIMARY KEY, v TEXT)');
      },
    );
    _db = db;
    return db;
  }

  Future<List<Project>> loadAll() async {
    final db = await _open();
    final rows = await db.query('projects', orderBy: 'updated DESC');
    final out = <Project>[];
    for (final r in rows) {
      try {
        out.add(Project.fromJson(
            Map<String, dynamic>.from(jsonDecode(r['json'] as String) as Map)));
      } catch (_) {
        // ردیف خراب نادیده گرفته می‌شود
      }
    }
    return out;
  }

  Future<void> save(Project pr) async {
    final db = await _open();
    await db.insert(
      'projects',
      {
        'id': pr.id,
        'name': pr.name,
        'updated': pr.updatedAt,
        'json': jsonEncode(pr.toJson()),
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> delete(String id) async {
    final db = await _open();
    await db.delete('projects', where: 'id = ?', whereArgs: [id]);
  }

  Future<String?> getPref(String key) async {
    final db = await _open();
    final r = await db.query('prefs', where: 'k = ?', whereArgs: [key]);
    if (r.isEmpty) return null;
    return r.first['v'] as String?;
  }

  Future<void> setPref(String key, String value) async {
    final db = await _open();
    await db.insert('prefs', {'k': key, 'v': value},
        conflictAlgorithm: ConflictAlgorithm.replace);
  }
}
