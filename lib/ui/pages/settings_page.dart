import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';

import '../../models/server_profile.dart';
import '../../services/haptics.dart';
import '../../services/native_bridge.dart';
import '../../state/app_controller.dart';
import '../app_glyphs.dart';
import '../widgets/common_widgets.dart';
import 'log_viewer_page.dart';

const String _appRepoUrl = 'https://github.com/wmy2981/cups-web-app';
const String _upstreamRepoUrl = 'https://github.com/hanxi/cups-web';
const String _appVersion = 'v0.5.0';

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key, required this.controller});

  final AppController controller;

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage>
    with WidgetsBindingObserver {
  AppController get controller => widget.controller;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    Future.microtask(controller.refreshNotificationPermission);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      controller.refreshNotificationPermission();
    }
  }

  Future<void> _openServerEditor(
    BuildContext context, {
    ServerProfile? existing,
  }) async {
    AppHaptics.light();
    await showFormSheet<void>(
      context: context,
      props: const SheetProps(detents: [0.78, 0.92]),
      builder: (_) =>
          _ServerEditorSheet(controller: controller, existing: existing),
    );
  }

  Future<void> _openRepo(BuildContext context, String url) async {
    AppHaptics.selection();
    final opened = await NativeBridge.instance.openUrl(url);
    if (!opened && context.mounted) {
      showAppToast(context, '无法打开链接', level: BannerLevel.warning);
    }
  }

  Future<void> _handlePermissionTap(BuildContext context) async {
    AppHaptics.selection();
    final perm = controller.notificationPermission;
    if (perm.granted) {
      await NativeBridge.instance.openNotificationSettings();
      return;
    }
    if (perm.canRequest) {
      final granted = await controller.requestNotificationPermission();
      if (!context.mounted) return;
      showAppToast(
        context,
        granted ? '已开启通知权限' : '未获得通知权限，可在系统设置中开启',
        level: granted ? BannerLevel.success : BannerLevel.warning,
      );
      return;
    }
    final opened = await NativeBridge.instance.openNotificationSettings();
    if (!opened && context.mounted) {
      showAppToast(context, '无法打开系统通知设置', level: BannerLevel.warning);
    }
  }

  Future<void> _openSystemNotificationSettings(
    BuildContext context, {
    String? channelId,
  }) async {
    AppHaptics.selection();
    final opened = await NativeBridge.instance.openNotificationSettings(
      channelId: channelId,
    );
    if (!opened && context.mounted) {
      showAppToast(context, '无法打开系统通知设置', level: BannerLevel.warning);
    }
  }

  Future<void> _sendTestNotification(BuildContext context) async {
    AppHaptics.selection();
    var perm = controller.notificationPermission;
    if (!perm.granted && perm.canRequest) {
      await controller.requestNotificationPermission();
      perm = controller.notificationPermission;
    }
    if (!perm.granted) {
      if (context.mounted) {
        showAppToast(
          context,
          '系统通知未开启，请先授权通知权限',
          level: BannerLevel.warning,
        );
      }
      return;
    }
    final sent = await controller.sendTestNotification();
    if (!context.mounted) return;
    showAppToast(
      context,
      sent ? '已发送测试通知，请查看系统通知栏' : '测试通知发送失败，请检查系统通知设置',
      level: sent ? BannerLevel.success : BannerLevel.error,
    );
  }

  Future<void> _openLogs(BuildContext context) async {
    AppHaptics.light();
    await showLogViewerSheet(context, logger: controller.logger);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final theme = controller.themeSettings;
        final notif = controller.notificationSettings;
        final perm = controller.notificationPermission;
        final cs = context.colorScheme;

        return AppPageScaffold(
          title: '设置',
          actions: [
            IconButton(
              tooltip: '添加服务器',
              icon: const GlyphIcon(AppGlyphs.add),
              onPressed: () => _openServerEditor(context),
            ),
          ],
          body: AppContentView(
            children: [
              // Servers
              generateSection(
                atTop: true,
                title: '服务器',
                items: [
                  if (controller.servers.isEmpty)
                    DecorationListItem(
                      leading: const GlyphBadge(
                        glyph: AppGlyphs.server,
                        tone: GlyphTone.connection,
                      ),
                      title: const Text('添加服务器'),
                      trailing: const GlyphIcon(Glyphs.chevronForward),
                      onPressed: () => _openServerEditor(context),
                    )
                  else ...[
                    for (final server in controller.servers)
                      DecorationListItem(
                        leading: GlyphBadge(
                          glyph: AppGlyphs.server,
                          tone: server.id == controller.activeServerId
                              ? GlyphTone.connection
                              : GlyphTone.system,
                        ),
                        title: Text(
                          server.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        subtitle: Text(
                          server.normalizedBaseUrl,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        isSelected: server.id == controller.activeServerId,
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (server.id == controller.activeServerId)
                              GlyphIcon(
                                Glyphs.check,
                                color: cs.primary,
                                size: 20,
                              ),
                            IconButton(
                              tooltip: '编辑',
                              icon: const GlyphIcon(
                                AppGlyphs.sliders,
                                size: 18,
                              ),
                              onPressed: () => _openServerEditor(
                                context,
                                existing: server,
                              ),
                            ),
                          ],
                        ),
                        onPressed: () {
                          AppHaptics.selection();
                          controller.selectServer(server.id);
                        },
                      ),
                    DecorationListItem(
                      leading: const GlyphIcon(AppGlyphs.add, size: 20),
                      title: const Text('添加服务器'),
                      trailing: const GlyphIcon(Glyphs.chevronForward),
                      onPressed: () => _openServerEditor(context),
                    ),
                  ],
                ],
              ),

              // Appearance with sliding theme switcher
              const ListHeader(title: '外观'),
              Padding(
                padding: const EdgeInsets.only(
                  top: 2,
                  bottom: segmentedControlOverhangY + 4,
                ),
                child: SegmentedControl<ThemeMode>(
                  value: theme.themeMode,
                  segments: const [
                    (ThemeMode.system, '跟随系统'),
                    (ThemeMode.light, '浅色'),
                    (ThemeMode.dark, '深色'),
                  ],
                  onChanged: (mode) {
                    AppHaptics.selection();
                    controller.updateTheme(theme.copyWith(themeMode: mode));
                  },
                ),
              ),
              generateGroup([
                Builder(
                  builder: (rowContext) => DecorationListItem(
                    title: const Text('液态玻璃'),
                    trailing: Text(
                      switch (theme.liquidGlass) {
                        LiquidGlassOption.off => '关闭',
                        LiquidGlassOption.standard => '标准',
                        LiquidGlassOption.ultra => '高精',
                      },
                      style: context.listValueStyle,
                    ),
                    onPressed: () async {
                      final picked =
                          await showDropdownPicker<LiquidGlassOption>(
                            context: rowContext,
                            selected: theme.liquidGlass,
                            options: const [
                              (
                                value: LiquidGlassOption.off,
                                label: '关闭',
                                subtitle: null,
                              ),
                              (
                                value: LiquidGlassOption.standard,
                                label: '标准',
                                subtitle: null,
                              ),
                              (
                                value: LiquidGlassOption.ultra,
                                label: '高精',
                                subtitle: null,
                              ),
                            ],
                          );
                      if (picked != null) {
                        await controller.updateTheme(
                          theme.copyWith(liquidGlass: picked),
                        );
                      }
                    },
                  ),
                ),
                DecorationListItem(
                  title: const Text('动态取色'),
                  trailing: Switch(
                    value: theme.useDynamicColor,
                    onChanged: (v) async {
                      AppHaptics.selection();
                      await controller.updateTheme(
                        theme.copyWith(useDynamicColor: v),
                      );
                      if (v) await controller.refreshDynamicSeedColor();
                    },
                  ),
                ),
                Builder(
                  builder: (rowContext) => DecorationListItem(
                    title: const Text('色彩风格'),
                    trailing: Text(
                      _colorStyleLabel(theme.colorStyle),
                      style: context.listValueStyle,
                    ),
                    onPressed: () async {
                      final picked = await showDropdownPicker<ColorStyle>(
                        context: rowContext,
                        selected: theme.colorStyle,
                        options: const [
                          (value: ColorStyle.vivid, label: '鲜明', subtitle: null),
                          (value: ColorStyle.tinted, label: '浸润', subtitle: null),
                          (value: ColorStyle.soft, label: '柔和', subtitle: null),
                          (
                            value: ColorStyle.monochrome,
                            label: '单色',
                            subtitle: null,
                          ),
                        ],
                      );
                      if (picked != null) {
                        await controller.updateTheme(
                          theme.copyWith(colorStyle: picked),
                        );
                      }
                    },
                  ),
                ),
                DecorationListItem(
                  title: const Text('纯黑背景'),
                  trailing: Switch(
                    value: theme.pureBlackDark,
                    onChanged: (v) {
                      AppHaptics.selection();
                      controller.updateTheme(
                        theme.copyWith(pureBlackDark: v),
                      );
                    },
                  ),
                ),
                DecorationListItem(
                  title: const Text('主题色'),
                  subtitle: Padding(
                    padding: const EdgeInsets.only(top: 10, bottom: 4),
                    child: Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      children: [
                        for (final swatch in presetSeedColors)
                          PressRegion(
                            onTap: () {
                              AppHaptics.selection();
                              controller.updateTheme(
                                theme.copyWith(
                                  seedColorValue: swatch.color,
                                  useDynamicColor: false,
                                ),
                              );
                            },
                            child: Container(
                              width: 30,
                              height: 30,
                              decoration: BoxDecoration(
                                color: Color(swatch.color),
                                shape: BoxShape.circle,
                                border:
                                    !theme.useDynamicColor &&
                                        theme.seedColorValue == swatch.color
                                    ? Border.all(
                                        color: cs.onSurface,
                                        width: 2.5,
                                      )
                                    : null,
                              ),
                              child:
                                  !theme.useDynamicColor &&
                                      theme.seedColorValue == swatch.color
                                  ? const Center(
                                      child: GlyphIcon(
                                        Glyphs.check,
                                        size: 15,
                                        color: Colors.white,
                                      ),
                                    )
                                  : null,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ]),

              // Notifications
              generateSection(
                title: '通知',
                items: [
                  DecorationListItem(
                    leading: const GlyphBadge(
                      glyph: AppGlyphs.bell,
                      tone: GlyphTone.settings,
                    ),
                    title: const Text('通知权限'),
                    trailing: StatusPill(
                      label: perm.granted
                          ? '已开启'
                          : (perm.canRequest ? '未授权' : '已关闭'),
                      tone: perm.granted
                          ? StatusTone.success
                          : (perm.canRequest
                                ? StatusTone.warning
                                : StatusTone.error),
                    ),
                    onPressed: () => _handlePermissionTap(context),
                  ),
                  DecorationListItem(
                    title: const Text('系统通知设置'),
                    trailing: const GlyphIcon(Glyphs.chevronForward),
                    onPressed: () => _openSystemNotificationSettings(context),
                  ),
                  DecorationListItem(
                    title: const Text('测试通知'),
                    subtitle: const Text('发送一条测试通知，检查系统通知是否正常'),
                    trailing: const GlyphIcon(Glyphs.chevronForward),
                    onPressed: () => _sendTestNotification(context),
                  ),
                  DecorationListItem(
                    title: const Text('任务状态通知'),
                    trailing: Switch(
                      value: notif.enabled,
                      onChanged: (v) async {
                        AppHaptics.selection();
                        await controller.updateNotificationSettings(
                          notif.copyWith(enabled: v),
                        );
                        if (v &&
                            !controller.notificationPermission.granted &&
                            controller.notificationPermission.canRequest) {
                          await controller.requestNotificationPermission();
                        }
                      },
                    ),
                  ),
                  if (notif.enabled) ...[
                    DecorationListItem(
                      title: const Text('打印完成'),
                      trailing: Switch(
                        value: notif.printCompleted,
                        onChanged: (v) {
                          AppHaptics.selection();
                          controller.updateNotificationSettings(
                            notif.copyWith(printCompleted: v),
                          );
                        },
                      ),
                      onPressed: perm.supportsChannels
                          ? () => _openSystemNotificationSettings(
                              context,
                              channelId:
                                  NotificationCategory.printCompleted.channelId,
                            )
                          : null,
                    ),
                    DecorationListItem(
                      title: const Text('打印异常'),
                      trailing: Switch(
                        value: notif.printFailed,
                        onChanged: (v) {
                          AppHaptics.selection();
                          controller.updateNotificationSettings(
                            notif.copyWith(printFailed: v),
                          );
                        },
                      ),
                      onPressed: perm.supportsChannels
                          ? () => _openSystemNotificationSettings(
                              context,
                              channelId:
                                  NotificationCategory.printFailed.channelId,
                            )
                          : null,
                    ),
                    DecorationListItem(
                      title: const Text('任务提交'),
                      trailing: Switch(
                        value: notif.printSubmitted,
                        onChanged: (v) {
                          AppHaptics.selection();
                          controller.updateNotificationSettings(
                            notif.copyWith(printSubmitted: v),
                          );
                        },
                      ),
                      onPressed: perm.supportsChannels
                          ? () => _openSystemNotificationSettings(
                              context,
                              channelId:
                                  NotificationCategory.printSubmitted.channelId,
                            )
                          : null,
                    ),
                    DecorationListItem(
                      title: const Text('扫描完成'),
                      trailing: Switch(
                        value: notif.scanCompleted,
                        onChanged: (v) {
                          AppHaptics.selection();
                          controller.updateNotificationSettings(
                            notif.copyWith(scanCompleted: v),
                          );
                        },
                      ),
                      onPressed: perm.supportsChannels
                          ? () => _openSystemNotificationSettings(
                              context,
                              channelId:
                                  NotificationCategory.scanCompleted.channelId,
                            )
                          : null,
                    ),
                  ],
                ],
              ),

              // Haptics (mobile only; desktops have no vibration motor)
              if (!_isDesktopPlatform)
                generateSection(
                  title: '交互',
                  items: [
                    DecorationListItem(
                      title: const Text('触觉反馈'),
                      trailing: Switch(
                        value: theme.hapticEnabled,
                        onChanged: (v) async {
                          await controller.updateTheme(
                            theme.copyWith(hapticEnabled: v),
                          );
                          if (v) AppHaptics.success();
                        },
                      ),
                    ),
                  ],
              ),

              // Diagnostics
              generateSection(
                title: '诊断',
                items: [
                  DecorationListItem(
                    leading: const GlyphBadge(
                      glyph: AppGlyphs.document,
                      tone: GlyphTone.data,
                    ),
                    title: const Text('运行日志'),
                    subtitle: const Text('查看、搜索、筛选与导出应用日志'),
                    trailing: const GlyphIcon(Glyphs.chevronForward),
                    onPressed: () => _openLogs(context),
                  ),
                ],
              ),

              // About & Repository Links
              generateSection(
                title: '关于',
                last: true,
                items: [
                  const DecorationListItem(
                    title: Text('CUPS Web'),
                    trailing: StatusPill(
                      label: _appVersion,
                      tone: StatusTone.accent,
                    ),
                  ),
                  DecorationListItem(
                    leading: const GlyphBadge(
                      glyph: AppGlyphs.github,
                      tone: GlyphTone.connection,
                    ),
                    title: const Text('App 仓库'),
                    subtitle: const Text('wmy2981/cups-web-app'),
                    trailing: const GlyphIcon(
                      AppGlyphs.externalLink,
                      size: 18,
                    ),
                    onPressed: () => _openRepo(context, _appRepoUrl),
                  ),
                  DecorationListItem(
                    leading: const GlyphBadge(
                      glyph: AppGlyphs.fork,
                      tone: GlyphTone.data,
                    ),
                    title: const Text('上游项目'),
                    subtitle: const Text('hanxi/cups-web'),
                    trailing: const GlyphIcon(
                      AppGlyphs.externalLink,
                      size: 18,
                    ),
                    onPressed: () => _openRepo(context, _upstreamRepoUrl),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  String _colorStyleLabel(ColorStyle style) => switch (style) {
    ColorStyle.vivid => '鲜明',
    ColorStyle.tinted => '浸润',
    ColorStyle.soft => '柔和',
    ColorStyle.monochrome => '单色',
  };

  bool get _isDesktopPlatform => switch (defaultTargetPlatform) {
    TargetPlatform.windows || TargetPlatform.macOS || TargetPlatform.linux =>
      true,
    TargetPlatform.android || TargetPlatform.iOS || TargetPlatform.fuchsia =>
      false,
  };
}

class _ServerEditorSheet extends StatefulWidget {
  const _ServerEditorSheet({required this.controller, this.existing});

  final AppController controller;
  final ServerProfile? existing;

  @override
  State<_ServerEditorSheet> createState() => _ServerEditorSheetState();
}

class _ServerEditorSheetState extends State<_ServerEditorSheet> {
  late final TextEditingController _nameCtrl;
  late final TextEditingController _urlCtrl;
  late final TextEditingController _tokenCtrl;
  bool _useXApiKey = false;
  bool _testing = false;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _nameCtrl = TextEditingController(text: e?.name ?? '');
    _urlCtrl = TextEditingController(text: e?.baseUrl ?? '');
    _tokenCtrl = TextEditingController(text: e?.apiToken ?? '');
    _useXApiKey = e?.useXApiKeyHeader ?? false;
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _urlCtrl.dispose();
    _tokenCtrl.dispose();
    super.dispose();
  }

  ServerProfile _buildDraft() => ServerProfile(
    id:
        widget.existing?.id ??
        'srv_${DateTime.now().microsecondsSinceEpoch}',
    name: _nameCtrl.text.trim().isEmpty ? '打印机服务器' : _nameCtrl.text.trim(),
    baseUrl: _urlCtrl.text.trim(),
    apiToken: _tokenCtrl.text.trim(),
    useXApiKeyHeader: _useXApiKey,
    lastUsername: widget.existing?.lastUsername ?? '',
    lastRole: widget.existing?.lastRole ?? '',
    lastVersion: widget.existing?.lastVersion ?? '',
  );

  Future<void> _testConnection() async {
    final draft = _buildDraft();
    if (draft.normalizedBaseUrl.isEmpty || draft.apiToken.isEmpty) {
      AppHaptics.warning();
      showAppToast(context, '请填写服务器地址与密钥', level: BannerLevel.warning);
      return;
    }
    setState(() => _testing = true);
    try {
      final res = await widget.controller.testServerProfile(draft);
      AppHaptics.success();
      if (!mounted) return;
      final versionText = res.version.isNotEmpty ? ' · ${res.version}' : '';
      showAppToast(
        context,
        '连接成功 · ${res.user.username}$versionText',
        level: BannerLevel.success,
      );
    } catch (e) {
      AppHaptics.error();
      if (!mounted) return;
      showAppToast(context, '连接失败：$e', level: BannerLevel.error);
    } finally {
      if (mounted) setState(() => _testing = false);
    }
  }

  Future<void> _save() async {
    final draft = _buildDraft();
    if (draft.normalizedBaseUrl.isEmpty) {
      AppHaptics.warning();
      showAppToast(context, '请填写服务器地址', level: BannerLevel.warning);
      return;
    }
    if (draft.apiToken.isEmpty) {
      AppHaptics.warning();
      showAppToast(context, '请填写 API 密钥', level: BannerLevel.warning);
      return;
    }
    AppHaptics.success();
    await widget.controller.upsertServer(draft, activate: true);
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _delete() async {
    final existing = widget.existing;
    if (existing == null) return;
    final ok = await showConfirmDialog(
      context: context,
      title: '删除服务器',
      message: '确定删除「${existing.name}」吗？',
      confirmLabel: '删除',
      destructive: true,
    );
    if (!ok || !mounted) return;
    await widget.controller.removeServer(existing.id);
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return AppPageScaffold(
      title: widget.existing == null ? '添加服务器' : '编辑服务器',
      loading: _testing,
      actions: [
        IconButton(
          tooltip: '关闭',
          icon: const GlyphIcon(Glyphs.close),
          onPressed: () => Navigator.of(context).pop(),
        ),
      ],
      body: AppContentView(
        children: [
          generateSection(
            atTop: true,
            items: [
              AppInputListItem(
                label: '名称',
                controller: _nameCtrl,
                hintText: '可选',
                textInputAction: TextInputAction.next,
              ),
              AppInputListItem(
                label: '地址',
                controller: _urlCtrl,
                hintText: 'http://192.168.1.10:8080',
                keyboardType: TextInputType.url,
                textInputAction: TextInputAction.next,
              ),
              AppInputListItem(
                label: '密钥',
                controller: _tokenCtrl,
                hintText: 'cw_...',
                obscureText: true,
                textInputAction: TextInputAction.done,
              ),
              DecorationListItem(
                title: const Text('使用 X-API-Key'),
                trailing: Switch(
                  value: _useXApiKey,
                  onChanged: (v) {
                    AppHaptics.selection();
                    setState(() => _useXApiKey = v);
                  },
                ),
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.only(top: 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 10,
              children: [
                OutlinedButton(
                  onPressed: _testing ? null : _testConnection,
                  child: const Text('测试连接'),
                ),
                FilledButton(
                  onPressed: _testing ? null : _save,
                  child: const Text('保存'),
                ),
                if (widget.existing != null)
                  TextButton(
                    onPressed: _delete,
                    child: Text(
                      '删除服务器',
                      style: TextStyle(color: context.colorScheme.destructive),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
