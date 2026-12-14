import 'dart:io';
import 'dart:math' as math;

import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../models/export_options.dart';
import 'ocr_service.dart';
import '../l10n/i18n.dart';

/// صفحة جاهزة للتصدير: صورة + (اختياري) أسطر النص لطبقة البحث
class PdfPageInput {
  const PdfPageInput(this.imagePath, [this.lines]);
  final String imagePath;
  final List<OcrLine>? lines;
}

class PdfService {
  /// المجلد الذي تُحفظ فيه ملفات PDF داخل التطبيق
  static Future<Directory> outputDir() async {
    final docs = await getApplicationDocumentsDirectory();
    final dir = Directory('${docs.path}/pdfs');
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  }

  /// ينشئ ملف PDF من الصفحات
  static Future<File> create(
    List<PdfPageInput> pages,
    String name, {
    PageSizeOption pageSize = PageSizeOption.a4,
  }) async {
    final doc = pw.Document(creator: 'PDF Scanner');
    final font = pw.Font.helvetica();

    for (final page in pages) {
      final image = pw.MemoryImage(await File(page.imagePath).readAsBytes());
      final iw = (image.width ?? 1000).toDouble();
      final ih = (image.height ?? 1414).toDouble();
      final format = _formatFor(pageSize, iw, ih);

      // موضع الصورة داخل الصفحة (تحتويها بالكامل وفي المنتصف)
      final scale = math.min(format.width / iw, format.height / ih);
      final dw = iw * scale;
      final dh = ih * scale;
      final ox = (format.width - dw) / 2;
      final oy = (format.height - dh) / 2;

      final children = <pw.Widget>[
        pw.Positioned(
          left: ox,
          top: oy,
          child: pw.Image(image, width: dw, height: dh, fit: pw.BoxFit.fill),
        ),
      ];

      // طبقة النص المخفية: غير مرئية لكن يمكن البحث فيها ونسخها
      for (final line in page.lines ?? <OcrLine>[]) {
        final text = _latin1(line.text);
        if (text.trim().isEmpty) continue;
        children.add(
          pw.Positioned(
            left: ox + line.left * scale,
            top: oy + line.top * scale,
            child: pw.Text(
              text,
              softWrap: false,
              style: pw.TextStyle(
                font: font,
                fontSize: math.max(1.0, line.height * scale * 0.8),
                renderingMode: PdfTextRenderingMode.invisible,
              ),
            ),
          ),
        );
      }

      doc.addPage(
        pw.Page(
          pageFormat: format,
          margin: pw.EdgeInsets.zero,
          build: (_) => pw.SizedBox(
            width: format.width,
            height: format.height,
            child: pw.Stack(children: children),
          ),
        ),
      );
    }

    final file = await uniqueFile(name);
    await file.writeAsBytes(await doc.save());
    return file;
  }

  /// مسار ملف جديد باسم غير مستخدم
  static Future<File> uniqueFile(String name) async {
    final dir = await outputDir();
    var file = File('${dir.path}/$name.pdf');
    var i = 2;
    while (await file.exists()) {
      file = File('${dir.path}/$name ($i).pdf');
      i++;
    }
    return file;
  }

  static PdfPageFormat _formatFor(PageSizeOption size, double iw, double ih) {
    final landscape = iw > ih;
    switch (size) {
      case PageSizeOption.a4:
        return landscape ? PdfPageFormat.a4.landscape : PdfPageFormat.a4;
      case PageSizeOption.letter:
        return landscape ? PdfPageFormat.letter.landscape : PdfPageFormat.letter;
      case PageSizeOption.fit:
        // عرض A4 مع ارتفاع يطابق نسبة الصورة
        final width = landscape ? PdfPageFormat.a4.height : PdfPageFormat.a4.width;
        return PdfPageFormat(width, width * ih / iw);
    }
  }

  /// الخط المدمج يدعم الحروف اللاتينية فقط؛ نحوّل أو نحذف ما سواها
  static String _latin1(String input) {
    const map = {
      0x2018: "'", 0x2019: "'", 0x201C: '"', 0x201D: '"',
      0x2013: '-', 0x2014: '-', 0x2022: '*', 0x2026: '...',
    };
    final out = StringBuffer();
    for (final r in input.runes) {
      if ((r >= 32 && r <= 126) || (r >= 160 && r <= 255)) {
        out.writeCharCode(r);
      } else if (map.containsKey(r)) {
        out.write(map[r]);
      }
    }
    return out.toString();
  }

  /// يزيل الرموز غير المسموحة في أسماء الملفات
  static String safeName(String input) {
    final cleaned = input.replaceAll(RegExp(r'[\\/:*?"<>|]'), '').trim();
    return cleaned.isEmpty ? tr('pdf_1') : cleaned;
  }
}
