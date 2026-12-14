import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// نافذة خطأ واضحة: عنوان مفهوم + زر إغلاق + تفاصيل تقنية مخفية يمكن نسخها
Future<void> showErrorDialog(
  BuildContext context, {
  required String title,
  String? message,
  Object? error,
}) {
  final details = error?.toString() ?? '';
  return showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      icon: const Icon(Icons.error_outline, size: 40),
      title: Text(title, textAlign: TextAlign.center),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (message != null) Text(message, textAlign: TextAlign.center),
            if (details.isNotEmpty) ...[
              const SizedBox(height: 12),
              ExpansionTile(
                tilePadding: EdgeInsets.zero,
                title: const Text('التفاصيل التقنية'),
                children: [
                  Directionality(
                    textDirection: TextDirection.ltr,
                    child: SelectableText(
                      details.length > 1500
                          ? '${details.substring(0, 1500)}…'
                          : details,
                      style: const TextStyle(fontSize: 11),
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
            icon: const Icon(Icons.copy, size: 18),
            label: const Text('نسخ التفاصيل'),
            onPressed: () {
              Clipboard.setData(ClipboardData(text: details));
              Navigator.pop(ctx);
            },
          ),
        FilledButton(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('إغلاق'),
        ),
      ],
    ),
  );
}
