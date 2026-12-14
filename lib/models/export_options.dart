/// جودة/حجم ملف PDF
enum ExportQuality { small, balanced, high }

extension ExportQualityInfo on ExportQuality {
  String get label {
    switch (this) {
      case ExportQuality.small:
        return 'صغير';
      case ExportQuality.balanced:
        return 'متوازن';
      case ExportQuality.high:
        return 'عالي';
    }
  }

  String get hint {
    switch (this) {
      case ExportQuality.small:
        return 'أصغر حجم — مناسب للواتساب والإيميل';
      case ExportQuality.balanced:
        return 'جودة جيدة وحجم معقول';
      case ExportQuality.high:
        return 'أعلى جودة — مناسب للطباعة';
    }
  }

  /// أطول ضلع للصورة بالبكسل
  int get maxSide {
    switch (this) {
      case ExportQuality.small:
        return 1600;
      case ExportQuality.balanced:
        return 2400;
      case ExportQuality.high:
        return 3508; // A4 بدقة 300 نقطة/بوصة
    }
  }

  int get jpegQuality {
    switch (this) {
      case ExportQuality.small:
        return 60;
      case ExportQuality.balanced:
        return 85;
      case ExportQuality.high:
        return 92;
    }
  }
}

/// مقاس صفحة PDF
enum PageSizeOption { a4, letter, fit }

extension PageSizeOptionLabel on PageSizeOption {
  String get label {
    switch (this) {
      case PageSizeOption.a4:
        return 'A4';
      case PageSizeOption.letter:
        return 'Letter';
      case PageSizeOption.fit:
        return 'مثل الصورة';
    }
  }
}

class ExportOptions {
  const ExportOptions({
    required this.fileName,
    this.quality = ExportQuality.balanced,
    this.pageSize = PageSizeOption.a4,
    this.searchable = true,
  });

  final String fileName;
  final ExportQuality quality;
  final PageSizeOption pageSize;

  /// إضافة طبقة نص مخفية تجعل الملف قابلاً للبحث والنسخ
  final bool searchable;
}
