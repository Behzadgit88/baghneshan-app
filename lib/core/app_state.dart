import 'dart:convert';

import 'package:flutter/foundation.dart';

import 'models.dart';
import 'storage.dart';

/// وضعیت کلی برنامه: فهرست پروژه‌ها و پروژه فعلی.
class AppState extends ChangeNotifier {
  final Storage _storage = Storage();
  List<Project> projects = [];
  Project? current;
  bool loaded = false;

  static const _kCurrent = 'current_project';

  Future<void> load() async {
    projects = await _storage.loadAll();
    final id = await _storage.getPref(_kCurrent);
    if (id != null) {
      for (final p in projects) {
        if (p.id == id) current = p;
      }
    }
    loaded = true;
    notifyListeners();
  }

  String _newId() => DateTime.now().microsecondsSinceEpoch.toRadixString(36);

  Future<Project> createProject(String name) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final p = Project(
      id: _newId(),
      name: name.trim().isEmpty ? 'پروژه بدون نام' : name.trim(),
      createdAt: now,
      updatedAt: now,
    );
    projects.insert(0, p);
    current = p;
    await _storage.save(p);
    await _storage.setPref(_kCurrent, p.id);
    notifyListeners();
    return p;
  }

  Future<void> select(Project p) async {
    current = p;
    await _storage.setPref(_kCurrent, p.id);
    notifyListeners();
  }

  /// ذخیره تغییرات پروژه (هر تغییر فوراً روی گوشی نوشته می‌شود).
  Future<void> save(Project p) async {
    p.updatedAt = DateTime.now().millisecondsSinceEpoch;
    await _storage.save(p);
    notifyListeners();
  }

  Future<void> rename(Project p, String name) async {
    p.name = name.trim().isEmpty ? p.name : name.trim();
    await save(p);
  }

  Future<void> deleteProject(Project p) async {
    projects.removeWhere((e) => e.id == p.id);
    await _storage.delete(p.id);
    if (current?.id == p.id) {
      current = null;
      await _storage.setPref(_kCurrent, '');
    }
    notifyListeners();
  }

  /// بازیابی از پشتیبان JSON. همیشه به‌صورت پروژه جدید اضافه می‌شود
  /// تا چیزی را روی پروژه موجود بازنویسی نکند.
  Future<Project> importJson(String text) async {
    final decoded = jsonDecode(text);
    if (decoded is! Map || decoded['format'] != 'baghneshan') {
      throw const FormatException('این فایل پشتیبان باغ‌نشان نیست.');
    }
    final p = Project.fromJson(Map<String, dynamic>.from(decoded));
    if (projects.any((e) => e.id == p.id)) {
      p.id = _newId();
      p.name = '${p.name} (بازیابی‌شده)';
    }
    p.updatedAt = DateTime.now().millisecondsSinceEpoch;
    projects.insert(0, p);
    await _storage.save(p);
    current = p;
    await _storage.setPref(_kCurrent, p.id);
    notifyListeners();
    return p;
  }
}

final AppState appState = AppState();
