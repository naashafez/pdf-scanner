import 'package:flutter/material.dart';

import '../models/export_options.dart';
import '../l10n/i18n.dart';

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
              Text(tr('export_sheet_1'), style: text.titleLarge),
              SizedBox(height: 16),
              TextField(
                controller: _name,
                decoration: InputDecoration(
                  labelText: tr('export_sheet_2'),
                  suffixText: '.pdf',
                  border: OutlineInputBorder(),
                ),
              ),
              SizedBox(height: 20),
              Text(tr('export_sheet_3'), style: text.labelLarge),
              SizedBox(height: 8),
              SegmentedButton<ExportQuality>(
                segments: [
                  for (final q in ExportQuality.values)
                    ButtonSegment(value: q, label: Text(q.label)),
                ],
                selected: {_quality},
                onSelectionChanged: (s) => setState(() => _quality = s.first),
              ),
              SizedBox(height: 4),
              Text(_quality.hint, style: text.bodySmall),
              SizedBox(height: 20),
              Text(tr('export_sheet_4'), style: text.labelLarge),
              SizedBox(height: 8),
              SegmentedButton<PageSizeOption>(
                segments: [
                  for (final p in PageSizeOption.values)
                    ButtonSegment(value: p, label: Text(p.label)),
                ],
                selected: {_size},
                onSelectionChanged: (s) => setState(() => _size = s.first),
              ),
              SizedBox(height: 12),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: _searchable,
                onChanged: (v) => setState(() => _searchable = v),
                title: Text(tr('export_sheet_5')),
                subtitle: Text(
                    tr('export_sheet_6')),
              ),
              SizedBox(height: 12),
              FilledButton.icon(
                style:
                    FilledButton.styleFrom(minimumSize: Size.fromHeight(52)),
                icon: Icon(Icons.picture_as_pdf),
                label: Text(tr('annotate_12')),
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
