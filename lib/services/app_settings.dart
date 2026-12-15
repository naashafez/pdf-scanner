import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../l10n/i18n.dart';
import '../models/export_options.dart';
import '../models/scan_page.dart';
import 'ocr_service.dart';

/// إعدادات التطبيق المحفوظة على الجهاز
class AppSettings extends ChangeNotifier {
  AppSettings._();
  static final AppSettings instance = AppSettings._();

  SharedPreferences? _prefs;

  ThemeMode themeMode = ThemeMode.system;
  PageFilter defaultFilter = PageFilter.autoColor;
  ExportQuality exportQuality = ExportQuality.balanced;
  PageSizeOption pageSize = PageSizeOption.a4;
  bool searchable = true;
  OcrEngine ocrEngine = OcrEngine.arabic;

  /// مسار التوقيع المحفوظ (صورة PNG شفافة)
  String? signaturePath;

  /// لغة الواجهة (null = لغة الجهاز)
  String? languageCode;

  /// الأصوات والاهتزاز
  bool sounds = true;

  /// هل شاهد المستخدم شاشات الترحيب؟
  bool onboarded = false;
  bool haptics = true;

  /// القسم المفتوح في الشريط السفلي (يُحفظ عند تغيير اللغة)
  int currentTab = 0;

  Future<void> load() async {
    try {
      final p = await SharedPreferences.getInstance();
      _prefs = p;
      T pick<T>(List<T> values, String key, T fallback) {
        final i = p.getInt(key);
        return (i != null && i >= 0 && i < values.length) ? values[i] : fallback;
      }

      themeMode = pick(ThemeMode.values, 'themeMode', ThemeMode.system);
      defaultFilter = pick(PageFilter.values, 'defaultFilter', PageFilter.autoColor);
      exportQuality =
          pick(ExportQuality.values, 'exportQuality', ExportQuality.balanced);
      pageSize = pick(PageSizeOption.values, 'pageSize', PageSizeOption.a4);
      ocrEngine = pick(OcrEngine.values, 'ocrEngine', OcrEngine.arabic);
      searchable = p.getBool('searchable') ?? true;
      signaturePath = p.getString('signaturePath');
      languageCode = p.getString('language');
      sounds = p.getBool('sounds') ?? true;
      onboarded = p.getBool('onboarded') ?? false;
      haptics = p.getBool('haptics') ?? true;
    } catch (_) {
      // في حال فشل القراءة نستخدم القيم الافتراضية
    }
  }

  void update({
    ThemeMode? themeMode,
    PageFilter? defaultFilter,
    ExportQuality? exportQuality,
    PageSizeOption? pageSize,
    bool? searchable,
    OcrEngine? ocrEngine,
  }) {
    final p = _prefs;
    if (themeMode != null) {
      this.themeMode = themeMode;
      p?.setInt('themeMode', themeMode.index);
    }
    if (defaultFilter != null) {
      this.defaultFilter = defaultFilter;
      p?.setInt('defaultFilter', defaultFilter.index);
    }
    if (exportQuality != null) {
      this.exportQuality = exportQuality;
      p?.setInt('exportQuality', exportQuality.index);
    }
    if (pageSize != null) {
      this.pageSize = pageSize;
      p?.setInt('pageSize', pageSize.index);
    }
    if (searchable != null) {
      this.searchable = searchable;
      p?.setBool('searchable', searchable);
    }
    if (ocrEngine != null) {
      this.ocrEngine = ocrEngine;
      p?.setInt('ocrEngine', ocrEngine.index);
    }
    notifyListeners();
  }

  Future<void> setLanguage(String? code) async {
    languageCode = code;
    if (code == null) {
      await _prefs?.remove('language');
    } else {
      await _prefs?.setString('language', code);
    }
    await I18n.load(I18n.resolve(code));
    notifyListeners();
  }

  void finishOnboarding() {
    onboarded = true;
    _prefs?.setBool('onboarded', true);
    notifyListeners();
  }

  void setSounds(bool v) {
    sounds = v;
    _prefs?.setBool('sounds', v);
    notifyListeners();
  }

  void setHaptics(bool v) {
    haptics = v;
    _prefs?.setBool('haptics', v);
    notifyListeners();
  }

  void setSignature(String? path) {
    signaturePath = path;
    if (path == null) {
      _prefs?.remove('signaturePath');
    } else {
      _prefs?.setString('signaturePath', path);
    }
    notifyListeners();
  }
}
