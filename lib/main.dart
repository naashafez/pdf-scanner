import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:pdfrx/pdfrx.dart';

import 'l10n/i18n.dart';
import 'screens/main_shell.dart';
import 'screens/onboarding_screen.dart';
import 'screens/pdf_reader_screen.dart';
import 'services/app_settings.dart';
import 'services/recent_files.dart';
import 'theme.dart';

/// مفتاح التنقل العام
final navigatorKey = GlobalKey<NavigatorState>();

Future<void> _init() async {
  WidgetsFlutterBinding.ensureInitialized();
  await pdfrxFlutterInitialize();
  await AppSettings.instance.load();
  await I18n.load(I18n.resolve(AppSettings.instance.languageCode));
  await RecentFiles.instance.load();
}

/// التطبيق الكامل
Future<void> main() async {
  await _init();
  runApp(const MyApp());
}

/// العارض المستقل: يعمل عند فتح ملف PDF من تطبيق آخر (واتساب، الملفات…)
/// في نافذة خاصة به، دون تحميل باقي أقسام التطبيق.
@pragma('vm:entry-point')
Future<void> viewerMain() async {
  await _init();
  runApp(const ViewerApp());
}

List<LocalizationsDelegate<dynamic>> get _delegates => const [
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ];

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
        localizationsDelegates: _delegates,
        themeMode: settings.themeMode,
        theme: buildAppTheme(Brightness.light),
        darkTheme: buildAppTheme(Brightness.dark),
        // إعادة بناء الواجهة كاملة عند تغيير اللغة
        home: settings.onboarded
            ? MainShell(key: ValueKey(I18n.code))
            : OnboardingScreen(onDone: settings.finishOnboarding),
      ),
    );
  }
}

class ViewerApp extends StatelessWidget {
  const ViewerApp({super.key});

  @override
  Widget build(BuildContext context) {
    final settings = AppSettings.instance;
    return MaterialApp(
      title: tr('reader_home_1'),
      debugShowCheckedModeBanner: false,
      locale: Locale(I18n.code),
      supportedLocales: [for (final c in kLanguages.keys) Locale(c)],
      localizationsDelegates: _delegates,
      themeMode: settings.themeMode,
      theme: buildAppTheme(Brightness.light),
      darkTheme: buildAppTheme(Brightness.dark),
      home: const _ViewerHome(),
    );
  }
}

class _ViewerHome extends StatefulWidget {
  const _ViewerHome();

  @override
  State<_ViewerHome> createState() => _ViewerHomeState();
}

class _ViewerHomeState extends State<_ViewerHome> {
  static const _channel = MethodChannel('pdf_scanner/open_file');
  String? _path;
  bool _loading = true;
  int _version = 0;

  @override
  void initState() {
    super.initState();
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'openFile' && call.arguments is String) {
        await _show(call.arguments as String);
      }
    });
    _channel.invokeMethod<String>('getInitialFile').then((p) {
      if (p != null) {
        _show(p);
      } else if (mounted) {
        setState(() => _loading = false);
      }
    }).catchError((_) {
      if (mounted) setState(() => _loading = false);
    });
  }

  Future<void> _show(String temp) async {
    final path = await RecentFiles.keepCopy(temp);
    if (!mounted) return;
    // ملف جديد يستبدل المعروض حالياً
    Navigator.of(context).popUntil((r) => r.isFirst);
    setState(() {
      _path = path;
      _loading = false;
      _version++;
    });
  }

  @override
  Widget build(BuildContext context) {
    final path = _path;
    if (path != null) {
      return PdfReaderScreen(
        key: ValueKey('$path#$_version'),
        path: path,
        standalone: true,
      );
    }
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.close),
          onPressed: () => SystemNavigator.pop(),
        ),
        title: Text(tr('reader_home_1')),
      ),
      body: Center(
        child: _loading
            ? const CircularProgressIndicator()
            : Text(tr('pdf_reader_17')),
      ),
    );
  }
}
