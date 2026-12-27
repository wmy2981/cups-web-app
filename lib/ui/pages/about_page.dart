import 'package:flutter/widgets.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';

import '../../services/haptics.dart';
import '../../services/native_bridge.dart';
import '../app_glyphs.dart';
import '../widgets/common_widgets.dart';
import '../widgets/flclash_list_item.dart';

const String _aboutAppRepoUrl = 'https://github.com/wmy2981/cups-web-app';
const String _aboutUpstreamRepoUrl = 'https://github.com/hanxi/cups-web';
const String _aboutPrismUiUrl = 'https://github.com/chen08209/prism_ui';

/// Pixel-level port of FlClash's `AboutView` (`lib/views/about.dart`).
class AboutPage extends StatelessWidget {
  const AboutPage({super.key, required this.version});

  final String version;

  static const _logoSize = 96.0;
  static const _logoInset = 14.0;

  Future<void> _openUrl(BuildContext context, String url) async {
    AppHaptics.selection();
    final opened = await NativeBridge.instance.openUrl(url);
    if (!opened && context.mounted) {
      showAppToast(context, '无法打开链接', level: BannerLevel.warning);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = context.colorScheme;
    final isCompact = context.isInCompactSheet;
    return AppPageScaffold(
      title: '关于',
      actions: isCompact
          ? [
              IconButton(
                tooltip: '关闭',
                icon: const AppGlyphIcon(Glyphs.close),
                onPressed: () => Navigator.of(context).pop(),
              ),
            ]
          : const [],
      body: ListView(
        padding: context.listInsets.page().copyWith(
          top: context.contentTopPadding + (isCompact ? 4 : 8),
          bottom: 32 + context.bottomInset,
        ),
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 16),
            child: Column(
              children: [
                DecoratedBox(
                  decoration: ShapeDecoration(
                    color: context.raisedSurfaceLevel.colorOf(cs),
                    shape: AppShape.all(AppCorner.fit(_logoSize)),
                  ),
                  child: const Padding(
                    padding: EdgeInsets.all(_logoInset),
                    child: AppBrandMark(size: _logoSize - _logoInset * 2),
                  ),
                ),
                const SizedBox(height: 20),
                Text(
                  'CUPS Web',
                  style: AppTextStyle.title2.of(context, emphasized: true),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  alignment: WrapAlignment.center,
                  children: [
                    _AboutPill(
                      label: version,
                      color: cs.primary,
                      foregroundColor: cs.onPrimary,
                    ),
                    _AboutPill(
                      label: 'prism_ui',
                      color: context.raisedSurfaceLevel.colorOf(cs),
                      foregroundColor: cs.onSurfaceVariant,
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 420),
                  child: Text(
                    '专为 hanxi/cups-web 打造的跨平台原生打印与扫描客户端，'
                    '支持多服务器、打印队列、远程扫描、驱动与字体管理。',
                    textAlign: TextAlign.center,
                    style: AppTextStyle.subheadline
                        .of(context)
                        .copyWith(color: cs.onSurfaceVariant, height: 1.5),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          generateSection(
            title: '更多',
            last: true,
            items: [
              FlListItem(
                leading: const AppGlyphBadge(
                  glyph: AppGlyphs.github,
                  tone: GlyphTone.connection,
                ),
                title: const Text('App 仓库'),
                subtitle: const Text(
                  'github.com/wmy2981/cups-web-app',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                trailing: const AppGlyphIcon(AppGlyphs.externalLink),
                onTap: () => _openUrl(context, _aboutAppRepoUrl),
              ),
              FlListItem(
                leading: const AppGlyphBadge(
                  glyph: AppGlyphs.repo,
                  tone: GlyphTone.data,
                ),
                title: const Text('上游项目'),
                subtitle: const Text(
                  'github.com/hanxi/cups-web',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                trailing: const AppGlyphIcon(AppGlyphs.externalLink),
                onTap: () => _openUrl(context, _aboutUpstreamRepoUrl),
              ),
              FlListItem(
                leading: const AppGlyphBadge(
                  glyph: AppGlyphs.compose,
                  tone: GlyphTone.settings,
                ),
                title: const Text('UI 组件库'),
                subtitle: const Text(
                  'github.com/chen08209/prism_ui',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                trailing: const AppGlyphIcon(AppGlyphs.externalLink),
                onTap: () => _openUrl(context, _aboutPrismUiUrl),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _AboutPill extends StatelessWidget {
  const _AboutPill({
    required this.label,
    required this.color,
    required this.foregroundColor,
  });

  final String label;
  final Color color;
  final Color foregroundColor;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: ShapeDecoration(color: color, shape: AppShape.full),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        child: Text(
          label,
          style: AppTextStyle.caption1
              .of(context, emphasized: true)
              .copyWith(color: foregroundColor),
        ),
      ),
    );
  }
}
