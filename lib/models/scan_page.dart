/// أنواع تصحيح الألوان المتاحة لكل صفحة
enum PageFilter { original, autoColor, grayscale, blackWhite }

extension PageFilterLabel on PageFilter {
  String get label {
    switch (this) {
      case PageFilter.original:
        return 'الأصلية';
      case PageFilter.autoColor:
        return 'تحسين تلقائي';
      case PageFilter.grayscale:
        return 'رمادي';
      case PageFilter.blackWhite:
        return 'أبيض وأسود';
    }
  }
}

/// صفحة واحدة داخل المستند
class ScanPage {
  ScanPage({
    required this.id,
    required this.originalPath,
    required this.displayPath,
    this.filter = PageFilter.autoColor,
    this.quarterTurns = 0,
    this.fineAngle = 0,
  });

  final String id;

  /// الصورة الأصلية كما جاءت من الكاميرا (لا تُعدَّل أبداً)
  final String originalPath;

  /// الصورة بعد التعديلات — هي التي تدخل في ملف PDF
  String displayPath;

  PageFilter filter;

  /// تدوير بمقدار 90 درجة (0 إلى 3)
  int quarterTurns;

  /// تصحيح الميل الدقيق بالدرجات (-10 إلى 10)
  double fineAngle;
}
