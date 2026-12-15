import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/services.dart';

import 'app_settings.dart';

enum Sound { tap, success, shutter, delete, error }

/// أصوات قصيرة واهتزاز خفيف لتفاعل أوضح (يمكن إيقافها من الإعدادات)
class Sfx {
  static final Map<Sound, AudioPlayer> _players = {};

  static Future<void> _play(Sound s) async {
    if (!AppSettings.instance.sounds) return;
    try {
      final p = _players[s] ??= AudioPlayer()
        ..setPlayerMode(PlayerMode.lowLatency)
        ..setReleaseMode(ReleaseMode.stop);
      await p.stop();
      await p.play(AssetSource('sounds/${s.name}.wav'), volume: 0.6);
    } catch (_) {
      // الصوت ميزة إضافية — لا نوقف التطبيق بسببها
    }
  }

  static void _haptic(Sound s) {
    if (!AppSettings.instance.haptics) return;
    switch (s) {
      case Sound.tap:
        HapticFeedback.selectionClick();
      case Sound.success:
        HapticFeedback.mediumImpact();
      case Sound.shutter:
        HapticFeedback.lightImpact();
      case Sound.delete:
        HapticFeedback.lightImpact();
      case Sound.error:
        HapticFeedback.heavyImpact();
    }
  }

  static void tap() {
    _haptic(Sound.tap);
    _play(Sound.tap);
  }

  static void success() {
    _haptic(Sound.success);
    _play(Sound.success);
  }

  static void shutter() {
    _haptic(Sound.shutter);
    _play(Sound.shutter);
  }

  static void delete() {
    _haptic(Sound.delete);
    _play(Sound.delete);
  }

  static void error() {
    _haptic(Sound.error);
    _play(Sound.error);
  }
}
