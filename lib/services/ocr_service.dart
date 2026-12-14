import 'package:flutter_tesseract_ocr/flutter_tesseract_ocr.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import '../l10n/i18n.dart';

/// محرك استخراج النص
enum OcrEngine { arabic, latin }

extension OcrEngineLabel on OcrEngine {
  String get label {
    switch (this) {
      case OcrEngine.arabic:
        return tr('ocr_10');
      case OcrEngine.latin:
        return tr('ocr_11');
    }
  }
}

/// سطر نص مع موقعه داخل الصورة (بالبكسل) — يُستخدم لجعل PDF قابلاً للبحث
class OcrLine {
  const OcrLine(this.text, this.left, this.top, this.width, this.height);
  final String text;
  final double left;
  final double top;
  final double width;
  final double height;
}

/// استخراج النص من الصور — يعمل بالكامل على الجهاز وبدون إنترنت.
/// - العربية: محرك Tesseract (ملفات اللغة داخل التطبيق)
/// - الإنجليزية: Google ML Kit (أسرع وأدق للحروف اللاتينية)
class OcrService {
  static Future<String> recognize(
    List<String> imagePaths, {
    OcrEngine engine = OcrEngine.arabic,
    void Function(int done)? onProgress,
  }) async {
    final buffer = StringBuffer();
    void addPage(int i, String text) {
      if (imagePaths.length > 1) buffer.writeln(tr('ocr_12', {'p0': i + 1}));
      buffer.writeln(text.trim());
      buffer.writeln();
      onProgress?.call(i + 1);
    }

    if (engine == OcrEngine.arabic) {
      for (var i = 0; i < imagePaths.length; i++) {
        final text = await FlutterTesseractOcr.extractText(
          imagePaths[i],
          language: 'ara+eng',
          args: {
            'psm': '3',
            'preserve_interword_spaces': '1',
          },
        );
        addPage(i, text);
      }
    } else {
      final recognizer = TextRecognizer(script: TextRecognitionScript.latin);
      try {
        for (var i = 0; i < imagePaths.length; i++) {
          final result = await recognizer
              .processImage(InputImage.fromFilePath(imagePaths[i]));
          addPage(i, result.text);
        }
      } finally {
        await recognizer.close();
      }
    }
    return buffer.toString().trim();
  }

  /// يستخرج أسطر النص مع مواقعها لكل صورة (للحروف اللاتينية)
  static Future<List<List<OcrLine>>> lines(
    List<String> imagePaths, {
    void Function(int done)? onProgress,
  }) async {
    final recognizer = TextRecognizer(script: TextRecognitionScript.latin);
    final all = <List<OcrLine>>[];
    try {
      for (var i = 0; i < imagePaths.length; i++) {
        final result =
            await recognizer.processImage(InputImage.fromFilePath(imagePaths[i]));
        final pageLines = <OcrLine>[];
        for (final block in result.blocks) {
          for (final line in block.lines) {
            final r = line.boundingBox;
            pageLines.add(OcrLine(line.text, r.left, r.top, r.width, r.height));
          }
        }
        all.add(pageLines);
        onProgress?.call(i + 1);
      }
    } finally {
      await recognizer.close();
    }
    return all;
  }
}
