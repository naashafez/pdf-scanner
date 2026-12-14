import 'dart:io';

import 'package:cunning_document_scanner/cunning_document_scanner.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:share_plus/share_plus.dart';

import '../models/export_options.dart';
import '../models/scan_page.dart';
import '../services/draft_store.dart';
import '../services/image_processor.dart';
import '../services/ocr_service.dart';
import '../services/pdf_service.dart';
import 'edit_page_screen.dart';
import 'export_sheet.dart';
import 'ocr_screen.dart';
import '../widgets/error_dialog.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, this.onOpenFiles});

  /// ينتقل إلى قسم "ملفاتي" في شريط التنقل
  final VoidCallback? onOpenFiles;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final List<ScanPage> _pages = [];
  String? _busyMessage;
  int _idCounter = 0;
  ExportQuality _lastQuality = ExportQuality.balanced;
  PageSizeOption _lastPageSize = PageSizeOption.a4;
  bool _lastSearchable = true;

  @override
  void initState() {
    super.initState();
    _restoreDraft();
  }

  // ───────────── الحفظ التلقائي ─────────────

  Future<void> _restoreDraft() async {
    final pages = await DraftStore.load();
    if (!mounted || pages.isEmpty) return;
    setState(() => _pages.addAll(pages));
    _snack('تمت استعادة ${pages.length} صفحة من آخر جلسة');
  }

  void _persist() => DraftStore.save(_pages);

  // ───────────── إضافة الصفحات ─────────────

  Future<void> _scanWithCamera() async {
    List<String>? paths;
    try {
      final result = await CunningDocumentScanner.scanDocuments(
        noOfPages: 100,
        scannerSource: ScannerSource.camera,
      );
      paths = result?.images;
    } on CunningDocumentScannerException catch (e) {
      if (!mounted) return;
      if (e.code == 'permission_denied') {
        await showErrorDialog(context,
            title: 'لا يوجد إذن للكاميرا',
            message:
                'اسمح للتطبيق باستخدام الكاميرا من إعدادات الجوال ← التطبيقات ← ماسح PDF ← الأذونات.');
      } else {
        await showErrorDialog(context,
            title: 'تعذّر فتح الماسح',
            message:
                'جرّب مرة أخرى. إذا تكرر الخطأ استخدم زر المعرض لاستيراد صورة.',
            error: e.message);
      }
      return;
    } catch (e) {
      if (!mounted) return;
      await showErrorDialog(context,
          title: 'تعذّر فتح الماسح',
          message: 'جرّب مرة أخرى. إذا تكرر الخطأ استخدم زر المعرض لاستيراد صورة.',
          error: e);
      return;
    }
    if (paths == null || paths.isEmpty) return;
    await _addImages(paths);
  }

  Future<void> _importFromGallery() async {
    try {
      final files = await ImagePicker().pickMultiImage();
      if (files.isEmpty) return;
      await _addImages(files.map((f) => f.path).toList());
    } catch (e) {
      if (mounted) {
        await showErrorDialog(context, title: 'تعذّر استيراد الصور', error: e);
      }
    }
  }

  Future<void> _addImages(List<String> paths) async {
    for (var i = 0; i < paths.length; i++) {
      setState(() =>
          _busyMessage = 'جارٍ تحسين الصفحة ${i + 1} من ${paths.length}…');
      try {
        final id = 'p${DateTime.now().microsecondsSinceEpoch}_${_idCounter++}';
        final original = await DraftStore.importOriginal(paths[i], id);
        final page = ScanPage(
          id: id,
          originalPath: original,
          displayPath: original,
        );
        page.displayPath =
            await ImageProcessor.render(page.originalPath, filter: page.filter);
        if (!mounted) return;
        setState(() => _pages.add(page));
        _persist();
      } catch (e) {
        if (mounted) {
          await showErrorDialog(context,
              title: 'تعذّرت معالجة صورة', error: e);
        }
      }
    }
    if (mounted) setState(() => _busyMessage = null);
  }

  // ───────────── تعديل / حذف / ترتيب ─────────────

  Future<void> _editPage(ScanPage page) async {
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => EditPageScreen(page: page)),
    );
    if (changed == true && mounted) {
      setState(() {});
      _persist();
    }
  }

  Future<void> _deletePage(ScanPage page) async {
    final index = _pages.indexOf(page);
    setState(() => _pages.remove(page));
    _persist();
    if (!mounted) return;
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    final reason = await ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(
          content: const Text('تم حذف الصفحة'),
          action: SnackBarAction(
            label: 'تراجع',
            onPressed: () {
              if (!mounted) return;
              setState(() =>
                  _pages.insert(index.clamp(0, _pages.length).toInt(), page));
              _persist();
            },
          ),
        ))
        .closed;
    if (reason != SnackBarClosedReason.action && !_pages.contains(page)) {
      await DraftStore.deletePageFiles(page);
    }
  }

  void _reorder(int oldIndex, int newIndex) {
    setState(() {
      if (newIndex > oldIndex) newIndex--;
      final page = _pages.removeAt(oldIndex);
      _pages.insert(newIndex, page);
    });
    _persist();
  }

  Future<void> _clearAll({bool confirm = true}) async {
    if (confirm) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('مستند جديد'),
          content: const Text('سيتم حذف كل الصفحات الحالية. هل أنت متأكد؟'),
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
    }
    final old = List<ScanPage>.from(_pages);
    setState(_pages.clear);
    _persist();
    for (final p in old) {
      await DraftStore.deletePageFiles(p);
    }
  }

  // ───────────── التصدير إلى PDF ─────────────

  Future<void> _exportPdf() async {
    if (_pages.isEmpty) return;
    final now = DateTime.now();
    String two(int n) => n.toString().padLeft(2, '0');
    final options = await showExportSheet(
      context,
      initial: ExportOptions(
        fileName:
            'مستند ${now.year}-${two(now.month)}-${two(now.day)} ${two(now.hour)}-${two(now.minute)}',
        quality: _lastQuality,
        pageSize: _lastPageSize,
        searchable: _lastSearchable,
      ),
    );
    if (options == null || !mounted) return;
    _lastQuality = options.quality;
    _lastPageSize = options.pageSize;
    _lastSearchable = options.searchable;

    final pages = List<ScanPage>.from(_pages);
    final tempFiles = <String>[];
    try {
      // 1) تجهيز الصور بالجودة المطلوبة
      final images = <String>[];
      for (var i = 0; i < pages.length; i++) {
        final p = pages[i];
        if (options.quality == ExportQuality.balanced) {
          images.add(p.displayPath);
          continue;
        }
        setState(() =>
            _busyMessage = 'تجهيز الصفحة ${i + 1} من ${pages.length}…');
        final path = await ImageProcessor.render(
          p.originalPath,
          filter: p.filter,
          quarterTurns: p.quarterTurns,
          fineAngle: p.fineAngle,
          maxSide: options.quality.maxSide,
          jpegQuality: options.quality.jpegQuality,
        );
        tempFiles.add(path);
        images.add(path);
      }

      // 2) قراءة النص لطبقة البحث
      List<List<OcrLine>>? lines;
      if (options.searchable) {
        if (mounted) setState(() => _busyMessage = 'قراءة النص…');
        try {
          lines = await OcrService.lines(
            images,
            onProgress: (d) {
              if (mounted) {
                setState(() =>
                    _busyMessage = 'قراءة النص: $d من ${images.length}…');
              }
            },
          );
        } catch (_) {
          lines = null; // إذا فشل OCR نكمل بدون طبقة البحث
        }
      }

      // 3) إنشاء الملف
      if (mounted) setState(() => _busyMessage = 'جارٍ إنشاء ملف PDF…');
      final file = await PdfService.create(
        [
          for (var i = 0; i < images.length; i++)
            PdfPageInput(images[i], lines?[i]),
        ],
        PdfService.safeName(options.fileName),
        pageSize: options.pageSize,
      );
      if (!mounted) return;
      setState(() => _busyMessage = null);
      await _showSavedSheet(file);
    } catch (e) {
      if (mounted) setState(() => _busyMessage = null);
      if (mounted) {
        await showErrorDialog(context, title: 'تعذّر إنشاء الملف', error: e);
      }
    } finally {
      for (final f in tempFiles) {
        ImageProcessor.deleteQuietly(f);
      }
    }
  }

  Future<void> _showSavedSheet(File file) async {
    final sizeKb = (await file.length()) / 1024;
    final sizeText = sizeKb > 1024
        ? '${(sizeKb / 1024).toStringAsFixed(1)} ميجابايت'
        : '${sizeKb.toStringAsFixed(0)} كيلوبايت';
    if (!mounted) return;

    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.check_circle, size: 56, color: Colors.green),
              const SizedBox(height: 8),
              Text('تم حفظ الملف',
                  style: Theme.of(ctx).textTheme.titleLarge),
              const SizedBox(height: 4),
              Text('${_pages.length} صفحة • $sizeText'),
              const SizedBox(height: 20),
              Builder(
                builder: (btnCtx) => FilledButton.icon(
                  style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(48)),
                  icon: const Icon(Icons.share),
                  label: const Text('مشاركة / حفظ في الملفات'),
                  onPressed: () => sharePdf(btnCtx, file),
                ),
              ),
              const SizedBox(height: 8),
              if (widget.onOpenFiles != null) ...[
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(48)),
                  icon: const Icon(Icons.folder_outlined),
                  label: const Text('عرض في ملفاتي'),
                  onPressed: () {
                    Navigator.pop(ctx);
                    widget.onOpenFiles!();
                  },
                ),
                const SizedBox(height: 8),
              ],
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(48)),
                icon: const Icon(Icons.note_add_outlined),
                label: const Text('بدء مستند جديد'),
                onPressed: () {
                  Navigator.pop(ctx);
                  _clearAll(confirm: false);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _openOcr() {
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) =>
          OcrScreen(imagePaths: _pages.map((p) => p.displayPath).toList()),
    ));
  }

  void _snack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(msg), showCloseIcon: true));
  }

  // ───────────── الواجهة ─────────────

  @override
  Widget build(BuildContext context) {
    final hasPages = _pages.isNotEmpty;

    return Stack(
      children: [
        Scaffold(
          appBar: AppBar(
            title: const Text('ماسح PDF'),
            actions: [
              if (hasPages)
                TextButton.icon(
                  onPressed: _openOcr,
                  icon: const Icon(Icons.text_snippet_outlined),
                  label: const Text('النص'),
                ),
              if (hasPages)
                PopupMenuButton<String>(
                  tooltip: 'المزيد',
                  onSelected: (v) {
                    if (v == 'clear') _clearAll();
                  },
                  itemBuilder: (_) => const [
                    PopupMenuItem(
                      value: 'clear',
                      child: ListTile(
                        leading: Icon(Icons.delete_sweep_outlined),
                        title: Text('مستند جديد (حذف الصفحات)'),
                      ),
                    ),
                  ],
                ),
            ],
          ),
          body: hasPages ? _buildPageList() : _buildEmptyState(),
          bottomNavigationBar: SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
              child: Row(
                children: [
                  Expanded(
                    child: FilledButton.tonalIcon(
                      style: FilledButton.styleFrom(
                          minimumSize: const Size.fromHeight(52)),
                      onPressed: _scanWithCamera,
                      icon: const Icon(Icons.document_scanner_outlined),
                      label: Text(hasPages ? 'إضافة صفحات' : 'مسح بالكاميرا'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.outlined(
                    tooltip: 'من المعرض',
                    iconSize: 26,
                    padding: const EdgeInsets.all(12),
                    onPressed: _importFromGallery,
                    icon: const Icon(Icons.photo_library_outlined),
                  ),
                  if (hasPages) ...[
                    const SizedBox(width: 8),
                    Expanded(
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(
                            minimumSize: const Size.fromHeight(52)),
                        onPressed: _exportPdf,
                        icon: const Icon(Icons.picture_as_pdf),
                        label: const Text('حفظ PDF'),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
        if (_busyMessage != null) _buildBusyOverlay(_busyMessage!),
      ],
    );
  }

  Widget _buildEmptyState() {
    final scheme = Theme.of(context).colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.document_scanner_outlined,
                size: 96, color: scheme.primary),
            const SizedBox(height: 16),
            Text('ابدأ بمسح مستند',
                style: Theme.of(context).textTheme.headlineSmall),
            const SizedBox(height: 8),
            Text(
              'صوّر صفحة أو أكثر، وسيتم تحديد حواف الورقة وتصحيح الزاوية والألوان تلقائياً، ثم احفظها كملف PDF واحد.',
              textAlign: TextAlign.center,
              style: TextStyle(color: scheme.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPageList() {
    return ReorderableListView.builder(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
      itemCount: _pages.length,
      onReorder: _reorder,
      buildDefaultDragHandles: false,
      header: Padding(
        padding: const EdgeInsets.only(bottom: 8, right: 4, left: 4),
        child: Text(
          '${_pages.length} صفحة — اسحب ☰ لتغيير الترتيب، واضغط على الصفحة لتعديلها',
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ),
      itemBuilder: (context, index) {
        final page = _pages[index];
        return Card(
          key: ValueKey(page.id),
          clipBehavior: Clip.antiAlias,
          margin: const EdgeInsets.symmetric(vertical: 6),
          child: InkWell(
            onTap: () => _editPage(page),
            child: SizedBox(
              height: 120,
              child: Row(
                children: [
                  AspectRatio(
                    aspectRatio: 0.75,
                    child: Image.file(
                      File(page.displayPath),
                      key: ValueKey(page.displayPath),
                      fit: BoxFit.cover,
                      cacheWidth: 300,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text('صفحة ${index + 1}',
                            style: Theme.of(context).textTheme.titleMedium),
                        const SizedBox(height: 4),
                        Text(page.filter.label,
                            style: Theme.of(context).textTheme.bodySmall),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'تعديل',
                    icon: const Icon(Icons.tune),
                    onPressed: () => _editPage(page),
                  ),
                  IconButton(
                    tooltip: 'حذف',
                    icon: const Icon(Icons.delete_outline),
                    onPressed: () => _deletePage(page),
                  ),
                  ReorderableDragStartListener(
                    index: index,
                    child: const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 12),
                      child: Icon(Icons.drag_handle),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildBusyOverlay(String message) {
    return Positioned.fill(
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
                  Text(message),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// مشاركة ملف PDF (يتيح أيضاً "حفظ في الملفات" أو Google Drive)
Future<void> sharePdf(BuildContext context, File file) async {
  final box = context.findRenderObject() as RenderBox?;
  await Share.shareXFiles(
    [XFile(file.path, mimeType: 'application/pdf')],
    sharePositionOrigin:
        box == null ? null : box.localToGlobal(Offset.zero) & box.size,
  );
}
