
import '../l10n/i18n.dart';/// أنواع تصحيح الألوان المتاحة لكل صفحة
enum PageFilter { original, autoColor, grayscale, blackWhite }

extension PageFilterLabel on PageFilter {
  String get label {
    switch (this) {
      case PageFilter.original:
        return tr('scan_page_1');
      case PageFilter.autoColor:
        return tr('scan_page_2');
      case PageFilter.grayscale:
        return tr('scan_page_3');
      case PageFilter.blackWhite:
        return tr('scan_page_4');
    }
  }
}

enum AnnotationType { signature, text }

/// عنصر فوق الصفحة: توقيع أو نص.
/// الموقع والحجم نسبيان (0 إلى 1) حتى يبقيا صحيحين بأي دقة.
class PageAnnotation {
  PageAnnotation({
    required this.type,
    this.text = '',
    this.imagePath,
    this.x = 0.5,
    this.y = 0.8,
    this.size = 0.3,
    this.color = 0xFF0D2A8A,
  });

  final AnnotationType type;
  String text;

  /// صورة التوقيع (PNG شفافة)
  String? imagePath;

  /// مركز العنصر نسبةً لعرض/ارتفاع الصفحة
  double x;
  double y;

  /// التوقيع: عرضه نسبةً لعرض الصفحة — النص: حجم الخط نسبةً لعرض الصفحة
  double size;

  int color;

  PageAnnotation copy() => PageAnnotation(
        type: type,
        text: text,
        imagePath: imagePath,
        x: x,
        y: y,
        size: size,
        color: color,
      );

  Map<String, dynamic> toJson(String Function(String) rel) => {
        'type': type.index,
        'text': text,
        if (imagePath != null) 'image': rel(imagePath!),
        'x': x,
        'y': y,
        'size': size,
        'color': color,
      };

  static PageAnnotation fromJson(
      Map<String, dynamic> m, String Function(String) abs) {
    final t = (m['type'] as num?)?.toInt() ?? 1;
    return PageAnnotation(
      type: AnnotationType.values[t.clamp(0, 1).toInt()],
      text: m['text'] as String? ?? '',
      imagePath: m['image'] == null ? null : abs(m['image'] as String),
      x: (m['x'] as num?)?.toDouble() ?? 0.5,
      y: (m['y'] as num?)?.toDouble() ?? 0.8,
      size: (m['size'] as num?)?.toDouble() ?? 0.3,
      color: (m['color'] as num?)?.toInt() ?? 0xFF0D2A8A,
    );
  }
}

/// صفحة واحدة داخل المستند
class ScanPage {
  ScanPage({
    required this.id,
    required this.originalPath,
    required this.displayPath,
    String? basePath,
    this.filter = PageFilter.autoColor,
    this.quarterTurns = 0,
    this.fineAngle = 0,
    List<PageAnnotation>? annotations,
  })  : basePath = basePath ?? displayPath,
        annotations = annotations ?? [];

  final String id;

  /// الصورة الأصلية كما جاءت من الكاميرا (لا تُعدَّل أبداً)
  final String originalPath;

  /// الصورة بعد تصحيح الألوان والميل (بدون توقيع/نص)
  String basePath;

  /// الصورة النهائية (مع التوقيع والنص) — هي التي تدخل في ملف PDF
  String displayPath;

  PageFilter filter;

  /// تدوير بمقدار 90 درجة (0 إلى 3)
  int quarterTurns;

  /// تصحيح الميل الدقيق بالدرجات (-10 إلى 10)
  double fineAngle;

  /// التوقيعات والنصوص المضافة
  List<PageAnnotation> annotations;
}
