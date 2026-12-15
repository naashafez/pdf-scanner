import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:share_plus/share_plus.dart';

import '../services/app_settings.dart';
import 'documents_screen.dart';
import '../services/sfx.dart';
import '../tools/tools_screen.dart';
import 'home_screen.dart';
import 'reader_home_screen.dart';
import 'settings_screen.dart';
import '../l10n/i18n.dart';

/// الهيكل الرئيسي: شريط تنقل سفلي بين أقسام التطبيق
class MainShell extends StatefulWidget {
  const MainShell({super.key});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  final _homeKey = GlobalKey<HomeScreenState>();
  late int _index = AppSettings.instance.currentTab;
  int _filesVersion = 0;
  bool _askingExit = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await _checkLastCrash();
      _diag.setMethodCallHandler((call) async {
        if (call.method == 'launchAction' && call.arguments is String) {
          _runAction(call.arguments as String);
        }
      });
      try {
        final a = await _diag.invokeMethod<String>('launchAction');
        if (a != null) _runAction(a);
      } catch (_) {}
    });
  }

  static const _diag = MethodChannel('pdf_scanner/diag');

  /// اختصارات أيقونة التطبيق
  void _runAction(String action) {
    if (!mounted) return;
    Navigator.of(context).popUntil((r) => r.isFirst);
    switch (action) {
      case 'scan':
        setState(() => _index = AppSettings.instance.currentTab = 0);
        _homeKey.currentState?.scanNow();
      case 'open':
        setState(() => _index = AppSettings.instance.currentTab = 1);
        ReaderHomeScreen.pickAndOpen(context);
      case 'tools':
        setState(() => _index = AppSettings.instance.currentTab = 2);
    }
  }

  /// إذا أُغلق التطبيق بشكل مفاجئ في المرة السابقة نعرض التفاصيل لإرسالها للمطور
  Future<void> _checkLastCrash() async {
    String? report;
    try {
      report = await const MethodChannel('pdf_scanner/diag')
          .invokeMethod<String>('lastCrash');
    } catch (_) {}
    if (report == null || report.trim().isEmpty || !mounted) return;
    final text = report;
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: const Icon(Icons.bug_report_outlined, size: 36),
        title: Text(tr('crash_title')),
        content: Text(tr('crash_body')),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: Text(tr('error_dialog_3'))),
          FilledButton.icon(
            icon: const Icon(Icons.share),
            label: Text(tr('crash_send')),
            onPressed: () {
              Navigator.pop(ctx);
              Share.share('PDF Studio crash report\n\n$text');
            },
          ),
        ],
      ),
    );
  }

  void _goTo(int index) {
    // الضغط على "المسح" وأنت فيه يعيدك للشاشة الرئيسية
    if (index == 0 && _index == 0) {
      _homeKey.currentState?.handleBack();
      return;
    }
    Sfx.tap();
    setState(() {
      if (index == 3) _filesVersion++; // تحديث قائمة الملفات عند فتحها
      _index = index;
      AppSettings.instance.currentTab = index;
    });
  }

  /// زر/سحب الرجوع في الجوال:
  /// قسم آخر ← المسح، المستند ← الشاشة الرئيسية، الرئيسية ← سؤال قبل الخروج
  Future<void> _handleBack() async {
    if (_index != 0) {
      setState(() => _index = AppSettings.instance.currentTab = 0);
      return;
    }
    if (_homeKey.currentState?.handleBack() ?? false) return;
    if (_askingExit) return;

    _askingExit = true;
    final exit = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('main_shell_1')),
        content: Text(tr('main_shell_2')),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(tr('main_shell_3'))),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(tr('main_shell_4'))),
        ],
      ),
    );
    _askingExit = false;
    if (exit == true) SystemNavigator.pop();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _handleBack();
      },
      child: Scaffold(
        body: IndexedStack(
          index: _index,
          children: [
            HomeScreen(key: _homeKey, onOpenFiles: () => _goTo(3)),
            ReaderHomeScreen(),
            ToolsScreen(),
            DocumentsScreen(
              key: ValueKey(_filesVersion),
              onStartScan: () =>
                  setState(() => _index = AppSettings.instance.currentTab = 0),
            ),
            SettingsScreen(),
          ],
        ),
        bottomNavigationBar: NavigationBar(
          selectedIndex: _index,
          onDestinationSelected: _goTo,
          destinations: [
            NavigationDestination(
              icon: Icon(Icons.document_scanner_outlined),
              selectedIcon: Icon(Icons.document_scanner),
              label: tr('main_shell_5'),
            ),
            NavigationDestination(
              icon: Icon(Icons.chrome_reader_mode_outlined),
              selectedIcon: Icon(Icons.chrome_reader_mode),
              label: tr('main_shell_6'),
            ),
            NavigationDestination(
              icon: Icon(Icons.handyman_outlined),
              selectedIcon: Icon(Icons.handyman),
              label: tr('tools_tab'),
            ),
            NavigationDestination(
              icon: Icon(Icons.folder_outlined),
              selectedIcon: Icon(Icons.folder),
              label: tr('documents_15'),
            ),
            NavigationDestination(
              icon: Icon(Icons.settings_outlined),
              selectedIcon: Icon(Icons.settings),
              label: tr('main_shell_7'),
            ),
          ],
        ),
      ),
    );
  }
}
