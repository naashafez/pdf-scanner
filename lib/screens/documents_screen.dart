import 'dart:io';

import 'package:flutter/material.dart';
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';

import '../services/pdf_service.dart';
import '../services/pdf_tools.dart';
import '../widgets/error_dialog.dart';
import 'home_screen.dart' show sharePdf;
import 'pdf_reader_screen.dart';
import 'sign_pdf_screen.dart';
import '../tools/tool_kit.dart' show saveToDevice, canSaveToDevice;
import '../l10n/i18n.dart';
import '../services/sfx.dart';

/// قسم "ملفاتي": ملفات PDF المحفوظة
class DocumentsScreen extends StatefulWidget {
  const DocumentsScreen({super.key, this.onStartScan});

  /// ينتقل إلى قسم المسح
  final VoidCallback? onStartScan;

  @override
  State<DocumentsScreen> createState() => _DocumentsScreenState();
}

class _DocumentsScreenState extends State<DocumentsScreen> {
  List<File>? _files;

  /// الملفات المحددة (بترتيب التحديد — يُستخدم في الدمج)
  final List<File> _selected = [];
  String? _busy;

  bool get _selecting => _selected.isNotEmpty;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final dir = await PdfService.outputDir();
    final files = dir
        .listSync()
        .whereType<File>()
        .where((f) => f.path.toLowerCase().endsWith('.pdf'))
        .toList()
      ..sort((a, b) => b.lastModifiedSync().compareTo(a.lastModifiedSync()));
    if (mounted) {
      setState(() {
        _files = files;
        _selected.removeWhere((s) => !files.any((f) => f.path == s.path));
      });
    }
  }

  String _name(File f) => f.path.split('/').last;
  String _bareName(File f) =>
      _name(f).replaceAll(RegExp(r'\.pdf$', caseSensitive: false), '');

  String _details(File f) {
    final kb = f.lengthSync() / 1024;
    final size = kb > 1024
        ? tr('documents_1', {'p0': (kb / 1024).toStringAsFixed(1)})
        : tr('documents_2', {'p0': kb.toStringAsFixed(0)});
    final d = f.lastModifiedSync();
    String two(int n) => n.toString().padLeft(2, '0');
    return '$size • ${d.year}/${two(d.month)}/${two(d.day)} ${two(d.hour)}:${two(d.minute)}';
  }

  void _toggle(File f) {
    Sfx.select();
    setState(() {
      final i = _selected.indexWhere((s) => s.path == f.path);
      if (i >= 0) {
        _selected.removeAt(i);
      } else {
        _selected.add(f);
      }
    });
  }

  // ───── العمليات ─────

  void _open(File f) {
    Sfx.open();
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => PdfReaderScreen(path: f.path)),
    );
  }

  Future<void> _print(File f) async {
    final bytes = await f.readAsBytes();
    await Printing.layoutPdf(onLayout: (_) => bytes, name: _name(f));
  }

  Future<String?> _askName(String title, String initial) {
    final controller = TextEditingController(text: initial);
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: InputDecoration(
            suffixText: '.pdf',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(tr('annotate_5'))),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, controller.text),
              child: Text(tr('annotate_12'))),
        ],
      ),
    );
  }

  Future<void> _rename(File f) async {
    final name = await _askName(tr('documents_3'), _bareName(f));
    if (name == null) return;
    final clean = PdfService.safeName(name);
    if (clean == _bareName(f)) return;
    final target = await PdfService.uniqueFile(clean);
    await f.rename(target.path);
    await _load();
  }

  Future<void> _exportImages(File f, BuildContext shareCtx) async {
    setState(() => _busy = tr('documents_4'));
    try {
      final paths = await PdfTools.toImages(
        f,
        onProgress: (p) {
          if (mounted) setState(() => _busy = tr('documents_5', {'p0': p}));
        },
      );
      if (!mounted) return;
      setState(() => _busy = null);
      final box = shareCtx.findRenderObject() as RenderBox?;
      await Share.shareXFiles(
        paths.map((p) => XFile(p, mimeType: 'image/jpeg')).toList(),
        sharePositionOrigin:
            box == null ? null : box.localToGlobal(Offset.zero) & box.size,
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = null);
      await showErrorDialog(context, title: tr('documents_6'), error: e);
    }
  }

  Future<void> _merge() async {
    if (_selected.length < 2) return;
    final name = await _askName(tr('documents_7'), tr('documents_8'));
    if (name == null) return;
    setState(() => _busy = tr('documents_9'));
    try {
      await PdfTools.merge(
        List<File>.from(_selected),
        name,
        onProgress: (m) {
          if (mounted) setState(() => _busy = tr('documents_10', {'p0': m}));
        },
      );
      if (!mounted) return;
      setState(() {
        _busy = null;
        _selected.clear();
      });
      await _load();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(tr('documents_11'))));
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = null);
      await showErrorDialog(context, title: tr('documents_12'), error: e);
    }
  }

  Future<void> _delete(List<File> files) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('annotate_14')),
        content: Text(files.length == 1
            ? tr('documents_13', {'p0': _name(files.first)})
            : tr('documents_14', {'p0': files.length})),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(tr('annotate_5'))),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(tr('annotate_14'))),
        ],
      ),
    );
    if (ok != true) return;
    Sfx.delete();
    for (final f in files) {
      try {
        await f.delete();
      } catch (_) {}
    }
    setState(_selected.clear);
    await _load();
  }

  // ───── الواجهة ─────

  @override
  Widget build(BuildContext context) {
    final files = _files;
    return Stack(
        children: [
          Scaffold(
            appBar: _selecting ? _selectionBar() : _normalBar(),
            body: files == null
                ? Center(child: CircularProgressIndicator())
                : files.isEmpty
                    ? _buildEmpty()
                    : _buildList(files),
          ),
          if (_busy != null)
            Positioned.fill(
              child: Material(
                color: Colors.black54,
                child: Center(
                  child: Card(
                    child: Padding(
                      padding: EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          CircularProgressIndicator(),
                          SizedBox(height: 16),
                          Text(_busy!, textAlign: TextAlign.center),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
    );
  }

  PreferredSizeWidget _normalBar() => AppBar(
        title: Text(tr('documents_15')),
        actions: [
          IconButton(
            tooltip: tr('documents_16'),
            icon: Icon(Icons.refresh),
            onPressed: _load,
          ),
        ],
      );

  PreferredSizeWidget _selectionBar() => AppBar(
        leading: IconButton(
          tooltip: tr('documents_17'),
          icon: Icon(Icons.close),
          onPressed: () => setState(_selected.clear),
        ),
        title: Text(tr('documents_18', {'p0': _selected.length})),
        actions: [
          TextButton.icon(
            onPressed: _selected.length >= 2 ? _merge : null,
            icon: Icon(Icons.merge_type),
            label: Text(tr('documents_19')),
          ),
          IconButton(
            tooltip: tr('annotate_14'),
            icon: Icon(Icons.delete_outline),
            onPressed: () => _delete(List<File>.from(_selected)),
          ),
        ],
      );

  Widget _buildEmpty() {
    return Center(
      child: Padding(
        padding: EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.folder_open,
                size: 80, color: Theme.of(context).colorScheme.primary),
            SizedBox(height: 12),
            Text(tr('documents_20')),
            SizedBox(height: 16),
            if (widget.onStartScan != null)
              FilledButton.icon(
                onPressed: widget.onStartScan,
                icon: Icon(Icons.document_scanner_outlined),
                label: Text(tr('documents_21')),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildList(List<File> files) {
    final scheme = Theme.of(context).colorScheme;
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: EdgeInsets.fromLTRB(12, 4, 12, 16),
        children: [
          if (!_selecting && files.length > 1)
            Padding(
              padding: EdgeInsets.fromLTRB(4, 0, 4, 8),
              child: Text(
                tr('documents_22'),
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
          for (final f in files)
            Builder(builder: (tileCtx) {
              final order =
                  _selected.indexWhere((s) => s.path == f.path);
              final isSelected = order >= 0;
              return Card(
                margin: EdgeInsets.symmetric(vertical: 5),
                color: isSelected ? scheme.primaryContainer : null,
                child: ListTile(
                  contentPadding: EdgeInsetsDirectional.only(
                      start: 12, end: 4),
                  leading: isSelected
                      ? CircleAvatar(
                          backgroundColor: scheme.primary,
                          child: Text('${order + 1}',
                              style: TextStyle(color: scheme.onPrimary)),
                        )
                      : CircleAvatar(
                          backgroundColor: Colors.red.withValues(alpha: 0.12),
                          child: Icon(Icons.picture_as_pdf,
                              color: Colors.red),
                        ),
                  title: Text(_name(f),
                      maxLines: 1, overflow: TextOverflow.ellipsis),
                  subtitle: Text(_details(f)),
                  onTap: () => _selecting ? _toggle(f) : _open(f),
                  onLongPress: () => _toggle(f),
                  trailing: _selecting
                      ? null
                      : PopupMenuButton<String>(
                          tooltip: tr('documents_23'),
                          onSelected: (v) {
                            switch (v) {
                              case 'open':
                                _open(f);
                              case 'share':
                                sharePdf(tileCtx, f);
                              case 'print':
                                _print(f);
                              case 'device':
                                saveToDevice(context, [f]);
                              case 'sign':
                                Navigator.of(context)
                                    .push(MaterialPageRoute(
                                        builder: (_) =>
                                            SignPdfScreen(path: f.path)))
                                    .then((_) => _load());
                              case 'rename':
                                _rename(f);
                              case 'images':
                                _exportImages(f, tileCtx);
                              case 'select':
                                _toggle(f);
                              case 'delete':
                                _delete([f]);
                            }
                          },
                          itemBuilder: (_) => [
                            PopupMenuItem(
                                value: 'open',
                                child: ListTile(
                                    leading: Icon(Icons.visibility_outlined),
                                    title: Text(tr('documents_24')))),
                            PopupMenuItem(
                                value: 'share',
                                child: ListTile(
                                    leading: Icon(Icons.share),
                                    title: Text(tr('documents_25')))),
                            if (canSaveToDevice)
                              PopupMenuItem(
                                  value: 'device',
                                  child: ListTile(
                                      leading: Icon(Icons.save_alt),
                                      title: Text(tr('save_device')))),
                            PopupMenuItem(
                                value: 'sign',
                                child: ListTile(
                                    leading: Icon(Icons.draw_outlined),
                                    title: Text(tr('annotate_17')))),
                            PopupMenuItem(
                                value: 'print',
                                child: ListTile(
                                    leading: Icon(Icons.print_outlined),
                                    title: Text(tr('documents_26')))),
                            PopupMenuItem(
                                value: 'rename',
                                child: ListTile(
                                    leading: Icon(Icons.edit_outlined),
                                    title: Text(tr('documents_3')))),
                            PopupMenuItem(
                                value: 'images',
                                child: ListTile(
                                    leading: Icon(Icons.image_outlined),
                                    title: Text(tr('documents_27')))),
                            PopupMenuItem(
                                value: 'select',
                                child: ListTile(
                                    leading: Icon(Icons.merge_type),
                                    title: Text(tr('documents_28')))),
                            PopupMenuItem(
                                value: 'delete',
                                child: ListTile(
                                    leading: Icon(Icons.delete_outline),
                                    title: Text(tr('annotate_14')))),
                          ],
                        ),
                ),
              );
            }),
        ],
      ),
    );
  }
}
