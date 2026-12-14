import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../models/scan_page.dart';
import '../services/annotation_baker.dart';
import '../services/app_settings.dart';
import '../services/draft_store.dart';
import '../services/image_processor.dart';
import '../widgets/error_dialog.dart';
import 'signature_pad_screen.dart';

/// إضافة توقيع ونص وتاريخ فوق الصفحة
class AnnotateScreen extends StatefulWidget {
  const AnnotateScreen({super.key, required this.page});
  final ScanPage page;

  @override
  State<AnnotateScreen> createState() => _AnnotateScreenState();
}

class _AnnotateScreenState extends State<AnnotateScreen> {
  late final List<PageAnnotation> _items =
      widget.page.annotations.map((a) => a.copy()).toList();
  final Map<String, double> _sigAspect = {}; // ارتفاع/عرض لكل توقيع
  final List<String> _newSignatureFiles = [];
  Size? _imageSize;
  int? _selected;
  bool _changed = false;
  bool _saving = false;

  static const _textColors = [
    0xFF0D2A8A,
    0xFF111111,
    0xFFB00020,
    0xFF1B5E20,
  ];

  @override
  void initState() {
    super.initState();
    _loadSizes();
  }

  Future<void> _loadSizes() async {
    final size = await _sizeOf(widget.page.basePath);
    for (final a in _items) {
      if (a.imagePath != null) await _cacheAspect(a.imagePath!);
    }
    if (mounted) setState(() => _imageSize = size);
  }

  Future<Size> _sizeOf(String path) async {
    final codec = await ui.instantiateImageCodec(await File(path).readAsBytes());
    final frame = await codec.getNextFrame();
    return Size(frame.image.width.toDouble(), frame.image.height.toDouble());
  }

  Future<void> _cacheAspect(String path) async {
    if (_sigAspect.containsKey(path) || !File(path).existsSync()) return;
    final s = await _sizeOf(path);
    _sigAspect[path] = s.height / s.width;
  }

  void _add(PageAnnotation a) {
    setState(() {
      _items.add(a);
      _selected = _items.length - 1;
      _changed = true;
    });
  }

  // ───── إضافة العناصر ─────

  Future<void> _addSignature() async {
    final settings = AppSettings.instance;
    final saved = settings.signaturePath;
    String? source;

    if (saved != null && File(saved).existsSync()) {
      final choice = await showModalBottomSheet<String>(
        context: context,
        showDragHandle: true,
        builder: (ctx) => SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.history_edu),
                title: const Text('استخدام توقيعي المحفوظ'),
                subtitle: Container(
                  height: 56,
                  margin: const EdgeInsets.only(top: 6),
                  color: Colors.white,
                  child: Image.file(File(saved)),
                ),
                onTap: () => Navigator.pop(ctx, 'saved'),
              ),
              ListTile(
                leading: const Icon(Icons.draw_outlined),
                title: const Text('رسم توقيع جديد'),
                onTap: () => Navigator.pop(ctx, 'new'),
              ),
              const SizedBox(height: 8),
            ],
          ),
        ),
      );
      if (choice == null) return;
      if (choice == 'saved') source = saved;
    }

    if (source == null) {
      if (!mounted) return;
      final drawn = await Navigator.of(context).push<String>(
        MaterialPageRoute(builder: (_) => const SignaturePadScreen()),
      );
      if (drawn == null) return;
      settings.setSignature(drawn); // يصبح التوقيع المحفوظ
      source = drawn;
    }

    final copy = await DraftStore.importSignature(source);
    _newSignatureFiles.add(copy);
    await _cacheAspect(copy);
    _add(PageAnnotation(
      type: AnnotationType.signature,
      imagePath: copy,
      x: 0.7,
      y: 0.85,
      size: 0.3,
    ));
  }

  Future<String?> _askText({String initial = ''}) {
    final controller = TextEditingController(text: initial);
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('النص'),
        content: TextField(
          controller: controller,
          autofocus: true,
          maxLines: 3,
          minLines: 1,
          decoration: const InputDecoration(
            hintText: 'اكتب النص هنا',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('إلغاء')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, controller.text.trim()),
              child: const Text('تم')),
        ],
      ),
    );
  }

  Future<void> _addText() async {
    final text = await _askText();
    if (text == null || text.isEmpty) return;
    _add(PageAnnotation(
        type: AnnotationType.text, text: text, x: 0.5, y: 0.5, size: 0.04));
  }

  void _addDate() {
    final d = DateTime.now();
    String two(int n) => n.toString().padLeft(2, '0');
    _add(PageAnnotation(
      type: AnnotationType.text,
      text: '${d.year}/${two(d.month)}/${two(d.day)}',
      x: 0.3,
      y: 0.9,
      size: 0.03,
    ));
  }

  // ───── الحفظ ─────

  Future<void> _save() async {
    setState(() => _saving = true);
    final page = widget.page;
    try {
      final oldDisplay = page.displayPath;
      final oldSigs = page.annotations
          .map((a) => a.imagePath)
          .whereType<String>()
          .toSet();

      page.annotations = _items;
      page.displayPath = _items.isEmpty
          ? page.basePath
          : await AnnotationBaker.bake(page.basePath, _items);

      if (oldDisplay != page.displayPath &&
          oldDisplay != page.basePath &&
          oldDisplay != page.originalPath) {
        ImageProcessor.deleteQuietly(oldDisplay);
      }
      final keep = _items.map((a) => a.imagePath).whereType<String>().toSet();
      for (final p in oldSigs.difference(keep)) {
        ImageProcessor.deleteQuietly(p);
      }
      _newSignatureFiles.removeWhere(keep.contains);
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      await showErrorDialog(context, title: 'تعذّر حفظ التعديلات', error: e);
    }
  }

  @override
  void dispose() {
    // تواقيع أضيفت ثم أُلغيت
    for (final p in _newSignatureFiles) {
      if (!widget.page.annotations.any((a) => a.imagePath == p)) {
        ImageProcessor.deleteQuietly(p);
      }
    }
    super.dispose();
  }

  // ───── الواجهة ─────

  @override
  Widget build(BuildContext context) {
    final selected = _selected != null && _selected! < _items.length
        ? _items[_selected!]
        : null;

    return PopScope(
      canPop: !_changed,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final discard = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('تجاهل التعديلات؟'),
            actions: [
              TextButton(
                  onPressed: () => Navigator.pop(ctx, false),
                  child: const Text('متابعة')),
              FilledButton(
                  onPressed: () => Navigator.pop(ctx, true),
                  child: const Text('تجاهل')),
            ],
          ),
        );
        if (discard == true && context.mounted) Navigator.of(context).pop(false);
      },
      child: Scaffold(
        appBar: AppBar(
          leading: const BackButton(),
          title: const Text('توقيع وكتابة'),
          actions: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: FilledButton(
                onPressed: _saving || !_changed ? null : _save,
                child: _saving
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2))
                    : const Text('حفظ'),
              ),
            ),
          ],
        ),
        body: Column(
          children: [
            Expanded(
              child: Container(
                color: Theme.of(context).colorScheme.surfaceContainerHighest,
                padding: const EdgeInsets.all(12),
                child: _imageSize == null
                    ? const Center(child: CircularProgressIndicator())
                    : _buildCanvas(),
              ),
            ),
            _buildToolbar(selected),
          ],
        ),
      ),
    );
  }

  Widget _buildCanvas() {
    final imgSize = _imageSize!;
    return LayoutBuilder(builder: (context, c) {
      // أبعاد الصورة المعروضة
      final scale = (c.maxWidth / imgSize.width) < (c.maxHeight / imgSize.height)
          ? c.maxWidth / imgSize.width
          : c.maxHeight / imgSize.height;
      final dw = imgSize.width * scale;
      final dh = imgSize.height * scale;

      return Center(
        child: SizedBox(
          width: dw,
          height: dh,
          child: GestureDetector(
            onTap: () => setState(() => _selected = null),
            child: Stack(
              clipBehavior: Clip.hardEdge,
              children: [
                Positioned.fill(
                  child: Image.file(File(widget.page.basePath), fit: BoxFit.fill),
                ),
                for (var i = 0; i < _items.length; i++)
                  _buildItem(i, _items[i], dw, dh),
              ],
            ),
          ),
        ),
      );
    });
  }

  Widget _buildItem(int index, PageAnnotation a, double dw, double dh) {
    final isSelected = index == _selected;
    Widget child;
    double w, h;

    if (a.type == AnnotationType.signature) {
      w = a.size * dw;
      h = w * (_sigAspect[a.imagePath] ?? 0.4);
      child = a.imagePath != null && File(a.imagePath!).existsSync()
          ? Image.file(File(a.imagePath!), fit: BoxFit.fill)
          : const Icon(Icons.broken_image);
    } else {
      final tp = AnnotationBaker.textPainterFor(a, dw);
      w = tp.width;
      h = tp.height;
      child = CustomPaint(painter: _TextPainterWidget(tp));
    }

    return Positioned(
      left: a.x * dw - w / 2,
      top: a.y * dh - h / 2,
      width: w,
      height: h,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => setState(() => _selected = index),
        onPanStart: (_) => setState(() => _selected = index),
        onPanUpdate: (d) => setState(() {
          a.x = (a.x + d.delta.dx / dw).clamp(0.0, 1.0);
          a.y = (a.y + d.delta.dy / dh).clamp(0.0, 1.0);
          _changed = true;
        }),
        child: DecoratedBox(
          position: DecorationPosition.foreground,
          decoration: BoxDecoration(
            border: isSelected
                ? Border.all(
                    color: Theme.of(context).colorScheme.primary, width: 2)
                : null,
          ),
          child: child,
        ),
      ),
    );
  }

  Widget _buildToolbar(PageAnnotation? selected) {
    final scheme = Theme.of(context).colorScheme;
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (selected != null) ...[
              Row(
                children: [
                  const Icon(Icons.format_size, size: 20),
                  Expanded(
                    child: Slider(
                      min: selected.type == AnnotationType.signature ? 0.08 : 0.015,
                      max: selected.type == AnnotationType.signature ? 0.8 : 0.12,
                      value: selected.size.clamp(
                        selected.type == AnnotationType.signature ? 0.08 : 0.015,
                        selected.type == AnnotationType.signature ? 0.8 : 0.12,
                      ),
                      onChanged: (v) => setState(() {
                        selected.size = v;
                        _changed = true;
                      }),
                    ),
                  ),
                  if (selected.type == AnnotationType.text)
                    IconButton(
                      tooltip: 'تعديل النص',
                      icon: const Icon(Icons.edit_outlined),
                      onPressed: () async {
                        final t = await _askText(initial: selected.text);
                        if (t != null && t.isNotEmpty) {
                          setState(() {
                            selected.text = t;
                            _changed = true;
                          });
                        }
                      },
                    ),
                  IconButton(
                    tooltip: 'حذف',
                    icon: Icon(Icons.delete_outline, color: scheme.error),
                    onPressed: () => setState(() {
                      _items.removeAt(_selected!);
                      _selected = null;
                      _changed = true;
                    }),
                  ),
                ],
              ),
              if (selected.type == AnnotationType.text)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      for (final c in _textColors)
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 6),
                          child: GestureDetector(
                            onTap: () => setState(() {
                              selected.color = c;
                              _changed = true;
                            }),
                            child: CircleAvatar(
                              radius: 15,
                              backgroundColor: Color(c),
                              child: selected.color == c
                                  ? const Icon(Icons.check,
                                      size: 16, color: Colors.white)
                                  : null,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
            ] else
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  _items.isEmpty
                      ? 'أضف توقيعاً أو نصاً، ثم اسحبه لمكانه'
                      : 'اضغط على عنصر لتغيير حجمه أو حذفه، واسحبه لتحريكه',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
            Row(
              children: [
                Expanded(
                  child: FilledButton.tonalIcon(
                    onPressed: _addSignature,
                    icon: const Icon(Icons.draw_outlined),
                    label: const Text('توقيع'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: FilledButton.tonalIcon(
                    onPressed: _addText,
                    icon: const Icon(Icons.text_fields),
                    label: const Text('نص'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: FilledButton.tonalIcon(
                    onPressed: _addDate,
                    icon: const Icon(Icons.today_outlined),
                    label: const Text('التاريخ'),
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

class _TextPainterWidget extends CustomPainter {
  _TextPainterWidget(this.tp);
  final TextPainter tp;

  @override
  void paint(Canvas canvas, Size size) => tp.paint(canvas, Offset.zero);

  @override
  bool shouldRepaint(covariant _TextPainterWidget old) => true;
}
