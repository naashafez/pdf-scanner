import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../screens/pdf_reader_screen.dart';
import 'recent_files.dart';

/// يستقبل ملفات PDF التي يفتحها المستخدم من تطبيقات أخرى
/// ("فتح باستخدام" أو "مشاركة")، ويفتحها في القارئ.
class OpenFileService {
  static const _channel = MethodChannel('pdf_scanner/open_file');
  static GlobalKey<NavigatorState>? _navigator;

  static Future<void> init(GlobalKey<NavigatorState> navigator) async {
    _navigator = navigator;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'openFile' && call.arguments is String) {
        await _open(call.arguments as String);
      }
    });
    try {
      final initial = await _channel.invokeMethod<String>('getInitialFile');
      if (initial != null) await _open(initial);
    } catch (_) {
      // المنصة لا تدعم القناة (مثل آيفون حالياً)
    }
  }

  static Future<void> _open(String tempPath) async {
    final path = await RecentFiles.keepCopy(tempPath);
    final nav = _navigator?.currentState;
    if (nav == null) return;
    nav.push(MaterialPageRoute(builder: (_) => PdfReaderScreen(path: path)));
  }
}
