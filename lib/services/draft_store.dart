import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import '../models/scan_page.dart';
import 'image_processor.dart';

/// يحفظ الصفحات الحالية تلقائياً حتى لا تضيع إذا أُغلق التطبيق.
/// تُخزَّن المسارات نسبية لأن مسار مجلد التطبيق على آيفون قد يتغير بعد التحديث.
class DraftStore {
  static Future<void> _queue = Future.value();

  static Future<String> _base() async =>
      (await getApplicationSupportDirectory()).path;

  /// ينسخ صورة الكاميرا/المعرض إلى مجلد التطبيق الدائم
  static Future<String> importOriginal(String sourcePath, String id) async {
    final base = await _base();
    final dir = Directory('$base/originals');
    if (!await dir.exists()) await dir.create(recursive: true);
    var ext = 'jpg';
    final dot = sourcePath.lastIndexOf('.');
    if (dot != -1) {
      final e = sourcePath.substring(dot + 1).toLowerCase();
      if (e.isNotEmpty && e.length <= 5 && !e.contains('/')) ext = e;
    }
    final dest = '${dir.path}/$id.$ext';
    await File(sourcePath).copy(dest);
    return dest;
  }

  /// يحفظ قائمة الصفحات (تُنفَّذ عمليات الحفظ بالترتيب)
  static Future<void> save(List<ScanPage> pages) {
    final snapshot = pages
        .map((p) => _PageRecord(p.id, p.originalPath, p.displayPath,
            p.filter.index, p.quarterTurns, p.fineAngle))
        .toList();
    _queue = _queue.then((_) => _write(snapshot)).catchError((_) {});
    return _queue;
  }

  static Future<void> _write(List<_PageRecord> records) async {
    final base = await _base();
    String rel(String p) =>
        p.startsWith('$base/') ? p.substring(base.length + 1) : p;
    final data = records
        .map((r) => {
              'id': r.id,
              'original': rel(r.original),
              'display': rel(r.display),
              'filter': r.filter,
              'turns': r.turns,
              'angle': r.angle,
            })
        .toList();
    final file = File('$base/draft.json');
    final tmp = File('$base/draft.json.tmp');
    await tmp.writeAsString(jsonEncode(data), flush: true);
    await tmp.rename(file.path);
  }

  /// يستعيد الصفحات المحفوظة من آخر جلسة
  static Future<List<ScanPage>> load() async {
    try {
      final base = await _base();
      final file = File('$base/draft.json');
      if (!await file.exists()) return [];
      final list = jsonDecode(await file.readAsString()) as List<dynamic>;
      String abs(String p) => p.startsWith('/') ? p : '$base/$p';

      final pages = <ScanPage>[];
      for (final item in list) {
        final m = item as Map<String, dynamic>;
        final original = abs(m['original'] as String);
        var display = abs(m['display'] as String);
        if (!File(original).existsSync()) continue;
        if (!File(display).existsSync()) display = original;
        final filterIndex = (m['filter'] as num?)?.toInt() ?? 1;
        pages.add(ScanPage(
          id: m['id'] as String,
          originalPath: original,
          displayPath: display,
          filter: PageFilter.values[
              filterIndex.clamp(0, PageFilter.values.length - 1).toInt()],
          quarterTurns: (m['turns'] as num?)?.toInt() ?? 0,
          fineAngle: (m['angle'] as num?)?.toDouble() ?? 0,
        ));
      }
      return pages;
    } catch (_) {
      return [];
    }
  }

  /// يحذف ملفات صفحة (الأصل والنسخة المعدّلة)
  static Future<void> deletePageFiles(ScanPage page) async {
    await ImageProcessor.deleteQuietly(page.displayPath);
    if (page.originalPath != page.displayPath) {
      await ImageProcessor.deleteQuietly(page.originalPath);
    }
  }
}

class _PageRecord {
  const _PageRecord(this.id, this.original, this.display, this.filter,
      this.turns, this.angle);
  final String id;
  final String original;
  final String display;
  final int filter;
  final int turns;
  final double angle;
}
