// اختبارات تعمل على محاكي أندرويد في GitHub Actions:
// تجرّب كل أدوات PDF على ملفات حقيقية، وتفتح كل شاشات التطبيق.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart' show PdfPageFormat;
import 'package:pdf/widgets.dart' as pw;
import 'package:pdfrx/pdfrx.dart';

import 'package:pdf_scanner/l10n/i18n.dart';
import 'package:pdf_scanner/main.dart' as app;
import 'package:pdf_scanner/models/scan_page.dart';
import 'package:pdf_scanner/services/annotation_baker.dart';
import 'package:pdf_scanner/services/app_settings.dart';
import 'package:pdf_scanner/services/image_processor.dart';
import 'package:pdf_scanner/services/pdf_service.dart';
import 'package:pdf_scanner/services/pdf_tools.dart';
import 'package:pdf_scanner/services/recent_files.dart';
import 'package:pdf_scanner/services/sfx.dart';
import 'package:pdf_scanner/screens/pdf_reader_screen.dart';

Future<String> _makePdf(String name, int pages) async {
  final doc = pw.Document();
  for (var i = 1; i <= pages; i++) {
    doc.addPage(pw.Page(
      pageFormat: PdfPageFormat.a4,
      build: (_) => pw.Center(
        child: pw.Text('$name page $i', style: const pw.TextStyle(fontSize: 40)),
      ),
    ));
  }
  final dir = await getTemporaryDirectory();
  final f = File('${dir.path}/$name.pdf');
  await f.writeAsBytes(await doc.save());
  return f.path;
}

Future<int> _count(String path) => PdfTools.pageCount(path);

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  late String a, b;

  setUpAll(() async {
    await pdfrxFlutterInitialize();
    await AppSettings.instance.load();
    await I18n.load('ar');
    await RecentFiles.instance.load();
    a = await _makePdf('alpha', 3);
    b = await _makePdf('beta', 2);
  });

  test('merge', () async {
    final out = await PdfTools.merge([File(a), File(b)], 'merged test');
    expect(await _count(out.path), 5);
  });

  test('merge same file twice', () async {
    final out = await PdfTools.merge([File(a), File(a)], 'merged twice');
    expect(await _count(out.path), 6);
  });

  test('split each / ranges', () async {
    final each = await PdfTools.splitGroups(a, [[1], [2], [3]], 'alpha');
    expect(each.length, 3);
    final groups = PdfTools.parseRanges('1-2, 3', 3)!;
    final ranges = await PdfTools.splitGroups(a, groups, 'alpha r');
    expect(await _count(ranges.first.path), 2);
  });

  test('rotate / delete / organize', () async {
    final r = await PdfTools.rebuild(a, 'rot', (p) => [
          p[0].rotatedBy(PdfPageRotation.clockwise90),
          p[1],
          p[2],
        ]);
    expect(await _count(r.path), 3);
    final d = await PdfTools.rebuild(a, 'del', (p) => [p[0], p[2]]);
    expect(await _count(d.path), 2);
    final o = await PdfTools.rebuild(a, 'org', (p) => [p[2], p[1], p[0]]);
    expect(await _count(o.path), 3);
  });

  test('compress', () async {
    final c = await PdfTools.compress(a, CompressLevel.medium, 'cmp');
    expect(await _count(c.path), 3);
  });

  test('to images jpg/png', () async {
    final jpg = await PdfTools.toImages(File(b));
    expect(jpg.length, 2);
    final png = await PdfTools.toImages(File(b), png: true);
    expect(png.length, 2);
  });

  test('text / word', () async {
    final t = await PdfTools.extractText(a);
    expect(t.first.contains('alpha'), true);
    final w = await PdfTools.toWord(a, 'word test');
    expect(await w.length() > 100, true);
  });

  test('scan pipeline: render, bake, create pdf', () async {
    final jpg = await PdfTools.pageToJpg(await File(a).readAsBytes(), 0);
    final dir = await getTemporaryDirectory();
    final src = File('${dir.path}/src.jpg')..writeAsBytesSync(jpg);
    for (final f in PageFilter.values) {
      await ImageProcessor.render(src.path, filter: f, quarterTurns: 1, fineAngle: 3);
    }
    final base = await ImageProcessor.render(src.path, filter: PageFilter.autoColor);
    final baked = await AnnotationBaker.bake(base, [
      PageAnnotation(type: AnnotationType.text, text: 'مرحبا Test', x: 0.5, y: 0.5, size: 0.05),
    ]);
    final pdf = await PdfService.create([PdfPageInput(baked)], 'scan test');
    expect(await _count(pdf.path), 1);
    final id = await ImageProcessor.composeIdCard(src.path, src.path);
    expect(File(id).existsSync(), true);
  });

  test('signed page replace (sign flow)', () async {
    final doc = await PdfDocument.openFile(a);
    final jpg = await PdfTools.pageToJpg(await File(a).readAsBytes(), 1);
    final single = await PdfDocument.createFromJpegData(jpg,
        width: doc.pages[1].width, height: doc.pages[1].height, sourceName: 'sig');
    final pages = doc.pages.toList();
    pages[1] = single.pages.first;
    doc.pages = pages;
    final bytes = await doc.encodePdf();
    await doc.dispose();
    await single.dispose();
    expect(bytes.length > 100, true);
  });

  test('sounds', () async {
    Sfx.tap();
    Sfx.success();
    Sfx.shutter();
    await Future<void>.delayed(const Duration(milliseconds: 500));
  });

  testWidgets('open every tab and tool screen', (tester) async {
    await tester.pumpWidget(const app.MyApp());
    await tester.pumpAndSettle(const Duration(seconds: 2));

    final nav = find.byType(NavigationDestination);
    expect(nav, findsNWidgets(5));
    for (var i = 0; i < 5; i++) {
      await tester.tap(nav.at(i));
      await tester.pumpAndSettle(const Duration(seconds: 1));
    }

    // تبويب الأدوات: افتح كل أداة ثم ارجع
    await tester.tap(nav.at(2));
    await tester.pumpAndSettle();
    final tiles = find.byType(InkWell);
    final count = tiles.evaluate().length;
    for (var i = 0; i < count; i++) {
      final t = find.byType(InkWell).at(i);
      await tester.ensureVisible(t);
      await tester.tap(t);
      await tester.pumpAndSettle(const Duration(seconds: 1));
      final back = find.byType(BackButton);
      if (back.evaluate().isNotEmpty) {
        await tester.tap(back.first);
        await tester.pumpAndSettle(const Duration(seconds: 1));
      }
    }
  });

  testWidgets('reader opens a pdf', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Builder(builder: (context) {
        return const SizedBox();
      }),
    ));
    final nav = tester.state<NavigatorState>(find.byType(Navigator));
    // ignore: unawaited_futures
    nav.push(MaterialPageRoute(builder: (_) => PdfReaderScreen(path: a)));
    await tester.pumpAndSettle(const Duration(seconds: 3));
  });
}

