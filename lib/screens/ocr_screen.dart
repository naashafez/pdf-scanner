import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import '../services/app_settings.dart';
import '../services/ocr_service.dart';
import '../l10n/i18n.dart';

/// استخراج النص من الصفحات الممسوحة ونسخه أو مشاركته
class OcrScreen extends StatefulWidget {
  const OcrScreen({super.key, required this.imagePaths});

  final List<String> imagePaths;

  @override
  State<OcrScreen> createState() => _OcrScreenState();
}

class _OcrScreenState extends State<OcrScreen> {
  OcrEngine _engine = AppSettings.instance.ocrEngine;
  String? _text;
  String? _error;
  int _done = 0;
  int _runId = 0;
  final _controller = TextEditingController();

  @override
  void initState() {
    super.initState();
    _run();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _run() async {
    final id = ++_runId;
    setState(() {
      _text = null;
      _error = null;
      _done = 0;
    });
    try {
      final text = await OcrService.recognize(
        widget.imagePaths,
        engine: _engine,
        onProgress: (d) {
          if (mounted && id == _runId) setState(() => _done = d);
        },
      );
      if (!mounted || id != _runId) return;
      _controller.text = text;
      setState(() => _text = text);
    } catch (e) {
      if (mounted && id == _runId) setState(() => _error = '$e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final ready = _text != null;
    return Scaffold(
      appBar: AppBar(
        leading: BackButton(),
        title: Text(tr('ocr_1')),
        actions: [
          if (ready) ...[
            IconButton(
              tooltip: tr('ocr_2'),
              icon: Icon(Icons.copy),
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: _controller.text));
                if (!context.mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text(tr('ocr_3'))));
              },
            ),
            Builder(
              builder: (btnCtx) => IconButton(
                tooltip: tr('documents_25'),
                icon: Icon(Icons.share),
                onPressed: () {
                  final box = btnCtx.findRenderObject() as RenderBox?;
                  Share.share(
                    _controller.text,
                    sharePositionOrigin: box == null
                        ? null
                        : box.localToGlobal(Offset.zero) & box.size,
                  );
                },
              ),
            ),
          ],
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: SizedBox(
              width: double.infinity,
              child: SegmentedButton<OcrEngine>(
                segments: [
                  for (final e in OcrEngine.values)
                    ButtonSegment(value: e, label: Text(e.label)),
                ],
                selected: {_engine},
                onSelectionChanged: (s) {
                  setState(() => _engine = s.first);
                  _run();
                },
              ),
            ),
          ),
          Expanded(child: _buildBody()),
        ],
      ),
    );
  }

  Widget _buildBody() {
    if (_error != null) {
      return Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(tr('ocr_4', {'p0': _error}), textAlign: TextAlign.center),
              SizedBox(height: 12),
              FilledButton(onPressed: _run, child: Text(tr('ocr_5'))),
            ],
          ),
        ),
      );
    }
    if (_text == null) {
      final total = widget.imagePaths.length;
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(),
            SizedBox(height: 16),
            Text(tr('ocr_6', {'p0': (_done + 1).clamp(1, total), 'p1': total})),
            if (_engine == OcrEngine.arabic)
              Padding(
                padding: EdgeInsets.only(top: 8),
                child: Text(tr('ocr_7')),
              ),
          ],
        ),
      );
    }
    if (_text!.isEmpty) {
      return Center(child: Text(tr('ocr_8')));
    }
    return Padding(
      padding: EdgeInsets.all(16),
      child: TextField(
        controller: _controller,
        maxLines: null,
        expands: true,
        textAlignVertical: TextAlignVertical.top,
        textDirection: _engine == OcrEngine.arabic
            ? TextDirection.rtl
            : TextDirection.ltr,
        style: TextStyle(fontSize: 16, height: 1.6),
        decoration: InputDecoration(
          border: OutlineInputBorder(),
          helperText: tr('ocr_9'),
        ),
      ),
    );
  }
}
