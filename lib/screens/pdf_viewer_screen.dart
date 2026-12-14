import 'dart:io';

import 'package:flutter/material.dart';
import 'package:printing/printing.dart';

import 'home_screen.dart' show sharePdf;

/// عرض ملف PDF داخل التطبيق مع الطباعة والمشاركة
class PdfViewerScreen extends StatelessWidget {
  const PdfViewerScreen({super.key, required this.file});
  final File file;

  String get _name => file.path.split('/').last;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leading: const BackButton(),
        title: Text(_name, overflow: TextOverflow.ellipsis),
        actions: [
          IconButton(
            tooltip: 'طباعة',
            icon: const Icon(Icons.print_outlined),
            onPressed: () async {
              final bytes = await file.readAsBytes();
              await Printing.layoutPdf(onLayout: (_) => bytes, name: _name);
            },
          ),
          Builder(
            builder: (btnCtx) => IconButton(
              tooltip: 'مشاركة',
              icon: const Icon(Icons.share),
              onPressed: () => sharePdf(btnCtx, file),
            ),
          ),
        ],
      ),
      body: FutureBuilder(
        future: file.readAsBytes(),
        builder: (context, snap) {
          if (!snap.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final bytes = snap.data!;
          return PdfPreview(
            build: (_) => bytes,
            useActions: false,
            canChangeOrientation: false,
            canChangePageFormat: false,
            canDebug: false,
            maxPageWidth: 900,
            pdfFileName: _name,
          );
        },
      ),
    );
  }
}
