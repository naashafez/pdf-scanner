import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import 'pdf_service.dart';
import '../l10n/i18n.dart';

/// أدوات على ملفات PDF المحفوظة: دمج، وتحويل إلى صور
class PdfTools {
  static const _dpi = 200.0;

  /// يدمج عدة ملفات PDF في ملف واحد (بالترتيب المعطى)
  static Future<File> merge(
    List<File> files,
    String name, {
    void Function(String message)? onProgress,
  }) async {
    final doc = pw.Document(creator: 'PDF Scanner');
    var pageNo = 0;
    for (var f = 0; f < files.length; f++) {
      final bytes = await files[f].readAsBytes();
      await for (final page in Printing.raster(bytes, dpi: _dpi)) {
        pageNo++;
        onProgress?.call(tr('pdf_tools_1', {'p0': f + 1, 'p1': files.length, 'p2': pageNo}));
        final jpg = await compute(
            _toJpg, _RasterJob(page.pixels, page.width, page.height));
        final image = pw.MemoryImage(jpg);
        final format = PdfPageFormat(
            page.width * 72 / _dpi, page.height * 72 / _dpi);
        doc.addPage(pw.Page(
          pageFormat: format,
          margin: pw.EdgeInsets.zero,
          build: (_) => pw.SizedBox(
            width: format.width,
            height: format.height,
            child: pw.Image(image, fit: pw.BoxFit.fill),
          ),
        ));
      }
    }
    final file = await PdfService.uniqueFile(PdfService.safeName(name));
    await file.writeAsBytes(await doc.save());
    return file;
  }

  /// يحوّل صفحة واحدة (تبدأ من 0) إلى صورة JPG
  static Future<Uint8List> pageToJpg(Uint8List pdfBytes, int pageIndex,
      {double dpi = _dpi}) async {
    await for (final page
        in Printing.raster(pdfBytes, pages: [pageIndex], dpi: dpi)) {
      return compute(_toJpg, _RasterJob(page.pixels, page.width, page.height));
    }
    throw StateError('page $pageIndex not found');
  }

  /// يحوّل صفحات ملف PDF إلى صور JPG ويعيد مساراتها
  static Future<List<String>> toImages(
    File file, {
    void Function(int page)? onProgress,
  }) async {
    final bytes = await file.readAsBytes();
    final tmp = await getTemporaryDirectory();
    final dir = Directory('${tmp.path}/pdf_images');
    if (await dir.exists()) await dir.delete(recursive: true);
    await dir.create(recursive: true);

    final base = file.path.split('/').last.replaceAll(
        RegExp(r'\.pdf$', caseSensitive: false), '');
    final paths = <String>[];
    var i = 0;
    await for (final page in Printing.raster(bytes, dpi: _dpi)) {
      i++;
      onProgress?.call(i);
      final jpg =
          await compute(_toJpg, _RasterJob(page.pixels, page.width, page.height));
      final path = '${dir.path}/$base - $i.jpg';
      await File(path).writeAsBytes(jpg);
      paths.add(path);
    }
    return paths;
  }
}

class _RasterJob {
  const _RasterJob(this.rgba, this.width, this.height);
  final Uint8List rgba;
  final int width;
  final int height;
}

Uint8List _toJpg(_RasterJob job) {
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
  return img.encodeJpg(out, quality: 85);
}
