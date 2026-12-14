import 'package:flutter/material.dart';

import '../models/export_options.dart';

/// نافذة خيارات الحفظ: الاسم، الجودة، مقاس الصفحة، قابلية البحث
Future<ExportOptions?> showExportSheet(
  BuildContext context, {
  required ExportOptions initial,
}) {
  return showModalBottomSheet<ExportOptions>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => _ExportSheet(initial: initial),
  );
}

class _ExportSheet extends StatefulWidget {
  const _ExportSheet({required this.initial});
  final ExportOptions initial;

  @override
  State<_ExportSheet> createState() => _ExportSheetState();
}

class _ExportSheetState extends State<_ExportSheet> {
  late final TextEditingController _name =
      TextEditingController(text: widget.initial.fileName);
  late ExportQuality _quality = widget.initial.quality;
  late PageSizeOption _size = widget.initial.pageSize;
  late bool _searchable = widget.initial.searchable;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        bottom: MediaQuery.of(context).viewInsets.bottom + 20,
      ),
      child: SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('حفظ كملف PDF', style: text.titleLarge),
              const SizedBox(height: 16),
              TextField(
                controller: _name,
                decoration: const InputDecoration(
                  labelText: 'اسم الملف',
                  suffixText: '.pdf',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 20),
              Text('الجودة والحجم', style: text.labelLarge),
              const SizedBox(height: 8),
              SegmentedButton<ExportQuality>(
                segments: [
                  for (final q in ExportQuality.values)
                    ButtonSegment(value: q, label: Text(q.label)),
                ],
                selected: {_quality},
                onSelectionChanged: (s) => setState(() => _quality = s.first),
              ),
              const SizedBox(height: 4),
              Text(_quality.hint, style: text.bodySmall),
              const SizedBox(height: 20),
              Text('مقاس الصفحة', style: text.labelLarge),
              const SizedBox(height: 8),
              SegmentedButton<PageSizeOption>(
                segments: [
                  for (final p in PageSizeOption.values)
                    ButtonSegment(value: p, label: Text(p.label)),
                ],
                selected: {_size},
                onSelectionChanged: (s) => setState(() => _size = s.first),
              ),
              const SizedBox(height: 12),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: _searchable,
                onChanged: (v) => setState(() => _searchable = v),
                title: const Text('ملف قابل للبحث والنسخ'),
                subtitle: const Text(
                    'يضيف نصاً مخفياً للكتابة الإنجليزية فيمكن البحث فيها ونسخها من الملف'),
              ),
              const SizedBox(height: 12),
              FilledButton.icon(
                style:
                    FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
                icon: const Icon(Icons.picture_as_pdf),
                label: const Text('حفظ'),
                onPressed: () => Navigator.pop(
                  context,
                  ExportOptions(
                    fileName: _name.text,
                    quality: _quality,
                    pageSize: _size,
                    searchable: _searchable,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
