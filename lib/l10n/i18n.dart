import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';

/// اللغات المدعومة: الرمز ← اسم اللغة بلغتها
const Map<String, String> kLanguages = {
  'ar': 'العربية',
  'en': 'English',
  'fr': 'Français',
  'es': 'Español',
  'de': 'Deutsch',
  'pt': 'Português',
  'ru': 'Русский',
  'tr': 'Türkçe',
  'hi': 'हिन्दी',
  'zh': '中文',
};

/// نصوص الواجهة لكل لغة (ملفات assets/i18n/<code>.json)
class I18n {
  static Map<String, String> _strings = {};
  static Map<String, String> _fallback = {};
  static String code = 'ar';

  /// يحوّل إعداد المستخدم (null = لغة الجهاز) إلى لغة مدعومة
  static String resolve(String? preferred) {
    if (preferred != null && kLanguages.containsKey(preferred)) return preferred;
    final device = ui.PlatformDispatcher.instance.locale.languageCode;
    return kLanguages.containsKey(device) ? device : 'en';
  }

  static Future<Map<String, String>> _read(String c) async {
    try {
      final raw = await rootBundle.loadString('assets/i18n/$c.json');
      return (jsonDecode(raw) as Map<String, dynamic>)
          .map((k, v) => MapEntry(k, v.toString()));
    } catch (_) {
      return {};
    }
  }

  static Future<void> load(String c) async {
    code = c;
    _fallback = await _read('en');
    _strings = c == 'en' ? _fallback : await _read(c);
  }

  static bool get isRtl => code == 'ar';
}

/// ترجمة نص بالمفتاح، مع تعويض {p0} {p1} …
String tr(String key, [Map<String, Object?>? args]) {
  var s = I18n._strings[key] ?? I18n._fallback[key] ?? key;
  if (args != null) {
    args.forEach((k, v) => s = s.replaceAll('{$k}', '$v'));
  }
  return s;
}
