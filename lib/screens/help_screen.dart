import 'package:flutter/material.dart';

/// قسم المساعدة: شرح مختصر لاستخدام التطبيق
class HelpScreen extends StatelessWidget {
  const HelpScreen({super.key});

  static const _tips = [
    (
      Icons.document_scanner_outlined,
      'المسح بالكاميرا',
      'اضغط "مسح بالكاميرا" ووجّه الجوال نحو الورقة. يحدد التطبيق الحواف ويصحح الزاوية تلقائياً، ويمكنك تصوير عدة صفحات متتالية.'
    ),
    (
      Icons.photo_library_outlined,
      'من المعرض',
      'زر الصورة بجانب زر المسح يتيح لك إضافة صور موجودة في جوالك.'
    ),
    (
      Icons.tune,
      'تعديل الصفحة',
      'اضغط على أي صفحة لتغيير الألوان (تحسين تلقائي، رمادي، أبيض وأسود)، أو تدويرها، أو تصحيح ميلها بالشريط.'
    ),
    (
      Icons.drag_handle,
      'ترتيب الصفحات',
      'اسحب أيقونة ☰ بجانب الصفحة لتغيير ترتيبها. وزر سلة المهملات يحذفها (يمكنك التراجع).'
    ),
    (
      Icons.picture_as_pdf_outlined,
      'الحفظ كـ PDF',
      'اضغط "حفظ PDF" واختر الاسم والجودة ومقاس الصفحة. تجد الملفات لاحقاً في قسم "ملفاتي".'
    ),
    (
      Icons.text_snippet_outlined,
      'استخراج النص',
      'زر "النص" في الأعلى يقرأ الكتابة من الصفحات (عربي وإنجليزي) لتنسخها أو تشاركها.'
    ),
    (
      Icons.save_outlined,
      'حفظ تلقائي',
      'صفحاتك محفوظة تلقائياً؛ إذا أغلقت التطبيق ستجدها عند فتحه مرة أخرى.'
    ),
    (
      Icons.arrow_back,
      'التنقل',
      'استخدم الشريط السفلي للتنقل بين الأقسام، وسهم الرجوع أعلى أي شاشة للعودة. زر الرجوع في الجوال يعيدك للمسح، وضغطتان متتاليتان تغلقان التطبيق.'
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('المساعدة')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          for (final (icon, title, body) in _tips)
            Card(
              margin: const EdgeInsets.only(bottom: 10),
              child: ListTile(
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                leading: CircleAvatar(
                  backgroundColor: scheme.primaryContainer,
                  child: Icon(icon, color: scheme.onPrimaryContainer),
                ),
                title: Text(title,
                    style: const TextStyle(fontWeight: FontWeight.w600)),
                subtitle: Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(body, style: const TextStyle(height: 1.5)),
                ),
              ),
            ),
          const SizedBox(height: 8),
          Center(
            child: Text(
              'ماسح PDF • الإصدار 1.1\nبدون علامة مائية وبدون قيود',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
        ],
      ),
    );
  }
}
