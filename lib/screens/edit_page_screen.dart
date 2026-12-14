import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../models/scan_page.dart';
import '../services/annotation_baker.dart';
import '../services/image_processor.dart';
import '../widgets/error_dialog.dart';

/// شاشة تعديل صفحة: الألوان، التدوير 90°، وتصحيح الميل الدقيق
class EditPageScreen extends StatefulWidget {
  const EditPageScreen({super.key, required this.page});

  final ScanPage page;

  @override
  State<EditPageScreen> createState() => _EditPageScreenState();
}

class _EditPageScreenState extends State<EditPageScreen> {
  late PageFilter _filter = widget.page.filter;
  late int _turns = widget.page.quarterTurns;
  late double _angle = widget.page.fineAngle;

  /// زاوية الميل المطبّقة فعلاً على صورة المعاينة الحالية
  late double _renderedAngle = widget.page.fineAngle;
  late String _preview = widget.page.basePath;

  final Set<String> _createdFiles = {};
  bool _busy = false;
  bool _dragging = false;
  int _jobId = 0;

  bool get _dirty =>
      _filter != widget.page.filter ||
      _turns != widget.page.quarterTurns ||
      _angle != widget.page.fineAngle;

  Future<void> _render() async {
    final id = ++_jobId;
    final angle = _angle;
    setState(() => _busy = true);
    try {
      final path = await ImageProcessor.render(
        widget.page.originalPath,
        filter: _filter,
        quarterTurns: _turns,
        fineAngle: angle,
      );
      _createdFiles.add(path);
      if (!mounted || id != _jobId) return;
      setState(() {
        _preview = path;
        _renderedAngle = angle;
        _busy = false;
      });
    } catch (e) {
      if (!mounted || id != _jobId) return;
      setState(() => _busy = false);
      await showErrorDialog(context, title: 'خطأ في معالجة الصورة', error: e);
    }
  }

  Future<void> _save() async {
    setState(() => _busy = true);
    final page = widget.page;
    final oldBase = page.basePath;
    final oldDisplay = page.displayPath;
    try {
      page
        ..filter = _filter
        ..quarterTurns = _turns
        ..fineAngle = _angle
        ..basePath = _preview;
      // إعادة دمج التوقيع/النص فوق الصورة الجديدة
      page.displayPath = page.annotations.isEmpty
          ? _preview
          : await AnnotationBaker.bake(_preview, page.annotations);
      for (final old in {oldBase, oldDisplay}) {
        if (old != page.originalPath &&
            old != page.basePath &&
            old != page.displayPath) {
          ImageProcessor.deleteQuietly(old);
        }
      }
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      await showErrorDialog(context, title: 'تعذّر الحفظ', error: e);
    }
  }

  void _reset() {
    setState(() {
      _filter = PageFilter.autoColor;
      _turns = 0;
      _angle = 0;
    });
    _render();
  }

  @override
  void dispose() {
    // حذف ملفات المعاينة غير المستخدمة
    for (final path in _createdFiles) {
      if (path != widget.page.displayPath && path != widget.page.basePath) {
        ImageProcessor.deleteQuietly(path);
      }
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return PopScope(
      canPop: !_dirty,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final discard = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('تجاهل التعديلات؟'),
            content: const Text('لم تحفظ التعديلات على هذه الصفحة.'),
            actions: [
              TextButton(
                  onPressed: () => Navigator.pop(ctx, false),
                  child: const Text('متابعة التعديل')),
              FilledButton(
                  onPressed: () => Navigator.pop(ctx, true),
                  child: const Text('تجاهل')),
            ],
          ),
        );
        if (discard == true && context.mounted) {
          Navigator.of(context).pop(false);
        }
      },
      child: Scaffold(
      appBar: AppBar(
        leading: const BackButton(),
        title: const Text('تعديل الصفحة'),
        actions: [
          TextButton(onPressed: _busy ? null : _reset, child: const Text('إعادة ضبط')),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: FilledButton(
              onPressed: _busy || !_dirty ? null : _save,
              child: const Text('حفظ'),
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          // ── المعاينة ──
          Expanded(
            child: Container(
              color: scheme.surfaceContainerHighest,
              padding: const EdgeInsets.all(16),
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Transform.rotate(
                    angle: (_angle - _renderedAngle) * math.pi / 180,
                    child: Image.file(
                      File(_preview),
                      key: ValueKey(_preview),
                      fit: BoxFit.contain,
                      gaplessPlayback: true,
                    ),
                  ),
                  if (_dragging)
                    Positioned.fill(
                      child: IgnorePointer(
                        child: CustomPaint(
                            painter: _GridPainter(scheme.primary)),
                      ),
                    ),
                  if (_busy) const CircularProgressIndicator(),
                ],
              ),
            ),
          ),

          // ── أدوات التحكم ──
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('تصحيح الألوان',
                      style: Theme.of(context).textTheme.labelLarge),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      for (final f in PageFilter.values)
                        ChoiceChip(
                          label: Text(f.label),
                          selected: _filter == f,
                          onSelected: (_) {
                            if (_filter == f) return;
                            setState(() => _filter = f);
                            _render();
                          },
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Text('تصحيح الميل: ${_angle.toStringAsFixed(1)}°',
                          style: Theme.of(context).textTheme.labelLarge),
                      const Spacer(),
                      IconButton(
                        tooltip: 'تدوير لليسار',
                        icon: const Icon(Icons.rotate_left),
                        onPressed: () {
                          setState(() => _turns = (_turns + 3) % 4);
                          _render();
                        },
                      ),
                      IconButton(
                        tooltip: 'تدوير لليمين',
                        icon: const Icon(Icons.rotate_right),
                        onPressed: () {
                          setState(() => _turns = (_turns + 1) % 4);
                          _render();
                        },
                      ),
                    ],
                  ),
                  Slider(
                    min: -10,
                    max: 10,
                    divisions: 200,
                    value: _angle,
                    label: '${_angle.toStringAsFixed(1)}°',
                    onChangeStart: (_) => setState(() => _dragging = true),
                    onChanged: (v) => setState(() => _angle = v),
                    onChangeEnd: (_) {
                      setState(() => _dragging = false);
                      if (_angle != _renderedAngle) _render();
                    },
                  ),
                  Text(
                    'حرّك الشريط حتى تصبح سطور الكتابة موازية للشبكة',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    ),
    );
  }
}

/// شبكة مساعدة لضبط استقامة الصفحة
class _GridPainter extends CustomPainter {
  _GridPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color.withValues(alpha: 0.6)
      ..strokeWidth = 1;
    const lines = 8;
    for (var i = 1; i < lines; i++) {
      final dx = size.width * i / lines;
      final dy = size.height * i / lines;
      canvas.drawLine(Offset(dx, 0), Offset(dx, size.height), paint);
      canvas.drawLine(Offset(0, dy), Offset(size.width, dy), paint);
    }
  }

  @override
  bool shouldRepaint(covariant _GridPainter oldDelegate) =>
      oldDelegate.color != color;
}
