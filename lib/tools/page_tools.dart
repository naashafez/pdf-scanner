import 'dart:io';

import 'package:flutter/material.dart';
import 'package:pdfrx/pdfrx.dart';

import '../l10n/i18n.dart';
import '../services/pdf_tools.dart';
import 'tool_kit.dart';
import '../services/sfx.dart';

/// أساس مشترك لأدوات تعمل على صفحات ملف واحد
abstract class _SingleFileToolState<T extends StatefulWidget> extends State<T> {
  PickedPdf? file;
  PdfDocumentRef? ref;
  int pageCount = 0;
  String? busy;

  ToolInfo get info;

  Future<void> pick() async {
    final files = await pickPdfs(context);
    if (files.isEmpty) return;
    setState(() {
      file = files.first;
      ref = PdfDocumentRefFile(files.first.path);
      pageCount = 0;
      onNewFile();
    });
  }

  void onNewFile() {}

  void setBusy(String? b) {
    if (mounted) setState(() => busy = b);
  }

  void loaded(int n) {
    if (pageCount != n && mounted) setState(() => pageCount = n);
  }

  Widget fileCard({String? subtitle}) => Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: PickFileCard(
          color: info.color,
          file: file,
          onPick: pick,
          subtitle: file == null
              ? null
              : (subtitle ??
                  (pageCount > 0
                      ? tr('home_52', {'p0': pageCount})
                      : tr('tools_change_file'))),
        ),
      );

  Widget emptyHint() => Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Text(tr('tools_pick_first'),
              textAlign: TextAlign.center,
              style: TextStyle(color: Theme.of(context).colorScheme.outline)),
        ),
      );

  Future<void> finish(List<File>? files, {String? message}) async {
    if (files == null || !mounted) return;
    await showToolResult(context, files: files, message: message);
  }
}

// ───────────────────── تدوير ─────────────────────

class RotateTool extends StatefulWidget {
  const RotateTool({super.key, required this.info});
  final ToolInfo info;
  @override
  State<RotateTool> createState() => _RotateToolState();
}

class _RotateToolState extends _SingleFileToolState<RotateTool> {
  final Map<int, int> _turns = {};
  @override
  ToolInfo get info => widget.info;
  @override
  void onNewFile() => _turns.clear();

  void _rotateAll(int d) => setState(() {
        Sfx.rotate();
        for (var n = 1; n <= pageCount; n++) {
          _turns[n] = ((_turns[n] ?? 0) + d) % 4;
        }
      });

  Future<void> _save() async {
    final f = file!;
    final out = await runTool(context, () {
      return PdfTools.rebuild(
        f.path,
        tr('tools_name_rotated', {'p0': PdfTools.bareName(f.name)}),
        (pages) => [
          for (var i = 0; i < pages.length; i++)
            (_turns[i + 1] ?? 0) == 0
                ? pages[i]
                : pages[i].rotatedBy(PdfPageRotation.values[_turns[i + 1]!]),
        ],
      );
    }, setBusy: setBusy, busyText: tr('tools_working'));
    await finish(out == null ? null : [out]);
  }

  @override
  Widget build(BuildContext context) {
    final changed = _turns.values.any((t) => t != 0);
    return ToolScaffold(
      info: info,
      busy: busy,
      actionLabel: tr('tools_save_new'),
      onAction: file != null && changed ? _save : null,
      body: Column(
        children: [
          fileCard(),
          if (file != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              child: Row(
                children: [
                  Expanded(
                    child: Text(tr('tools_rotate_hint'),
                        style: Theme.of(context).textTheme.bodySmall),
                  ),
                  IconButton.filledTonal(
                    tooltip: tr('crop_6'),
                    onPressed: () => _rotateAll(3),
                    icon: const Icon(Icons.rotate_left),
                  ),
                  IconButton.filledTonal(
                    tooltip: tr('crop_7'),
                    onPressed: () => _rotateAll(1),
                    icon: const Icon(Icons.rotate_right),
                  ),
                ],
              ),
            ),
          Expanded(
            child: ref == null
                ? emptyHint()
                : PageGrid(
                    key: ValueKey(ref),
                    documentRef: ref!,
                    onLoaded: loaded,
                    quarterTurns: (n) => _turns[n] ?? 0,
                    onTap: (n) {
                      Sfx.rotate();
                      setState(() => _turns[n] = ((_turns[n] ?? 0) + 1) % 4);
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

// ───────────────────── حذف صفحات ─────────────────────

class DeletePagesTool extends StatefulWidget {
  const DeletePagesTool({super.key, required this.info});
  final ToolInfo info;
  @override
  State<DeletePagesTool> createState() => _DeletePagesToolState();
}

class _DeletePagesToolState extends _SingleFileToolState<DeletePagesTool> {
  final Set<int> _del = {};
  @override
  ToolInfo get info => widget.info;
  @override
  void onNewFile() => _del.clear();

  Future<void> _save() async {
    final f = file!;
    final out = await runTool(context, () {
      return PdfTools.rebuild(
        f.path,
        tr('tools_name_edited', {'p0': PdfTools.bareName(f.name)}),
        (pages) => [
          for (var i = 0; i < pages.length; i++)
            if (!_del.contains(i + 1)) pages[i],
        ],
      );
    }, setBusy: setBusy, busyText: tr('tools_working'));
    await finish(out == null ? null : [out]);
  }

  @override
  Widget build(BuildContext context) {
    final valid = _del.isNotEmpty && _del.length < pageCount;
    return ToolScaffold(
      info: info,
      busy: busy,
      actionLabel: _del.isEmpty
          ? tr('tools_save_new')
          : tr('tools_delete_n', {'p0': _del.length}),
      onAction: file != null && valid ? _save : null,
      body: Column(
        children: [
          fileCard(),
          if (file != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
              child: Text(tr('tools_delete_hint'),
                  style: Theme.of(context).textTheme.bodySmall),
            ),
          Expanded(
            child: ref == null
                ? emptyHint()
                : PageGrid(
                    key: ValueKey(ref),
                    documentRef: ref!,
                    onLoaded: loaded,
                    onTap: (n) => setState(
                        () => _del.contains(n) ? _del.remove(n) : _del.add(n)),
                    decorate: (n, thumb) => Stack(
                      fit: StackFit.expand,
                      children: [
                        Opacity(
                            opacity: _del.contains(n) ? 0.35 : 1, child: thumb),
                        if (_del.contains(n))
                          const Center(
                            child: CircleAvatar(
                              backgroundColor: Colors.red,
                              child: Icon(Icons.delete, color: Colors.white),
                            ),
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

// ───────────────────── تقسيم / استخراج ─────────────────────

enum _SplitMode { selected, each, ranges }

class SplitTool extends StatefulWidget {
  const SplitTool({super.key, required this.info});
  final ToolInfo info;
  @override
  State<SplitTool> createState() => _SplitToolState();
}

class _SplitToolState extends _SingleFileToolState<SplitTool> {
  _SplitMode _mode = _SplitMode.selected;
  final Set<int> _sel = {};
  final _ranges = TextEditingController();
  @override
  ToolInfo get info => widget.info;
  @override
  void onNewFile() => _sel.clear();

  @override
  void dispose() {
    _ranges.dispose();
    super.dispose();
  }

  List<List<int>>? get _groups {
    switch (_mode) {
      case _SplitMode.selected:
        final list = _sel.toList()..sort();
        return list.isEmpty ? null : [list];
      case _SplitMode.each:
        return pageCount < 2
            ? null
            : [for (var n = 1; n <= pageCount; n++) [n]];
      case _SplitMode.ranges:
        return PdfTools.parseRanges(_ranges.text, pageCount);
    }
  }

  Future<void> _run() async {
    final f = file!;
    final groups = _groups!;
    final out = await runTool(context, () {
      return PdfTools.splitGroups(f.path, groups, PdfTools.bareName(f.name));
    }, setBusy: setBusy, busyText: tr('tools_working'));
    await finish(out);
  }

  @override
  Widget build(BuildContext context) {
    return ToolScaffold(
      info: info,
      busy: busy,
      actionLabel: tr('tools_split_go'),
      onAction: file != null && _groups != null ? _run : null,
      body: Column(
        children: [
          fileCard(),
          if (file != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
              child: SegmentedButton<_SplitMode>(
                showSelectedIcon: false,
                segments: [
                  ButtonSegment(
                      value: _SplitMode.selected,
                      label: Text(tr('tools_split_selected'))),
                  ButtonSegment(
                      value: _SplitMode.each,
                      label: Text(tr('tools_split_each'))),
                  ButtonSegment(
                      value: _SplitMode.ranges,
                      label: Text(tr('tools_split_ranges'))),
                ],
                selected: {_mode},
                onSelectionChanged: (s) => setState(() => _mode = s.first),
              ),
            ),
          if (file != null && _mode == _SplitMode.ranges)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: TextField(
                controller: _ranges,
                keyboardType: TextInputType.text,
                textDirection: TextDirection.ltr,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  labelText: tr('tools_ranges_label'),
                  hintText: '1-3, 5, 8-10',
                  helperText: _ranges.text.isNotEmpty && _groups == null
                      ? tr('tools_ranges_invalid')
                      : tr('tools_ranges_help'),
                  border: const OutlineInputBorder(),
                ),
              ),
            ),
          if (file != null && _mode == _SplitMode.each)
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text(tr('tools_split_each_hint', {'p0': pageCount})),
            ),
          if (file != null && _mode == _SplitMode.selected)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Text(tr('tools_split_selected_hint'),
                  style: Theme.of(context).textTheme.bodySmall),
            ),
          Expanded(
            child: ref == null
                ? emptyHint()
                : PageGrid(
                    key: ValueKey(ref),
                    documentRef: ref!,
                    onLoaded: loaded,
                    onTap: (n) {
                      if (_mode != _SplitMode.selected) return;
                      setState(() =>
                          _sel.contains(n) ? _sel.remove(n) : _sel.add(n));
                    },
                    decorate: (n, thumb) => Stack(
                      fit: StackFit.expand,
                      children: [
                        thumb,
                        if (_mode == _SplitMode.selected && _sel.contains(n))
                          Container(
                            decoration: BoxDecoration(
                              border: Border.all(color: info.color, width: 3),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            alignment: Alignment.topRight,
                            padding: const EdgeInsets.all(4),
                            child: CircleAvatar(
                              radius: 12,
                              backgroundColor: info.color,
                              child: const Icon(Icons.check,
                                  size: 16, color: Colors.white),
                            ),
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

// ───────────────────── ترتيب الصفحات ─────────────────────

class OrganizeTool extends StatefulWidget {
  const OrganizeTool({super.key, required this.info});
  final ToolInfo info;
  @override
  State<OrganizeTool> createState() => _OrganizeToolState();
}

class _OrganizeToolState extends _SingleFileToolState<OrganizeTool> {
  List<int> _order = [];
  @override
  ToolInfo get info => widget.info;
  @override
  void onNewFile() => _order = [];

  bool get _changed {
    for (var i = 0; i < _order.length; i++) {
      if (_order[i] != i + 1) return true;
    }
    return false;
  }

  Future<void> _save() async {
    final f = file!;
    final order = List<int>.from(_order);
    final out = await runTool(context, () {
      return PdfTools.rebuild(
        f.path,
        tr('tools_name_edited', {'p0': PdfTools.bareName(f.name)}),
        (pages) => [for (final n in order) pages[n - 1]],
      );
    }, setBusy: setBusy, busyText: tr('tools_working'));
    await finish(out == null ? null : [out]);
  }

  @override
  Widget build(BuildContext context) {
    return ToolScaffold(
      info: info,
      busy: busy,
      actionLabel: tr('tools_save_new'),
      onAction: file != null && _changed ? _save : null,
      body: Column(
        children: [
          fileCard(),
          Expanded(
            child: ref == null
                ? emptyHint()
                : PdfDocumentViewBuilder(
                    key: ValueKey(ref),
                    documentRef: ref!,
                    builder: (context, doc) {
                      if (doc == null) {
                        return const Center(child: CircularProgressIndicator());
                      }
                      if (_order.length != doc.pages.length) {
                        _order = [for (var n = 1; n <= doc.pages.length; n++) n];
                        WidgetsBinding.instance.addPostFrameCallback(
                            (_) => loaded(doc.pages.length));
                      }
                      return ReorderableListView.builder(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                        header: Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Text(tr('tools_organize_hint'),
                              style: Theme.of(context).textTheme.bodySmall),
                        ),
                        itemCount: _order.length,
                        onReorder: (a, b) => setState(() {
                          Sfx.pop();
                          if (b > a) b--;
                          _order.insert(b, _order.removeAt(a));
                        }),
                        itemBuilder: (context, i) {
                          final n = _order[i];
                          return Card(
                            key: ValueKey(n),
                            margin: const EdgeInsets.symmetric(vertical: 4),
                            child: ListTile(
                              leading: SizedBox(
                                width: 44,
                                height: 60,
                                child: PdfPageView(
                                    document: doc, pageNumber: n, maximumDpi: 40),
                              ),
                              title: Text(tr('home_58', {'p0': i + 1})),
                              subtitle: n != i + 1
                                  ? Text(tr('tools_was_page', {'p0': n}))
                                  : null,
                              trailing: ReorderableDragStartListener(
                                index: i,
                                child: const Icon(Icons.drag_handle),
                              ),
                            ),
                          );
                        },
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
