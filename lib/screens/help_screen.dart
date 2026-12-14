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
      'أضف صوراً من جوالك، ثم دوّرها بزرَّي التدوير واسحب الدوائر الأربع إلى زوايا الورقة.'
    ),
    (
      Icons.tune,
      'تعديل الصفحة',
      'زر "تدوير" على الصفحة يديرها 90° مباشرة. وزر "تعديل" لتغيير الألوان وتصحيح الميل بالشريط.'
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
      Icons.draw_outlined,
      'التوقيع والكتابة',
      'زر "توقيع" على أي صفحة يتيح إضافة توقيعك أو نص أو التاريخ، ثم اسحبه لمكانه وغيّر حجمه. يُحفظ توقيعك لاستخدامه لاحقاً.'
    ),
    (
      Icons.badge_outlined,
      'بطاقة الهوية',
      'صوّر وجهي البطاقة فيجمعهما التطبيق في صفحة A4 واحدة بالمقاس الحقيقي، جاهزة للطباعة.'
    ),
    (
      Icons.folder_outlined,
      'ملفاتي',
      'اضغط على ملف لعرضه. من قائمة ⋮ يمكنك الطباعة، إعادة التسمية، المشاركة كصور. اضغط مطولاً لتحديد عدة ملفات ودمجها.'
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
      'سهم الرجوع أعلى "المستند الحالي" يعيدك للشاشة الرئيسية وتبقى صفحاتك محفوظة (اضغط "متابعة المستند الحالي" للعودة إليها). الضغط على "المسح" في الشريط السفلي يعيدك للرئيسية أيضاً. والرجوع من الشاشة الرئيسية يسألك قبل الخروج.'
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
              'ماسح PDF • الإصدار 1.4\nبدون علامة مائية وبدون قيود',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
        ],
      ),
    );
  }
}
