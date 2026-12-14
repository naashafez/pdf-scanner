import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;
import 'package:path_provider/path_provider.dart';

import '../models/scan_page.dart';

/// مهمة معالجة تُرسل إلى Isolate منفصل حتى لا تتجمد الواجهة
class _Job {
  const _Job(this.input, this.output, this.filterIndex, this.quarterTurns,
      this.fineAngle, this.maxSide, this.jpegQuality);

  final String input;
  final String output;
  final int filterIndex;
  final int quarterTurns;
  final double fineAngle;
  final int maxSide;
  final int jpegQuality;
}

class ImageProcessor {
  static int _counter = 0;

  /// يعالج الصورة الأصلية ويحفظ النتيجة كملف JPG جديد ويعيد مساره.
  /// المعالجة تبدأ دائماً من الأصل، فلا تتراكم خسارة الجودة.
  static Future<String> render(
    String originalPath, {
    required PageFilter filter,
    int quarterTurns = 0,
    double fineAngle = 0,
    int maxSide = 2400,
    int jpegQuality = 85,
  }) async {
    final base = await getApplicationSupportDirectory();
    final dir = Directory('${base.path}/pages');
    if (!await dir.exists()) await dir.create(recursive: true);
    final out =
        '${dir.path}/p_${DateTime.now().microsecondsSinceEpoch}_${_counter++}.jpg';
    await compute(
      _run,
      _Job(originalPath, out, filter.index, quarterTurns, fineAngle, maxSide,
          jpegQuality),
    );
    return out;
  }

  /// يجمع وجهي بطاقة الهوية في صفحة A4 واحدة بالمقاس الحقيقي للبطاقة
  static Future<String> composeIdCard(String front, String? back) async {
    final base = await getApplicationSupportDirectory();
    final dir = Directory('${base.path}/originals');
    if (!await dir.exists()) await dir.create(recursive: true);
    final out = '${dir.path}/id_${DateTime.now().microsecondsSinceEpoch}.jpg';
    await compute(_composeIdCard, [front, back ?? '', out]);
    return out;
  }

  static Future<void> deleteQuietly(String path) async {
    try {
      final f = File(path);
      if (await f.exists()) await f.delete();
    } catch (_) {}
  }
}

void _run(_Job job) {
  final decoded = img.decodeImage(File(job.input).readAsBytesSync());
  if (decoded == null) {
    throw const FormatException('تعذّرت قراءة الصورة');
  }

  // تطبيق اتجاه الكاميرا (EXIF) وتوحيد الصيغة إلى RGB
  var im = img.bakeOrientation(decoded);
  if (im.numChannels != 3 || im.format != img.Format.uint8 || im.hasPalette) {
    im = im.convert(format: img.Format.uint8, numChannels: 3);
  }

  // تصغير الصور الضخمة لحجم مناسب (جودة طباعة ممتازة وحجم ملف معقول)
  final longest = math.max(im.width, im.height);
  if (longest > job.maxSide) {
    im = im.width >= im.height
        ? img.copyResize(im,
            width: job.maxSide, interpolation: img.Interpolation.average)
        : img.copyResize(im,
            height: job.maxSide, interpolation: img.Interpolation.average);
  }

  // تدوير 90°
  final turns = job.quarterTurns % 4;
  if (turns != 0) {
    im = img.copyRotate(im, angle: 90 * turns);
  }

  // تصحيح الميل الدقيق
  if (job.fineAngle.abs() >= 0.1) {
    im = _straighten(im, job.fineAngle);
  }

  // الفلاتر
  switch (PageFilter.values[job.filterIndex]) {
    case PageFilter.original:
      break;
    case PageFilter.autoColor:
      im = _autoColor(im);
      break;
    case PageFilter.grayscale:
      im = _autoColor(img.grayscale(im));
      break;
    case PageFilter.blackWhite:
      im = _blackWhite(im);
      break;
  }

  File(job.output).writeAsBytesSync(img.encodeJpg(im, quality: job.jpegQuality));
}

/// يدير الصورة بزاوية صغيرة ثم يقص أكبر مستطيل بنفس النسبة
/// حتى لا تظهر زوايا سوداء.
img.Image _straighten(img.Image src, double degrees) {
  final w = src.width.toDouble();
  final h = src.height.toDouble();
  final rotated = img.copyRotate(src,
      angle: degrees, interpolation: img.Interpolation.linear);

  final t = degrees.abs() * math.pi / 180;
  final c = math.cos(t);
  final s = math.sin(t);
  final k = math.min(w / (w * c + h * s), h / (w * s + h * c));

  final cw = math.max(1, (w * k).floor());
  final ch = math.max(1, (h * k).floor());
  final x = math.max(0, ((rotated.width - cw) / 2).round());
  final y = math.max(0, ((rotated.height - ch) / 2).round());
  return img.copyCrop(rotated, x: x, y: y, width: cw, height: ch);
}

/// تصحيح تلقائي للألوان: يمدّ مدى كل قناة لونية على حدة
/// فيصحح توازن الأبيض (الورق يصبح أبيض) ويرفع التباين.
img.Image _autoColor(img.Image im) {
  final hr = List<int>.filled(256, 0);
  final hg = List<int>.filled(256, 0);
  final hb = List<int>.filled(256, 0);
  for (final p in im) {
    hr[p.r.toInt()]++;
    hg[p.g.toInt()]++;
    hb[p.b.toInt()]++;
  }
  final total = im.width * im.height;
  final lr = _stretchLut(hr, total);
  final lg = _stretchLut(hg, total);
  final lb = _stretchLut(hb, total);
  for (final p in im) {
    p.setRgb(lr[p.r.toInt()], lg[p.g.toInt()], lb[p.b.toInt()]);
  }
  return im;
}

List<int> _stretchLut(List<int> hist, int total) {
  final lowCut = total * 0.005;
  final highCut = total * 0.01;

  var lo = 0;
  var acc = 0;
  for (var i = 0; i < 256; i++) {
    acc += hist[i];
    if (acc > lowCut) {
      lo = i;
      break;
    }
  }
  var hi = 255;
  acc = 0;
  for (var i = 255; i >= 0; i--) {
    acc += hist[i];
    if (acc > highCut) {
      hi = i;
      break;
    }
  }

  if (hi - lo < 16) return List<int>.generate(256, (i) => i);

  return List<int>.generate(256, (i) {
    if (i <= lo) return 0;
    if (i >= hi) return 255;
    final t = (i - lo) / (hi - lo);
    // منحنى خفيف يفتّح الدرجات المتوسطة
    return (255 * math.pow(t, 0.85)).round().clamp(0, 255).toInt();
  });
}

/// أبيض وأسود بعتبة تكيّفية: يقارن كل بكسل بمتوسط محيطه،
/// فيزيل الظلال ويُبقي الكتابة واضحة.
img.Image _blackWhite(img.Image src) {
  final gray = img.grayscale(src);
  final w = gray.width;
  final h = gray.height;
  const f = 8;

  final small = img.gaussianBlur(
    img.copyResize(gray,
        width: math.max(1, w ~/ f),
        height: math.max(1, h ~/ f),
        interpolation: img.Interpolation.average),
    radius: 6,
  );
  final sw = small.width;
  final sh = small.height;
  final means = Uint8List(sw * sh);
  for (final p in small) {
    means[p.y * sw + p.x] = p.r.toInt();
  }

  for (final p in gray) {
    // استيفاء ثنائي الخطية للمتوسط المحلي
    final fx = ((p.x + 0.5) / f - 0.5).clamp(0.0, sw - 1.0);
    final fy = ((p.y + 0.5) / f - 0.5).clamp(0.0, sh - 1.0);
    final x0 = fx.floor();
    final y0 = fy.floor();
    final x1 = math.min(x0 + 1, sw - 1);
    final y1 = math.min(y0 + 1, sh - 1);
    final ax = fx - x0;
    final ay = fy - y0;
    final top = means[y0 * sw + x0] * (1 - ax) + means[y0 * sw + x1] * ax;
    final bottom = means[y1 * sw + x0] * (1 - ax) + means[y1 * sw + x1] * ax;
    final mean = top * (1 - ay) + bottom * ay;

    final o = p.r < mean - 12 ? 0 : 255;
    p.setRgb(o, o, o);
  }
  return gray;
}

void _composeIdCard(List<String> args) {
  // A4 بدقة 300 نقطة/بوصة، والبطاقة 85.6 مم = 1011 بكسل
  const pageW = 2480, pageH = 3508, cardW = 1011, gap = 160;

  img.Image load(String path) {
    final decoded = img.decodeImage(File(path).readAsBytesSync());
    if (decoded == null) throw const FormatException('تعذّرت قراءة صورة البطاقة');
    var im = img.bakeOrientation(decoded);
    if (im.numChannels != 3 || im.format != img.Format.uint8 || im.hasPalette) {
      im = im.convert(format: img.Format.uint8, numChannels: 3);
    }
    if (im.height > im.width) im = img.copyRotate(im, angle: 90);
    return img.copyResize(im,
        width: cardW, interpolation: img.Interpolation.average);
  }

  final cards = [load(args[0]), if (args[1].isNotEmpty) load(args[1])];
  final page = img.Image(width: pageW, height: pageH, numChannels: 3);
  img.fill(page, color: img.ColorRgb8(255, 255, 255));

  final total =
      cards.fold<int>(0, (sum, c) => sum + c.height) + gap * (cards.length - 1);
  var y = ((pageH - total) * 0.35).round();
  for (final c in cards) {
    img.compositeImage(page, c, dstX: (pageW - c.width) ~/ 2, dstY: y);
    y += c.height + gap;
  }
  File(args[2]).writeAsBytesSync(img.encodeJpg(page, quality: 92));
}
