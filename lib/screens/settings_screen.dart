import 'dart:io';

import 'package:flutter/material.dart';

import '../models/export_options.dart';
import '../models/scan_page.dart';
import '../services/app_settings.dart';
import '../services/ocr_service.dart';
import 'signature_pad_screen.dart';

/// شاشة الإعدادات
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppSettings.instance;
    return Scaffold(
      appBar: AppBar(title: const Text('الإعدادات')),
      body: ListenableBuilder(
        listenable: s,
        builder: (context, _) => ListView(
          padding: const EdgeInsets.only(bottom: 24),
          children: [
            const _Header('المظهر'),
            _Choice<ThemeMode>(
              icon: Icons.brightness_6_outlined,
              title: 'الوضع',
              value: s.themeMode,
              options: const {
                ThemeMode.system: 'تلقائي',
                ThemeMode.light: 'فاتح',
                ThemeMode.dark: 'داكن',
              },
              onChanged: (v) => s.update(themeMode: v),
            ),
            const _Header('المسح'),
            _Choice<PageFilter>(
              icon: Icons.auto_fix_high_outlined,
              title: 'تصحيح الألوان الافتراضي للصفحات الجديدة',
              value: s.defaultFilter,
              options: {for (final f in PageFilter.values) f: f.label},
              onChanged: (v) => s.update(defaultFilter: v),
            ),
            const _Header('الحفظ كـ PDF'),
            _Choice<ExportQuality>(
              icon: Icons.high_quality_outlined,
              title: 'الجودة الافتراضية',
              value: s.exportQuality,
              options: {for (final q in ExportQuality.values) q: q.label},
              onChanged: (v) => s.update(exportQuality: v),
            ),
            _Choice<PageSizeOption>(
              icon: Icons.crop_portrait,
              title: 'مقاس الصفحة الافتراضي',
              value: s.pageSize,
              options: {for (final p in PageSizeOption.values) p: p.label},
              onChanged: (v) => s.update(pageSize: v),
            ),
            SwitchListTile(
              secondary: const Icon(Icons.manage_search),
              title: const Text('ملف قابل للبحث والنسخ'),
              subtitle: const Text('للكتابة الإنجليزية'),
              value: s.searchable,
              onChanged: (v) => s.update(searchable: v),
            ),
            const _Header('استخراج النص'),
            _Choice<OcrEngine>(
              icon: Icons.translate,
              title: 'اللغة الافتراضية',
              value: s.ocrEngine,
              options: {for (final e in OcrEngine.values) e: e.label},
              onChanged: (v) => s.update(ocrEngine: v),
            ),
            const _Header('التوقيع'),
            _SignatureTile(settings: s),
          ],
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 4),
      child: Text(
        text,
        style: Theme.of(context).textTheme.labelLarge?.copyWith(
              color: Theme.of(context).colorScheme.primary,
              fontWeight: FontWeight.bold,
            ),
      ),
    );
  }
}

/// خيار يفتح قائمة اختيار
class _Choice<T> extends StatelessWidget {
  const _Choice({
    required this.icon,
    required this.title,
    required this.value,
    required this.options,
    required this.onChanged,
  });

  final IconData icon;
  final String title;
  final T value;
  final Map<T, String> options;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: Icon(icon),
      title: Text(title),
      subtitle: Text(options[value] ?? ''),
      trailing: const Icon(Icons.chevron_left),
      onTap: () async {
        final picked = await showModalBottomSheet<T>(
          context: context,
          showDragHandle: true,
          builder: (ctx) => SafeArea(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(title, style: Theme.of(ctx).textTheme.titleMedium),
                ),
                for (final entry in options.entries)
                  ListTile(
                    title: Text(entry.value),
                    leading: Icon(entry.key == value
                        ? Icons.radio_button_checked
                        : Icons.radio_button_unchecked),
                    onTap: () => Navigator.pop(ctx, entry.key),
                  ),
                const SizedBox(height: 8),
              ],
            ),
          ),
        );
        if (picked != null) onChanged(picked);
      },
    );
  }
}

class _SignatureTile extends StatelessWidget {
  const _SignatureTile({required this.settings});
  final AppSettings settings;

  @override
  Widget build(BuildContext context) {
    final path = settings.signaturePath;
    final exists = path != null && File(path).existsSync();
    return Column(
      children: [
        ListTile(
          leading: const Icon(Icons.draw_outlined),
          title: Text(exists ? 'توقيعي المحفوظ' : 'لا يوجد توقيع محفوظ'),
          subtitle: const Text('يُستخدم عند إضافة توقيع على الصفحات'),
          trailing: TextButton(
            onPressed: () async {
              final newPath = await Navigator.of(context).push<String>(
                MaterialPageRoute(builder: (_) => const SignaturePadScreen()),
              );
              if (newPath != null) settings.setSignature(newPath);
            },
            child: Text(exists ? 'تغيير' : 'إنشاء'),
          ),
        ),
        if (exists)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                Expanded(
                  child: Container(
                    height: 80,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                          color: Theme.of(context).colorScheme.outlineVariant),
                    ),
                    padding: const EdgeInsets.all(8),
                    child: Image.file(File(path), key: ValueKey(path)),
                  ),
                ),
                IconButton(
                  tooltip: 'حذف التوقيع',
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () {
                    try {
                      File(path).deleteSync();
                    } catch (_) {}
                    settings.setSignature(null);
                  },
                ),
              ],
            ),
          ),
      ],
    );
  }
}
