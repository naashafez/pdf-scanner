import 'dart:io';

import 'package:flutter/material.dart';

import '../models/export_options.dart';
import '../models/scan_page.dart';
import '../services/app_settings.dart';
import '../services/ocr_service.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/sfx.dart';
import 'help_screen.dart';
import 'signature_pad_screen.dart';
import '../l10n/i18n.dart';

/// شاشة الإعدادات
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppSettings.instance;
    return Scaffold(
      appBar: AppBar(title: Text(tr('main_shell_7'))),
      body: ListenableBuilder(
        listenable: s,
        builder: (context, _) => ListView(
          padding: EdgeInsets.only(bottom: 24),
          children: [
            _Header(tr('settings_lang')),
            _Choice<String>(
              icon: Icons.language,
              title: tr('settings_lang'),
              value: s.languageCode ?? '',
              options: {
                '': tr('settings_lang_system'),
                ...kLanguages,
              },
              onChanged: (v) => s.setLanguage(v.isEmpty ? null : v),
            ),
            _Header(tr('settings_1')),
            _Choice<ThemeMode>(
              icon: Icons.brightness_6_outlined,
              title: tr('settings_2'),
              value: s.themeMode,
              options: {
                ThemeMode.system: tr('settings_3'),
                ThemeMode.light: tr('settings_4'),
                ThemeMode.dark: tr('settings_5'),
              },
              onChanged: (v) => s.update(themeMode: v),
            ),
            _Header(tr('main_shell_5')),
            _Choice<PageFilter>(
              icon: Icons.auto_fix_high_outlined,
              title: tr('settings_6'),
              value: s.defaultFilter,
              options: {for (final f in PageFilter.values) f: f.label},
              onChanged: (v) => s.update(defaultFilter: v),
            ),
            _Header(tr('help_8')),
            _Choice<ExportQuality>(
              icon: Icons.high_quality_outlined,
              title: tr('settings_7'),
              value: s.exportQuality,
              options: {for (final q in ExportQuality.values) q: q.label},
              onChanged: (v) => s.update(exportQuality: v),
            ),
            _Choice<PageSizeOption>(
              icon: Icons.crop_portrait,
              title: tr('settings_8'),
              value: s.pageSize,
              options: {for (final p in PageSizeOption.values) p: p.label},
              onChanged: (v) => s.update(pageSize: v),
            ),
            SwitchListTile(
              secondary: Icon(Icons.manage_search),
              title: Text(tr('export_sheet_5')),
              subtitle: Text(tr('settings_9')),
              value: s.searchable,
              onChanged: (v) {
                Sfx.toggle();
                s.update(searchable: v);
              },
            ),
            _Header(tr('help_15')),
            _Choice<OcrEngine>(
              icon: Icons.translate,
              title: tr('settings_10'),
              value: s.ocrEngine,
              options: {for (final e in OcrEngine.values) e: e.label},
              onChanged: (v) => s.update(ocrEngine: v),
            ),
            _Header(tr('settings_11')),
            _SignatureTile(settings: s),
            _Header(tr('settings_effects')),
            SwitchListTile(
              secondary: const Icon(Icons.volume_up_outlined),
              title: Text(tr('settings_sounds')),
              value: s.sounds,
              onChanged: (v) {
                s.setSounds(v);
                if (v) Sfx.toggle();
              },
            ),
            SwitchListTile(
              secondary: const Icon(Icons.vibration),
              title: Text(tr('settings_haptics')),
              value: s.haptics,
              onChanged: (v) {
                s.setHaptics(v);
                Sfx.toggle();
              },
            ),
            _Header(tr('help_21')),
            ListTile(
              leading: const Icon(Icons.help_outline),
              title: Text(tr('settings_help_open')),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const HelpScreen())),
            ),
            _Header(tr('about_title')),
            const _AboutCard(),
            ListTile(
              leading: const Icon(Icons.privacy_tip_outlined),
              title: Text(tr('privacy_title')),
              trailing: const Icon(Icons.open_in_new, size: 18),
              onTap: () => launchUrl(
                Uri.parse(
                    'https://github.com/naashafez/pdf-scanner/blob/main/PRIVACY_POLICY.md'),
                mode: LaunchMode.externalApplication,
              ),
            ),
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
      padding: EdgeInsets.fromLTRB(16, 20, 16, 4),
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
      trailing: Icon(Icons.chevron_right),
      onTap: () async {
        final picked = await showModalBottomSheet<T>(
          context: context,
          showDragHandle: true,
          isScrollControlled: true,
          builder: (ctx) {
            final scheme = Theme.of(ctx).colorScheme;
            return ConstrainedBox(
              constraints: BoxConstraints(
                  maxHeight: MediaQuery.of(ctx).size.height * 0.75),
              child: SafeArea(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Text(title,
                          textAlign: TextAlign.center,
                          style: Theme.of(ctx).textTheme.titleMedium),
                    ),
                    Flexible(
                      child: ListView(
                        shrinkWrap: true,
                        padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                        children: [
                          for (final entry in options.entries)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 3),
                              child: ListTile(
                                selected: entry.key == value,
                                selectedTileColor:
                                    scheme.primary.withValues(alpha: 0.1),
                                title: Text(entry.value,
                                    style: TextStyle(
                                        fontWeight: entry.key == value
                                            ? FontWeight.w700
                                            : FontWeight.w400)),
                                trailing: entry.key == value
                                    ? Icon(Icons.check_circle,
                                        color: scheme.primary)
                                    : null,
                                onTap: () {
                                  Sfx.select();
                                  Navigator.pop(ctx, entry.key);
                                },
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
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
          leading: Icon(Icons.draw_outlined),
          title: Text(exists ? tr('settings_12') : tr('settings_13')),
          subtitle: Text(tr('settings_14')),
          trailing: TextButton(
            onPressed: () async {
              final newPath = await Navigator.of(context).push<String>(
                MaterialPageRoute(builder: (_) => SignaturePadScreen()),
              );
              if (newPath != null) settings.setSignature(newPath);
            },
            child: Text(exists ? tr('settings_15') : tr('settings_16')),
          ),
        ),
        if (exists)
          Padding(
            padding: EdgeInsets.symmetric(horizontal: 16),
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
                    padding: EdgeInsets.all(8),
                    child: Image.file(File(path), key: ValueKey(path)),
                  ),
                ),
                IconButton(
                  tooltip: tr('settings_17'),
                  icon: Icon(Icons.delete_outline),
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


/// قسم "حول التطبيق"
class _AboutCard extends StatelessWidget {
  const _AboutCard();

  static const _phone = '+966534227993';

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      child: Card(
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(14),
                    child: Image.asset('assets/icon/icon.png',
                        width: 52, height: 52),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(tr('app_name'),
                            style: const TextStyle(
                                fontSize: 18, fontWeight: FontWeight.w800)),
                        Text(tr('about_version', {'p0': '4.0'}),
                            style: Theme.of(context).textTheme.bodySmall),
                      ],
                    ),
                  ),
                ],
              ),
              const Divider(height: 28),
              Row(
                children: [
                  Icon(Icons.person_outline, color: scheme.primary),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(tr('about_developer'),
                        style: const TextStyle(fontWeight: FontWeight.w600)),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Icon(Icons.phone_outlined, color: scheme.primary),
                  const SizedBox(width: 10),
                  Text('${tr('about_contact')}: '),
                  const Text(_phone,
                      textDirection: TextDirection.ltr,
                      style: TextStyle(fontWeight: FontWeight.w700)),
                ],
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: FilledButton.tonalIcon(
                      icon: const Icon(Icons.call_outlined),
                      label: Text(tr('about_call')),
                      onPressed: () => launchUrl(Uri.parse('tel:$_phone')),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                          backgroundColor: const Color(0xFF25D366),
                          foregroundColor: Colors.white),
                      icon: const Icon(Icons.chat_outlined),
                      label: const Text('WhatsApp'),
                      onPressed: () => launchUrl(
                        Uri.parse('https://wa.me/966534227993'),
                        mode: LaunchMode.externalApplication,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
