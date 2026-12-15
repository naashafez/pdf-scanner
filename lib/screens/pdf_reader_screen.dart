import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:printing/printing.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/pdf_edit.dart';
import '../services/recent_files.dart';
import '../services/sfx.dart';
import '../widgets/error_dialog.dart';
import '../services/pdf_service.dart';
import 'home_screen.dart' show sharePdf;
import 'sign_pdf_screen.dart';
import '../l10n/i18n.dart';

/// قارئ PDF: تكبير، بحث في النص، تحديد ونسخ، صفحات مصغرة،
/// الانتقال لصفحة، وضع ليلي، عرض صفحة بصفحة، ويتذكر آخر صفحة.
class PdfReaderScreen extends StatefulWidget {
  const PdfReaderScreen({super.key, required this.path, this.standalone = false});
  final String path;

  /// يعمل كعارض مستقل (مفتوح من تطبيق آخر): زر الإغلاق يغلق النافذة
  final bool standalone;

  @override
  State<PdfReaderScreen> createState() => _PdfReaderScreenState();
}

class _PdfReaderScreenState extends State<PdfReaderScreen> {
  final _controller = PdfViewerController();
  final _searchController = TextEditingController();
  late final PdfDocumentRef _docRef;
  PdfTextSearcher? _searcher;

  late final RecentFile _recent;
  int _page = 1;
  int _pageCount = 0;
  bool _searching = false;
  bool _dark = false;
  bool _paged = false;
  bool _fullscreen = false;

  // ───── التظليل والملاحظات (غير محفوظة بعد) ─────
  final List<HighlightSpec> _highlights = [];
  final List<NoteSpec> _notes = [];
  PdfTextSelection? _selection;
  bool _hasSelection = false;
  bool _noteMode = false;
  bool _savingEdits = false;

  bool get _hasEdits => _highlights.isNotEmpty || _notes.isNotEmpty;

  static const _hlColors = [0xFFFFEB3B, 0xFF4ADE80, 0xFFF472B6, 0xFF60A5FA];

  Future<void> _addHighlight(int color) async {
    final sel = _selection;
    if (sel == null) return;
    final ranges = await sel.getSelectedTextRanges();
    for (final r in ranges) {
      final rects = <List<double>>[];
      PdfRect? line;
      for (var i = r.start; i < r.end && i < r.pageText.charRects.length; i++) {
        final c = r.pageText.charRects[i];
        if (c.width <= 0 || c.height <= 0) continue;
        if (line != null &&
            (c.bottom - line.bottom).abs() < line.height * 0.5 &&
            c.left >= line.left - line.height * 2) {
          line = PdfRect(
            line.left < c.left ? line.left : c.left,
            line.top > c.top ? line.top : c.top,
            line.right > c.right ? line.right : c.right,
            line.bottom < c.bottom ? line.bottom : c.bottom,
          );
        } else {
          if (line != null) rects.add([line.left, line.top, line.right, line.bottom]);
          line = c;
        }
      }
      if (line != null) rects.add([line.left, line.top, line.right, line.bottom]);
      if (rects.isNotEmpty) {
        _highlights.add(HighlightSpec(r.pageNumber, rects, color));
      }
    }
    await _controller.textSelectionDelegate.clearTextSelection();
    Sfx.pop();
    setState(() => _hasSelection = false);
  }

  bool _onTap(BuildContext context, PdfViewerController controller,
      PdfViewerGeneralTapHandlerDetails details) {
    if (!_noteMode || details.type != PdfViewerGeneralTapType.tap) return false;
    final hit = controller.getPdfPageHitTestResult(details.documentPosition,
        useDocumentLayoutCoordinates: true);
    if (hit == null) return false;
    _askNote(hit.page.pageNumber, hit.offset.x, hit.offset.y);
    return true;
  }

  Future<void> _askNote(int page, double x, double y) async {
    final c = TextEditingController();
    final text = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: const Icon(Icons.sticky_note_2_outlined),
        title: Text(tr('rd_note')),
        content: TextField(
          controller: c,
          autofocus: true,
          maxLines: 4,
          minLines: 2,
          decoration: InputDecoration(hintText: tr('rd_note_hint')),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: Text(tr('annotate_5'))),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, c.text.trim()),
              child: Text(tr('annotate_6'))),
        ],
      ),
    );
    setState(() => _noteMode = false);
    if (text == null || text.isEmpty) return;
    Sfx.pop();
    setState(() => _notes.add(NoteSpec(page, x, y, text)));
  }

  void _undoEdit() {
    Sfx.delete();
    setState(() {
      if (_notes.isNotEmpty && (_highlights.isEmpty || _lastWasNote)) {
        _notes.removeLast();
      } else if (_highlights.isNotEmpty) {
        _highlights.removeLast();
      }
    });
  }

  bool get _lastWasNote => false;

  Future<void> _saveEdits() async {
    setState(() => _savingEdits = true);
    try {
      final bare = _name.replaceAll(RegExp(r'\.pdf$', caseSensitive: false), '');
      final out = await PdfEdit.apply(
        widget.path,
        tr('tools_name_edited', {'p0': bare}),
        [
          if (_highlights.isNotEmpty) PdfEdit.highlights(_highlights),
          if (_notes.isNotEmpty) PdfEdit.notes(_notes),
        ],
      );
      if (!mounted) return;
      Sfx.success();
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(tr('sign_saved'))));
      Navigator.of(context).pushReplacement(MaterialPageRoute(
          builder: (_) => PdfReaderScreen(path: out.path, standalone: widget.standalone)));
    } catch (e) {
      if (!mounted) return;
      setState(() => _savingEdits = false);
      await showErrorDialog(context, title: tr('sign_failed'), error: e);
    }
  }

  void _paintEdits(Canvas canvas, Rect pageRect, PdfPage page) {
    for (final h in _highlights) {
      if (h.page != page.pageNumber) continue;
      final paint = Paint()..color = Color(h.color).withValues(alpha: 0.45);
      for (final r in h.rects) {
        canvas.drawRect(
            PdfRect(r[0], r[1], r[2], r[3])
                .toRectInDocument(page: page, pageRect: pageRect),
            paint);
      }
    }
    for (final n in _notes) {
      if (n.page != page.pageNumber) continue;
      final rect = PdfRect(n.x, n.y + 20, n.x + 20, n.y)
          .toRectInDocument(page: page, pageRect: pageRect);
      canvas.drawRRect(
          RRect.fromRectAndRadius(rect, const Radius.circular(4)),
          Paint()..color = const Color(0xFFFFC800));
      canvas.drawRRect(
          RRect.fromRectAndRadius(rect, const Radius.circular(4)),
          Paint()
            ..color = const Color(0xFF8A6D00)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.5);
    }
  }

  String get _name => widget.path.split('/').last;

  @override
  void initState() {
    super.initState();
    _recent = RecentFiles.instance.touch(widget.path);
    _page = _recent.lastPage;
    _docRef = PdfDocumentRefFile(widget.path, passwordProvider: _askPassword);
  }

  @override
  void dispose() {
    _searcher?.dispose();
    _searchController.dispose();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    super.dispose();
  }

  void _onSearchUpdate() {
    if (mounted) setState(() {});
  }

  Future<String?> _askPassword() {
    final c = TextEditingController();
    return showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        icon: Icon(Icons.lock_outline),
        title: Text(tr('pdf_reader_1')),
        content: TextField(
          controller: c,
          autofocus: true,
          obscureText: true,
          decoration: InputDecoration(
            labelText: tr('pdf_reader_2'),
            border: OutlineInputBorder(),
          ),
          onSubmitted: (v) => Navigator.pop(ctx, v),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(tr('annotate_5'))),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, c.text),
              child: Text(tr('pdf_reader_3'))),
        ],
      ),
    );
  }

  // ───── أدوات ─────

  Future<void> _goToPageDialog() async {
    if (!_controller.isReady) return;
    final c = TextEditingController();
    final page = await showDialog<int>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('pdf_reader_4')),
        content: TextField(
          controller: c,
          autofocus: true,
          keyboardType: TextInputType.number,
          decoration: InputDecoration(
            hintText: '1 - $_pageCount',
            border: OutlineInputBorder(),
          ),
          onSubmitted: (v) => Navigator.pop(ctx, int.tryParse(v.trim())),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(tr('annotate_5'))),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, int.tryParse(c.text.trim())),
              child: Text(tr('pdf_reader_5'))),
        ],
      ),
    );
    if (page == null) return;
    await _controller.goToPage(pageNumber: page.clamp(1, _pageCount).toInt());
  }

  void _showThumbnails() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => SizedBox(
        height: MediaQuery.of(ctx).size.height * 0.75,
        child: PdfDocumentViewBuilder(
          documentRef: _docRef,
          builder: (context, document) {
            if (document == null) {
              return Center(child: CircularProgressIndicator());
            }
            return GridView.builder(
              padding: EdgeInsets.all(12),
              gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
                maxCrossAxisExtent: 140,
                childAspectRatio: 0.68,
                mainAxisSpacing: 12,
                crossAxisSpacing: 12,
              ),
              itemCount: document.pages.length,
              itemBuilder: (context, i) {
                final current = i + 1 == _page;
                return InkWell(
                  onTap: () {
                    Navigator.pop(ctx);
                    _controller.goToPage(pageNumber: i + 1);
                  },
                  child: Column(
                    children: [
                      Expanded(
                        child: Container(
                          decoration: BoxDecoration(
                            border: Border.all(
                              color: current
                                  ? Theme.of(context).colorScheme.primary
                                  : Colors.black12,
                              width: current ? 3 : 1,
                            ),
                          ),
                          child: PdfPageView(
                            document: document,
                            pageNumber: i + 1,
                            maximumDpi: 72,
                          ),
                        ),
                      ),
                      SizedBox(height: 4),
                      Text('${i + 1}'),
                    ],
                  ),
                );
              },
            );
          },
        ),
      ),
    );
  }

  Future<void> _print() async {
    final bytes = await File(widget.path).readAsBytes();
    await Printing.layoutPdf(onLayout: (_) => bytes, name: _name);
  }

  /// حفظ نسخة من الملف باسم جديد في "ملفاتي"
  Future<void> _saveAs() async {
    final bare = _name.replaceAll(RegExp(r'\.pdf$', caseSensitive: false), '');
    final controller = TextEditingController(text: bare);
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
    if (name == null) return;
    final target = await PdfService.uniqueFile(PdfService.safeName(name));
    await File(widget.path).copy(target.path);
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(tr('sign_saved'))));
  }

  void _toggleFullscreen() {
    setState(() => _fullscreen = !_fullscreen);
    SystemChrome.setEnabledSystemUIMode(
        _fullscreen ? SystemUiMode.immersiveSticky : SystemUiMode.edgeToEdge);
  }

  Future<void> _openLink(Uri url) async {
    final go = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('pdf_reader_6')),
        content: Directionality(
          textDirection: TextDirection.ltr,
          child: Text(url.toString(), style: TextStyle(color: Colors.blue)),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(tr('annotate_5'))),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(tr('pdf_reader_3'))),
        ],
      ),
    );
    if (go == true) {
      await launchUrl(url, mode: LaunchMode.externalApplication);
    }
  }

  void _closeSearch() {
    _searcher?.resetTextSearch();
    _searchController.clear();
    setState(() => _searching = false);
  }

  // ───── الواجهة ─────

  PreferredSizeWidget _buildSearchBar() {
    final s = _searcher;
    return AppBar(
      leading: IconButton(
        tooltip: tr('pdf_reader_7'),
        icon: Icon(Icons.close),
        onPressed: _closeSearch,
      ),
      titleSpacing: 0,
      title: TextField(
        controller: _searchController,
        autofocus: true,
        textInputAction: TextInputAction.search,
        decoration: InputDecoration(
          hintText: tr('pdf_reader_8'),
          border: InputBorder.none,
        ),
        onSubmitted: (v) {
          if (v.trim().isNotEmpty) s?.startTextSearch(v.trim());
        },
      ),
      actions: [
        if (s != null && s.isSearching)
          Padding(
            padding: EdgeInsets.symmetric(horizontal: 8),
            child: SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2)),
          ),
        if (s != null && s.hasMatches)
          Center(
            child: Text('${(s.currentIndex ?? 0) + 1}/${s.matches.length}'),
          ),
        if (s != null &&
            !s.isSearching &&
            !s.hasMatches &&
            _searchController.text.isNotEmpty)
          Center(child: Text(tr('pdf_reader_9'))),
        IconButton(
          tooltip: tr('pdf_reader_10'),
          icon: Icon(Icons.keyboard_arrow_up),
          onPressed: s != null && s.hasMatches ? () => s.goToPrevMatch() : null,
        ),
        IconButton(
          tooltip: tr('pdf_reader_11'),
          icon: Icon(Icons.keyboard_arrow_down),
          onPressed: s != null && s.hasMatches ? () => s.goToNextMatch() : null,
        ),
      ],
    );
  }

  PreferredSizeWidget _buildMainBar() {
    return AppBar(
      leading: widget.standalone
          ? IconButton(
              tooltip: tr('error_dialog_3'),
              icon: const Icon(Icons.close),
              onPressed: () => SystemNavigator.pop(),
            )
          : const BackButton(),
      centerTitle: false,
      title: _hasEdits
          ? Text(tr('rd_edits', {'p0': _highlights.length + _notes.length}),
              style: const TextStyle(fontSize: 16))
          : Text(_name, overflow: TextOverflow.ellipsis,
          style: TextStyle(fontSize: 16)),
      actions: [
        if (_hasEdits) ...[
          IconButton(
            tooltip: tr('home_25'),
            icon: const Icon(Icons.undo),
            onPressed: _undoEdit,
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: FilledButton(
              onPressed: _savingEdits ? null : _saveEdits,
              child: _savingEdits
                  ? const SizedBox(
                      width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                  : Text(tr('annotate_12')),
            ),
          ),
        ],
        if (!_hasEdits)
        IconButton(
          tooltip: tr('pdf_reader_12'),
          icon: Icon(Icons.search),
          onPressed: _searcher == null
              ? null
              : () => setState(() => _searching = true),
        ),
        IconButton(
          tooltip: tr('annotate_17'),
          icon: const Icon(Icons.draw_outlined),
          onPressed: () => Navigator.of(context).push(MaterialPageRoute(
              builder: (_) => SignPdfScreen(path: widget.path))),
        ),
        IconButton(
          tooltip: tr('pdf_reader_13'),
          icon: Icon(Icons.grid_view),
          onPressed: _showThumbnails,
        ),
        PopupMenuButton<String>(
          tooltip: tr('home_43'),
          onSelected: (v) {
            switch (v) {
              case 'note':
                Sfx.tap();
                setState(() => _noteMode = true);
              case 'hlhelp':
                ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text(tr('rd_highlight_help'))));
              case 'goto':
                _goToPageDialog();
              case 'dark':
                Sfx.toggle();
                setState(() => _dark = !_dark);
              case 'paged':
                Sfx.toggle();
                setState(() => _paged = !_paged);
              case 'full':
                _toggleFullscreen();
              case 'share':
                sharePdf(context, File(widget.path));
              case 'print':
                _print();
              case 'saveas':
                _saveAs();
            }
          },
          itemBuilder: (_) => [
            PopupMenuItem(
                value: 'hlhelp',
                child: ListTile(
                    leading: const Icon(Icons.border_color_outlined),
                    title: Text(tr('rd_highlight')))),
            PopupMenuItem(
                value: 'note',
                child: ListTile(
                    leading: const Icon(Icons.sticky_note_2_outlined),
                    title: Text(tr('rd_note_add')))),
            PopupMenuItem(
                value: 'goto',
                child: ListTile(
                    leading: Icon(Icons.low_priority),
                    title: Text(tr('pdf_reader_4')))),
            CheckedPopupMenuItem(
                value: 'dark', checked: _dark, child: Text(tr('pdf_reader_14'))),
            CheckedPopupMenuItem(
                value: 'paged',
                checked: _paged,
                child: Text(tr('pdf_reader_15'))),
            PopupMenuItem(
                value: 'full',
                child: ListTile(
                    leading: Icon(Icons.fullscreen),
                    title: Text(tr('pdf_reader_16')))),
            PopupMenuItem(
                value: 'share',
                child: ListTile(
                    leading: Icon(Icons.share), title: Text(tr('documents_25')))),
            PopupMenuItem(
                value: 'saveas',
                child: ListTile(
                    leading: Icon(Icons.save_as_outlined),
                    title: Text(tr('sign_save_as')))),
            PopupMenuItem(
                value: 'print',
                child: ListTile(
                    leading: Icon(Icons.print_outlined),
                    title: Text(tr('documents_26')))),
          ],
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return PopScope(
      canPop: !_searching && !_fullscreen && !_hasEdits && !_noteMode,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        if (_searching) {
          _closeSearch();
          return;
        }
        if (_fullscreen) {
          _toggleFullscreen();
          return;
        }
        if (_noteMode) {
          setState(() => _noteMode = false);
          return;
        }
        if (_hasEdits) {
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
          if (discard == true && context.mounted) {
            setState(() {
              _highlights.clear();
              _notes.clear();
            });
            Navigator.of(context).maybePop();
          }
        }
      },
      child: Scaffold(
        appBar: _fullscreen
            ? null
            : (_searching ? _buildSearchBar() : _buildMainBar()),
        body: Stack(
          children: [
            PdfViewer(
              _docRef,
              controller: _controller,
              initialPageNumber: _recent.lastPage,
              params: PdfViewerParams(
                backgroundColor:
                    _dark ? Color(0xFF121212) : Color(0xFFE0E0E0),
                darkMode: _dark ? PdfDarkModeSettings() : null,
                paging: _paged ? PdfPaging() : null,
                loadingBannerBuilder: (context, done, total) => Center(
                  child: CircularProgressIndicator(
                    value: total != null && total > 0 ? done / total : null,
                  ),
                ),
                errorBannerBuilder: (context, error, stackTrace, ref) => Center(
                  child: Padding(
                    padding: EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.error_outline, size: 48),
                        SizedBox(height: 12),
                        Text(tr('pdf_reader_17'),
                            style: TextStyle(fontSize: 18)),
                        SizedBox(height: 8),
                        Text('$error',
                            textAlign: TextAlign.center,
                            style: TextStyle(fontSize: 12)),
                      ],
                    ),
                  ),
                ),
                linkHandlerParams: PdfLinkHandlerParams(
                  onLinkTap: (link) {
                    if (link.url != null) {
                      _openLink(link.url!);
                    } else if (link.dest != null) {
                      _controller.goToDest(link.dest);
                    }
                  },
                ),
                pagePaintCallbacks: [
                  if (_searcher != null) _searcher!.pageTextMatchPaintCallback,
                  _paintEdits,
                ],
                onGeneralTap: _onTap,
                textSelectionParams: PdfTextSelectionParams(
                  onTextSelectionChange: (sel) {
                    _selection = sel;
                    final has = sel.hasSelectedText;
                    if (has != _hasSelection && mounted) {
                      setState(() => _hasSelection = has);
                    }
                  },
                ),
                viewerOverlayBuilder: (context, size, handleLinkTap) => [
                  PdfViewerScrollThumb(
                    controller: _controller,
                    orientation: ScrollbarOrientation.right,
                    thumbSize: Size(44, 28),
                    thumbBuilder: (context, thumbSize, pageNumber, controller) =>
                        Container(
                      decoration: BoxDecoration(
                        color: scheme.primary,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        '${pageNumber ?? ''}',
                        style: TextStyle(
                            color: scheme.onPrimary,
                            fontWeight: FontWeight.bold),
                      ),
                    ),
                  ),
                ],
                onViewerReady: (document, controller) {
                  _searcher?.dispose();
                  _searcher = PdfTextSearcher(controller)
                    ..addListener(_onSearchUpdate);
                  setState(() => _pageCount = document.pages.length);
                },
                onPageChanged: (n) {
                  if (n == null) return;
                  if (_paged && n != _page) Sfx.page();
                  setState(() => _page = n);
                  RecentFiles.instance.updatePage(widget.path, n, _pageCount);
                },
              ),
            ),
            if (_hasSelection || _noteMode)
              Positioned(
                left: 12,
                right: 12,
                bottom: 64,
                child: Material(
                  elevation: 6,
                  borderRadius: BorderRadius.circular(18),
                  color: scheme.surface,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    child: _noteMode
                        ? Row(
                            children: [
                              const Icon(Icons.touch_app_outlined),
                              const SizedBox(width: 8),
                              Expanded(child: Text(tr('rd_note_tap'))),
                              TextButton(
                                onPressed: () => setState(() => _noteMode = false),
                                child: Text(tr('annotate_5')),
                              ),
                            ],
                          )
                        : Row(
                            children: [
                              const Icon(Icons.border_color_outlined),
                              const SizedBox(width: 8),
                              Expanded(child: Text(tr('rd_highlight'))),
                              for (final c in _hlColors)
                                Padding(
                                  padding: const EdgeInsets.symmetric(horizontal: 4),
                                  child: GestureDetector(
                                    onTap: () => _addHighlight(c),
                                    child: CircleAvatar(
                                        radius: 15, backgroundColor: Color(c)),
                                  ),
                                ),
                            ],
                          ),
                  ),
                ),
              ),
            // رقم الصفحة الحالية
            if (_pageCount > 0)
              Positioned(
                bottom: 16,
                left: 0,
                right: 0,
                child: Center(
                  child: Material(
                    color: Colors.black.withValues(alpha: 0.65),
                    borderRadius: BorderRadius.circular(20),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(20),
                      onTap: _goToPageDialog,
                      child: Padding(
                        padding: EdgeInsets.symmetric(
                            horizontal: 16, vertical: 8),
                        child: Text(
                          '$_page / $_pageCount',
                          textDirection: TextDirection.ltr,
                          style: TextStyle(
                              color: Colors.white, fontWeight: FontWeight.w600),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            if (_fullscreen)
              PositionedDirectional(
                top: MediaQuery.of(context).padding.top + 8,
                end: 8,
                child: IconButton.filledTonal(
                  tooltip: tr('pdf_reader_18'),
                  icon: Icon(Icons.fullscreen_exit),
                  onPressed: _toggleFullscreen,
                ),
              ),
          ],
        ),
      ),
    );
  }
}
