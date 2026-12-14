import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';

/// لوحة رسم التوقيع — تعيد مسار صورة PNG شفافة للتوقيع
class SignaturePadScreen extends StatefulWidget {
  const SignaturePadScreen({super.key});

  @override
  State<SignaturePadScreen> createState() => _SignaturePadScreenState();
}

class _SignaturePadScreenState extends State<SignaturePadScreen> {
  final List<List<Offset>> _strokes = [];
  Color _color = const Color(0xFF0D2A8A); // أزرق حبر
  double _width = 4;
  bool _saving = false;

  static const _colors = [
    Color(0xFF0D2A8A),
    Color(0xFF111111),
    Color(0xFFB00020),
  ];

  Future<void> _save() async {
    final points = _strokes.expand((s) => s).toList();
    if (points.isEmpty) return;
    setState(() => _saving = true);

    // حدود التوقيع + هامش
    var minX = points.first.dx, maxX = minX;
    var minY = points.first.dy, maxY = minY;
    for (final p in points) {
      minX = math.min(minX, p.dx);
      maxX = math.max(maxX, p.dx);
      minY = math.min(minY, p.dy);
      maxY = math.max(maxY, p.dy);
    }
    final pad = _width * 2;
    final bounds = Rect.fromLTRB(minX - pad, minY - pad, maxX + pad, maxY + pad);
    const scale = 3.0; // دقة أعلى لطباعة واضحة

    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    canvas.scale(scale);
    canvas.translate(-bounds.left, -bounds.top);
    _SignaturePainter(_strokes, _color, _width).paint(canvas, bounds.size);
    final image = await recorder.endRecording().toImage(
          math.max(1, (bounds.width * scale).ceil()),
          math.max(1, (bounds.height * scale).ceil()),
        );
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);

    final base = await getApplicationSupportDirectory();
    final dir = Directory('${base.path}/signatures');
    if (!await dir.exists()) await dir.create(recursive: true);
    final file =
        File('${dir.path}/sig_${DateTime.now().millisecondsSinceEpoch}.png');
    await file.writeAsBytes(bytes!.buffer.asUint8List());
    if (!mounted) return;
    Navigator.of(context).pop(file.path);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        leading: const BackButton(),
        title: const Text('ارسم توقيعك'),
        actions: [
          TextButton(
            onPressed: _strokes.isEmpty ? null : () => setState(_strokes.clear),
            child: const Text('مسح'),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: FilledButton(
              onPressed: _strokes.isEmpty || _saving ? null : _save,
              child: const Text('حفظ'),
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: Container(
              margin: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: scheme.outlineVariant, width: 1.5),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: Stack(
                  children: [
                    if (_strokes.isEmpty)
                      const Center(
                        child: Text('وقّع هنا بإصبعك',
                            style: TextStyle(color: Colors.black38, fontSize: 18)),
                      ),
                    Positioned(
                      left: 24,
                      right: 24,
                      bottom: 60,
                      child: Container(height: 1, color: Colors.black12),
                    ),
                    Positioned.fill(
                      child: GestureDetector(
                      onPanStart: (d) => setState(
                          () => _strokes.add([d.localPosition])),
                      onPanUpdate: (d) =>
                          setState(() => _strokes.last.add(d.localPosition)),
                      child: CustomPaint(
                        painter: _SignaturePainter(_strokes, _color, _width),
                        size: Size.infinite,
                      ),
                    ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: Row(
                children: [
                  for (final c in _colors)
                    Padding(
                      padding: const EdgeInsetsDirectional.only(end: 8),
                      child: GestureDetector(
                        onTap: () => setState(() => _color = c),
                        child: CircleAvatar(
                          radius: 18,
                          backgroundColor: c,
                          child: _color == c
                              ? const Icon(Icons.check, color: Colors.white, size: 18)
                              : null,
                        ),
                      ),
                    ),
                  const SizedBox(width: 8),
                  const Icon(Icons.line_weight),
                  Expanded(
                    child: Slider(
                      min: 2,
                      max: 8,
                      value: _width,
                      onChanged: (v) => setState(() => _width = v),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SignaturePainter extends CustomPainter {
  _SignaturePainter(this.strokes, this.color, this.width);
  final List<List<Offset>> strokes;
  final Color color;
  final double width;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = width
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke
      ..isAntiAlias = true;
    for (final s in strokes) {
      if (s.length == 1) {
        canvas.drawCircle(s.first, width / 2, paint..style = PaintingStyle.fill);
        paint.style = PaintingStyle.stroke;
        continue;
      }
      final path = Path()..moveTo(s.first.dx, s.first.dy);
      for (var i = 1; i < s.length - 1; i++) {
        final mid = Offset((s[i].dx + s[i + 1].dx) / 2, (s[i].dy + s[i + 1].dy) / 2);
        path.quadraticBezierTo(s[i].dx, s[i].dy, mid.dx, mid.dy);
      }
      path.lineTo(s.last.dx, s.last.dy);
      canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _SignaturePainter old) => true;
}
