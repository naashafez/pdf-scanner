// يضبط إعدادات أندرويد وآيفون بعد تشغيل `flutter create .`
// التشغيل:  dart run tool/setup_platforms.dart
import 'dart:convert';
import 'dart:io';

const appName = 'PDF Studio';
const androidMinSdk = 24;
const iosMinVersion = '15.5';

Future<void> main() async {
  _android();
  _ios();
  await _downloadOcrLanguages();
  stdout.writeln('✓ تم ضبط إعدادات أندرويد وآيفون');
}

/// تنزيل ملفات اللغة العربية والإنجليزية لمحرك Tesseract (مرة واحدة فقط)
Future<void> _downloadOcrLanguages() async {
  final dir = Directory('assets/tessdata');
  if (!dir.existsSync()) dir.createSync(recursive: true);
  final client = HttpClient();
  try {
    for (final lang in ['ara', 'eng']) {
      final file = File('assets/tessdata/$lang.traineddata');
      if (file.existsSync() && file.lengthSync() > 100000) continue;
      stdout.writeln('تنزيل ملف اللغة: $lang ...');
      final url = Uri.parse(
          'https://github.com/tesseract-ocr/tessdata_fast/raw/main/$lang.traineddata');
      final request = await client.getUrl(url);
      final response = await request.close();
      if (response.statusCode != 200) {
        throw HttpException('فشل التنزيل ($lang): ${response.statusCode}');
      }
      await response.pipe(file.openWrite());
      if (file.lengthSync() < 100000) {
        throw HttpException('ملف اللغة $lang غير صالح');
      }
    }
  } finally {
    client.close();
  }
}

void _android() {
  final manifest = File('android/app/src/main/AndroidManifest.xml');
  if (manifest.existsSync()) {
    var s = manifest.readAsStringSync();
    if (!s.contains('android.permission.CAMERA')) {
      s = s.replaceFirstMapped(
        RegExp(r'<manifest[^>]*>'),
        (m) =>
            '${m[0]}\n    <uses-permission android:name="android.permission.CAMERA" />',
      );
    }
    s = s.replaceFirst(
        RegExp(r'android:label="[^"]*"'), 'android:label="@string/app_name"');
    manifest.writeAsStringSync(s);
  }

  // فتح ملفات PDF من تطبيقات أخرى ("فتح باستخدام" و"مشاركة")
  if (manifest.existsSync()) {
    var m = manifest.readAsStringSync();
    if (!m.contains('application/pdf')) {
      const viewer = '''
        <!-- عارض PDF مستقل: يفتح في نافذة خاصة عند فتح ملف من تطبيق آخر -->
        <activity
            android:name=".ViewerActivity"
            android:exported="true"
            android:label="@string/viewer_name"
            android:launchMode="singleTask"
            android:taskAffinity="com.hawi.pdf_scanner.viewer"
            android:theme="@style/LaunchTheme"
            android:configChanges="orientation|keyboardHidden|keyboard|screenSize|smallestScreenSize|locale|layoutDirection|fontScale|screenLayout|density|uiMode"
            android:hardwareAccelerated="true"
            android:windowSoftInputMode="adjustResize">
            <meta-data
                android:name="io.flutter.embedding.android.NormalTheme"
                android:resource="@style/NormalTheme" />
            <intent-filter>
                <action android:name="android.intent.action.VIEW" />
                <category android:name="android.intent.category.DEFAULT" />
                <category android:name="android.intent.category.BROWSABLE" />
                <data android:scheme="content" />
                <data android:scheme="file" />
                <data android:mimeType="application/pdf" />
            </intent-filter>
            <intent-filter>
                <action android:name="android.intent.action.SEND" />
                <category android:name="android.intent.category.DEFAULT" />
                <data android:mimeType="application/pdf" />
            </intent-filter>
        </activity>
''';
      m = m.replaceFirst('</application>', '$viewer    </application>');
    }
    // للسماح بفتح الروابط داخل ملفات PDF (Android 11+)
    if (!m.contains('android.intent.action.VIEW" />\n            <data android:scheme="https"')) {
      m = m.replaceFirst('</manifest>', '''    <queries>
        <intent>
            <action android:name="android.intent.action.VIEW" />
            <data android:scheme="https" />
        </intent>
        <intent>
            <action android:name="android.intent.action.DIAL" />
            <data android:scheme="tel" />
        </intent>
    </queries>
</manifest>''');
    }
    if (!m.contains('android.app.shortcuts')) {
      final i = m.indexOf('</activity>');
      if (i != -1) {
        m = m.substring(0, i) +
            '    <meta-data android:name="android.app.shortcuts" android:resource="@xml/shortcuts" />\n        ' +
            m.substring(i);
      }
    }
    manifest.writeAsStringSync(m);
  }
  _writeShortcuts();
  _writeMainActivity();
  _writeAppNames();

  // قواعد R8 لنسخة الإصدار (تمنع أخطاء ML Kit وتحمي مكتبة Tesseract)
  if (Directory('android/app').existsSync()) {
    File('android/app/proguard-rules.pro').writeAsStringSync('''
-dontwarn com.google.mlkit.vision.text.chinese.**
-dontwarn com.google.mlkit.vision.text.devanagari.**
-dontwarn com.google.mlkit.vision.text.japanese.**
-dontwarn com.google.mlkit.vision.text.korean.**
-keep class com.googlecode.tesseract.android.** { *; }
-keep class com.googlecode.leptonica.android.** { *; }
''');
  }

  for (final path in [
    'android/app/build.gradle.kts',
    'android/app/build.gradle',
  ]) {
    final f = File(path);
    if (!f.existsSync()) continue;
    var s = f.readAsStringSync();
    // إيقاف تصغير/تشفير الكود (R8) في نسخة الإصدار: يسبب أعطالاً في الماسح
    if (!s.contains('isMinifyEnabled') && !s.contains('minifyEnabled')) {
      s = s.replaceFirstMapped(
        RegExp(r'signingConfig\s*=\s*signingConfigs[^\n]*'),
        (m) => path.endsWith('.kts')
            ? '${m[0]}\n            isMinifyEnabled = false\n            isShrinkResources = false'
            : '${m[0]}\n            minifyEnabled false\n            shrinkResources false',
      );
    }
    s = s
        .replaceAll(RegExp(r'minSdk\s*=\s*[^\n]+'), 'minSdk = $androidMinSdk')
        .replaceAll(
            RegExp(r'minSdkVersion\s+[^\n]+'), 'minSdkVersion $androidMinSdk');
    f.writeAsStringSync(s);
  }
}

void _ios() {
  final plist = File('ios/Runner/Info.plist');
  if (plist.existsSync()) {
    var s = plist.readAsStringSync();
    final additions = StringBuffer();
    if (!s.contains('NSCameraUsageDescription')) {
      additions.write(
          '\t<key>NSCameraUsageDescription</key>\n\t<string>يحتاج التطبيق الكاميرا لمسح المستندات</string>\n');
    }
    if (!s.contains('NSPhotoLibraryUsageDescription')) {
      additions.write(
          '\t<key>NSPhotoLibraryUsageDescription</key>\n\t<string>يحتاج التطبيق الوصول للصور لاستيراد المستندات</string>\n');
    }
    if (additions.isNotEmpty) {
      final i = s.lastIndexOf('</dict>');
      s = s.substring(0, i) + additions.toString() + s.substring(i);
    }
    s = s.replaceFirstMapped(
      RegExp(r'(<key>CFBundleDisplayName</key>\s*<string>)[^<]*(</string>)'),
      (m) => '${m[1]}$appName${m[2]}',
    );
    plist.writeAsStringSync(s);
  }

  final pbx = File('ios/Runner.xcodeproj/project.pbxproj');
  if (pbx.existsSync()) {
    pbx.writeAsStringSync(pbx.readAsStringSync().replaceAll(
        RegExp(r'IPHONEOS_DEPLOYMENT_TARGET = [0-9.]+;'),
        'IPHONEOS_DEPLOYMENT_TARGET = $iosMinVersion;'));
  }

  final appInfo = File('ios/Flutter/AppFrameworkInfo.plist');
  if (appInfo.existsSync()) {
    appInfo.writeAsStringSync(appInfo.readAsStringSync().replaceFirstMapped(
          RegExp(r'(<key>MinimumOSVersion</key>\s*<string>)[^<]*(</string>)'),
          (m) => '${m[1]}$iosMinVersion${m[2]}',
        ));
  }

  if (!Directory('ios').existsSync()) return;
  final podfile = File('ios/Podfile');
  if (podfile.existsSync()) {
    podfile.writeAsStringSync(podfile.readAsStringSync().replaceFirst(
        RegExp(r"#?\s*platform :ios, '[0-9.]+'"),
        "platform :ios, '$iosMinVersion'"));
  } else {
    final hasTests = Directory('ios/RunnerTests').existsSync();
    podfile.writeAsStringSync(_podfileTemplate(hasTests));
  }
}

String _podfileTemplate(bool hasTests) => '''
platform :ios, '$iosMinVersion'

# CocoaPods analytics sends network stats synchronously affecting flutter build latency.
ENV['COCOAPODS_DISABLE_STATS'] = 'true'

project 'Runner', {
  'Debug' => :debug,
  'Profile' => :release,
  'Release' => :release,
}

def flutter_root
  generated_xcode_build_settings_path = File.expand_path(File.join('..', 'Flutter', 'Generated.xcconfig'), __FILE__)
  unless File.exist?(generated_xcode_build_settings_path)
    raise "#{generated_xcode_build_settings_path} must exist. If you're running pod install manually, make sure flutter pub get is executed first"
  end

  File.foreach(generated_xcode_build_settings_path) do |line|
    matches = line.match(/FLUTTER_ROOT\\=(.*)/)
    return matches[1].strip if matches
  end
  raise "FLUTTER_ROOT not found in #{generated_xcode_build_settings_path}. Try deleting Generated.xcconfig, then run flutter pub get"
end

require File.expand_path(File.join('packages', 'flutter_tools', 'bin', 'podhelper'), flutter_root)

flutter_ios_podfile_setup

target 'Runner' do
  use_frameworks!

  flutter_install_all_ios_pods File.dirname(File.realpath(__FILE__))
${hasTests ? "  target 'RunnerTests' do\n    inherit! :search_paths\n  end\n" : ''}end

post_install do |installer|
  installer.pods_project.targets.each do |target|
    flutter_additional_ios_build_settings(target)
    target.build_configurations.each do |config|
      config.build_settings['IPHONEOS_DEPLOYMENT_TARGET'] = '$iosMinVersion'
    end
  end
end
''';

/// MainActivity يستقبل ملفات PDF من التطبيقات الأخرى ويمررها إلى Flutter
void _writeMainActivity() {
  final root = Directory('android/app/src/main/kotlin');
  if (!root.existsSync()) return;
  final files = root
      .listSync(recursive: true)
      .whereType<File>()
      .where((f) => f.path.endsWith('MainActivity.kt'))
      .toList();
  if (files.isEmpty) return;
  final file = files.first;
  final viewerFile = File('${file.parent.path}/ViewerActivity.kt');
  final pkg = RegExp(r'^package\s+([\w.]+)', multiLine: true)
          .firstMatch(file.readAsStringSync())
          ?.group(1) ??
      'com.hawi.pdf_scanner';
  file.writeAsStringSync('package $pkg\n' + r'''
import android.app.ActivityManager
import android.app.ApplicationExitInfo
import android.os.Build
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity : FlutterActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        // حفظ أخطاء Java/Kotlin قبل إغلاق التطبيق
        val previous = Thread.getDefaultUncaughtExceptionHandler()
        Thread.setDefaultUncaughtExceptionHandler { thread, error ->
            try {
                File(filesDir, "crash_java.txt").writeText(android.util.Log.getStackTraceString(error))
            } catch (e: Exception) {
            }
            previous?.uncaughtException(thread, error)
        }
        super.onCreate(savedInstanceState)
    }

    private var channel: MethodChannel? = null
    private var pendingAction: String? = null
    private var saveResult: MethodChannel.Result? = null
    private var savePath: String? = null

    private fun actionOf(intent: android.content.Intent?): String? {
        val a = intent?.action ?: return null
        return if (a.startsWith("com.hawi.pdf_scanner.")) a.substringAfterLast('.') else null
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        pendingAction = actionOf(intent)
        channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "pdf_scanner/diag")
        channel?.setMethodCallHandler { call, result ->
            when (call.method) {
                "lastCrash" -> result.success(lastCrash())
                "launchAction" -> {
                    result.success(pendingAction)
                    pendingAction = null
                }
                "saveToDevice" -> {
                    val path = call.argument<String>("path")
                    val name = call.argument<String>("name")
                    val mime = call.argument<String>("mime") ?: "application/octet-stream"
                    if (path == null || name == null) {
                        result.success(false)
                    } else {
                        saveResult?.success(false)
                        saveResult = result
                        savePath = path
                        val i = android.content.Intent(android.content.Intent.ACTION_CREATE_DOCUMENT)
                        i.addCategory(android.content.Intent.CATEGORY_OPENABLE)
                        i.type = mime
                        i.putExtra(android.content.Intent.EXTRA_TITLE, name)
                        try {
                            startActivityForResult(i, 4711)
                        } catch (e: Exception) {
                            saveResult = null
                            result.success(false)
                        }
                    }
                }
                else -> result.notImplemented()
            }
        }
    }

    override fun onNewIntent(intent: android.content.Intent) {
        super.onNewIntent(intent)
        val a = actionOf(intent) ?: return
        channel?.invokeMethod("launchAction", a)
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: android.content.Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != 4711) return
        val r = saveResult ?: return
        saveResult = null
        val uri = data?.data
        val path = savePath
        if (resultCode != RESULT_OK || uri == null || path == null) {
            r.success(false)
            return
        }
        try {
            contentResolver.openOutputStream(uri)?.use { out ->
                File(path).inputStream().use { it.copyTo(out) }
            }
            r.success(true)
        } catch (e: Exception) {
            r.success(false)
        }
    }

    private fun lastCrash(): String? {
        val sb = StringBuilder()
        try {
            val f = File(filesDir, "crash_java.txt")
            if (f.exists()) {
                sb.append(f.readText().take(4000)).append("\n")
                f.delete()
            }
        } catch (e: Exception) {
        }
        if (Build.VERSION.SDK_INT >= 30) {
            try {
                val am = getSystemService(ACTIVITY_SERVICE) as ActivityManager
                val prefs = getSharedPreferences("diag", MODE_PRIVATE)
                val seen = prefs.getLong("seen", 0L)
                val info = am.getHistoricalProcessExitReasons(packageName, 0, 5).firstOrNull {
                    (it.reason == ApplicationExitInfo.REASON_CRASH ||
                        it.reason == ApplicationExitInfo.REASON_CRASH_NATIVE ||
                        it.reason == ApplicationExitInfo.REASON_ANR) && it.timestamp > seen
                }
                if (info != null) {
                    prefs.edit().putLong("seen", info.timestamp).apply()
                    sb.append("exit reason=").append(info.reason)
                        .append(" status=").append(info.status)
                        .append(" desc=").append(info.description ?: "").append("\n")
                    info.traceInputStream?.use { stream ->
                        val raw = stream.readBytes()
                        // التقرير الأصلي ثنائي؛ نستخرج النصوص المقروءة فقط
                        val text = StringBuilder()
                        val run = StringBuilder()
                        for (b in raw) {
                            val c = b.toInt() and 0xFF
                            if (c in 32..126) {
                                run.append(c.toChar())
                            } else {
                                if (run.length >= 5) text.append(run).append('\n')
                                run.setLength(0)
                            }
                            if (text.length > 6000) break
                        }
                        sb.append(text)
                    }
                }
            } catch (e: Exception) {
            }
        }
        return if (sb.isBlank()) null else sb.toString()
    }
}
''');
  viewerFile.writeAsStringSync('''
package $pkg

import android.content.Intent
import android.net.Uri
import android.os.Build
import android.provider.OpenableColumns
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

class ViewerActivity : FlutterActivity() {
    override fun getDartEntrypointFunctionName(): String = "viewerMain"

    private var channel: MethodChannel? = null
    private var pendingPath: String? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "pdf_scanner/open_file")
        channel?.setMethodCallHandler { call, result ->
            if (call.method == "getInitialFile") {
                result.success(pendingPath)
                pendingPath = null
            } else {
                result.notImplemented()
            }
        }
        pendingPath = copyFromIntent(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        val path = copyFromIntent(intent) ?: return
        channel?.invokeMethod("openFile", path)
    }

    private fun uriFrom(intent: Intent?): Uri? {
        if (intent == null) return null
        return when (intent.action) {
            Intent.ACTION_VIEW -> intent.data
            Intent.ACTION_SEND ->
                if (Build.VERSION.SDK_INT >= 33) {
                    intent.getParcelableExtra(Intent.EXTRA_STREAM, Uri::class.java)
                } else {
                    @Suppress("DEPRECATION")
                    intent.getParcelableExtra<Uri>(Intent.EXTRA_STREAM)
                }
            else -> null
        }
    }

    private fun copyFromIntent(intent: Intent?): String? {
        val uri = uriFrom(intent) ?: return null
        return try {
            var name = displayName(uri) ?: "document.pdf"
            name = name.map { if (it in "/:*?<>|") '_' else it }.joinToString("")
            if (!name.lowercase().endsWith(".pdf")) name += ".pdf"
            val dir = File(cacheDir, "incoming")
            dir.mkdirs()
            val out = File(dir, name)
            val input = contentResolver.openInputStream(uri) ?: return null
            input.use { inp -> out.outputStream().use { outp -> inp.copyTo(outp) } }
            out.absolutePath
        } catch (e: Exception) {
            null
        }
    }

    private fun displayName(uri: Uri): String? {
        if (uri.scheme == "file") return uri.lastPathSegment
        return try {
            contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)?.use { c ->
                if (c.moveToFirst()) c.getString(0) else null
            }
        } catch (e: Exception) {
            null
        }
    }
}
''');
}

/// اسم التطبيق بلغة الجهاز (من ملفات الترجمة)
void _writeAppNames() {
  final res = Directory('android/app/src/main/res');
  if (!res.existsSync()) return;
  for (final f in Directory('assets/i18n').listSync().whereType<File>()) {
    if (!f.path.endsWith('.json')) continue;
    final code = f.uri.pathSegments.last.replaceAll('.json', '');
    final map = jsonDecode(f.readAsStringSync()) as Map<String, dynamic>;
    String esc(Object? v) => (v ?? 'PDF Studio')
        .toString()
        .replaceAll('&', '&amp;')
        .replaceAll('<', '&lt;')
        .replaceAll("'", r"\'");
    final name = esc(map['app_name']);
    final viewerName = esc(map['reader_home_1']);
    final scScan = esc(map['sc_scan']);
    final scOpen = esc(map['sc_open']);
    final scTools = esc(map['sc_tools']);
    final dirs = [if (code == 'en') 'values', 'values-$code'];
    for (final d in dirs) {
      final dir = Directory('${res.path}/$d')..createSync(recursive: true);
      File('${dir.path}/strings.xml').writeAsStringSync(
          '<?xml version="1.0" encoding="utf-8"?>\n<resources>\n    <string name="app_name">$name</string>\n    <string name="viewer_name">$viewerName</string>\n    <string name="shortcut_scan">$scScan</string>\n    <string name="shortcut_open">$scOpen</string>\n    <string name="shortcut_tools">$scTools</string>\n</resources>\n');
    }
  }
}

/// اختصارات تظهر عند الضغط المطوّل على أيقونة التطبيق
void _writeShortcuts() {
  if (!Directory('android/app/src/main/res').existsSync()) return;
  final dir = Directory('android/app/src/main/res/xml')..createSync(recursive: true);
  String item(String id) => '''
    <shortcut
        android:shortcutId="$id"
        android:enabled="true"
        android:icon="@mipmap/ic_launcher"
        android:shortcutShortLabel="@string/shortcut_$id">
        <intent
            android:action="com.hawi.pdf_scanner.$id"
            android:targetPackage="com.hawi.pdf_scanner"
            android:targetClass="com.hawi.pdf_scanner.MainActivity" />
    </shortcut>''';
  File('${dir.path}/shortcuts.xml').writeAsStringSync('''<?xml version="1.0" encoding="utf-8"?>
<shortcuts xmlns:android="http://schemas.android.com/apk/res/android">
${item('scan')}
${item('open')}
${item('tools')}
</shortcuts>
''');
}
