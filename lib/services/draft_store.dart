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

  /// ينسخ صورة إلى مجلد التطبيق الدائم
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

  /// نسخة دائمة من صورة توقيع خاصة بعنصر واحد
  static Future<String> importSignature(String sourcePath) async {
    final base = await _base();
    final dir = Directory('$base/annotations');
    if (!await dir.exists()) await dir.create(recursive: true);
    final dest = '${dir.path}/s_${DateTime.now().microsecondsSinceEpoch}.png';
    await File(sourcePath).copy(dest);
    return dest;
  }

  /// يحفظ قائمة الصفحات (تُنفَّذ عمليات الحفظ بالترتيب)
  static Future<void> save(List<ScanPage> pages) {
    final snapshot = pages
        .map((p) => ScanPage(
              id: p.id,
              originalPath: p.originalPath,
              displayPath: p.displayPath,
              basePath: p.basePath,
              filter: p.filter,
              quarterTurns: p.quarterTurns,
              fineAngle: p.fineAngle,
              annotations: p.annotations.map((a) => a.copy()).toList(),
            ))
        .toList();
    _queue = _queue.then((_) => _write(snapshot)).catchError((_) {});
    return _queue;
  }

  static Future<void> _write(List<ScanPage> pages) async {
    final base = await _base();
    String rel(String p) =>
        p.startsWith('$base/') ? p.substring(base.length + 1) : p;
    final data = pages
        .map((p) => {
              'id': p.id,
              'original': rel(p.originalPath),
              'display': rel(p.displayPath),
              'base': rel(p.basePath),
              'filter': p.filter.index,
              'turns': p.quarterTurns,
              'angle': p.fineAngle,
              'annotations': p.annotations.map((a) => a.toJson(rel)).toList(),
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
        if (!File(original).existsSync()) continue;
        var display = abs(m['display'] as String);
        if (!File(display).existsSync()) display = original;
        var basePath = m['base'] == null ? display : abs(m['base'] as String);
        if (!File(basePath).existsSync()) basePath = display;
        final filterIndex = (m['filter'] as num?)?.toInt() ?? 1;
        final anns = (m['annotations'] as List<dynamic>? ?? [])
            .map((e) => PageAnnotation.fromJson(e as Map<String, dynamic>, abs))
            .toList();
        pages.add(ScanPage(
          id: m['id'] as String,
          originalPath: original,
          displayPath: display,
          basePath: basePath,
          filter: PageFilter.values[
              filterIndex.clamp(0, PageFilter.values.length - 1).toInt()],
          quarterTurns: (m['turns'] as num?)?.toInt() ?? 0,
          fineAngle: (m['angle'] as num?)?.toDouble() ?? 0,
          annotations: anns,
        ));
      }
      return pages;
    } catch (_) {
      return [];
    }
  }

  /// يحذف كل ملفات صفحة
  static Future<void> deletePageFiles(ScanPage page) async {
    final paths = {
      page.displayPath,
      page.basePath,
      page.originalPath,
      for (final a in page.annotations)
        if (a.imagePath != null) a.imagePath!,
    };
    for (final p in paths) {
      await ImageProcessor.deleteQuietly(p);
    }
  }
}
