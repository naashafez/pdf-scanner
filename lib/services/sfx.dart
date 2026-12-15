import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/services.dart';

import 'app_settings.dart';

/// كل صوت يناسب نوع الإجراء
enum Sound {
  tap, // لمسة عادية
  select, // تحديد عنصر
  toggle, // مفتاح تشغيل/إيقاف
  open, // فتح شاشة أو أداة
  pop, // إضافة عنصر
  rotate, // تدوير
  shutter, // التقاط بالكاميرا (خفيف)
  success, // حفظ
  complete, // انتهاء أداة
  delete, // حذف
  error, // خطأ
  page, // تقليب صفحة
}

/// أصوات قصيرة واهتزاز خفيف (يمكن إيقافهما من الإعدادات)
class Sfx {
  static final Map<Sound, AudioPlayer> _players = {};
  static final Map<Sound, DateTime> _last = {};

  static double _volume(Sound s) => switch (s) {
        // مستويات هادئة: اللمسات تكاد تُسمع، والتأكيدات أوضح قليلاً
        Sound.tap || Sound.select || Sound.toggle || Sound.page => 0.18,
        Sound.shutter || Sound.rotate => 0.25,
        _ => 0.32,
      };

  static Future<void> play(Sound s) async {
    _haptic(s);
    if (!AppSettings.instance.sounds) return;
    // منع تكرار نفس الصوت بسرعة كبيرة
    final now = DateTime.now();
    final prev = _last[s];
    if (prev != null && now.difference(prev).inMilliseconds < 120) return;
    _last[s] = now;
    try {
      final p = _players[s] ??= (AudioPlayer()
        // لا نحتاج تتبّع موضع التشغيل (كان يعمل مع كل إطار ويستهلك الجهاز)
        ..positionUpdater = null
        ..setPlayerMode(PlayerMode.lowLatency)
        ..setReleaseMode(ReleaseMode.stop));
      await p.stop();
      await p.play(AssetSource('sounds/${s.name}.wav'), volume: _volume(s));
    } catch (_) {
      // الصوت ميزة إضافية — لا نوقف التطبيق بسببها
    }
  }

  static void _haptic(Sound s) {
    if (!AppSettings.instance.haptics) return;
    switch (s) {
      case Sound.tap:
      case Sound.select:
      case Sound.toggle:
      case Sound.page:
        HapticFeedback.selectionClick();
      case Sound.open:
      case Sound.pop:
      case Sound.rotate:
      case Sound.shutter:
      case Sound.delete:
        HapticFeedback.lightImpact();
      case Sound.success:
      case Sound.complete:
        HapticFeedback.mediumImpact();
      case Sound.error:
        HapticFeedback.heavyImpact();
    }
  }

  static void tap() => play(Sound.tap);
  static void select() => play(Sound.select);
  static void toggle() => play(Sound.toggle);
  static void open() => play(Sound.open);
  static void pop() => play(Sound.pop);
  static void rotate() => play(Sound.rotate);
  static void shutter() => play(Sound.shutter);
  static void success() => play(Sound.success);
  static void complete() => play(Sound.complete);
  static void delete() => play(Sound.delete);
  static void error() => play(Sound.error);
  static void page() => play(Sound.page);
}
