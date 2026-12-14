import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';

import '../services/recent_files.dart';
import '../widgets/error_dialog.dart';
import 'pdf_reader_screen.dart';
import '../l10n/i18n.dart';

/// قسم "القارئ": فتح أي ملف PDF من الجوال + الملفات الأخيرة
class ReaderHomeScreen extends StatelessWidget {
  const ReaderHomeScreen({super.key});

  Future<void> _pickAndOpen(BuildContext context) async {
    try {
      const group = XTypeGroup(
        label: 'PDF',
        extensions: ['pdf'],
        mimeTypes: ['application/pdf'],
        uniformTypeIdentifiers: ['com.adobe.pdf'],
      );
      final file = await openFile(acceptedTypeGroups: [group]);
      if (file == null) return;
      final path = await RecentFiles.keepCopy(file.path);
      if (!context.mounted) return;
      _open(context, path);
    } catch (e) {
      if (context.mounted) {
        await showErrorDialog(context, title: tr('pdf_reader_17'), error: e);
      }
    }
  }

  void _open(BuildContext context, String path) {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => PdfReaderScreen(path: path)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final recent = RecentFiles.instance;

    return Scaffold(
      appBar: AppBar(title: Text(tr('reader_home_1'))),
      body: ListenableBuilder(
        listenable: recent,
        builder: (context, _) {
          final items = recent.items.where((f) => f.exists).toList();
          return ListView(
            padding: EdgeInsets.fromLTRB(16, 8, 16, 24),
            children: [
              Card(
                margin: EdgeInsets.zero,
                color: scheme.primaryContainer,
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () => _pickAndOpen(context),
                  child: Padding(
                    padding: EdgeInsets.all(20),
                    child: Row(
                      children: [
                        CircleAvatar(
                          radius: 28,
                          backgroundColor: scheme.primary,
                          child: Icon(Icons.file_open_outlined,
                              color: scheme.onPrimary, size: 28),
                        ),
                        SizedBox(width: 16),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(tr('reader_home_2'),
                                  style: text.titleMedium?.copyWith(
                                      fontWeight: FontWeight.bold,
                                      color: scheme.onPrimaryContainer)),
                              SizedBox(height: 4),
                              Text(tr('reader_home_3'),
                                  style: text.bodySmall?.copyWith(
                                      color: scheme.onPrimaryContainer)),
                            ],
                          ),
                        ),
                        Icon(Icons.chevron_right,
                            color: scheme.onPrimaryContainer),
                      ],
                    ),
                  ),
                ),
              ),
              SizedBox(height: 12),
              Card(
                margin: EdgeInsets.zero,
                child: Padding(
                  padding: EdgeInsets.all(14),
                  child: Row(
                    children: [
                      Icon(Icons.info_outline, color: scheme.primary),
                      SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          tr('reader_home_4'),
                          style: TextStyle(height: 1.5),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              SizedBox(height: 20),
              Row(
                children: [
                  Text(tr('reader_home_5'), style: text.titleMedium),
                  Spacer(),
                  if (items.isNotEmpty)
                    TextButton(
                      onPressed: () async {
                        final ok = await showDialog<bool>(
                          context: context,
                          builder: (ctx) => AlertDialog(
                            title: Text(tr('reader_home_6')),
                            actions: [
                              TextButton(
                                  onPressed: () => Navigator.pop(ctx, false),
                                  child: Text(tr('annotate_5'))),
                              FilledButton(
                                  onPressed: () => Navigator.pop(ctx, true),
                                  child: Text(tr('reader_home_7'))),
                            ],
                          ),
                        );
                        if (ok == true) await recent.clear();
                      },
                      child: Text(tr('reader_home_8')),
                    ),
                ],
              ),
              SizedBox(height: 4),
              if (items.isEmpty)
                Padding(
                  padding: EdgeInsets.symmetric(vertical: 32),
                  child: Column(
                    children: [
                      Icon(Icons.history, size: 56, color: scheme.outline),
                      SizedBox(height: 8),
                      Text(tr('reader_home_9'),
                          style: TextStyle(color: scheme.outline)),
                    ],
                  ),
                ),
              for (final f in items)
                Card(
                  margin: EdgeInsets.symmetric(vertical: 5),
                  child: ListTile(
                    leading: CircleAvatar(
                      backgroundColor: Colors.red.withValues(alpha: 0.12),
                      child: Icon(Icons.picture_as_pdf, color: Colors.red),
                    ),
                    title: Text(f.name,
                        maxLines: 1, overflow: TextOverflow.ellipsis),
                    subtitle: f.pageCount > 0
                        ? Padding(
                            padding: EdgeInsets.only(top: 6),
                            child: Row(
                              children: [
                                Expanded(
                                  child: LinearProgressIndicator(
                                    value: f.lastPage / f.pageCount,
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                ),
                                SizedBox(width: 8),
                                Text('${f.lastPage}/${f.pageCount}',
                                    textDirection: TextDirection.ltr,
                                    style: text.bodySmall),
                              ],
                            ),
                          )
                        : null,
                    onTap: () => _open(context, f.path),
                    trailing: IconButton(
                      tooltip: tr('reader_home_10'),
                      icon: Icon(Icons.close),
                      onPressed: () => recent.remove(f),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}
