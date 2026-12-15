import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdfrx/pdfrx.dart';

import '../l10n/i18n.dart';
import '../models/export_options.dart';
import '../models/scan_page.dart';
import '../services/draft_store.dart';
import '../services/image_processor.dart';
import '../services/pdf_service.dart';
import '../services/pdf_tools.dart';
import '../widgets/error_dialog.dart';
import 'annotate_screen.dart';
import 'pdf_reader_screen.dart';
import '../services/sfx.dart';

/// توقيع ملف PDF موجود: اختر الصفحة، أضف توقيعاً/نصاً/تاريخاً، ثم "حفظ باسم".
/// الصفحات الموقّعة تُحفظ كصورة، وباقي الصفحات تبقى كما هي تماماً.
class SignPdfScreen extends StatefulWidget {
  const SignPdfScreen({super.key, required this.path});
  final String path;

  @override
  State<SignPdfScreen> createState() => _SignPdfScreenState();
}

class _SignPdfScreenState extends State<SignPdfScreen> {
  late final PdfDocumentRef _ref = PdfDocumentRefFile(widget.path);
  final Map<int, ScanPage> _edited = {}; // رقم الصفحة ← صورتها الموقّعة
  Uint8List? _bytes;
  String? _busy;

  String get _bareName => widget.path
      .split('/')
      .last
      .replaceAll(RegExp(r'\.pdf$', caseSensitive: false), '');

  bool get _hasChanges =>
      _edited.values.any((p) => p.annotations.isNotEmpty);

  @override
  void dispose() {
    for (final p in _edited.values) {
      DraftStore.deletePageFiles(p);
    }
    super.dispose();
  }

  Future<void> _editPage(int pageNumber) async {
    var page = _edited[pageNumber];
    var created = false;
    if (page == null) {
      setState(() => _busy = tr('sign_preparing'));
      try {
        _bytes ??= await File(widget.path).readAsBytes();
        final jpg = await PdfTools.pageToJpg(_bytes!, pageNumber - 1);
        final base = await getApplicationSupportDirectory();
        final dir = Directory('${base.path}/sign');
        if (!await dir.exists()) await dir.create(recursive: true);
        final f = File(
            '${dir.path}/p${pageNumber}_${DateTime.now().microsecondsSinceEpoch}.jpg');
        await f.writeAsBytes(jpg);
        page = ScanPage(
          id: 's$pageNumber',
          originalPath: f.path,
          displayPath: f.path,
          basePath: f.path,
          filter: PageFilter.original,
        );
        created = true;
      } catch (e) {
        if (!mounted) return;
        setState(() => _busy = null);
        await showErrorDialog(context, title: tr('sign_open_failed'), error: e);
        return;
      }
      if (!mounted) return;
      setState(() => _busy = null);
    }

    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => AnnotateScreen(page: page!)),
    );
    if (!mounted) return;
    if (changed == true || !created) {
      setState(() => _edited[pageNumber] = page!);
    } else {
      await DraftStore.deletePageFiles(page);
    }
  }

  Future<void> _saveAs() async {
    final controller =
        TextEditingController(text: tr('sign_default_name', {'p0': _bareName}));
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('sign_save_as')),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: InputDecoration(
            labelText: tr('sign_new_name'),
            suffixText: '.pdf',
            border: const OutlineInputBorder(),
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
    if (name == null || !mounted) return;

    setState(() => _busy = tr('sign_saving'));
    PdfDocument? doc;
    final extras = <PdfDocument>[];
    try {
      doc = await PdfDocument.openFile(widget.path);
      final pages = doc.pages.toList();
      final stamp = DateTime.now().microsecondsSinceEpoch;
      for (final entry in _edited.entries) {
        if (entry.value.annotations.isEmpty) continue;
        final src = pages[entry.key - 1];
        final jpg = await File(entry.value.displayPath).readAsBytes();
        final single = await PdfDocument.createFromJpegData(
          jpg,
          width: src.width,
          height: src.height,
          sourceName: 'signed_${entry.key}_$stamp',
        );
        extras.add(single);
        pages[entry.key - 1] = single.pages.first;
      }
      final out = await PdfDocument.createNew(sourceName: 'signed_$stamp');
      extras.add(out);
      out.pages = pages;
      final bytes = await out.encodePdf();
      final file = await PdfService.uniqueFile(PdfService.safeName(name));
      await file.writeAsBytes(bytes);
      if (!mounted) return;
      setState(() => _busy = null);
      Sfx.success();
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(tr('sign_saved'))));
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(builder: (_) => PdfReaderScreen(path: file.path)),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = null);
      await showErrorDialog(context, title: tr('sign_failed'), error: e);
    } finally {
      for (final d in extras.reversed) {
        await d.dispose();
      }
      await doc?.dispose();
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return PopScope(
      canPop: !_hasChanges,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final discard = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: Text(tr('annotate_8')),
            actions: [
              TextButton(
                  onPressed: () => Navigator.pop(ctx, false),
                  child: Text(tr('annotate_9'))),
              FilledButton(
                  onPressed: () => Navigator.pop(ctx, true),
                  child: Text(tr('annotate_10'))),
            ],
          ),
        );
        if (discard == true && context.mounted) Navigator.of(context).pop();
      },
      child: Stack(
        children: [
          Scaffold(
            appBar: AppBar(
              leading: const BackButton(),
              title: Text(tr('sign_title')),
              actions: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: FilledButton.icon(
                    onPressed: _hasChanges ? _saveAs : null,
                    icon: const Icon(Icons.save_as_outlined, size: 20),
                    label: Text(tr('sign_save_as')),
                  ),
                ),
              ],
            ),
            body: Column(
              children: [
                Container(
                  width: double.infinity,
                  color: scheme.secondaryContainer,
                  padding: const EdgeInsets.all(12),
                  child: Text(
                    '${tr('sign_hint')}\n${tr('sign_note')}',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                        color: scheme.onSecondaryContainer, height: 1.5),
                  ),
                ),
                Expanded(
                  child: PdfDocumentViewBuilder(
                    documentRef: _ref,
                    errorBuilder: (context, error, stackTrace) => Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text('${tr('sign_open_failed')}\n$error',
                            textAlign: TextAlign.center),
                      ),
                    ),
                    builder: (context, document) {
                      if (document == null) {
                        return const Center(child: CircularProgressIndicator());
                      }
                      return GridView.builder(
                        padding: const EdgeInsets.all(12),
                        gridDelegate:
                            const SliverGridDelegateWithMaxCrossAxisExtent(
                          maxCrossAxisExtent: 180,
                          childAspectRatio: 0.7,
                          mainAxisSpacing: 12,
                          crossAxisSpacing: 12,
                        ),
                        itemCount: document.pages.length,
                        itemBuilder: (context, i) {
                          final n = i + 1;
                          final edited = _edited[n];
                          final signed =
                              edited != null && edited.annotations.isNotEmpty;
                          return InkWell(
                            onTap: _busy == null ? () => _editPage(n) : null,
                            child: Column(
                              children: [
                                Expanded(
                                  child: Container(
                                    decoration: BoxDecoration(
                                      color: Colors.white,
                                      border: Border.all(
                                        color: signed
                                            ? scheme.primary
                                            : Colors.black12,
                                        width: signed ? 3 : 1,
                                      ),
                                    ),
                                    child: Stack(
                                      fit: StackFit.expand,
                                      children: [
                                        if (edited != null)
                                          Image.file(File(edited.displayPath),
                                              key: ValueKey(edited.displayPath),
                                              fit: BoxFit.contain)
                                        else
                                          PdfPageView(
                                            document: document,
                                            pageNumber: n,
                                            maximumDpi: 72,
                                          ),
                                        if (signed)
                                          PositionedDirectional(
                                            top: 4,
                                            end: 4,
                                            child: CircleAvatar(
                                              radius: 13,
                                              backgroundColor: scheme.primary,
                                              child: Icon(Icons.draw,
                                                  size: 15,
                                                  color: scheme.onPrimary),
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  signed
                                      ? '${tr('home_58', {'p0': n})} • ${tr('sign_signed')}'
                                      : tr('home_58', {'p0': n}),
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                              ],
                            ),
                          );
                        },
                      );
                    },
                  ),
                ),
              ],
            ),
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
                          Text(_busy!),
                        ],
                      ),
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

/// توقيع صورة وحفظها كملف PDF جديد
Future<void> signImageFile(BuildContext context, String imagePath) async {
  final base = await getApplicationSupportDirectory();
  final dir = Directory('${base.path}/sign');
  if (!await dir.exists()) await dir.create(recursive: true);
  // نسخة JPG موحّدة (مع تصحيح اتجاه الكاميرا)
  final rendered = await ImageProcessor.render(imagePath,
      filter: PageFilter.original, maxSide: 3000, jpegQuality: 90);
  final page = ScanPage(
    id: 'img',
    originalPath: rendered,
    displayPath: rendered,
    basePath: rendered,
    filter: PageFilter.original,
  );
  if (!context.mounted) return;
  final changed = await Navigator.of(context).push<bool>(
    MaterialPageRoute(builder: (_) => AnnotateScreen(page: page)),
  );
  if (changed != true || !context.mounted) {
    await DraftStore.deletePageFiles(page);
    return;
  }

  final bare = imagePath
      .split('/')
      .last
      .replaceAll(RegExp(r'\.[A-Za-z0-9]+$'), '');
  final controller =
      TextEditingController(text: tr('sign_default_name', {'p0': bare}));
  final name = await showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(tr('sign_save_as')),
      content: TextField(
        controller: controller,
        autofocus: true,
        decoration: InputDecoration(
          labelText: tr('sign_new_name'),
          suffixText: '.pdf',
          border: const OutlineInputBorder(),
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
  if (name == null || !context.mounted) {
    await DraftStore.deletePageFiles(page);
    return;
  }
  try {
    final file = await PdfService.create(
      [PdfPageInput(page.displayPath)],
      PdfService.safeName(name),
      pageSize: PageSizeOption.fit,
    );
    await DraftStore.deletePageFiles(page);
    if (!context.mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(tr('sign_saved'))));
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => PdfReaderScreen(path: file.path)),
    );
  } catch (e) {
    if (context.mounted) {
      await showErrorDialog(context, title: tr('sign_failed'), error: e);
    }
  }
}
