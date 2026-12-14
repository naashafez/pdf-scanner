import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// ملف فُتح مؤخراً في القارئ
class RecentFile {
  RecentFile({
    required this.path,
    required this.name,
    this.lastPage = 1,
    this.pageCount = 0,
    DateTime? openedAt,
  }) : openedAt = openedAt ?? DateTime.now();

  final String path;
  final String name;
  int lastPage;
  int pageCount;
  DateTime openedAt;

  bool get exists => File(path).existsSync();

  Map<String, dynamic> toJson() => {
        'path': path,
        'name': name,
        'page': lastPage,
        'count': pageCount,
        'at': openedAt.millisecondsSinceEpoch,
      };

  static RecentFile fromJson(Map<String, dynamic> m) => RecentFile(
        path: m['path'] as String,
        name: m['name'] as String? ?? '',
        lastPage: (m['page'] as num?)?.toInt() ?? 1,
        pageCount: (m['count'] as num?)?.toInt() ?? 0,
        openedAt: DateTime.fromMillisecondsSinceEpoch(
            (m['at'] as num?)?.toInt() ?? 0),
      );
}

/// قائمة الملفات المفتوحة مؤخراً + آخر صفحة لكل ملف
class RecentFiles extends ChangeNotifier {
  RecentFiles._();
  static final RecentFiles instance = RecentFiles._();

  static const _key = 'recentFiles';
  static const _max = 30;
  final List<RecentFile> items = [];

  Future<void> load() async {
    try {
      final p = await SharedPreferences.getInstance();
      final raw = p.getString(_key);
      if (raw == null) return;
      items
        ..clear()
        ..addAll((jsonDecode(raw) as List<dynamic>)
            .map((e) => RecentFile.fromJson(e as Map<String, dynamic>))
            .where((f) => f.exists));
    } catch (_) {}
  }

  Future<void> _save() async {
    try {
      final p = await SharedPreferences.getInstance();
      await p.setString(_key, jsonEncode(items.map((e) => e.toJson()).toList()));
    } catch (_) {}
  }

  RecentFile? find(String path) {
    for (final f in items) {
      if (f.path == path) return f;
    }
    return null;
  }

  /// يسجل فتح ملف ويعيد سجله (مع آخر صفحة إن وُجدت)
  RecentFile touch(String path) {
    var f = find(path);
    if (f == null) {
      f = RecentFile(path: path, name: path.split('/').last);
    } else {
      items.remove(f);
      f.openedAt = DateTime.now();
    }
    items.insert(0, f);
    if (items.length > _max) items.removeRange(_max, items.length);
    _save();
    notifyListeners();
    return f;
  }

  void updatePage(String path, int page, int count) {
    final f = find(path);
    if (f == null) return;
    f
      ..lastPage = page
      ..pageCount = count;
    _save();
  }

  Future<void> remove(RecentFile f) async {
    items.remove(f);
    // نسخ الملفات المفتوحة من تطبيقات أخرى تُحذف معها
    if (await isImportedCopy(f.path)) {
      try {
        await File(f.path).delete();
      } catch (_) {}
    }
    await _save();
    notifyListeners();
  }

  Future<void> clear() async {
    for (final f in List<RecentFile>.from(items)) {
      if (await isImportedCopy(f.path)) {
        try {
          await File(f.path).delete();
        } catch (_) {}
      }
    }
    items.clear();
    await _save();
    notifyListeners();
  }

  /// مجلد نسخ الملفات القادمة من تطبيقات أخرى
  static Future<Directory> importDir() async {
    final base = await getApplicationSupportDirectory();
    final dir = Directory('${base.path}/opened');
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  }

  static Future<bool> isImportedCopy(String path) async =>
      path.startsWith((await importDir()).path);

  /// ينسخ ملفاً (من مجلد مؤقت) إلى مجلد التطبيق حتى يبقى في "الأخيرة"
  static Future<String> keepCopy(String tempPath) async {
    final dir = await importDir();
    final src = File(tempPath);
    final name = tempPath.split('/').last;
    final size = await src.length();
    var dest = File('${dir.path}/$name');
    // نفس الملف (الاسم والحجم) لا يُنسخ مرتين
    if (await dest.exists() && await dest.length() == size) return dest.path;
    var i = 2;
    while (await dest.exists()) {
      final base = name.replaceAll(RegExp(r'\.pdf$', caseSensitive: false), '');
      dest = File('${dir.path}/$base ($i).pdf');
      i++;
    }
    await src.copy(dest.path);
    return dest.path;
  }
}
