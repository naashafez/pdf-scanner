import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'documents_screen.dart';
import 'help_screen.dart';
import 'home_screen.dart';
import 'settings_screen.dart';

/// الهيكل الرئيسي: شريط تنقل سفلي بين أقسام التطبيق
class MainShell extends StatefulWidget {
  const MainShell({super.key});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  final _homeKey = GlobalKey<HomeScreenState>();
  int _index = 0;
  int _filesVersion = 0;
  bool _askingExit = false;

  void _goTo(int index) {
    // الضغط على "المسح" وأنت فيه يعيدك للشاشة الرئيسية
    if (index == 0 && _index == 0) {
      _homeKey.currentState?.handleBack();
      return;
    }
    setState(() {
      if (index == 1) _filesVersion++; // تحديث قائمة الملفات عند فتحها
      _index = index;
    });
  }

  /// زر/سحب الرجوع في الجوال:
  /// قسم آخر ← المسح، المستند ← الشاشة الرئيسية، الرئيسية ← سؤال قبل الخروج
  Future<void> _handleBack() async {
    if (_index != 0) {
      setState(() => _index = 0);
      return;
    }
    if (_homeKey.currentState?.handleBack() ?? false) return;
    if (_askingExit) return;

    _askingExit = true;
    final exit = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('الخروج من التطبيق؟'),
        content: const Text('صفحاتك محفوظة وستجدها عند العودة.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('البقاء')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('خروج')),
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
            HomeScreen(key: _homeKey, onOpenFiles: () => _goTo(1)),
            DocumentsScreen(
              key: ValueKey(_filesVersion),
              onStartScan: () => setState(() => _index = 0),
            ),
            const SettingsScreen(),
            const HelpScreen(),
          ],
        ),
        bottomNavigationBar: NavigationBar(
          selectedIndex: _index,
          onDestinationSelected: _goTo,
          destinations: const [
            NavigationDestination(
              icon: Icon(Icons.document_scanner_outlined),
              selectedIcon: Icon(Icons.document_scanner),
              label: 'المسح',
            ),
            NavigationDestination(
              icon: Icon(Icons.folder_outlined),
              selectedIcon: Icon(Icons.folder),
              label: 'ملفاتي',
            ),
            NavigationDestination(
              icon: Icon(Icons.settings_outlined),
              selectedIcon: Icon(Icons.settings),
              label: 'الإعدادات',
            ),
            NavigationDestination(
              icon: Icon(Icons.help_outline),
              selectedIcon: Icon(Icons.help),
              label: 'المساعدة',
            ),
          ],
        ),
      ),
    );
  }
}
