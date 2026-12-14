import 'dart:io';

import 'package:flutter/material.dart';
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';

import '../services/pdf_service.dart';
import '../services/pdf_tools.dart';
import '../widgets/error_dialog.dart';
import 'home_screen.dart' show sharePdf;
import 'pdf_viewer_screen.dart';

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
        ? '${(kb / 1024).toStringAsFixed(1)} م.ب'
        : '${kb.toStringAsFixed(0)} ك.ب';
    final d = f.lastModifiedSync();
    String two(int n) => n.toString().padLeft(2, '0');
    return '$size • ${d.year}/${two(d.month)}/${two(d.day)} ${two(d.hour)}:${two(d.minute)}';
  }

  void _toggle(File f) {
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
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => PdfViewerScreen(file: f)),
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
          decoration: const InputDecoration(
            suffixText: '.pdf',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('إلغاء')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, controller.text),
              child: const Text('حفظ')),
        ],
      ),
    );
  }

  Future<void> _rename(File f) async {
    final name = await _askName('إعادة تسمية', _bareName(f));
    if (name == null) return;
    final clean = PdfService.safeName(name);
    if (clean == _bareName(f)) return;
    final target = await PdfService.uniqueFile(clean);
    await f.rename(target.path);
    await _load();
  }

  Future<void> _exportImages(File f, BuildContext shareCtx) async {
    setState(() => _busy = 'تحويل الصفحات إلى صور…');
    try {
      final paths = await PdfTools.toImages(
        f,
        onProgress: (p) {
          if (mounted) setState(() => _busy = 'تحويل الصفحة $p…');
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
      await showErrorDialog(context, title: 'تعذّر التحويل إلى صور', error: e);
    }
  }

  Future<void> _merge() async {
    if (_selected.length < 2) return;
    final name = await _askName('اسم الملف المدمج', 'ملف مدمج');
    if (name == null) return;
    setState(() => _busy = 'جارٍ الدمج…');
    try {
      await PdfTools.merge(
        List<File>.from(_selected),
        name,
        onProgress: (m) {
          if (mounted) setState(() => _busy = 'جارٍ الدمج: $m');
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
          const SnackBar(content: Text('تم إنشاء الملف المدمج')));
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = null);
      await showErrorDialog(context, title: 'تعذّر الدمج', error: e);
    }
  }

  Future<void> _delete(List<File> files) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('حذف'),
        content: Text(files.length == 1
            ? 'هل تريد حذف "${_name(files.first)}"؟'
            : 'هل تريد حذف ${files.length} ملفات؟'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('إلغاء')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('حذف')),
        ],
      ),
    );
    if (ok != true) return;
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
                ? const Center(child: CircularProgressIndicator())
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
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const CircularProgressIndicator(),
                          const SizedBox(height: 16),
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
        title: const Text('ملفاتي'),
        actions: [
          IconButton(
            tooltip: 'تحديث',
            icon: const Icon(Icons.refresh),
            onPressed: _load,
          ),
        ],
      );

  PreferredSizeWidget _selectionBar() => AppBar(
        leading: IconButton(
          tooltip: 'إلغاء التحديد',
          icon: const Icon(Icons.close),
          onPressed: () => setState(_selected.clear),
        ),
        title: Text('${_selected.length} محدد'),
        actions: [
          TextButton.icon(
            onPressed: _selected.length >= 2 ? _merge : null,
            icon: const Icon(Icons.merge_type),
            label: const Text('دمج'),
          ),
          IconButton(
            tooltip: 'حذف',
            icon: const Icon(Icons.delete_outline),
            onPressed: () => _delete(List<File>.from(_selected)),
          ),
        ],
      );

  Widget _buildEmpty() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.folder_open,
                size: 80, color: Theme.of(context).colorScheme.primary),
            const SizedBox(height: 12),
            const Text('لا توجد ملفات محفوظة بعد'),
            const SizedBox(height: 16),
            if (widget.onStartScan != null)
              FilledButton.icon(
                onPressed: widget.onStartScan,
                icon: const Icon(Icons.document_scanner_outlined),
                label: const Text('ابدأ المسح'),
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
        padding: const EdgeInsets.fromLTRB(12, 4, 12, 16),
        children: [
          if (!_selecting && files.length > 1)
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
              child: Text(
                'اضغط مطولاً على ملف لتحديده (للدمج أو الحذف)',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
          for (final f in files)
            Builder(builder: (tileCtx) {
              final order =
                  _selected.indexWhere((s) => s.path == f.path);
              final isSelected = order >= 0;
              return Card(
                margin: const EdgeInsets.symmetric(vertical: 5),
                color: isSelected ? scheme.primaryContainer : null,
                child: ListTile(
                  contentPadding: const EdgeInsetsDirectional.only(
                      start: 12, end: 4),
                  leading: isSelected
                      ? CircleAvatar(
                          backgroundColor: scheme.primary,
                          child: Text('${order + 1}',
                              style: TextStyle(color: scheme.onPrimary)),
                        )
                      : CircleAvatar(
                          backgroundColor: Colors.red.withValues(alpha: 0.12),
                          child: const Icon(Icons.picture_as_pdf,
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
                          tooltip: 'خيارات',
                          onSelected: (v) {
                            switch (v) {
                              case 'open':
                                _open(f);
                              case 'share':
                                sharePdf(tileCtx, f);
                              case 'print':
                                _print(f);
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
                          itemBuilder: (_) => const [
                            PopupMenuItem(
                                value: 'open',
                                child: ListTile(
                                    leading: Icon(Icons.visibility_outlined),
                                    title: Text('عرض'))),
                            PopupMenuItem(
                                value: 'share',
                                child: ListTile(
                                    leading: Icon(Icons.share),
                                    title: Text('مشاركة'))),
                            PopupMenuItem(
                                value: 'print',
                                child: ListTile(
                                    leading: Icon(Icons.print_outlined),
                                    title: Text('طباعة'))),
                            PopupMenuItem(
                                value: 'rename',
                                child: ListTile(
                                    leading: Icon(Icons.edit_outlined),
                                    title: Text('إعادة تسمية'))),
                            PopupMenuItem(
                                value: 'images',
                                child: ListTile(
                                    leading: Icon(Icons.image_outlined),
                                    title: Text('مشاركة كصور JPG'))),
                            PopupMenuItem(
                                value: 'select',
                                child: ListTile(
                                    leading: Icon(Icons.merge_type),
                                    title: Text('تحديد للدمج'))),
                            PopupMenuItem(
                                value: 'delete',
                                child: ListTile(
                                    leading: Icon(Icons.delete_outline),
                                    title: Text('حذف'))),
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
