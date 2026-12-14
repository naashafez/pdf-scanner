import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image/image.dart' as img;
import 'package:path_provider/path_provider.dart';

import '../models/scan_page.dart';

/// يدمج التوقيعات والنصوص داخل صورة الصفحة
class AnnotationBaker {
  static int _counter = 0;

  static Future<String> bake(
    String basePath,
    List<PageAnnotation> annotations, {
    int jpegQuality = 88,
  }) async {
    final base = await _decode(await File(basePath).readAsBytes());
    final w = base.width.toDouble();
    final h = base.height.toDouble();

    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    canvas.drawImage(base, Offset.zero, Paint()..filterQuality = FilterQuality.high);

    for (final a in annotations) {
      final center = Offset(a.x * w, a.y * h);
      if (a.type == AnnotationType.signature) {
        final path = a.imagePath;
        if (path == null || !File(path).existsSync()) continue;
        final sig = await _decode(await File(path).readAsBytes());
        final sw = a.size * w;
        final sh = sw * sig.height / sig.width;
        final dst = Rect.fromCenter(center: center, width: sw, height: sh);
        canvas.drawImageRect(
          sig,
          Rect.fromLTWH(0, 0, sig.width.toDouble(), sig.height.toDouble()),
          dst,
          Paint()..filterQuality = FilterQuality.high,
        );
      } else {
        final tp = textPainterFor(a, w);
        tp.paint(canvas, center - Offset(tp.width / 2, tp.height / 2));
      }
    }

    final out = await recorder.endRecording().toImage(base.width, base.height);
    final data = await out.toByteData(format: ui.ImageByteFormat.rawRgba);

    final dir = Directory('${(await getApplicationSupportDirectory()).path}/pages');
    if (!await dir.exists()) await dir.create(recursive: true);
    final outPath =
        '${dir.path}/a_${DateTime.now().microsecondsSinceEpoch}_${_counter++}.jpg';
    await compute(
      _encode,
      _EncodeJob(data!.buffer.asUint8List(), base.width, base.height, outPath,
          jpegQuality),
    );
    return outPath;
  }

  /// نفس طريقة رسم النص تُستخدم في المعاينة والدمج
  static TextPainter textPainterFor(PageAnnotation a, double pageWidth) {
    final tp = TextPainter(
      text: TextSpan(
        text: a.text,
        style: TextStyle(
          color: Color(a.color),
          fontSize: a.size * pageWidth,
          fontWeight: FontWeight.w600,
          height: 1.2,
        ),
      ),
      textAlign: TextAlign.center,
      textDirection: TextDirection.rtl,
    )..layout();
    return tp;
  }

  static Future<ui.Image> _decode(Uint8List bytes) async {
    final codec = await ui.instantiateImageCodec(bytes);
    final frame = await codec.getNextFrame();
    return frame.image;
  }
}

class _EncodeJob {
  const _EncodeJob(this.rgba, this.width, this.height, this.path, this.quality);
  final Uint8List rgba;
  final int width;
  final int height;
  final String path;
  final int quality;
}

void _encode(_EncodeJob job) {
  final im = img.Image.fromBytes(
    width: job.width,
    height: job.height,
    bytes: job.rgba.buffer,
    numChannels: 4,
    order: img.ChannelOrder.rgba,
  ).convert(numChannels: 3);
  File(job.path).writeAsBytesSync(img.encodeJpg(im, quality: job.quality));
}
