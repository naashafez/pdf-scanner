import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:share_plus/share_plus.dart';

import '../l10n/i18n.dart';
import '../models/export_options.dart';
import '../models/scan_page.dart';
import '../services/image_processor.dart';
import '../services/pdf_service.dart';
import '../services/pdf_tools.dart';
import '../screens/sign_pdf_screen.dart';
import 'tool_kit.dart';
import '../services/sfx.dart';

// ───────────────────── دمج ─────────────────────

class MergeTool extends StatefulWidget {
  const MergeTool({super.key, required this.info, this.initialFiles = const []});
  final ToolInfo info;

  /// ملفات مختارة مسبقاً (تُستخدم في الاختبارات)
  final List<PickedPdf> initialFiles;
  @override
  State<MergeTool> createState() => _MergeToolState();
}

class _MergeToolState extends State<MergeTool> {
  late final List<PickedPdf> _files = [...widget.initialFiles];
  String? _busy;

  Future<void> _add() async {
    final f = await pickPdfs(context, multiple: true);
    if (f.isNotEmpty) Sfx.pop();
    setState(() => _files.addAll(f));
  }

  Future<void> _merge() async {
    final name = await askOutputName(context, tr('documents_8'));
    if (name == null || !mounted) return;
    final out = await runTool(context, () {
      return PdfTools.merge([for (final f in _files) File(f.path)], name);
    }, setBusy: (b) => setState(() => _busy = b), busyText: tr('documents_9'));
    if (out != null && mounted) await showToolResult(context, files: [out]);
  }

  @override
  Widget build(BuildContext context) {
    final info = widget.info;
    return ToolScaffold(
      info: info,
      busy: _busy,
      actionLabel: tr('tools_merge_go', {'p0': _files.length}),
      onAction: _files.length >= 2 ? _merge : null,
      body: Column(
        children: [
          PickFileCard(
            color: info.color,
            onPick: _add,
            label: tr('tools_add_files'),
            subtitle: tr('tools_merge_hint'),
          ),
          Expanded(
            child: ReorderableListView.builder(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              itemCount: _files.length,
              onReorder: (a, b) => setState(() {
                if (b > a) b--;
                _files.insert(b, _files.removeAt(a));
              }),
              itemBuilder: (context, i) {
                final f = _files[i];
                return Card(
                  key: ObjectKey(f),
                  margin: const EdgeInsets.symmetric(vertical: 4),
                  child: ListTile(
                    leading: CircleAvatar(
                      backgroundColor: info.color,
                      child: Text('${i + 1}',
                          style: const TextStyle(color: Colors.white)),
                    ),
                    title: Text(f.name,
                        maxLines: 1, overflow: TextOverflow.ellipsis),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          icon: const Icon(Icons.close),
                          onPressed: () => setState(() => _files.removeAt(i)),
                        ),
                        ReorderableDragStartListener(
                          index: i,
                          child: const Icon(Icons.drag_handle),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

// ───────────────────── أساس أدوات الملف الواحد ─────────────────────

abstract class _OneFileState<T extends StatefulWidget> extends State<T> {
  PickedPdf? file;
  String? busy;
  ToolInfo get info;

  Future<void> pick() async {
    final f = await pickPdfs(context);
    if (f.isNotEmpty) setState(() => file = f.first);
  }

  void setBusy(String? b) {
    if (mounted) setState(() => busy = b);
  }

  Widget card() => PickFileCard(
        color: info.color,
        file: file,
        onPick: pick,
        subtitle: file == null ? null : fileSizeLabel(File(file!.path)),
      );
}

// ───────────────────── ضغط ─────────────────────

class CompressTool extends StatefulWidget {
  const CompressTool({super.key, required this.info});
  final ToolInfo info;
  @override
  State<CompressTool> createState() => _CompressToolState();
}

class _CompressToolState extends _OneFileState<CompressTool> {
  CompressLevel _level = CompressLevel.medium;
  @override
  ToolInfo get info => widget.info;

  Future<void> _run() async {
    final f = file!;
    final before = await File(f.path).length();
    if (!mounted) return;
    final out = await runTool(context, () {
      return PdfTools.compress(
        f.path,
        _level,
        tr('tools_name_compressed', {'p0': PdfTools.bareName(f.name)}),
        onProgress: (p, t) => setBusy(tr('tools_page_of', {'p0': p, 'p1': t})),
      );
    }, setBusy: setBusy, busyText: tr('tools_working'));
    if (out == null || !mounted) return;
    final after = await out.length();
    final saved = before == 0 ? 0 : ((before - after) * 100 / before).round();
    if (!mounted) return;
    await showToolResult(
      context,
      files: [out],
      message: saved > 0
          ? tr('tools_compress_result', {
              'p0': fileSizeLabel(File(f.path)),
              'p1': fileSizeLabel(out),
              'p2': saved,
            })
          : tr('tools_compress_none'),
    );
  }

  @override
  Widget build(BuildContext context) {
    String label(CompressLevel l) => switch (l) {
          CompressLevel.low => tr('tools_compress_low'),
          CompressLevel.medium => tr('tools_compress_medium'),
          CompressLevel.strong => tr('tools_compress_strong'),
        };
    String hint(CompressLevel l) => switch (l) {
          CompressLevel.low => tr('tools_compress_low_hint'),
          CompressLevel.medium => tr('tools_compress_medium_hint'),
          CompressLevel.strong => tr('tools_compress_strong_hint'),
        };
    return ToolScaffold(
      info: info,
      busy: busy,
      actionLabel: tr('tools_compress_go'),
      onAction: file != null ? _run : null,
      body: ListView(
        children: [
          card(),
          const SizedBox(height: 8),
          for (final l in CompressLevel.values)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              child: Card(
                margin: EdgeInsets.zero,
                color: _level == l ? info.color.withValues(alpha: 0.12) : null,
                child: ListTile(
                  onTap: () {
                    Sfx.select();
                    setState(() => _level = l);
                  },
                  leading: Icon(
                    _level == l
                        ? Icons.radio_button_checked
                        : Icons.radio_button_unchecked,
                    color: info.color,
                  ),
                  title: Text(label(l),
                      style: const TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: Text(hint(l)),
                ),
              ),
            ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text(tr('tools_compress_note'),
                style: Theme.of(context).textTheme.bodySmall),
          ),
        ],
      ),
    );
  }
}

// ───────────────────── PDF إلى صور ─────────────────────

class PdfToImagesTool extends StatefulWidget {
  const PdfToImagesTool({super.key, required this.info, required this.png});
  final ToolInfo info;
  final bool png;
  @override
  State<PdfToImagesTool> createState() => _PdfToImagesToolState();
}

class _PdfToImagesToolState extends _OneFileState<PdfToImagesTool> {
  bool _high = false;
  @override
  ToolInfo get info => widget.info;

  Future<void> _run() async {
    final f = file!;
    final out = await runTool(context, () {
      return PdfTools.toImages(
        File(f.path),
        png: widget.png,
        dpi: _high ? 300 : 150,
        onProgress: (p) => setBusy(tr('documents_5', {'p0': p})),
      );
    }, setBusy: setBusy, busyText: tr('tools_working'));
    if (out == null || !mounted) return;
    await showToolResult(context, files: [for (final p in out) File(p)]);
  }

  @override
  Widget build(BuildContext context) {
    return ToolScaffold(
      info: info,
      busy: busy,
      actionLabel: tr('tools_convert_go'),
      onAction: file != null ? _run : null,
      body: ListView(
        children: [
          card(),
          const SizedBox(height: 12),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: SegmentedButton<bool>(
              showSelectedIcon: false,
              segments: [
                ButtonSegment(value: false, label: Text(tr('tools_res_normal'))),
                ButtonSegment(value: true, label: Text(tr('tools_res_high'))),
              ],
              selected: {_high},
              onSelectionChanged: (s) => setState(() => _high = s.first),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text(tr('tools_images_note'),
                style: Theme.of(context).textTheme.bodySmall),
          ),
        ],
      ),
    );
  }
}

// ───────────────────── PDF إلى Word ─────────────────────

class PdfToWordTool extends StatefulWidget {
  const PdfToWordTool({super.key, required this.info});
  final ToolInfo info;
  @override
  State<PdfToWordTool> createState() => _PdfToWordToolState();
}

class _PdfToWordToolState extends _OneFileState<PdfToWordTool> {
  @override
  ToolInfo get info => widget.info;

  Future<void> _run() async {
    final f = file!;
    final out = await runTool(context, () {
      return PdfTools.toWord(f.path, PdfTools.bareName(f.name),
          onProgress: (p, t) =>
              setBusy(tr('tools_page_of', {'p0': p, 'p1': t})));
    }, setBusy: setBusy, busyText: tr('tools_working'));
    if (out == null || !mounted) return;
    await showToolResult(context, files: [out]);
  }

  @override
  Widget build(BuildContext context) {
    return ToolScaffold(
      info: info,
      busy: busy,
      actionLabel: tr('tools_convert_go'),
      onAction: file != null ? _run : null,
      body: ListView(
        children: [
          card(),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text(tr('tools_word_note'),
                style: Theme.of(context).textTheme.bodySmall),
          ),
        ],
      ),
    );
  }
}

// ───────────────────── PDF إلى نص ─────────────────────

class PdfToTextTool extends StatefulWidget {
  const PdfToTextTool({super.key, required this.info});
  final ToolInfo info;
  @override
  State<PdfToTextTool> createState() => _PdfToTextToolState();
}

class _PdfToTextToolState extends _OneFileState<PdfToTextTool> {
  final _text = TextEditingController();
  bool _done = false;
  @override
  ToolInfo get info => widget.info;

  @override
  Future<void> pick() async {
    await super.pick();
    setState(() {
      _done = false;
      _text.clear();
    });
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _run() async {
    final f = file!;
    final pages = await runTool(context, () {
      return PdfTools.extractText(f.path,
          onProgress: (p, t) =>
              setBusy(tr('tools_page_of', {'p0': p, 'p1': t})));
    }, setBusy: setBusy, busyText: tr('tools_working'));
    if (pages == null || !mounted) return;
    setState(() {
      _text.text = [
        for (var i = 0; i < pages.length; i++)
          '${tr('ocr_12', {'p0': i + 1})}\n${pages[i].trim()}'
      ].join('\n\n');
      _done = true;
    });
  }

  Future<void> _saveTxt() async {
    final f = await PdfTools.saveText(_text.text, PdfTools.bareName(file!.name));
    if (mounted) await showToolResult(context, files: [f]);
  }

  @override
  Widget build(BuildContext context) {
    final empty = _done && _text.text.replaceAll(RegExp(r'[—\s\d]'), '').isEmpty;
    return ToolScaffold(
      info: info,
      busy: busy,
      actionLabel: _done ? null : tr('tools_extract_go'),
      onAction: file != null ? _run : null,
      body: Column(
        children: [
          card(),
          if (_done)
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    if (empty)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Text(tr('tools_no_text'),
                            style: TextStyle(
                                color: Theme.of(context).colorScheme.error)),
                      ),
                    Expanded(
                      child: TextField(
                        controller: _text,
                        maxLines: null,
                        expands: true,
                        textAlignVertical: TextAlignVertical.top,
                        decoration:
                            const InputDecoration(border: OutlineInputBorder()),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            icon: const Icon(Icons.copy),
                            label: Text(tr('ocr_2')),
                            onPressed: () {
                              Clipboard.setData(ClipboardData(text: _text.text));
                              ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(content: Text(tr('ocr_3'))));
                            },
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: OutlinedButton.icon(
                            icon: const Icon(Icons.share),
                            label: Text(tr('documents_25')),
                            onPressed: () => Share.share(_text.text),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: FilledButton.icon(
                            icon: const Icon(Icons.save_alt),
                            label: const Text('.txt'),
                            onPressed: _saveTxt,
                          ),
                        ),
                      ],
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

// ───────────────────── صور إلى PDF ─────────────────────

class ImagesToPdfTool extends StatefulWidget {
  const ImagesToPdfTool({super.key, required this.info});
  final ToolInfo info;
  @override
  State<ImagesToPdfTool> createState() => _ImagesToPdfToolState();
}

class _ImagesToPdfToolState extends State<ImagesToPdfTool> {
  final List<String> _images = [];
  PageSizeOption _size = PageSizeOption.a4;
  String? _busy;

  Future<void> _add() async {
    final picked = await ImagePicker().pickMultiImage();
    if (picked.isNotEmpty) Sfx.pop();
    setState(() => _images.addAll(picked.map((x) => x.path)));
  }

  Future<void> _run() async {
    final name = await askOutputName(context, tr('tools_name_images'));
    if (name == null || !mounted) return;
    final temps = <String>[];
    final out = await runTool(context, () async {
      final pages = <PdfPageInput>[];
      for (var i = 0; i < _images.length; i++) {
        setState(() => _busy = tr('tools_page_of', {'p0': i + 1, 'p1': _images.length}));
        final p = await ImageProcessor.render(_images[i],
            filter: PageFilter.original, maxSide: 2600, jpegQuality: 88);
        temps.add(p);
        pages.add(PdfPageInput(p));
      }
      return PdfService.create(pages, PdfService.safeName(name), pageSize: _size);
    }, setBusy: (b) => setState(() => _busy = b), busyText: tr('tools_working'));
    for (final t in temps) {
      ImageProcessor.deleteQuietly(t);
    }
    if (out != null && mounted) await showToolResult(context, files: [out]);
  }

  @override
  Widget build(BuildContext context) {
    final info = widget.info;
    return ToolScaffold(
      info: info,
      busy: _busy,
      actionLabel: tr('tools_convert_go'),
      onAction: _images.isNotEmpty ? _run : null,
      body: Column(
        children: [
          PickFileCard(
            color: info.color,
            onPick: _add,
            label: tr('tools_add_images'),
            subtitle: _images.isEmpty
                ? null
                : tr('tools_images_count', {'p0': _images.length}),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
            child: SegmentedButton<PageSizeOption>(
              showSelectedIcon: false,
              segments: [
                for (final p in PageSizeOption.values)
                  ButtonSegment(value: p, label: Text(p.label)),
              ],
              selected: {_size},
              onSelectionChanged: (s) => setState(() => _size = s.first),
            ),
          ),
          Expanded(
            child: ReorderableListView.builder(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              itemCount: _images.length,
              onReorder: (a, b) => setState(() {
                if (b > a) b--;
                _images.insert(b, _images.removeAt(a));
              }),
              itemBuilder: (context, i) => Card(
                key: ValueKey('${_images[i]}#$i'),
                margin: const EdgeInsets.symmetric(vertical: 4),
                child: ListTile(
                  leading: ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: Image.file(File(_images[i]),
                        width: 44, height: 56, fit: BoxFit.cover, cacheWidth: 120),
                  ),
                  title: Text(tr('home_58', {'p0': i + 1})),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        icon: const Icon(Icons.close),
                        onPressed: () => setState(() => _images.removeAt(i)),
                      ),
                      ReorderableDragStartListener(
                          index: i, child: const Icon(Icons.drag_handle)),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ───────────────────── فك الحماية ─────────────────────

class UnlockTool extends StatefulWidget {
  const UnlockTool({super.key, required this.info});
  final ToolInfo info;
  @override
  State<UnlockTool> createState() => _UnlockToolState();
}

class _UnlockToolState extends _OneFileState<UnlockTool> {
  final _pw = TextEditingController();
  bool _show = false;
  @override
  ToolInfo get info => widget.info;

  @override
  void dispose() {
    _pw.dispose();
    super.dispose();
  }

  Future<void> _run() async {
    final f = file!;
    final out = await runTool(context, () {
      return PdfTools.rebuild(
        f.path,
        tr('tools_name_unlocked', {'p0': PdfTools.bareName(f.name)}),
        (pages) => pages,
        password: _pw.text,
      );
    }, setBusy: setBusy, busyText: tr('tools_working'));
    if (out != null && mounted) await showToolResult(context, files: [out]);
  }

  @override
  Widget build(BuildContext context) {
    return ToolScaffold(
      info: info,
      busy: busy,
      actionLabel: tr('tools_unlock_go'),
      onAction: file != null && _pw.text.isNotEmpty ? _run : null,
      body: ListView(
        children: [
          card(),
          Padding(
            padding: const EdgeInsets.all(16),
            child: TextField(
              controller: _pw,
              obscureText: !_show,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                labelText: tr('pdf_reader_2'),
                border: const OutlineInputBorder(),
                suffixIcon: IconButton(
                  icon: Icon(_show ? Icons.visibility_off : Icons.visibility),
                  onPressed: () => setState(() => _show = !_show),
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Text(tr('tools_unlock_note'),
                style: Theme.of(context).textTheme.bodySmall),
          ),
        ],
      ),
    );
  }
}

// ───────────────────── توقيع ─────────────────────

class SignTool extends StatelessWidget {
  const SignTool({super.key, required this.info});
  final ToolInfo info;

  @override
  Widget build(BuildContext context) {
    return ToolScaffold(
      info: info,
      body: ListView(
        children: [
          PickFileCard(
            color: info.color,
            onPick: () async {
              final f = await pickPdfs(context);
              if (f.isEmpty || !context.mounted) return;
              Navigator.of(context).pushReplacement(MaterialPageRoute(
                  builder: (_) => SignPdfScreen(path: f.first.path)));
            },
          ),
          const SizedBox(height: 12),
          PickFileCard(
            color: info.color,
            label: tr('tools_sign_image'),
            onPick: () async {
              final img = await ImagePicker().pickImage(source: ImageSource.gallery);
              if (img == null || !context.mounted) return;
              await signImageFile(context, img.path);
            },
          ),
        ],
      ),
    );
  }
}
