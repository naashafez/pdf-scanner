import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'documents_screen.dart';
import 'help_screen.dart';
import 'settings_screen.dart';
import 'home_screen.dart';

/// الهيكل الرئيسي: شريط تنقل سفلي بين أقسام التطبيق
class MainShell extends StatefulWidget {
  const MainShell({super.key});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  int _index = 0;
  int _filesVersion = 0;
  DateTime? _lastBackPress;

  void _goTo(int index) {
    setState(() {
      if (index == 1) _filesVersion++; // تحديث قائمة الملفات عند فتحها
      _index = index;
    });
  }

  /// زر الرجوع في الجوال: يعود للقسم الرئيسي، ثم يطلب ضغطة ثانية للخروج
  void _handleBack() {
    if (_index != 0) {
      _goTo(0);
      return;
    }
    final now = DateTime.now();
    if (_lastBackPress != null &&
        now.difference(_lastBackPress!) < const Duration(seconds: 2)) {
      SystemNavigator.pop(); // إغلاق التطبيق
      return;
    }
    _lastBackPress = now;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(
        content: Text('اضغط رجوع مرة أخرى للخروج'),
        duration: Duration(seconds: 2),
      ));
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
              HomeScreen(onOpenFiles: () => _goTo(1)),
              DocumentsScreen(
                key: ValueKey(_filesVersion),
                onStartScan: () => _goTo(0),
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
