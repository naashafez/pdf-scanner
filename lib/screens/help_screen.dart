import 'package:flutter/material.dart';
import '../l10n/i18n.dart';

/// قسم المساعدة: شرح مختصر لاستخدام التطبيق
class HelpScreen extends StatelessWidget {
  const HelpScreen({super.key});

  static List<(IconData, String, String)> get _tips => [
    (
      Icons.document_scanner_outlined,
      tr('help_1'),
      tr('help_2')
    ),
    (
      Icons.photo_library_outlined,
      tr('help_3'),
      tr('help_4')
    ),
    (
      Icons.tune,
      tr('edit_page_5'),
      tr('help_5')
    ),
    (
      Icons.drag_handle,
      tr('help_6'),
      tr('help_7')
    ),
    (
      Icons.picture_as_pdf_outlined,
      tr('help_8'),
      tr('help_9')
    ),
    (
      Icons.draw_outlined,
      tr('help_10'),
      tr('help_11')
    ),
    (
      Icons.badge_outlined,
      tr('help_12'),
      tr('help_13')
    ),
    (
      Icons.handyman_outlined,
      tr('tools_tab'),
      tr('help_tools')
    ),
    (
      Icons.chrome_reader_mode_outlined,
      tr('reader_home_1'),
      tr('help_reader')
    ),
    (
      Icons.folder_outlined,
      tr('documents_15'),
      tr('help_14')
    ),
    (
      Icons.text_snippet_outlined,
      tr('help_15'),
      tr('help_16')
    ),
    (
      Icons.save_outlined,
      tr('help_17'),
      tr('help_18')
    ),
    (
      Icons.arrow_back,
      tr('help_19'),
      tr('help_20')
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: Text(tr('help_21'))),
      body: ListView(
        padding: EdgeInsets.all(16),
        children: [
          for (final (icon, title, body) in _tips)
            Card(
              margin: EdgeInsets.only(bottom: 10),
              child: ListTile(
                contentPadding:
                    EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                leading: CircleAvatar(
                  backgroundColor: scheme.primaryContainer,
                  child: Icon(icon, color: scheme.onPrimaryContainer),
                ),
                title: Text(title,
                    style: TextStyle(fontWeight: FontWeight.w600)),
                subtitle: Padding(
                  padding: EdgeInsets.only(top: 4),
                  child: Text(body, style: TextStyle(height: 1.5)),
                ),
              ),
            ),
          SizedBox(height: 8),
          Center(
            child: Text(
              tr('help_22'),
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
        ],
      ),
    );
  }
}
