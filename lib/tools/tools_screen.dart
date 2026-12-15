import 'package:flutter/material.dart';

import '../l10n/i18n.dart';
import '../services/sfx.dart';
import 'edit_tools.dart';
import 'file_tools.dart';
import 'page_tools.dart';
import 'tool_kit.dart';

/// مجموعة أدوات
class _Group {
  const _Group(this.titleKey, this.tools);
  final String titleKey;
  final List<ToolInfo> tools;
}

/// للاختبارات: كل الأدوات
List<ToolInfo> allTools() => [for (final g in _groups()) ...g.tools];

List<_Group> _groups() {
  late final List<_Group> g;
  ToolInfo t(IconData icon, int color, String key,
          Widget Function(ToolInfo) build) =>
      _make(icon, Color(color), key, build);
  g = [
    _Group('tools_g_organize', [
      t(Icons.merge_type, 0xFFE5322D, 'merge', (i) => MergeTool(info: i)),
      t(Icons.call_split, 0xFFF97316, 'split', (i) => SplitTool(info: i)),
      t(Icons.rotate_90_degrees_cw_outlined, 0xFF8B5CF6, 'rotate',
          (i) => RotateTool(info: i)),
      t(Icons.delete_sweep_outlined, 0xFFDC2626, 'delete',
          (i) => DeletePagesTool(info: i)),
      t(Icons.low_priority, 0xFF0EA5E9, 'organize',
          (i) => OrganizeTool(info: i)),
    ]),
    _Group('tools_g_edit', [
      t(Icons.format_list_numbered, 0xFF9333EA, 'numbers',
          (i) => PageNumbersTool(info: i)),
      t(Icons.water_drop_outlined, 0xFF0891B2, 'watermark',
          (i) => WatermarkTool(info: i)),
    ]),
    _Group('tools_g_optimize', [
      t(Icons.compress, 0xFF16A34A, 'compress', (i) => CompressTool(info: i)),
    ]),
    _Group('tools_g_from_pdf', [
      t(Icons.image_outlined, 0xFFEAB308, 'to_jpg',
          (i) => PdfToImagesTool(info: i, png: false)),
      t(Icons.photo_size_select_actual_outlined, 0xFF14B8A6, 'to_png',
          (i) => PdfToImagesTool(info: i, png: true)),
      t(Icons.description_outlined, 0xFF2563EB, 'to_word',
          (i) => PdfToWordTool(info: i)),
      t(Icons.article_outlined, 0xFF64748B, 'to_text',
          (i) => PdfToTextTool(info: i)),
    ]),
    _Group('tools_g_to_pdf', [
      t(Icons.collections_outlined, 0xFFDB2777, 'from_images',
          (i) => ImagesToPdfTool(info: i)),
    ]),
    _Group('tools_g_security', [
      t(Icons.draw_outlined, 0xFF0F766E, 'sign', (i) => SignTool(info: i)),
      t(Icons.lock_open_outlined, 0xFF7C3AED, 'unlock',
          (i) => UnlockTool(info: i)),
    ]),
  ];
  return g;
}

ToolInfo _make(IconData icon, Color color, String key,
    Widget Function(ToolInfo) build) {
  late final ToolInfo info;
  info = ToolInfo(
    icon: icon,
    color: color,
    titleKey: 'tool_${key}_t',
    descKey: 'tool_${key}_d',
    builder: (_) => build(info),
  );
  return info;
}

/// تبويب "الأدوات"
class ToolsScreen extends StatelessWidget {
  const ToolsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final groups = _groups();
    var index = 0;
    return Scaffold(
      appBar: AppBar(title: Text(tr('tools_title'))),
      body: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Text(tr('tools_subtitle'),
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant)),
            ),
          ),
          for (final g in groups) ...[
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
                child: Text(tr(g.titleKey),
                    style: Theme.of(context)
                        .textTheme
                        .titleSmall
                        ?.copyWith(fontWeight: FontWeight.w800)),
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              sliver: SliverGrid(
                gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                  maxCrossAxisExtent: 190,
                  mainAxisExtent: 128,
                  mainAxisSpacing: 12,
                  crossAxisSpacing: 12,
                ),
                delegate: SliverChildListDelegate([
                  for (final tool in g.tools)
                    _AnimatedIn(
                      delay: Duration(milliseconds: 40 * index++),
                      child: _ToolTile(info: tool),
                    ),
                ]),
              ),
            ),
          ],
          const SliverToBoxAdapter(child: SizedBox(height: 24)),
        ],
      ),
    );
  }
}

class _ToolTile extends StatelessWidget {
  const _ToolTile({required this.info});
  final ToolInfo info;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.surfaceContainerLow,
      borderRadius: BorderRadius.circular(20),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () {
          Sfx.open();
          Navigator.of(context).push(MaterialPageRoute(builder: info.builder));
        },
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.6)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [info.color, Color.lerp(info.color, Colors.black, 0.18)!],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(12),
                  boxShadow: [
                    BoxShadow(
                      color: info.color.withValues(alpha: 0.35),
                      blurRadius: 10,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Icon(info.icon, color: Colors.white, size: 22),
              ),
              const Spacer(),
              Text(tr(info.titleKey),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14)),
              const SizedBox(height: 2),
              Text(tr(info.descKey),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall),
            ],
          ),
        ),
      ),
    );
  }
}

/// ظهور تدريجي مع انزلاق خفيف
class _AnimatedIn extends StatelessWidget {
  const _AnimatedIn({required this.child, required this.delay});
  final Widget child;
  final Duration delay;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 420) + delay,
      curve: Interval(
        delay.inMilliseconds / (420 + delay.inMilliseconds),
        1,
        curve: Curves.easeOutCubic,
      ),
      builder: (context, v, child) => Opacity(
        opacity: v,
        child: Transform.translate(offset: Offset(0, 16 * (1 - v)), child: child),
      ),
      child: child,
    );
  }
}
