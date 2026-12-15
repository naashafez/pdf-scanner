import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;
import 'package:path_provider/path_provider.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:printing/printing.dart';

import 'docx_writer.dart';
import 'pdf_service.dart';

/// مستوى الضغط
enum CompressLevel { low, medium, strong }

extension CompressLevelInfo on CompressLevel {
  double get dpi => switch (this) {
        CompressLevel.low => 150,
        CompressLevel.medium => 110,
        CompressLevel.strong => 80,
      };
  int get quality => switch (this) {
        CompressLevel.low => 80,
        CompressLevel.medium => 62,
        CompressLevel.strong => 45,
      };
}

/// أدوات PDF. العمليات على الصفحات (دمج، تقسيم، تدوير، حذف، ترتيب)
/// تحافظ على المحتوى الأصلي كما هو (نص قابل للتحديد وجودة كاملة).
class PdfTools {
  static const _dpi = 200.0;

  static String bareName(String path) => path
      .split('/')
      .last
      .replaceAll(RegExp(r'\.pdf$', caseSensitive: false), '');

  static Future<File> _save(Uint8List bytes, String name) async {
    final f = await PdfService.uniqueFile(PdfService.safeName(name));
    await f.writeAsBytes(bytes);
    return f;
  }

  /// مجلد الملفات الناتجة غير PDF (صور، Word، نص)
  static Future<Directory> exportsDir() async {
    final docs = await getApplicationDocumentsDirectory();
    final dir = Directory('${docs.path}/exports');
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  }

  static Future<File> _uniqueExport(String name, String ext) async {
    final dir = await exportsDir();
    final clean = PdfService.safeName(name);
    var f = File('${dir.path}/$clean.$ext');
    var i = 2;
    while (await f.exists()) {
      f = File('${dir.path}/$clean ($i).$ext');
      i++;
    }
    return f;
  }

  /// يفتح ملفاً، يبني قائمة صفحات جديدة منه، ويحفظها كملف جديد.
  /// (التعديل على مستند جديد — تعديل صفحات الملف المفتوح نفسه لا يُحفظ)
  static Future<File> rebuild(
    String path,
    String name,
    List<PdfPage> Function(List<PdfPage> pages) build, {
    String? password,
  }) async {
    final src = await PdfDocument.openFile(path,
        passwordProvider: password == null ? null : () => password);
    PdfDocument? out;
    try {
      out = await PdfDocument.createNew(
          sourceName: 'edit_${DateTime.now().microsecondsSinceEpoch}');
      out.pages = build(src.pages.toList());
      final bytes = await out.encodePdf();
      return await _save(bytes, name);
    } finally {
      await out?.dispose();
      await src.dispose();
    }
  }

  static Future<int> pageCount(String path) async {
    final doc = await PdfDocument.openFile(path);
    try {
      return doc.pages.length;
    } finally {
      await doc.dispose();
    }
  }

  /// دمج عدة ملفات بالترتيب
  static Future<File> merge(List<File> files, String name,
      {void Function(String message)? onProgress}) async {
    final docs = <PdfDocument>[];
    try {
      for (var i = 0; i < files.length; i++) {
        onProgress?.call('${i + 1}/${files.length}');
        docs.add(await PdfDocument.openFile(files[i].path));
      }
      final out = await PdfDocument.createNew(
          sourceName: 'merge_${DateTime.now().microsecondsSinceEpoch}');
      docs.add(out);
      out.pages = [
        for (final d in docs.sublist(0, docs.length - 1)) ...d.pages,
      ];
      final bytes = await out.encodePdf();
      return await _save(bytes, name);
    } finally {
      for (final d in docs.reversed) {
        await d.dispose();
      }
    }
  }

  /// يحفظ كل مجموعة صفحات في ملف مستقل
  static Future<List<File>> splitGroups(
    String path,
    List<List<int>> groups,
    String baseName,
  ) async {
    final src = await PdfDocument.openFile(path);
    final files = <File>[];
    try {
      for (var g = 0; g < groups.length; g++) {
        final out = await PdfDocument.createNew(
            sourceName: 'split_${g}_${DateTime.now().microsecondsSinceEpoch}');
        try {
          out.pages = [for (final n in groups[g]) src.pages[n - 1]];
          final first = groups[g].first, last = groups[g].last;
          final suffix = first == last ? '$first' : '$first-$last';
          files.add(await _save(await out.encodePdf(), '$baseName ($suffix)'));
        } finally {
          await out.dispose();
        }
      }
      return files;
    } finally {
      await src.dispose();
    }
  }

  /// يحلل نصاً مثل "1-3, 5, 8-10" إلى مجموعات صفحات
  static List<List<int>>? parseRanges(String text, int pageCount) {
    final groups = <List<int>>[];
    for (final part in text.split(RegExp(r'[,،;\s]+'))) {
      if (part.trim().isEmpty) continue;
      final m = RegExp(r'^(\d+)(?:-(\d+))?$').firstMatch(part.trim());
      if (m == null) return null;
      final a = int.parse(m.group(1)!);
      final b = m.group(2) == null ? a : int.parse(m.group(2)!);
      if (a < 1 || b > pageCount || a > b) return null;
      groups.add([for (var i = a; i <= b; i++) i]);
    }
    return groups.isEmpty ? null : groups;
  }

  /// ضغط: يعيد رسم الصفحات كصور بدقة وجودة أقل
  static Future<File> compress(
    String path,
    CompressLevel level,
    String name, {
    void Function(int page, int total)? onProgress,
  }) async {
    final bytes = await File(path).readAsBytes();
    final total = await pageCount(path);
    final docs = <PdfDocument>[];
    try {
      final pages = <PdfPage>[];
      var i = 0;
      await for (final r in Printing.raster(bytes, dpi: level.dpi)) {
        i++;
        onProgress?.call(i, total);
        final jpg = await compute(
            _encode, _RasterJob(r.pixels, r.width, r.height, false, level.quality));
        final d = await PdfDocument.createFromJpegData(
          jpg,
          width: r.width * 72 / level.dpi,
          height: r.height * 72 / level.dpi,
          sourceName: 'c_${i}_${DateTime.now().microsecondsSinceEpoch}',
        );
        docs.add(d);
        pages.add(d.pages.first);
      }
      final out = await PdfDocument.createNew(
          sourceName: 'compress_${DateTime.now().microsecondsSinceEpoch}');
      docs.add(out);
      out.pages = pages;
      return _save(await out.encodePdf(), name);
    } finally {
      for (final d in docs) {
        await d.dispose();
      }
    }
  }

  /// يحوّل صفحة واحدة (تبدأ من 0) إلى صورة JPG
  static Future<Uint8List> pageToJpg(Uint8List pdfBytes, int pageIndex,
      {double dpi = _dpi}) async {
    await for (final page
        in Printing.raster(pdfBytes, pages: [pageIndex], dpi: dpi)) {
      return compute(
          _encode, _RasterJob(page.pixels, page.width, page.height, false, 88));
    }
    throw StateError('page $pageIndex not found');
  }

  /// يحوّل صفحات ملف PDF إلى صور JPG أو PNG ويعيد مساراتها
  static Future<List<String>> toImages(
    File file, {
    bool png = false,
    double dpi = _dpi,
    void Function(int page)? onProgress,
  }) async {
    final bytes = await file.readAsBytes();
    final dir = await exportsDir();
    final base = bareName(file.path);
    final ext = png ? 'png' : 'jpg';
    final paths = <String>[];
    var i = 0;
    await for (final page in Printing.raster(bytes, dpi: dpi)) {
      i++;
      onProgress?.call(i);
      final data = await compute(
          _encode, _RasterJob(page.pixels, page.width, page.height, png, 90));
      var out = File('${dir.path}/$base - $i.$ext');
      var n = 2;
      while (await out.exists()) {
        out = File('${dir.path}/$base - $i ($n).$ext');
        n++;
      }
      await out.writeAsBytes(data);
      paths.add(out.path);
    }
    return paths;
  }

  /// نص كل صفحة
  static Future<List<String>> extractText(
    String path, {
    void Function(int page, int total)? onProgress,
  }) async {
    final doc = await PdfDocument.openFile(path);
    try {
      final texts = <String>[];
      for (var i = 0; i < doc.pages.length; i++) {
        onProgress?.call(i + 1, doc.pages.length);
        texts.add((await doc.pages[i].loadSearchText(ensureLoaded: true)) ?? '');
      }
      return texts;
    } finally {
      await doc.dispose();
    }
  }

  static Future<File> toWord(String path, String name,
      {void Function(int page, int total)? onProgress}) async {
    final texts = await extractText(path, onProgress: onProgress);
    final f = await _uniqueExport(name, 'docx');
    await f.writeAsBytes(DocxWriter.build(texts));
    return f;
  }

  static Future<File> saveText(String text, String name) async {
    final f = await _uniqueExport(name, 'txt');
    await f.writeAsString(text);
    return f;
  }
}

class _RasterJob {
  const _RasterJob(this.rgba, this.width, this.height, this.png, this.quality);
  final Uint8List rgba;
  final int width;
  final int height;
  final bool png;
  final int quality;
}

Uint8List _encode(_RasterJob job) {
  final im = img.Image.fromBytes(
    width: job.width,
    height: job.height,
    bytes: job.rgba.buffer,
    bytesOffset: job.rgba.offsetInBytes,
    numChannels: 4,
    order: img.ChannelOrder.rgba,
  );
  // خلفية بيضاء للمناطق الشفافة
  final out = img.Image(width: job.width, height: job.height, numChannels: 3);
  img.fill(out, color: img.ColorRgb8(255, 255, 255));
  img.compositeImage(out, im);
  return job.png ? img.encodePng(out, level: 6) : img.encodeJpg(out, quality: job.quality);
}
