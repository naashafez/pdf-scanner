// يضبط إعدادات أندرويد وآيفون بعد تشغيل `flutter create .`
// التشغيل:  dart run tool/setup_platforms.dart
import 'dart:io';

const appName = 'ماسح PDF';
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
        RegExp(r'android:label="[^"]*"'), 'android:label="$appName"');
    manifest.writeAsStringSync(s);
  }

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
