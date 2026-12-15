import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../l10n/i18n.dart';
import '../services/pdf_edit.dart';
import '../services/pdf_tools.dart';
import '../services/sfx.dart';
import 'tool_kit.dart';

// ───────────────────── ترقيم الصفحات ─────────────────────

class PageNumbersTool extends StatefulWidget {
  const PageNumbersTool({super.key, required this.info});
  final ToolInfo info;
  @override
  State<PageNumbersTool> createState() => _PageNumbersToolState();
}

class _PageNumbersToolState extends State<PageNumbersTool> {
  PickedPdf? _file;
  String? _busy;
  NumberPosition _pos = NumberPosition.bottomCenter;
  bool _total = false;
  double _size = 11;

  String _posLabel(NumberPosition p) => switch (p) {
        NumberPosition.bottomCenter => tr('num_bottom_center'),
        NumberPosition.bottomRight => tr('num_bottom_right'),
        NumberPosition.bottomLeft => tr('num_bottom_left'),
        NumberPosition.topCenter => tr('num_top_center'),
        NumberPosition.topRight => tr('num_top_right'),
        NumberPosition.topLeft => tr('num_top_left'),
      };

  Future<void> _run() async {
    final f = _file!;
    final out = await runTool(context, () {
      return PdfEdit.apply(
        f.path,
        tr('tools_name_numbered', {'p0': PdfTools.bareName(f.name)}),
        [PdfEdit.pageNumbers(position: _pos, fontSize: _size, withTotal: _total)],
      );
    }, setBusy: (b) => setState(() => _busy = b), busyText: tr('tools_working'));
    if (out != null && mounted) await showToolResult(context, files: [out]);
  }

  @override
  Widget build(BuildContext context) {
    final info = widget.info;
    return ToolScaffold(
      info: info,
      busy: _busy,
      actionLabel: tr('tools_apply'),
      onAction: _file != null ? _run : null,
      body: ListView(
        children: [
          PickFileCard(
            color: info.color,
            file: _file,
            onPick: () async {
              final f = await pickPdfs(context);
              if (f.isNotEmpty) setState(() => _file = f.first);
            },
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: Text(tr('num_position'),
                style: Theme.of(context).textTheme.titleSmall),
          ),
          // شبكة اختيار الموضع (تمثيل مصغر للصفحة)
          Center(
            child: Container(
              width: 170,
              height: 220,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: Colors.black26),
                boxShadow: const [
                  BoxShadow(color: Colors.black12, blurRadius: 8, offset: Offset(0, 3))
                ],
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  _posRow(const [
                    NumberPosition.topLeft,
                    NumberPosition.topCenter,
                    NumberPosition.topRight
                  ]),
                  Icon(Icons.article_outlined, size: 54, color: Colors.black12),
                  _posRow(const [
                    NumberPosition.bottomLeft,
                    NumberPosition.bottomCenter,
                    NumberPosition.bottomRight
                  ]),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(8),
            child: Text(_posLabel(_pos), textAlign: TextAlign.center),
          ),
          SwitchListTile(
            title: Text(tr('num_with_total')),
            subtitle: const Text('1 / 10', textDirection: TextDirection.ltr),
            value: _total,
            onChanged: (v) {
              Sfx.toggle();
              setState(() => _total = v);
            },
          ),
          ListTile(
            title: Text(tr('num_size')),
            trailing: Text('${_size.round()}'),
          ),
          Slider(
            min: 8,
            max: 20,
            divisions: 12,
            value: _size,
            activeColor: info.color,
            onChanged: (v) => setState(() => _size = v),
          ),
        ],
      ),
    );
  }

  Widget _posRow(List<NumberPosition> ps) {
    // في اتجاه العرض: اليسار يسار دائماً (ليس حسب لغة الواجهة)
    return Directionality(
      textDirection: TextDirection.ltr,
      child: Padding(
        padding: const EdgeInsets.all(6),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            for (final p in ps)
              GestureDetector(
                onTap: () {
                  Sfx.select();
                  setState(() => _pos = p);
                },
                child: Container(
                  width: 40,
                  height: 26,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: _pos == p ? widget.info.color : Colors.black.withValues(alpha: 0.06),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text('1',
                      style: TextStyle(
                          color: _pos == p ? Colors.white : Colors.black54,
                          fontWeight: FontWeight.bold)),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

// ───────────────────── علامة مائية ─────────────────────

class WatermarkTool extends StatefulWidget {
  const WatermarkTool({super.key, required this.info});
  final ToolInfo info;
  @override
  State<WatermarkTool> createState() => _WatermarkToolState();
}

class _WatermarkToolState extends State<WatermarkTool> {
  PickedPdf? _file;
  String? _busy;
  final _text = TextEditingController(text: '');
  double _opacity = 0.25;
  bool _diagonal = true;
  Color _color = const Color(0xFFDC2626);

  static const _colors = [
    Color(0xFFDC2626),
    Color(0xFF111827),
    Color(0xFF2563EB),
    Color(0xFF16A34A),
  ];

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  /// يرسم النص كصورة شفافة (يدعم العربية وكل اللغات)
  Future<(Uint8List, int, int)> _render() async {
    final tp = TextPainter(
      text: TextSpan(
        text: _text.text.trim(),
        style: TextStyle(
          fontFamily: 'Cairo',
          fontSize: 120,
          fontWeight: FontWeight.w700,
          color: _color.withValues(alpha: _opacity),
        ),
      ),
      textDirection: TextDirection.rtl,
    )..layout();
    final w = tp.width.ceil() + 20, h = tp.height.ceil() + 10;
    final rec = ui.PictureRecorder();
    final canvas = Canvas(rec);
    tp.paint(canvas, const Offset(10, 5));
    final img = await rec.endRecording().toImage(w, h);
    final data = await img.toByteData(format: ui.ImageByteFormat.rawStraightRgba);
    return (data!.buffer.asUint8List(), w, h);
  }

  Future<void> _run() async {
    final f = _file!;
    final (rgba, w, h) = await _render();
    if (!mounted) return;
    final out = await runTool(context, () {
      return PdfEdit.apply(
        f.path,
        tr('tools_name_watermarked', {'p0': PdfTools.bareName(f.name)}),
        [PdfEdit.watermark(rgba, w, h, _diagonal ? 0.75 : 0.6, _diagonal ? 40 : 0)],
      );
    }, setBusy: (b) => setState(() => _busy = b), busyText: tr('tools_working'));
    if (out != null && mounted) await showToolResult(context, files: [out]);
  }

  @override
  Widget build(BuildContext context) {
    final info = widget.info;
    return ToolScaffold(
      info: info,
      busy: _busy,
      actionLabel: tr('tools_apply'),
      onAction: _file != null && _text.text.trim().isNotEmpty ? _run : null,
      body: ListView(
        children: [
          PickFileCard(
            color: info.color,
            file: _file,
            onPick: () async {
              final f = await pickPdfs(context);
              if (f.isNotEmpty) setState(() => _file = f.first);
            },
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: TextField(
              controller: _text,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                labelText: tr('wm_text'),
                hintText: tr('wm_hint'),
              ),
            ),
          ),
          // معاينة
          Center(
            child: Container(
              width: 170,
              height: 220,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: Colors.black26),
              ),
              clipBehavior: Clip.antiAlias,
              alignment: Alignment.center,
              child: Transform.rotate(
                angle: _diagonal ? -0.7 : 0,
                child: Text(
                  _text.text.isEmpty ? tr('wm_hint') : _text.text,
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 26,
                    fontWeight: FontWeight.w700,
                    color: _color.withValues(alpha: _opacity),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (final c in _colors)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: GestureDetector(
                    onTap: () {
                      Sfx.select();
                      setState(() => _color = c);
                    },
                    child: CircleAvatar(
                      radius: 16,
                      backgroundColor: c,
                      child: _color == c
                          ? const Icon(Icons.check, size: 16, color: Colors.white)
                          : null,
                    ),
                  ),
                ),
            ],
          ),
          SwitchListTile(
            title: Text(tr('wm_diagonal')),
            value: _diagonal,
            onChanged: (v) {
              Sfx.toggle();
              setState(() => _diagonal = v);
            },
          ),
          ListTile(
            title: Text(tr('wm_opacity')),
            trailing: Text('${(_opacity * 100).round()}%'),
          ),
          Slider(
            min: 0.1,
            max: 0.8,
            value: _opacity,
            activeColor: info.color,
            onChanged: (v) => setState(() => _opacity = v),
          ),
        ],
      ),
    );
  }
}
