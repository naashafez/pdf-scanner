import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../l10n/i18n.dart';
import '../services/sfx.dart';

/// نافذة خطأ واضحة: عنوان مفهوم + زر إغلاق + تفاصيل تقنية مخفية يمكن نسخها
Future<void> showErrorDialog(
  BuildContext context, {
  required String title,
  String? message,
  Object? error,
}) {
  Sfx.error();
  final details = error?.toString() ?? '';
  return showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      icon: Icon(Icons.error_outline, size: 40),
      title: Text(title, textAlign: TextAlign.center),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (message != null) Text(message, textAlign: TextAlign.center),
            if (details.isNotEmpty) ...[
              SizedBox(height: 12),
              ExpansionTile(
                tilePadding: EdgeInsets.zero,
                title: Text(tr('error_dialog_1')),
                children: [
                  Directionality(
                    textDirection: TextDirection.ltr,
                    child: SelectableText(
                      details.length > 1500
                          ? '${details.substring(0, 1500)}…'
                          : details,
                      style: TextStyle(fontSize: 11),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
      actions: [
        if (details.isNotEmpty)
          TextButton.icon(
            icon: Icon(Icons.copy, size: 18),
            label: Text(tr('error_dialog_2')),
            onPressed: () {
              Clipboard.setData(ClipboardData(text: details));
              Navigator.pop(ctx);
            },
          ),
        FilledButton(
          onPressed: () => Navigator.pop(ctx),
          child: Text(tr('error_dialog_3')),
        ),
      ],
    ),
  );
}
