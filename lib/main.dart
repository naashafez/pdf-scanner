import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'package:pdfrx/pdfrx.dart';

import 'screens/main_shell.dart';
import 'services/app_settings.dart';
import 'services/open_file_service.dart';
import 'services/recent_files.dart';
import 'l10n/i18n.dart';

/// مفتاح التنقل العام (لفتح ملفات PDF القادمة من تطبيقات أخرى)
final navigatorKey = GlobalKey<NavigatorState>();

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await pdfrxFlutterInitialize();
  await AppSettings.instance.load();
  await I18n.load(I18n.resolve(AppSettings.instance.languageCode));
  await RecentFiles.instance.load();
  runApp(MyApp());
  WidgetsBinding.instance.addPostFrameCallback((_) {
    OpenFileService.init(navigatorKey);
  });
}

/// لون التطبيق الرئيسي — غيّره كما تحب
const Color kSeedColor = Color(0xFF0F766E);

ThemeData _buildTheme(Brightness brightness) {
  final scheme =
      ColorScheme.fromSeed(seedColor: kSeedColor, brightness: brightness);
  final radius = BorderRadius.circular(16);
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: scheme.surface,
    appBarTheme: AppBarTheme(
      centerTitle: true,
      backgroundColor: scheme.surface,
      surfaceTintColor: Colors.transparent,
      titleTextStyle: TextStyle(
        fontSize: 20,
        fontWeight: FontWeight.w700,
        color: scheme.onSurface,
      ),
    ),
    cardTheme: CardThemeData(
      elevation: 0,
      color: scheme.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: radius,
        side: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.5)),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        shape: RoundedRectangleBorder(borderRadius: radius),
        textStyle: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        shape: RoundedRectangleBorder(borderRadius: radius),
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      height: 68,
      indicatorColor: scheme.primaryContainer,
      labelTextStyle: WidgetStatePropertyAll(
        TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: scheme.onSurface),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    ),
    dialogTheme: DialogThemeData(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
    ),
  );
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    final settings = AppSettings.instance;
    return ListenableBuilder(
      listenable: settings,
      builder: (context, _) => MaterialApp(
        title: tr('main_1'),
        navigatorKey: navigatorKey,
        debugShowCheckedModeBanner: false,
        locale: Locale(I18n.code),
        supportedLocales: [for (final c in kLanguages.keys) Locale(c)],
        localizationsDelegates: [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        themeMode: settings.themeMode,
        theme: _buildTheme(Brightness.light),
        darkTheme: _buildTheme(Brightness.dark),
        // إعادة بناء الواجهة كاملة عند تغيير اللغة
        home: MainShell(key: ValueKey(I18n.code)),
      ),
    );
  }
}
