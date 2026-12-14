import 'package:flutter_test/flutter_test.dart';
import 'package:pdf_scanner/services/pdf_service.dart';

void main() {
  test('safeName removes illegal characters', () {
    expect(PdfService.safeName('a/b:c'), 'abc');
    expect(PdfService.safeName('   '), 'مستند');
  });
}
