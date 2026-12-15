import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:share_plus/share_plus.dart';

import '../l10n/i18n.dart';
import '../screens/pdf_reader_screen.dart';
import '../services/pdf_service.dart';
import '../services/sfx.dart';
import '../widgets/error_dialog.dart';

/// وصف أداة في شبكة الأدوات
class ToolInfo {
  const ToolInfo({
    required this.icon,
    required this.color,
    required this.titleKey,
    required this.descKey,
    required this.builder,
  });
  final IconData icon;
  final Color color;
  final String titleKey;
  final String descKey;
  final WidgetBuilder builder;
}

/// ملف مختار
class PickedPdf {
  const PickedPdf(this.path, this.name);
  final String path;
  final String name;
}

const _pdfGroup = XTypeGroup(
  label: 'PDF',
  extensions: ['pdf'],
  mimeTypes: ['application/pdf'],
  uniformTypeIdentifiers: ['com.adobe.pdf'],
);

/// اختيار ملف/ملفات PDF: من "ملفاتي" أو من الجوال
Future<List<PickedPdf>> pickPdfs(BuildContext context,
    {bool multiple = false}) async {
  final source = await showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    builder: (ctx) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            leading: const Icon(Icons.smartphone),
            title: Text(tr('tools_from_device')),
            onTap: () => Navigator.pop(ctx, 'device'),
          ),
          ListTile(
            leading: const Icon(Icons.folder_outlined),
            title: Text(tr('documents_15')),
            onTap: () => Navigator.pop(ctx, 'mine'),
          ),
          const SizedBox(height: 8),
        ],
      ),
    ),
  );
  if (source == null || !context.mounted) return [];

  if (source == 'device') {
    try {
      if (multiple) {
        final files = await openFiles(acceptedTypeGroups: [_pdfGroup]);
        return [for (final f in files) PickedPdf(f.path, f.name)];
      }
      final f = await openFile(acceptedTypeGroups: [_pdfGroup]);
      return f == null ? [] : [PickedPdf(f.path, f.name)];
    } catch (e) {
      if (context.mounted) {
        await showErrorDialog(context, title: tr('sign_open_failed'), error: e);
      }
      return [];
    }
  }

  final dir = await PdfService.outputDir();
  final files = dir
      .listSync()
      .whereType<File>()
      .where((f) => f.path.toLowerCase().endsWith('.pdf'))
      .toList()
    ..sort((a, b) => b.lastModifiedSync().compareTo(a.lastModifiedSync()));
  if (!context.mounted) return [];
  final chosen = await showModalBottomSheet<List<File>>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (ctx) => _MyFilesPicker(files: files, multiple: multiple),
  );
  return [
    for (final f in chosen ?? const <File>[])
      PickedPdf(f.path, f.path.split('/').last)
  ];
}

class _MyFilesPicker extends StatefulWidget {
  const _MyFilesPicker({required this.files, required this.multiple});
  final List<File> files;
  final bool multiple;

  @override
  State<_MyFilesPicker> createState() => _MyFilesPickerState();
}

class _MyFilesPickerState extends State<_MyFilesPicker> {
  final List<File> _sel = [];

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: MediaQuery.of(context).size.height * 0.7,
      child: Column(
        children: [
          Text(tr('documents_15'), style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          Expanded(
            child: widget.files.isEmpty
                ? Center(child: Text(tr('documents_20')))
                : ListView(
                    children: [
                      for (final f in widget.files)
                        widget.multiple
                            ? CheckboxListTile(
                                value: _sel.contains(f),
                                onChanged: (v) => setState(
                                    () => v == true ? _sel.add(f) : _sel.remove(f)),
                                secondary: const Icon(Icons.picture_as_pdf,
                                    color: Colors.red),
                                title: Text(f.path.split('/').last,
                                    maxLines: 1, overflow: TextOverflow.ellipsis),
                              )
                            : ListTile(
                                leading: const Icon(Icons.picture_as_pdf,
                                    color: Colors.red),
                                title: Text(f.path.split('/').last,
                                    maxLines: 1, overflow: TextOverflow.ellipsis),
                                onTap: () => Navigator.pop(context, [f]),
                              ),
                    ],
                  ),
          ),
          if (widget.multiple)
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: FilledButton(
                  style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(48)),
                  onPressed: _sel.isEmpty
                      ? null
                      : () => Navigator.pop(context, List<File>.from(_sel)),
                  child: Text(tr('tools_add_n', {'p0': _sel.length})),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// هيكل موحّد لشاشة أداة: رأس ملوّن + محتوى + زر تنفيذ + طبقة انتظار
class ToolScaffold extends StatelessWidget {
  const ToolScaffold({
    super.key,
    required this.info,
    required this.body,
    this.actionLabel,
    this.onAction,
    this.busy,
  });

  final ToolInfo info;
  final Widget body;
  final String? actionLabel;
  final VoidCallback? onAction;
  final String? busy;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return PopScope(
      canPop: busy == null,
      child: Stack(
        children: [
          Scaffold(
            appBar: AppBar(
              leading: const BackButton(),
              title: Text(tr(info.titleKey)),
            ),
            body: Column(
              children: [
                Container(
                  width: double.infinity,
                  margin: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: info.color.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 48,
                        height: 48,
                        decoration: BoxDecoration(
                          color: info.color,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Icon(info.icon, color: Colors.white),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Text(tr(info.descKey),
                            style: TextStyle(
                                color: scheme.onSurface, height: 1.5)),
                      ),
                    ],
                  ),
                ),
                Expanded(child: body),
                if (actionLabel != null)
                  SafeArea(
                    top: false,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: info.color,
                          foregroundColor: Colors.white,
                          minimumSize: const Size.fromHeight(54),
                        ),
                        onPressed: onAction == null
                            ? null
                            : () {
                                Sfx.tap();
                                onAction!();
                              },
                        icon: Icon(info.icon),
                        label: Text(actionLabel!,
                            style: const TextStyle(fontSize: 16)),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          if (busy != null)
            Positioned.fill(
              child: Material(
                color: Colors.black54,
                child: Center(
                  child: Card(
                    child: Padding(
                      padding: const EdgeInsets.all(28),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          CircularProgressIndicator(color: info.color),
                          const SizedBox(height: 16),
                          Text(busy!, textAlign: TextAlign.center),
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

/// مكان اختيار الملف داخل شاشة الأداة
class PickFileCard extends StatelessWidget {
  const PickFileCard({
    super.key,
    required this.color,
    required this.onPick,
    this.file,
    this.subtitle,
    this.label,
  });

  final Color color;
  final VoidCallback onPick;
  final PickedPdf? file;
  final String? subtitle;
  final String? label;

  @override
  Widget build(BuildContext context) {
    final f = file;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Card(
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onPick,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 24,
                  backgroundColor: color.withValues(alpha: 0.15),
                  child: Icon(f == null ? Icons.upload_file : Icons.picture_as_pdf,
                      color: color),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        f?.name ?? (label ?? tr('tools_pick_pdf')),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontWeight: FontWeight.w700, fontSize: 15),
                      ),
                      if (subtitle != null || f != null)
                        Text(subtitle ?? tr('tools_change_file'),
                            style: Theme.of(context).textTheme.bodySmall),
                    ],
                  ),
                ),
                Icon(f == null ? Icons.add_circle_outline : Icons.swap_horiz,
                    color: color),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// شبكة صفحات الملف مع إمكانية تزيين كل صفحة والضغط عليها
class PageGrid extends StatelessWidget {
  const PageGrid({
    super.key,
    required this.documentRef,
    required this.onTap,
    this.decorate,
    this.quarterTurns,
    this.onLoaded,
  });

  final PdfDocumentRef documentRef;
  final void Function(int pageNumber) onTap;
  final Widget Function(int pageNumber, Widget thumb)? decorate;
  final int Function(int pageNumber)? quarterTurns;
  final void Function(int pageCount)? onLoaded;

  @override
  Widget build(BuildContext context) {
    return PdfDocumentViewBuilder(
      documentRef: documentRef,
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
        if (onLoaded != null) {
          WidgetsBinding.instance
              .addPostFrameCallback((_) => onLoaded!(document.pages.length));
        }
        return GridView.builder(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
          gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
            maxCrossAxisExtent: 130,
            childAspectRatio: 0.66,
            mainAxisSpacing: 12,
            crossAxisSpacing: 12,
          ),
          itemCount: document.pages.length,
          itemBuilder: (context, i) {
            final n = i + 1;
            Widget thumb = Container(
              decoration: BoxDecoration(
                color: Colors.white,
                border: Border.all(color: Colors.black12),
                borderRadius: BorderRadius.circular(6),
              ),
              clipBehavior: Clip.antiAlias,
              child: RotatedBox(
                quarterTurns: quarterTurns?.call(n) ?? 0,
                child: PdfPageView(
                    document: document, pageNumber: n, maximumDpi: 60),
              ),
            );
            if (decorate != null) thumb = decorate!(n, thumb);
            return GestureDetector(
              onTap: () {
                Sfx.select();
                onTap(n);
              },
              child: Column(
                children: [
                  Expanded(child: thumb),
                  const SizedBox(height: 4),
                  Text('$n', style: Theme.of(context).textTheme.bodySmall),
                ],
              ),
            );
          },
        );
      },
    );
  }
}

/// حفظ نسخة في مكان يختاره المستخدم (التنزيلات، Google Drive…) — أندرويد
Future<void> saveToDevice(BuildContext context, List<File> files) async {
  var saved = 0;
  for (final f in files) {
    final name = f.path.split('/').last;
    final lower = name.toLowerCase();
    final mime = lower.endsWith('.pdf')
        ? 'application/pdf'
        : lower.endsWith('.png')
            ? 'image/png'
            : lower.endsWith('.jpg')
                ? 'image/jpeg'
                : lower.endsWith('.docx')
                    ? 'application/vnd.openxmlformats-officedocument.wordprocessingml.document'
                    : 'text/plain';
    try {
      final ok = await const MethodChannel('pdf_scanner/diag').invokeMethod<bool>(
          'saveToDevice', {'path': f.path, 'name': name, 'mime': mime});
      if (ok == true) saved++;
    } catch (_) {
      break;
    }
  }
  if (saved > 0 && context.mounted) {
    Sfx.success();
    ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(tr('save_device_done', {'p0': saved}))));
  }
}

bool get canSaveToDevice => Platform.isAndroid;

/// نافذة النتيجة: أيقونة نجاح متحركة + الملفات + فتح/مشاركة
Future<void> showToolResult(
  BuildContext context, {
  required List<File> files,
  String? message,
}) async {
  Sfx.complete();
  final isPdf = files.isNotEmpty && files.first.path.toLowerCase().endsWith('.pdf');
  await showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: 1),
              duration: const Duration(milliseconds: 550),
              curve: Curves.elasticOut,
              builder: (_, v, child) => Transform.scale(scale: v, child: child),
              child: const CircleAvatar(
                radius: 34,
                backgroundColor: Color(0xFF16A34A),
                child: Icon(Icons.check_rounded, color: Colors.white, size: 42),
              ),
            ),
            const SizedBox(height: 12),
            Text(tr('tools_done'), style: Theme.of(ctx).textTheme.titleLarge),
            if (message != null)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(message, textAlign: TextAlign.center),
              ),
            const SizedBox(height: 12),
            ConstrainedBox(
              constraints: BoxConstraints(
                  maxHeight: MediaQuery.of(ctx).size.height * 0.3),
              child: ListView(
                shrinkWrap: true,
                children: [
                  for (final f in files)
                    ListTile(
                      dense: true,
                      leading: Icon(_iconFor(f.path)),
                      title: Text(f.path.split('/').last,
                          maxLines: 1, overflow: TextOverflow.ellipsis),
                      subtitle: Text(_size(f)),
                      onTap: isPdf
                          ? () {
                              Navigator.pop(ctx);
                              Navigator.of(context).push(MaterialPageRoute(
                                  builder: (_) =>
                                      PdfReaderScreen(path: f.path)));
                            }
                          : null,
                    ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                if (isPdf && files.length == 1) ...[
                  Expanded(
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                          minimumSize: const Size.fromHeight(48)),
                      icon: const Icon(Icons.visibility_outlined),
                      label: Text(tr('documents_24')),
                      onPressed: () {
                        Navigator.pop(ctx);
                        Navigator.of(context).push(MaterialPageRoute(
                            builder: (_) =>
                                PdfReaderScreen(path: files.first.path)));
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                ],
                Expanded(
                  child: Builder(
                    builder: (b) => OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                          minimumSize: const Size.fromHeight(48)),
                      icon: const Icon(Icons.share),
                      label: Text(tr('documents_25')),
                      onPressed: () {
                        final box = b.findRenderObject() as RenderBox?;
                        Share.shareXFiles(
                          [for (final f in files) XFile(f.path)],
                          sharePositionOrigin: box == null
                              ? null
                              : box.localToGlobal(Offset.zero) & box.size,
                        );
                      },
                    ),
                  ),
                ),
              ],
            ),
            if (canSaveToDevice && files.length <= 5)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: TextButton.icon(
                  icon: const Icon(Icons.save_alt),
                  label: Text(tr('save_device')),
                  onPressed: () => saveToDevice(ctx, files),
                ),
              ),
            if (isPdf)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Text(tr('tools_saved_in_files'),
                    style: Theme.of(ctx).textTheme.bodySmall),
              ),
          ],
        ),
      ),
    ),
  );
}

IconData _iconFor(String path) {
  final p = path.toLowerCase();
  if (p.endsWith('.pdf')) return Icons.picture_as_pdf;
  if (p.endsWith('.docx')) return Icons.description_outlined;
  if (p.endsWith('.txt')) return Icons.article_outlined;
  return Icons.image_outlined;
}

String _size(File f) {
  try {
    final kb = f.lengthSync() / 1024;
    return kb > 1024
        ? tr('documents_1', {'p0': (kb / 1024).toStringAsFixed(1)})
        : tr('documents_2', {'p0': kb.toStringAsFixed(0)});
  } catch (_) {
    return '';
  }
}

String fileSizeLabel(File f) => _size(f);

/// يطلب اسم ملف الناتج
Future<String?> askOutputName(BuildContext context, String initial) {
  final c = TextEditingController(text: initial);
  return showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(tr('sign_new_name')),
      content: TextField(
        controller: c,
        autofocus: true,
        decoration: const InputDecoration(border: OutlineInputBorder()),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(ctx), child: Text(tr('annotate_5'))),
        FilledButton(
            onPressed: () => Navigator.pop(ctx, c.text),
            child: Text(tr('annotate_12'))),
      ],
    ),
  );
}

/// تنفيذ عملية مع عرض الخطأ وصوت مناسب
Future<T?> runTool<T>(
  BuildContext context,
  Future<T> Function() job, {
  required void Function(String? busy) setBusy,
  required String busyText,
}) async {
  setBusy(busyText);
  try {
    final r = await job();
    setBusy(null);
    return r;
  } catch (e) {
    setBusy(null);
    Sfx.error();
    if (context.mounted) {
      await showErrorDialog(context, title: tr('tools_failed'), error: e);
    }
    return null;
  }
}
