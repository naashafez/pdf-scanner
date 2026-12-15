import 'dart:io';

import 'package:cunning_document_scanner/cunning_document_scanner.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:share_plus/share_plus.dart';

import '../models/export_options.dart';
import '../models/scan_page.dart';
import '../services/annotation_baker.dart';
import '../services/app_settings.dart';
import '../services/draft_store.dart';
import '../services/image_processor.dart';
import '../services/ocr_service.dart';
import '../services/pdf_service.dart';
import '../widgets/error_dialog.dart';
import 'annotate_screen.dart';
import 'crop_screen.dart';
import 'edit_page_screen.dart';
import 'export_sheet.dart';
import 'ocr_screen.dart';
import '../tools/tool_kit.dart' show saveToDevice, canSaveToDevice;
import '../l10n/i18n.dart';
import '../services/sfx.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, this.onOpenFiles});

  /// ينتقل إلى قسم "ملفاتي" في شريط التنقل
  final VoidCallback? onOpenFiles;

  @override
  State<HomeScreen> createState() => HomeScreenState();
}

class HomeScreenState extends State<HomeScreen> {
  final List<ScanPage> _pages = [];
  String? _busyMessage;

  /// هل شاشة "المستند الحالي" مفتوحة؟ (وإلا تظهر الشاشة الرئيسية)
  bool _docOpen = false;

  /// زر الرجوع: من المستند إلى الشاشة الرئيسية. يعيد true إذا تعامل معه.
  bool handleBack() {
    if (_docOpen) {
      goHome();
      return true;
    }
    return false;
  }

  /// العودة للشاشة الرئيسية (الصفحات تبقى محفوظة)
  void goHome() {
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    setState(() => _docOpen = false);
  }

  /// مسح مباشر (من اختصار أيقونة التطبيق)
  Future<void> scanNow() async {
    if (_pages.isNotEmpty) setState(() => _docOpen = true);
    final paths = await _runScanner(source: ScannerSource.camera);
    if (paths != null) await _addImages(paths);
  }

  void _openDoc() {
    Sfx.open();
    setState(() => _docOpen = true);
  }

  /// قبل بدء مسح من الشاشة الرئيسية: إن وُجد مستند حالي نسأل
  /// هل نضيف إليه أم نبدأ مستنداً جديداً. يعيد false عند الإلغاء.
  Future<bool> _prepareNewScan() async {
    if (_pages.isEmpty || _docOpen) return true;
    final choice = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: Icon(Icons.description_outlined, size: 36),
        title: Text(tr('home_1')),
        content: Text(tr('home_2', {'p0': _pages.length})),
        actionsAlignment: MainAxisAlignment.center,
        actions: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              FilledButton(
                  onPressed: () => Navigator.pop(ctx, 'add'),
                  child: Text(tr('home_3'))),
              SizedBox(height: 8),
              OutlinedButton(
                  onPressed: () => Navigator.pop(ctx, 'new'),
                  child: Text(tr('home_4'))),
              TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: Text(tr('annotate_5'))),
            ],
          ),
        ],
      ),
    );
    if (choice == null) return false;
    if (choice == 'new') await _clearAll(confirm: false);
    return true;
  }
  int _idCounter = 0;

  AppSettings get _settings => AppSettings.instance;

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
    _snack(tr('home_5', {'p0': pages.length}));
  }

  void _persist() => DraftStore.save(_pages);

  // ───────────── المسح ─────────────

  /// يفتح الماسح ويعيد مسارات الصور (أو null عند الإلغاء/الخطأ)
  Future<List<String>?> _runScanner({
    required ScannerSource source,
    int pages = 100,
  }) async {
    try {
      final result = await CunningDocumentScanner.scanDocuments(
        noOfPages: pages,
        scannerSource: source,
      );
      final images = result?.images;
      return (images == null || images.isEmpty) ? null : images;
    } on CunningDocumentScannerException catch (e) {
      if (!mounted) return null;
      if (e.code == 'permission_denied') {
        await showErrorDialog(context,
            title: tr('home_6'),
            message:
                tr('home_7'));
      } else {
        await showErrorDialog(context,
            title: tr('home_8'),
            message: tr('home_9'),
            error: '${e.code}: ${e.message}');
      }
    } catch (e) {
      if (mounted) {
        await showErrorDialog(context,
            title: tr('home_8'), message: tr('home_9'), error: e);
      }
    }
    return null;
  }

  Future<void> _scanWithCamera() async {
    if (!await _prepareNewScan()) return;
    final paths = await _runScanner(source: ScannerSource.camera);
    if (paths != null) await _addImages(paths);
  }

  /// استيراد من المعرض مع شاشة قص وتدوير
  Future<void> _importFromGallery() async {
    if (!await _prepareNewScan()) return;
    List<XFile> files;
    try {
      files = await ImagePicker().pickMultiImage();
    } catch (e) {
      if (mounted) {
        await showErrorDialog(context, title: tr('home_10'), error: e);
      }
      return;
    }
    if (files.isEmpty || !mounted) return;

    final cropped = <String>[];
    for (var i = 0; i < files.length; i++) {
      final out = await Navigator.of(context).push<String>(
        MaterialPageRoute(
          builder: (_) => CropScreen(
            imagePath: files[i].path,
            index: i + 1,
            total: files.length,
          ),
        ),
      );
      if (!mounted) return;
      if (out != null) cropped.add(out);
    }
    if (cropped.isNotEmpty) {
      await _addImages(cropped);
      for (final p in cropped) {
        ImageProcessor.deleteQuietly(p);
      }
    }
  }

  /// تدوير سريع للصفحة 90° مع عقارب الساعة
  Future<void> _rotatePage(ScanPage page) async {
    Sfx.rotate();
    setState(() => _busyMessage = tr('home_11'));
    final oldBase = page.basePath;
    final oldDisplay = page.displayPath;
    try {
      page.quarterTurns = (page.quarterTurns + 1) % 4;
      page.basePath = await ImageProcessor.render(
        page.originalPath,
        filter: page.filter,
        quarterTurns: page.quarterTurns,
        fineAngle: page.fineAngle,
      );
      page.displayPath = page.annotations.isEmpty
          ? page.basePath
          : await AnnotationBaker.bake(page.basePath, page.annotations);
      for (final old in {oldBase, oldDisplay}) {
        if (old != page.originalPath &&
            old != page.basePath &&
            old != page.displayPath) {
          ImageProcessor.deleteQuietly(old);
        }
      }
      _persist();
    } catch (e) {
      page.quarterTurns = (page.quarterTurns + 3) % 4;
      page.basePath = oldBase;
      page.displayPath = oldDisplay;
      if (mounted) {
        await showErrorDialog(context, title: tr('home_12'), error: e);
      }
    } finally {
      if (mounted) setState(() => _busyMessage = null);
    }
  }

  /// مسح وجهي بطاقة الهوية في صفحة واحدة
  Future<void> _scanIdCard() async {
    if (!await _prepareNewScan()) return;
    if (!mounted) return;
    final go = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: Icon(Icons.badge_outlined, size: 40),
        title: Text(tr('home_13')),
        content: Text(
            tr('home_14')),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(tr('annotate_5'))),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(tr('home_15'))),
        ],
      ),
    );
    if (go != true) return;

    final front = await _runScanner(source: ScannerSource.camera, pages: 1);
    if (front == null || !mounted) return;

    final wantBack = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        icon: Icon(Icons.flip_outlined, size: 40),
        title: Text(tr('home_16')),
        content: Text(tr('home_17')),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(tr('home_18'))),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(tr('home_19'))),
        ],
      ),
    );
    List<String>? back;
    if (wantBack == true) {
      back = await _runScanner(source: ScannerSource.camera, pages: 1);
    }

    setState(() => _busyMessage = tr('home_20'));
    try {
      final composed =
          await ImageProcessor.composeIdCard(front.first, back?.first);
      final page = await _createPage(composed, alreadyImported: true);
      if (!mounted) return;
      setState(() {
        _pages.add(page);
        _docOpen = true;
      });
      _persist();
    } catch (e) {
      if (mounted) {
        await showErrorDialog(context, title: tr('home_21'), error: e);
      }
    } finally {
      if (mounted) setState(() => _busyMessage = null);
    }
  }

  Future<ScanPage> _createPage(String source, {bool alreadyImported = false}) async {
    final id = 'p${DateTime.now().microsecondsSinceEpoch}_${_idCounter++}';
    final original =
        alreadyImported ? source : await DraftStore.importOriginal(source, id);
    final filter = _settings.defaultFilter;
    final rendered = await ImageProcessor.render(original, filter: filter);
    return ScanPage(
      id: id,
      originalPath: original,
      displayPath: rendered,
      basePath: rendered,
      filter: filter,
    );
  }

  Future<void> _addImages(List<String> paths) async {
    Sfx.shutter();
    for (var i = 0; i < paths.length; i++) {
      setState(() =>
          _busyMessage = tr('home_22', {'p0': i + 1, 'p1': paths.length}));
      try {
        final page = await _createPage(paths[i]);
        if (!mounted) return;
        setState(() {
          _pages.add(page);
          _docOpen = true;
        });
        _persist();
      } catch (e) {
        if (mounted) {
          await showErrorDialog(context, title: tr('home_23'), error: e);
        }
      }
    }
    if (mounted) setState(() => _busyMessage = null);
  }

  // ───────────── تعديل / حذف / ترتيب ─────────────

  Future<void> _editPage(ScanPage page) async {
    Sfx.open();
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => EditPageScreen(page: page)),
    );
    if (changed == true && mounted) {
      setState(() {});
      _persist();
    }
  }

  Future<void> _annotatePage(ScanPage page) async {
    Sfx.open();
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => AnnotateScreen(page: page)),
    );
    if (changed == true && mounted) {
      setState(() {});
      _persist();
    }
  }

  Future<void> _deletePage(ScanPage page) async {
    Sfx.delete();
    final index = _pages.indexOf(page);
    setState(() {
      _pages.remove(page);
      if (_pages.isEmpty) _docOpen = false;
    });
    _persist();
    if (!mounted) return;
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    final reason = await ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(
          content: Text(tr('home_24')),
          action: SnackBarAction(
            label: tr('home_25'),
            onPressed: () {
              if (!mounted) return;
              setState(() {
                _pages.insert(index.clamp(0, _pages.length).toInt(), page);
                _docOpen = true;
              });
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
    Sfx.pop();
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
          title: Text(tr('home_26')),
          content: Text(tr('home_27')),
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
    }
    final old = List<ScanPage>.from(_pages);
    setState(() {
      _pages.clear();
      _docOpen = false;
    });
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
            tr('home_28', {'p0': now.year, 'p1': two(now.month), 'p2': two(now.day), 'p3': two(now.hour), 'p4': two(now.minute)}),
        quality: _settings.exportQuality,
        pageSize: _settings.pageSize,
        searchable: _settings.searchable,
      ),
    );
    if (options == null || !mounted) return;
    _settings.update(
      exportQuality: options.quality,
      pageSize: options.pageSize,
      searchable: options.searchable,
    );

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
            _busyMessage = tr('home_29', {'p0': i + 1, 'p1': pages.length}));
        var path = await ImageProcessor.render(
          p.originalPath,
          filter: p.filter,
          quarterTurns: p.quarterTurns,
          fineAngle: p.fineAngle,
          maxSide: options.quality.maxSide,
          jpegQuality: options.quality.jpegQuality,
        );
        tempFiles.add(path);
        if (p.annotations.isNotEmpty) {
          path = await AnnotationBaker.bake(path, p.annotations,
              jpegQuality: options.quality.jpegQuality);
          tempFiles.add(path);
        }
        images.add(path);
      }

      // 2) قراءة النص لطبقة البحث
      List<List<OcrLine>>? lines;
      if (options.searchable) {
        if (mounted) setState(() => _busyMessage = tr('home_30'));
        try {
          lines = await OcrService.lines(
            images,
            onProgress: (d) {
              if (mounted) {
                setState(() =>
                    _busyMessage = tr('home_31', {'p0': d, 'p1': images.length}));
              }
            },
          );
        } catch (_) {
          lines = null; // إذا فشل OCR نكمل بدون طبقة البحث
        }
      }

      // 3) إنشاء الملف
      if (mounted) setState(() => _busyMessage = tr('home_32'));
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
      if (mounted) {
        setState(() => _busyMessage = null);
        await showErrorDialog(context, title: tr('home_33'), error: e);
      }
    } finally {
      for (final f in tempFiles) {
        ImageProcessor.deleteQuietly(f);
      }
    }
  }

  Future<void> _showSavedSheet(File file) async {
    Sfx.success();
    final sizeKb = (await file.length()) / 1024;
    final sizeText = sizeKb > 1024
        ? tr('home_34', {'p0': (sizeKb / 1024).toStringAsFixed(1)})
        : tr('home_35', {'p0': sizeKb.toStringAsFixed(0)});
    if (!mounted) return;

    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: EdgeInsets.fromLTRB(24, 0, 24, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.check_circle, size: 56, color: Colors.green),
              SizedBox(height: 8),
              Text(tr('home_36'), style: Theme.of(ctx).textTheme.titleLarge),
              SizedBox(height: 4),
              Text(tr('home_37', {'p0': _pages.length, 'p1': sizeText})),
              SizedBox(height: 20),
              Builder(
                builder: (btnCtx) => FilledButton.icon(
                  style: FilledButton.styleFrom(
                      minimumSize: Size.fromHeight(48)),
                  icon: Icon(Icons.share),
                  label: Text(tr('home_38')),
                  onPressed: () => sharePdf(btnCtx, file),
                ),
              ),
              if (canSaveToDevice) ...[
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(48)),
                  icon: const Icon(Icons.save_alt),
                  label: Text(tr('save_device')),
                  onPressed: () => saveToDevice(ctx, [file]),
                ),
              ],
              SizedBox(height: 8),
              if (widget.onOpenFiles != null) ...[
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                      minimumSize: Size.fromHeight(48)),
                  icon: Icon(Icons.folder_outlined),
                  label: Text(tr('home_39')),
                  onPressed: () {
                    Navigator.pop(ctx);
                    widget.onOpenFiles!();
                  },
                ),
                SizedBox(height: 8),
              ],
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                    minimumSize: Size.fromHeight(48)),
                icon: Icon(Icons.home_outlined),
                label: Text(tr('home_40')),
                onPressed: () {
                  Navigator.pop(ctx);
                  goHome();
                },
              ),
              SizedBox(height: 8),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                    minimumSize: Size.fromHeight(48)),
                icon: Icon(Icons.note_add_outlined),
                label: Text(tr('home_4')),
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
    final showDoc = _docOpen && _pages.isNotEmpty;

    return Stack(
      children: [
        Scaffold(
          appBar: showDoc
              ? AppBar(
                  leading: IconButton(
                    tooltip: tr('home_41'),
                    icon: BackButtonIcon(),
                    onPressed: goHome,
                  ),
                  title: Text(tr('home_42')),
                  actions: [
                    TextButton.icon(
                      onPressed: _openOcr,
                      icon: Icon(Icons.text_snippet_outlined),
                      label: Text(tr('annotate_3')),
                    ),
                    PopupMenuButton<String>(
                      tooltip: tr('home_43'),
                      onSelected: (v) {
                        if (v == 'clear') _clearAll();
                        if (v == 'id') _scanIdCard();
                        if (v == 'home') goHome();
                      },
                      itemBuilder: (_) => [
                        PopupMenuItem(
                          value: 'id',
                          child: ListTile(
                            leading: Icon(Icons.badge_outlined),
                            title: Text(tr('home_44')),
                          ),
                        ),
                        PopupMenuItem(
                          value: 'home',
                          child: ListTile(
                            leading: Icon(Icons.home_outlined),
                            title: Text(tr('home_40')),
                          ),
                        ),
                        PopupMenuItem(
                          value: 'clear',
                          child: ListTile(
                            leading: Icon(Icons.delete_sweep_outlined),
                            title: Text(tr('home_45')),
                          ),
                        ),
                      ],
                    ),
                  ],
                )
              : AppBar(title: Text(tr('main_1'))),
          body: showDoc ? _buildPageList() : _buildEmptyState(),
          bottomNavigationBar: showDoc ? _buildActionBar() : null,
        ),
        if (_busyMessage != null) _buildBusyOverlay(_busyMessage!),
      ],
    );
  }

  Widget _buildActionBar() {
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(12, 8, 12, 8),
        child: Row(
          children: [
            Expanded(
              flex: 4,
              child: FilledButton.tonalIcon(
                style: FilledButton.styleFrom(
                  minimumSize: Size.fromHeight(52),
                  padding: EdgeInsets.symmetric(horizontal: 8),
                ),
                onPressed: _scanWithCamera,
                icon: Icon(Icons.add_a_photo_outlined, size: 20),
                label: Text(tr('home_46'),
                    maxLines: 1, softWrap: false, overflow: TextOverflow.fade),
              ),
            ),
            SizedBox(width: 8),
            IconButton.outlined(
              tooltip: tr('help_3'),
              iconSize: 22,
              padding: EdgeInsets.all(14),
              onPressed: _importFromGallery,
              icon: Icon(Icons.photo_library_outlined),
            ),
            SizedBox(width: 8),
            Expanded(
              flex: 5,
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                  minimumSize: Size.fromHeight(52),
                  padding: EdgeInsets.symmetric(horizontal: 8),
                ),
                onPressed: _exportPdf,
                icon: Icon(Icons.picture_as_pdf, size: 20),
                label: Text(tr('home_47'),
                    maxLines: 1, softWrap: false, overflow: TextOverflow.fade),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyState() {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    return ListView(
      padding: EdgeInsets.fromLTRB(20, 8, 20, 24),
      children: [
        // بطاقة ترحيب
        Container(
          padding: EdgeInsets.all(24),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [scheme.primary, scheme.tertiary],
              begin: AlignmentDirectional.topStart,
              end: AlignmentDirectional.bottomEnd,
            ),
            borderRadius: BorderRadius.circular(24),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.document_scanner_outlined,
                  size: 44, color: scheme.onPrimary),
              SizedBox(height: 12),
              Text(tr('home_48'),
                  style: text.headlineSmall?.copyWith(
                      color: scheme.onPrimary, fontWeight: FontWeight.bold)),
              SizedBox(height: 6),
              Text(
                tr('home_49'),
                style: text.bodyMedium?.copyWith(
                    color: scheme.onPrimary.withValues(alpha: 0.9), height: 1.5),
              ),
              SizedBox(height: 20),
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: scheme.onPrimary,
                  foregroundColor: scheme.primary,
                  minimumSize: Size.fromHeight(52),
                ),
                onPressed: _scanWithCamera,
                icon: Icon(Icons.camera_alt_outlined),
                label: Text(tr('home_50')),
              ),
            ],
          ),
        ),
        if (_pages.isNotEmpty) ...[
          SizedBox(height: 16),
          Card(
            margin: EdgeInsets.zero,
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: _openDoc,
              child: Padding(
                padding: EdgeInsets.all(12),
                child: Row(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: SizedBox(
                        width: 48,
                        height: 64,
                        child: Image.file(
                          File(_pages.first.displayPath),
                          fit: BoxFit.cover,
                          cacheWidth: 150,
                        ),
                      ),
                    ),
                    SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(tr('home_51'),
                              style: text.titleMedium
                                  ?.copyWith(fontWeight: FontWeight.w700)),
                          Text(tr('home_52', {'p0': _pages.length}),
                              style: text.bodySmall),
                        ],
                      ),
                    ),
                    Icon(Icons.chevron_right),
                  ],
                ),
              ),
            ),
          ),
        ],
        SizedBox(height: 20),
        Text(tr('home_53'), style: text.titleMedium),
        SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: _QuickAction(
                icon: Icons.badge_outlined,
                title: tr('home_54'),
                subtitle: tr('home_55'),
                onTap: _scanIdCard,
              ),
            ),
            SizedBox(width: 12),
            Expanded(
              child: _QuickAction(
                icon: Icons.photo_library_outlined,
                title: tr('help_3'),
                subtitle: tr('home_56'),
                onTap: _importFromGallery,
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildPageList() {
    final scheme = Theme.of(context).colorScheme;
    return ReorderableListView.builder(
      padding: EdgeInsets.fromLTRB(12, 4, 12, 24),
      itemCount: _pages.length,
      onReorder: _reorder,
      buildDefaultDragHandles: false,
      header: Padding(
        padding: EdgeInsets.fromLTRB(4, 0, 4, 8),
        child: Text(
          tr('home_57', {'p0': _pages.length}),
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ),
      itemBuilder: (context, index) {
        final page = _pages[index];
        return Card(
          key: ValueKey(page.id),
          clipBehavior: Clip.antiAlias,
          margin: EdgeInsets.symmetric(vertical: 6),
          child: InkWell(
            onTap: () => _editPage(page),
            child: Padding(
              padding: EdgeInsets.all(8),
              child: Row(
                children: [
                  // صورة مصغرة مع رقم الصفحة
                  Stack(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(10),
                        child: SizedBox(
                          width: 84,
                          height: 112,
                          child: Image.file(
                            File(page.displayPath),
                            key: ValueKey(page.displayPath),
                            fit: BoxFit.cover,
                            cacheWidth: 300,
                          ),
                        ),
                      ),
                      PositionedDirectional(
                        top: 4,
                        start: 4,
                        child: CircleAvatar(
                          radius: 12,
                          backgroundColor: scheme.primary,
                          child: Text('${index + 1}',
                              style: TextStyle(
                                  fontSize: 12,
                                  color: scheme.onPrimary,
                                  fontWeight: FontWeight.bold)),
                        ),
                      ),
                    ],
                  ),
                  SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Text(tr('home_58', {'p0': index + 1}),
                                style: Theme.of(context).textTheme.titleMedium),
                            Spacer(),
                            ReorderableDragStartListener(
                              index: index,
                              child: Padding(
                                padding: EdgeInsets.all(8),
                                child: Icon(Icons.drag_handle),
                              ),
                            ),
                          ],
                        ),
                        Text(
                          page.filter.label +
                              (page.annotations.isNotEmpty
                                  ? tr('home_59', {'p0': page.annotations.length})
                                  : ''),
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                        SizedBox(height: 6),
                        Wrap(
                          spacing: 4,
                          children: [
                            _PageButton(
                              icon: Icons.tune,
                              label: tr('home_60'),
                              onTap: () => _editPage(page),
                            ),
                            _PageButton(
                              icon: Icons.rotate_right,
                              label: tr('home_61'),
                              onTap: () => _rotatePage(page),
                            ),
                            _PageButton(
                              icon: Icons.draw_outlined,
                              label: tr('annotate_17'),
                              onTap: () => _annotatePage(page),
                            ),
                            _PageButton(
                              icon: Icons.delete_outline,
                              label: tr('annotate_14'),
                              color: scheme.error,
                              onTap: () => _deletePage(page),
                            ),
                          ],
                        ),
                      ],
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
              padding: EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircularProgressIndicator(),
                  SizedBox(height: 16),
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

class _QuickAction extends StatelessWidget {
  const _QuickAction({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CircleAvatar(
                backgroundColor: scheme.primaryContainer,
                child: Icon(icon, color: scheme.onPrimaryContainer),
              ),
              SizedBox(height: 12),
              Text(title,
                  style: TextStyle(
                      fontWeight: FontWeight.w700, fontSize: 15)),
              SizedBox(height: 2),
              Text(subtitle, style: Theme.of(context).textTheme.bodySmall),
            ],
          ),
        ),
      ),
    );
  }
}

class _PageButton extends StatelessWidget {
  const _PageButton({
    required this.icon,
    required this.label,
    required this.onTap,
    this.color,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return TextButton.icon(
      style: TextButton.styleFrom(
        foregroundColor: color,
        visualDensity: VisualDensity.compact,
        padding: EdgeInsets.symmetric(horizontal: 8),
      ),
      onPressed: onTap,
      icon: Icon(icon, size: 18),
      label: Text(label),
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
