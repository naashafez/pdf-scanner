import 'dart:io';

import 'package:flutter/material.dart';

import '../services/pdf_service.dart';
import 'home_screen.dart' show sharePdf;

/// قائمة ملفات PDF المحفوظة داخل التطبيق
class DocumentsScreen extends StatefulWidget {
  const DocumentsScreen({super.key, this.onStartScan});

  /// ينتقل إلى قسم المسح
  final VoidCallback? onStartScan;

  @override
  State<DocumentsScreen> createState() => _DocumentsScreenState();
}

class _DocumentsScreenState extends State<DocumentsScreen> {
  List<File>? _files;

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
    if (mounted) setState(() => _files = files);
  }

  Future<void> _delete(File file) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('حذف الملف'),
        content: Text('هل تريد حذف "${_name(file)}"؟'),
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
    await file.delete();
    await _load();
  }

  String _name(File f) => f.path.split('/').last;

  String _details(File f) {
    final kb = f.lengthSync() / 1024;
    final size = kb > 1024
        ? '${(kb / 1024).toStringAsFixed(1)} م.ب'
        : '${kb.toStringAsFixed(0)} ك.ب';
    final d = f.lastModifiedSync();
    String two(int n) => n.toString().padLeft(2, '0');
    return '$size • ${d.year}/${two(d.month)}/${two(d.day)} ${two(d.hour)}:${two(d.minute)}';
  }

  @override
  Widget build(BuildContext context) {
    final files = _files;
    return Scaffold(
      appBar: AppBar(
        title: const Text('ملفاتي'),
        actions: [
          IconButton(
            tooltip: 'تحديث',
            icon: const Icon(Icons.refresh),
            onPressed: _load,
          ),
        ],
      ),
      body: files == null
          ? const Center(child: CircularProgressIndicator())
          : files.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(32),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.folder_open,
                            size: 80,
                            color: Theme.of(context).colorScheme.primary),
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
                )
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView.separated(
                    padding: const EdgeInsets.only(bottom: 16),
                    itemCount: files.length,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (context, i) {
                      final f = files[i];
                      return Builder(
                        builder: (tileCtx) => ListTile(
                          leading: const Icon(Icons.picture_as_pdf,
                              color: Colors.red, size: 36),
                          title: Text(_name(f),
                              maxLines: 1, overflow: TextOverflow.ellipsis),
                          subtitle: Text(_details(f)),
                          onTap: () => sharePdf(tileCtx, f),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                tooltip: 'مشاركة / فتح',
                                icon: const Icon(Icons.share),
                                onPressed: () => sharePdf(tileCtx, f),
                              ),
                              IconButton(
                                tooltip: 'حذف',
                                icon: const Icon(Icons.delete_outline),
                                onPressed: () => _delete(f),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
    );
  }
}
