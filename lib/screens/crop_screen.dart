import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image/image.dart' as img;
import 'package:path_provider/path_provider.dart';

/// شاشة قص وتدوير صورة: أزرار تدوير + سحب زوايا الورقة الأربع
/// تعيد مسار الصورة الناتجة، أو null إذا تخطّى المستخدم الصورة.
class CropScreen extends StatefulWidget {
  const CropScreen({
    super.key,
    required this.imagePath,
    this.index = 1,
    this.total = 1,
  });

  final String imagePath;
  final int index;
  final int total;

  @override
  State<CropScreen> createState() => _CropScreenState();
}

class _CropScreenState extends State<CropScreen> {
  Size? _size; // أبعاد الصورة الأصلية
  int _turns = 0; // تدوير 90° مع عقارب الساعة
  bool _working = false;

  /// الزوايا (نسبية 0..1) بالترتيب: أعلى يمين الشاشة… بالنسبة للصورة المعروضة:
  /// [أعلى يسار، أعلى يمين، أسفل يمين، أسفل يسار]
  List<Offset> _corners = _fullCorners();

  static List<Offset> _fullCorners() => const [
        Offset(0.03, 0.03),
        Offset(0.97, 0.03),
        Offset(0.97, 0.97),
        Offset(0.03, 0.97),
      ];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final codec =
        await ui.instantiateImageCodec(await File(widget.imagePath).readAsBytes());
    final frame = await codec.getNextFrame();
    if (mounted) {
      setState(() => _size =
          Size(frame.image.width.toDouble(), frame.image.height.toDouble()));
    }
  }

  /// تدوير الصورة مع نقل الزوايا معها
  void _rotate(bool clockwise) {
    setState(() {
      _turns = (_turns + (clockwise ? 1 : 3)) % 4;
      _corners = [
        for (final p in _corners)
          clockwise ? Offset(1 - p.dy, p.dx) : Offset(p.dy, 1 - p.dx),
      ];
      // إعادة الترتيب: أعلى يسار، أعلى يمين، أسفل يمين، أسفل يسار
      _corners = _sortCorners(_corners);
    });
  }

  static List<Offset> _sortCorners(List<Offset> pts) {
    final c = pts.reduce((a, b) => a + b) / 4;
    final sorted = [...pts]..sort((a, b) =>
        math.atan2(a.dy - c.dy, a.dx - c.dx)
            .compareTo(math.atan2(b.dy - c.dy, b.dx - c.dx)));
    // الأول بعد الترتيب بالزاوية يبدأ من أعلى اليسار تقريباً
    final start = sorted.indexWhere((p) => p.dx <= c.dx && p.dy <= c.dy);
    final s = start < 0 ? 0 : start;
    return [for (var i = 0; i < 4; i++) sorted[(s + i) % 4]];
  }

  Future<void> _done() async {
    setState(() => _working = true);
    try {
      final tmp = await getTemporaryDirectory();
      final out =
          '${tmp.path}/crop_${DateTime.now().microsecondsSinceEpoch}.jpg';
      await compute(_cropJob, _CropArgs(widget.imagePath, out, _turns, _corners));
      if (!mounted) return;
      Navigator.of(context).pop(out);
    } catch (e) {
      if (!mounted) return;
      setState(() => _working = false);
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('تعذّر القص: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        leading: const BackButton(),
        title: Text(widget.total > 1
            ? 'قص الصورة ${widget.index} من ${widget.total}'
            : 'قص الصورة'),
        titleTextStyle: const TextStyle(color: Colors.white, fontSize: 18),
        actions: [
          if (widget.total > 1)
            TextButton(
              onPressed: _working ? null : () => Navigator.of(context).pop(null),
              child: const Text('تخطي', style: TextStyle(color: Colors.white70)),
            ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: _size == null
                ? const Center(child: CircularProgressIndicator())
                : Padding(
                    padding: const EdgeInsets.all(20),
                    child: _buildEditor(),
                  ),
          ),
          _buildBar(),
        ],
      ),
    );
  }

  Widget _buildEditor() {
    final s = _size!;
    final odd = _turns.isOdd;
    final iw = odd ? s.height : s.width;
    final ih = odd ? s.width : s.height;

    return LayoutBuilder(builder: (context, c) {
      final scale = math.min(c.maxWidth / iw, c.maxHeight / ih);
      final dw = iw * scale;
      final dh = ih * scale;
      return Center(
        child: SizedBox(
          width: dw,
          height: dh,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned.fill(
                child: RotatedBox(
                  quarterTurns: _turns,
                  child: Image.file(File(widget.imagePath), fit: BoxFit.fill),
                ),
              ),
              Positioned.fill(
                child: CustomPaint(painter: _QuadPainter(_corners)),
              ),
              for (var i = 0; i < 4; i++)
                Positioned(
                  left: _corners[i].dx * dw - 22,
                  top: _corners[i].dy * dh - 22,
                  child: GestureDetector(
                    onPanUpdate: (d) => setState(() {
                      final p = _corners[i];
                      _corners[i] = Offset(
                        (p.dx + d.delta.dx / dw).clamp(0.0, 1.0),
                        (p.dy + d.delta.dy / dh).clamp(0.0, 1.0),
                      );
                    }),
                    child: Container(
                      width: 44,
                      height: 44,
                      alignment: Alignment.center,
                      child: Container(
                        width: 24,
                        height: 24,
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.25),
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 2.5),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      );
    });
  }

  Widget _buildBar() {
    Widget tool(IconData icon, String label, VoidCallback onTap) => Expanded(
          child: InkWell(
            onTap: _working ? null : onTap,
            borderRadius: BorderRadius.circular(12),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, color: Colors.white, size: 30),
                  const SizedBox(height: 4),
                  Text(label,
                      style: const TextStyle(color: Colors.white, fontSize: 12)),
                ],
              ),
            ),
          ),
        );

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.only(bottom: 8),
              child: Text('اسحب الدوائر الأربع إلى زوايا الورقة',
                  style: TextStyle(color: Colors.white60, fontSize: 12)),
            ),
            Row(
              children: [
                tool(Icons.rotate_left, 'تدوير لليسار', () => _rotate(false)),
                tool(Icons.rotate_right, 'تدوير لليمين', () => _rotate(true)),
                tool(Icons.crop_free, 'كامل الصورة',
                    () => setState(() => _corners = _fullCorners())),
                Expanded(
                  child: Center(
                    child: FloatingActionButton(
                      onPressed: _working ? null : _done,
                      child: _working
                          ? const SizedBox(
                              width: 22,
                              height: 22,
                              child: CircularProgressIndicator(strokeWidth: 2.5))
                          : const Icon(Icons.check, size: 30),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _QuadPainter extends CustomPainter {
  _QuadPainter(this.corners);
  final List<Offset> corners;

  @override
  void paint(Canvas canvas, Size size) {
    final pts = [for (final c in corners) Offset(c.dx * size.width, c.dy * size.height)];
    final quad = Path()..addPolygon(pts, true);
    // تعتيم خارج منطقة القص
    final outside = Path.combine(
      PathOperation.difference,
      Path()..addRect(Offset.zero & size),
      quad,
    );
    canvas.drawPath(outside, Paint()..color = Colors.black.withValues(alpha: 0.45));
    canvas.drawPath(
      quad,
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
  }

  @override
  bool shouldRepaint(covariant _QuadPainter old) => true;
}

class _CropArgs {
  const _CropArgs(this.input, this.output, this.turns, this.corners);
  final String input;
  final String output;
  final int turns;
  final List<Offset> corners;
}

void _cropJob(_CropArgs a) {
  final decoded = img.decodeImage(File(a.input).readAsBytesSync());
  if (decoded == null) throw const FormatException('تعذّرت قراءة الصورة');
  var im = img.bakeOrientation(decoded);
  if (im.numChannels != 3 || im.format != img.Format.uint8 || im.hasPalette) {
    im = im.convert(format: img.Format.uint8, numChannels: 3);
  }
  if (a.turns % 4 != 0) im = img.copyRotate(im, angle: 90 * (a.turns % 4));

  final w = im.width.toDouble();
  final h = im.height.toDouble();
  final p = [for (final c in a.corners) Offset(c.dx * w, c.dy * h)];
  final tl = p[0], tr = p[1], br = p[2], bl = p[3];

  // أبعاد الناتج = متوسط أطوال الأضلاع المتقابلة
  final outW = (((tr - tl).distance + (br - bl).distance) / 2).round();
  final outH = (((bl - tl).distance + (br - tr).distance) / 2).round();
  if (outW < 10 || outH < 10) throw const FormatException('منطقة القص صغيرة جداً');

  final out = img.copyRectify(
    im,
    topLeft: img.Point(tl.dx, tl.dy),
    topRight: img.Point(tr.dx, tr.dy),
    bottomLeft: img.Point(bl.dx, bl.dy),
    bottomRight: img.Point(br.dx, br.dy),
    interpolation: img.Interpolation.linear,
    toImage: img.Image(width: outW, height: outH, numChannels: 3),
  );
  File(a.output).writeAsBytesSync(img.encodeJpg(out, quality: 92));
}
