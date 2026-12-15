// تعديل ملفات PDF مباشرة عبر محرك PDFium (بدون تحويل الصفحات إلى صور):
// ترقيم الصفحات، علامة مائية، تظليل النص، وملاحظات.
// ignore_for_file: implementation_imports

import 'dart:ffi' as ffi;
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:ffi/ffi.dart';
import 'package:pdfium_dart/pdfium_dart.dart' as pb;
import 'package:pdfrx/pdfrx.dart';
import 'package:pdfrx_engine/src/native/pdfium.dart' as native;

import 'pdf_service.dart';

/// موضع رقم الصفحة
enum NumberPosition { bottomCenter, bottomRight, bottomLeft, topCenter, topRight, topLeft }

/// تظليل جزء من النص (إحداثيات PDF)
class HighlightSpec {
  const HighlightSpec(this.page, this.rects, this.color);
  final int page; // تبدأ من 1
  final List<List<double>> rects; // [left, top, right, bottom]
  final int color; // ARGB
  Map<String, Object> toMap() =>
      {'page': page, 'rects': rects, 'color': color};
}

/// ملاحظة لاصقة
class NoteSpec {
  const NoteSpec(this.page, this.x, this.y, this.text);
  final int page;
  final double x; // إحداثيات PDF
  final double y;
  final String text;
  Map<String, Object> toMap() => {'page': page, 'x': x, 'y': y, 'text': text};
}

class PdfEdit {
  /// يطبق العمليات على نسخة من الملف ويحفظها في "ملفاتي"
  static Future<File> apply(
    String path,
    String outName,
    List<Map<String, Object>> ops,
  ) async {
    final doc = await PdfDocument.openFile(path);
    try {
      // يجب تنفيذ أوامر PDFium على خيط pdfrx الخلفي نفسه، لأن دوال الخطوط
      // مسجّلة هناك؛ استدعاؤها من الخيط الرئيسي يُغلق التطبيق.
      final handle = await doc.useNativeDocumentHandle((h) => h);
      await PdfrxEntryFunctions.instance.compute(_runOnWorker, {'h': handle, 'ops': ops});
      final bytes = await doc.encodePdf();
      final f = await PdfService.uniqueFile(PdfService.safeName(outName));
      await f.writeAsBytes(bytes);
      return f;
    } finally {
      await doc.dispose();
    }
  }

  static Map<String, Object> pageNumbers({
    NumberPosition position = NumberPosition.bottomCenter,
    double fontSize = 11,
    bool withTotal = false,
    int start = 1,
  }) =>
      {
        'op': 'numbers',
        'pos': position.index,
        'size': fontSize,
        'total': withTotal ? 1 : 0,
        'start': start,
      };

  /// [rgba]: صورة نص العلامة المائية (بشفافية)، [widthRatio]: عرضها نسبةً لعرض الصفحة
  static Map<String, Object> watermark(
          Uint8List rgba, int w, int h, double widthRatio, double angle) =>
      {
        'op': 'image',
        'rgba': rgba,
        'w': w,
        'h': h,
        'ratio': widthRatio,
        'angle': angle,
      };

  static Map<String, Object> highlights(List<HighlightSpec> list) =>
      {'op': 'highlights', 'items': [for (final h in list) h.toMap()]};

  static Map<String, Object> notes(List<NoteSpec> list) =>
      {'op': 'notes', 'items': [for (final n in list) n.toMap()]};
}

// ───────────────────── التنفيذ داخل عامل PDFium ─────────────────────

void _runOnWorker(Map<String, Object> msg) =>
    _run(msg['h'] as int, (msg['ops'] as List).cast<Map<String, Object>>());

void _run(int handle, List<Map<String, Object>> ops) {
  final p = native.pdfium;
  final doc = pb.FPDF_DOCUMENT.fromAddress(handle);
  final count = p.FPDF_GetPageCount(doc);
  for (final op in ops) {
    switch (op['op']) {
      case 'numbers':
        _numbers(p, doc, count, op);
      case 'image':
        _image(p, doc, count, op);
      case 'highlights':
        _highlights(p, doc, op);
      case 'notes':
        _notes(p, doc, op);
    }
  }
}

/// أبعاد الصفحة بإحداثيات PDF + الدوران
class _Geo {
  _Geo(this.left, this.bottom, this.w, this.h, this.rot);
  final double left, bottom, w, h;
  final int rot;

  /// عرض/ارتفاع الصفحة كما تظهر للمستخدم
  double get dw => rot.isOdd ? h : w;
  double get dh => rot.isOdd ? w : h;

  /// يحوّل نقطة من إحداثيات العرض إلى إحداثيات PDF
  (double, double) toUser(double dx, double dy) {
    switch (rot) {
      case 1:
        return (left + w - dy, bottom + dx);
      case 2:
        return (left + w - dx, bottom + h - dy);
      case 3:
        return (left + dy, bottom + h - dx);
      default:
        return (left + dx, bottom + dy);
    }
  }

  double get angle => rot * math.pi / 2; // لتعويض دوران الصفحة
}

_Geo _geo(pb.PDFium p, pb.FPDF_PAGE page) {
  final rect = calloc<pb.FS_RECTF>();
  try {
    final ok = p.FPDF_GetPageBoundingBox(page, rect) != 0;
    final rot = p.FPDFPage_GetRotation(page) & 3;
    if (ok) {
      final r = rect.ref;
      final l = math.min(r.left, r.right).toDouble();
      final b = math.min(r.top, r.bottom).toDouble();
      return _Geo(l, b, (r.right - r.left).abs().toDouble(),
          (r.top - r.bottom).abs().toDouble(), rot);
    }
    final dw = p.FPDF_GetPageWidthF(page), dh = p.FPDF_GetPageHeightF(page);
    return rot.isOdd ? _Geo(0, 0, dh, dw, rot) : _Geo(0, 0, dw, dh, rot);
  } finally {
    calloc.free(rect);
  }
}

ffi.Pointer<ffi.UnsignedShort> _wide(String s) {
  final units = s.codeUnits;
  final ptr = calloc<ffi.UnsignedShort>(units.length + 1);
  for (var i = 0; i < units.length; i++) {
    ptr[i] = units[i];
  }
  ptr[units.length] = 0;
  return ptr;
}

double _helveticaWidth(String s, double size) {
  var w = 0.0;
  for (final c in s.codeUnits) {
    w += (c >= 48 && c <= 57) ? 0.556 : (c == 32 ? 0.278 : (c == 47 ? 0.278 : 0.5));
  }
  return w * size;
}

void _numbers(pb.PDFium p, pb.FPDF_DOCUMENT doc, int count, Map<String, Object> op) {
  final pos = NumberPosition.values[op['pos'] as int];
  final size = (op['size'] as num).toDouble();
  final withTotal = op['total'] == 1;
  final start = op['start'] as int;
  final fontName = 'Helvetica'.toNativeUtf8();
  final font = p.FPDFText_LoadStandardFont(doc, fontName.cast());
  try {
    for (var i = 0; i < count; i++) {
      final page = p.FPDF_LoadPage(doc, i);
      if (page.address == 0) continue;
      try {
        final g = _geo(p, page);
        final n = i + start;
        final text = withTotal ? '$n / ${count + start - 1}' : '$n';
        final tw = _helveticaWidth(text, size);
        final margin = math.max(18.0, g.dh * 0.03);

        // موضع بداية النص (أسفل يسار السطر) بإحداثيات العرض
        double dx;
        switch (pos) {
          case NumberPosition.bottomLeft:
          case NumberPosition.topLeft:
            dx = margin;
          case NumberPosition.bottomRight:
          case NumberPosition.topRight:
            dx = g.dw - margin - tw;
          default:
            dx = (g.dw - tw) / 2;
        }
        final top = pos.index >= 3;
        final dy = top ? g.dh - margin - size : margin;

        final (ux, uy) = g.toUser(dx, dy);
        final obj = p.FPDFPageObj_CreateTextObj(doc, font, size);
        final w = _wide(text);
        p.FPDFText_SetText(obj, w.cast());
        calloc.free(w);
        p.FPDFPageObj_SetFillColor(obj, 60, 60, 60, 255);
        final a = g.angle;
        p.FPDFPageObj_Transform(obj, math.cos(a), math.sin(a), -math.sin(a),
            math.cos(a), ux, uy);
        p.FPDFPage_InsertObject(page, obj);
        p.FPDFPage_GenerateContent(page);
      } finally {
        p.FPDF_ClosePage(page);
      }
    }
  } finally {
    p.FPDFFont_Close(font);
    calloc.free(fontName);
  }
}

void _image(pb.PDFium p, pb.FPDF_DOCUMENT doc, int count, Map<String, Object> op) {
  final rgba = op['rgba'] as Uint8List;
  final iw = op['w'] as int, ih = op['h'] as int;
  final ratio = (op['ratio'] as num).toDouble();
  final extra = (op['angle'] as num).toDouble() * math.pi / 180;

  for (var i = 0; i < count; i++) {
    final page = p.FPDF_LoadPage(doc, i);
    if (page.address == 0) continue;
    try {
      final g = _geo(p, page);
      final bmp = p.FPDFBitmap_Create(iw, ih, 1);
      try {
        final stride = p.FPDFBitmap_GetStride(bmp);
        final buf = p.FPDFBitmap_GetBuffer(bmp).cast<ffi.Uint8>();
        final dst = buf.asTypedList(stride * ih);
        for (var y = 0; y < ih; y++) {
          for (var x = 0; x < iw; x++) {
            final s = (y * iw + x) * 4, d = y * stride + x * 4;
            dst[d] = rgba[s + 2]; // B
            dst[d + 1] = rgba[s + 1]; // G
            dst[d + 2] = rgba[s]; // R
            dst[d + 3] = rgba[s + 3]; // A
          }
        }
        final obj = p.FPDFPageObj_NewImageObj(doc);
        p.FPDFImageObj_SetBitmap(ffi.nullptr, 0, obj, bmp);

        // الحجم والمركز بإحداثيات العرض
        final w = g.dw * ratio;
        final h = w * ih / iw;
        final (cx, cy) = g.toUser(g.dw / 2, g.dh / 2);
        final a = g.angle + extra;
        final c = math.cos(a), s = math.sin(a);
        // مصفوفة: تكبير المربع الأحادي إلى w×h ثم تدوير ثم نقل بحيث يكون المركز في (cx, cy)
        final e = cx - (w * c - h * s) / 2;
        final f = cy - (w * s + h * c) / 2;
        p.FPDFPageObj_Transform(obj, w * c, w * s, -h * s, h * c, e, f);
        p.FPDFPage_InsertObject(page, obj);
        p.FPDFPage_GenerateContent(page);
      } finally {
        p.FPDFBitmap_Destroy(bmp);
      }
    } finally {
      p.FPDF_ClosePage(page);
    }
  }
}

void _highlights(pb.PDFium p, pb.FPDF_DOCUMENT doc, Map<String, Object> op) {
  final items = (op['items'] as List).cast<Map>();
  for (final item in items) {
    final page = p.FPDF_LoadPage(doc, (item['page'] as int) - 1);
    if (page.address == 0) continue;
    final annot = p.FPDFPage_CreateAnnot(page, pb.FPDF_ANNOT_HIGHLIGHT);
    if (annot.address == 0) {
      p.FPDF_ClosePage(page);
      continue;
    }
    final quad = calloc<pb.FS_QUADPOINTSF>();
    final rect = calloc<pb.FS_RECTF>();
    try {
      final color = item['color'] as int;
      p.FPDFAnnot_SetColor(annot, pb.FPDFANNOT_COLORTYPE.FPDFANNOT_COLORTYPE_Color,
          (color >> 16) & 0xFF, (color >> 8) & 0xFF, color & 0xFF, 120);
      var l = double.infinity, b = double.infinity;
      var r = -double.infinity, t = -double.infinity;
      for (final raw in (item['rects'] as List)) {
        final q = (raw as List).cast<num>();
        final left = q[0].toDouble(), top = q[1].toDouble();
        final right = q[2].toDouble(), bottom = q[3].toDouble();
        quad.ref
          ..x1 = left
          ..y1 = top
          ..x2 = right
          ..y2 = top
          ..x3 = left
          ..y3 = bottom
          ..x4 = right
          ..y4 = bottom;
        p.FPDFAnnot_AppendAttachmentPoints(annot, quad);
        l = math.min(l, left);
        r = math.max(r, right);
        t = math.max(t, top);
        b = math.min(b, bottom);
      }
      rect.ref
        ..left = l
        ..top = t
        ..right = r
        ..bottom = b;
      p.FPDFAnnot_SetRect(annot, rect);
      p.FPDFAnnot_SetFlags(annot, pb.FPDF_ANNOT_FLAG_PRINT);
    } finally {
      calloc.free(quad);
      calloc.free(rect);
      p.FPDFPage_CloseAnnot(annot);
      p.FPDF_ClosePage(page);
    }
  }
}

void _notes(pb.PDFium p, pb.FPDF_DOCUMENT doc, Map<String, Object> op) {
  final items = (op['items'] as List).cast<Map>();
  for (final item in items) {
    final page = p.FPDF_LoadPage(doc, (item['page'] as int) - 1);
    if (page.address == 0) continue;
    final annot = p.FPDFPage_CreateAnnot(page, pb.FPDF_ANNOT_TEXT);
    if (annot.address == 0) {
      p.FPDF_ClosePage(page);
      continue;
    }
    final rect = calloc<pb.FS_RECTF>();
    final key = 'Contents'.toNativeUtf8();
    final value = _wide(item['text'] as String);
    try {
      final x = (item['x'] as num).toDouble(), y = (item['y'] as num).toDouble();
      rect.ref
        ..left = x
        ..top = y + 20
        ..right = x + 20
        ..bottom = y;
      p.FPDFAnnot_SetRect(annot, rect);
      p.FPDFAnnot_SetColor(annot, pb.FPDFANNOT_COLORTYPE.FPDFANNOT_COLORTYPE_Color,
          255, 200, 0, 255);
      p.FPDFAnnot_SetStringValue(annot, key.cast(), value.cast());
      p.FPDFAnnot_SetFlags(annot, pb.FPDF_ANNOT_FLAG_PRINT);
    } finally {
      calloc.free(rect);
      calloc.free(key);
      calloc.free(value);
      p.FPDFPage_CloseAnnot(annot);
      p.FPDF_ClosePage(page);
    }
  }
}
