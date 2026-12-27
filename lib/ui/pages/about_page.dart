import 'package:flutter/widgets.dart';
import 'package:prism_ui/prism_ui.dart';

import '../../services/app_update_service.dart';
import '../../services/haptics.dart';
import '../../services/native_bridge.dart';
import '../../state/app_controller.dart';
import '../app_glyphs.dart';
import '../widgets/common_widgets.dart';
import '../widgets/flclash_list_item.dart';

const String _aboutAppRepoUrl = 'https://github.com/wmy2981/cups-web-app';
const String _aboutUpstreamRepoUrl = 'https://github.com/hanxi/cups-web';
const String _aboutPrismUiUrl = 'https://github.com/chen08209/prism_ui';
const String _aboutDonateUrl = 'https://afdian.com/a/wmy2981';

/// Shows an update result dialog with release notes and a download button.
Future<void> showAppUpdateDialog(
  BuildContext context,
  AppUpdateInfo info,
) async {
  AppHaptics.light();
  final notes = info.releaseNotes.trim();
  final published = formatIsoShort(info.publishedAt);
  await showFloatingDialog<void>(
    context: context,
    child: AlertDialog(
      title: info.hasUpdate
          ? '发现新版本 ${info.latestVersion}'
          : '已是最新版本',
      actions: [
        TextButton(
          onPressed: () {
            AppHaptics.selection();
            Navigator.of(context).pop();
          },
          child: const Text('关闭'),
        ),
        if (info.hasUpdate)
          TextButton(
            onPressed: () async {
              AppHaptics.medium();
              Navigator.of(context).pop();
              final opened = await NativeBridge.instance.openUrl(
                info.releaseUrl,
              );
              if (!opened && context.mounted) {
                showAppToast(context, '无法打开链接', level: BannerLevel.warning);
              }
            },
            child: const Text('前往下载'),
          ),
      ],
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 320),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            spacing: 8,
            children: [
              Text(
                info.hasUpdate
                    ? '当前版本 ${info.currentVersion}，最新版本 ${info.latestVersion}'
                    : '当前版本 ${info.currentVersion} 已是最新。',
              ),
              if (published.isNotEmpty)
                Text(
                  '发布时间：$published',
                  style: AppTextStyle.footnote
                      .of(context)
                      .copyWith(color: context.colorScheme.onSurfaceVariant),
                ),
              if (notes.isNotEmpty)
                Text(
                  notes,
                  style: AppTextStyle.footnote
                      .of(context)
                      .copyWith(
                        color: context.colorScheme.onSurfaceVariant,
                        height: 1.45,
                      ),
                ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// Checks for an app update via [controller] and surfaces the result via
/// dialog or toast.
Future<void> runAppUpdateCheck(
  BuildContext context,
  AppController controller,
) async {
  AppHaptics.selection();
  final info = await controller.checkAppUpdate();
  if (!context.mounted) return;
  if (info == null) {
    AppHaptics.error();
    showAppToast(
      context,
      controller.appUpdateError ?? '检查更新失败，请稍后重试',
      level: BannerLevel.error,
    );
    return;
  }
  if (info.hasUpdate) {
    await showAppUpdateDialog(context, info);
  } else {
    AppHaptics.success();
    showAppToast(
      context,
      '当前已是最新版本（${info.currentVersion}）',
      level: BannerLevel.success,
    );
  }
}

/// Pixel-level port of FlClash's `AboutView` (`lib/views/about.dart`).
class AboutPage extends StatelessWidget {
  const AboutPage({
    super.key,
    this.version = appCurrentVersion,
    this.controller,
  });

  final String version;
  final AppController? controller;

  static const _logoSize = 96.0;
  static const _logoInset = 14.0;

  Future<void> _openUrl(BuildContext context, String url) async {
    AppHaptics.selection();
    final opened = await NativeBridge.instance.openUrl(url);
    if (!opened && context.mounted) {
      showAppToast(context, '无法打开链接', level: BannerLevel.warning);
    }
  }

  Widget _buildUpdateRow(BuildContext context, AppController c) {
    final info = c.appUpdateInfo;
    final checking = c.checkingAppUpdate;
    final err = c.appUpdateError;
    final subtitle = checking
        ? '正在检测 GitHub Release…'
        : info != null
        ? (info.hasUpdate
              ? '发现新版本 ${info.latestVersion}，点击查看更新说明并下载'
              : '已是最新版本（${info.latestVersion}）')
        : (err != null ? '$err（点击重试）' : '基于 GitHub Release 检测最新版');
    final Widget trailing;
    if (checking) {
      trailing = const ActivityIndicator(size: 18);
    } else if (info != null && info.hasUpdate) {
      trailing = StatusPill(
        label: info.latestVersion,
        tone: StatusTone.accent,
      );
    } else if (info != null) {
      trailing = const StatusPill(label: '最新', tone: StatusTone.success);
    } else {
      trailing = const AppIcon(AppIcons.refresh);
    }
    return FlListItem(
      leading: const AppIconBadge(
        icon: AppIcons.download,
        tone: GlyphTone.connection,
      ),
      title: Text(info != null && info.hasUpdate ? '发现新版本' : '检查更新'),
      subtitle: Text(subtitle),
      trailing: trailing,
      onTap: checking
          ? null
          : () {
              if (info != null && info.hasUpdate) {
                showAppUpdateDialog(context, info);
              } else {
                runAppUpdateCheck(context, c);
              }
            },
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = controller;
    if (c == null) return _buildContent(context, null);
    return ListenableBuilder(
      listenable: c,
      builder: (context, _) => _buildContent(context, c),
    );
  }

  Widget _buildContent(BuildContext context, AppController? c) {
    final cs = context.colorScheme;
    final showClose = shouldShowSheetCloseButton(context);
    final updateInfo = c?.appUpdateInfo;
    return AppPageScaffold(
      title: '关于',
      actions: showClose
          ? [
              IconButton(
                tooltip: '关闭',
                icon: const AppIcon(AppIcons.close),
                onPressed: () => Navigator.of(context).pop(),
              ),
            ]
          : const [],
      body: ListView(
        padding: context.listInsets.page().copyWith(
          top: context.contentTopPadding,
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
                    if (updateInfo != null && updateInfo.hasUpdate)
                      _AboutPill(
                        label: '新版本 ${updateInfo.latestVersion}',
                        color: cs.primaryContainer,
                        foregroundColor: cs.onPrimaryContainer,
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
          if (c != null) ...[
            const SizedBox(height: 20),
            generateSection(
              title: '更新',
              items: [_buildUpdateRow(context, c)],
            ),
          ],
          const SizedBox(height: 20),
          generateSection(
            title: '支持',
            items: [
              FlListItem(
                leading: const AppIconBadge(
                  icon: AppIcons.donate,
                  tone: GlyphTone.connection,
                ),
                title: const Text('捐赠'),
                subtitle: const Text(
                  'afdian.com/a/wmy2981',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                trailing: const AppIcon(AppIcons.externalLink),
                onTap: () => _openUrl(context, _aboutDonateUrl),
              ),
            ],
          ),
          const SizedBox(height: 20),
         generateSection(
           title: '更多',
            last: true,
            items: [
              FlListItem(
                leading: const AppIconBadge(
                  icon: AppIcons.github,
                  tone: GlyphTone.connection,
                ),
                title: const Text('App 仓库'),
                subtitle: const Text(
                  'github.com/wmy2981/cups-web-app',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                trailing: const AppIcon(AppIcons.externalLink),
                onTap: () => _openUrl(context, _aboutAppRepoUrl),
              ),
              FlListItem(
                leading: const AppIconBadge(
                  icon: AppIcons.repo,
                  tone: GlyphTone.data,
                ),
                title: const Text('上游项目'),
                subtitle: const Text(
                  'github.com/hanxi/cups-web',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                trailing: const AppIcon(AppIcons.externalLink),
                onTap: () => _openUrl(context, _aboutUpstreamRepoUrl),
              ),
              FlListItem(
                leading: const AppIconBadge(
                  icon: AppIcons.layers,
                  tone: GlyphTone.settings,
                ),
                title: const Text('UI 组件库'),
                subtitle: const Text(
                  'github.com/chen08209/prism_ui',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                trailing: const AppIcon(AppIcons.externalLink),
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
