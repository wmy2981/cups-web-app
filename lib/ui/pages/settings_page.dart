import 'package:flutter/widgets.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';

import '../../models/server_profile.dart';
import '../../services/haptics.dart';
import '../../state/app_controller.dart';
import '../app_glyphs.dart';
import '../widgets/common_widgets.dart';

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key, required this.controller});

  final AppController controller;

  Future<void> _openServerEditor(
    BuildContext context, {
    ServerProfile? existing,
  }) async {
    AppHaptics.light();
    await showFormSheet<void>(
      context: context,
      props: const SheetProps(detents: [0.85, 0.95]),
      builder: (_) =>
          _ServerEditorSheet(controller: controller, existing: existing),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final theme = controller.themeSettings;
        final cs = context.colorScheme;
        final bridge = controller.bridgeInfo;

        return AppPageScaffold(
          title: '设置',
          actions: [
            IconButton(
              tooltip: '添加服务器',
              icon: const GlyphIcon(AppGlyphs.add),
              onPressed: () => _openServerEditor(context),
            ),
          ],
          body: SectionsView(
            children: [
              // Servers (supports HTTP & HTTPS + API Token)
              generateSection(
                atTop: true,
                title: 'cups-web 服务器 (${controller.servers.length})',
                footer: '支持添加明文 HTTP（局域网 / 内网穿透）和 HTTPS 服务器，使用 API Token（cw_...）鉴权。',
                items: [
                  if (controller.servers.isEmpty)
                    DecorationListItem(
                      leading: const GlyphBadge(
                        glyph: AppGlyphs.server,
                        tone: GlyphTone.connection,
                      ),
                      title: const Text('添加第一个服务器'),
                      subtitle: const Text('填写服务器地址（支持 http:// 与 https://）和 API Token'),
                      trailing: const GlyphIcon(Glyphs.chevronForward),
                      onPressed: () => _openServerEditor(context),
                    )
                  else
                    for (final server in controller.servers)
                      DecorationListItem(
                        leading: GlyphBadge(
                          glyph: AppGlyphs.server,
                          tone: server.id == controller.activeServerId
                              ? GlyphTone.connection
                              : GlyphTone.system,
                        ),
                        title: Row(
                          spacing: 6,
                          children: [
                            Flexible(
                              child: Text(
                                server.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            StatusPill(
                              label: server.isHttp ? 'HTTP' : 'HTTPS',
                              tone: server.isHttp
                                  ? StatusTone.warning
                                  : StatusTone.success,
                            ),
                          ],
                        ),
                        subtitle: Text(
                          [
                            server.normalizedBaseUrl,
                            if (server.lastUsername.isNotEmpty)
                              '${server.lastUsername} (${server.lastRole})',
                            server.maskedToken,
                          ].join(' · '),
                          maxLines: 2,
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
                              icon: const GlyphIcon(AppGlyphs.sliders, size: 18),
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
                  if (controller.servers.isNotEmpty)
                    DecorationListItem(
                      leading: const GlyphIcon(AppGlyphs.add, size: 20),
                      title: const Text('添加新服务器'),
                      trailing: const GlyphIcon(Glyphs.chevronForward),
                      onPressed: () => _openServerEditor(context),
                    ),
                ],
              ),

              // Theme & Style (prism_ui)
              generateSection(
                title: '主题与外观 (prism_ui)',
                footer: '默认配置：无液态玻璃、动态取色、深浅色跟随系统。',
                items: [
                  DecorationListItem(
                    leading: const GlyphBadge(
                      glyph: AppGlyphs.palette,
                      tone: GlyphTone.settings,
                    ),
                    title: const Text('深浅色模式'),
                    trailing: Text(
                      switch (theme.themeMode) {
                        ThemeMode.system => '跟随系统',
                        ThemeMode.light => '浅色',
                        ThemeMode.dark => '深色',
                      },
                      style: context.listValueStyle,
                    ),
                    onPressed: () async {
                      final picked = await showOptionPickerSheet<ThemeMode>(
                        context: context,
                        title: '深浅色模式',
                        selected: theme.themeMode,
                        options: const [
                          (
                            value: ThemeMode.system,
                            label: '跟随系统',
                            subtitle: '默认',
                          ),
                          (value: ThemeMode.light, label: '浅色模式', subtitle: null),
                          (value: ThemeMode.dark, label: '深色模式', subtitle: null),
                        ],
                      );
                      if (picked != null) {
                        await controller.updateTheme(
                          theme.copyWith(themeMode: picked),
                        );
                      }
                    },
                  ),
                  DecorationListItem(
                    title: const Text('液态玻璃效果'),
                    subtitle: const Text('控制导航坞、弹窗与浮动面板玻璃材质'),
                    trailing: Text(
                      switch (theme.liquidGlass) {
                        LiquidGlassOption.off => '关闭',
                        LiquidGlassOption.standard => '标准',
                        LiquidGlassOption.ultra => '极清',
                      },
                      style: context.listValueStyle,
                    ),
                    onPressed: () async {
                      final picked =
                          await showOptionPickerSheet<LiquidGlassOption>(
                            context: context,
                            title: '液态玻璃效果',
                            selected: theme.liquidGlass,
                            options: const [
                              (
                                value: LiquidGlassOption.off,
                                label: '关闭（无液态玻璃）',
                                subtitle: '默认，清晰省电',
                              ),
                              (
                                value: LiquidGlassOption.standard,
                                label: '标准液态玻璃',
                                subtitle: 'LiquidGlassQuality.standard',
                              ),
                              (
                                value: LiquidGlassOption.ultra,
                                label: '极清液态玻璃',
                                subtitle: 'LiquidGlassQuality.ultra',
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
                  DecorationListItem(
                    title: const Text('动态取色'),
                    subtitle: Text(
                      controller.systemDynamicSeedColor != null
                          ? '已从系统壁纸提取主题色 ${controller.systemDynamicSeedColor!.hex}'
                          : '开启后在 Android 12+ 自动跟随壁纸取色，其它设备回退种子色',
                    ),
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
                  DecorationListItem(
                    title: const Text('色彩风格'),
                    trailing: Text(
                      _colorStyleLabel(theme.colorStyle),
                      style: context.listValueStyle,
                    ),
                    onPressed: () async {
                      final picked = await showOptionPickerSheet<ColorStyle>(
                        context: context,
                        title: '色彩风格',
                        selected: theme.colorStyle,
                        options: const [
                          (
                            value: ColorStyle.vivid,
                            label: '鲜明 (Vivid)',
                            subtitle: '高饱和主题强调色',
                          ),
                          (
                            value: ColorStyle.tinted,
                            label: '浸润 (Tinted)',
                            subtitle: '背景表面融入主题色相',
                          ),
                          (
                            value: ColorStyle.soft,
                            label: '柔和 (Soft)',
                            subtitle: '低饱和温和色调',
                          ),
                          (
                            value: ColorStyle.monochrome,
                            label: '单色 (Monochrome)',
                            subtitle: '纯黑白灰极简阶调',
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
                  DecorationListItem(
                    title: const Text('纯黑深色背景 (OLED)'),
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
                    title: Text(
                      theme.useDynamicColor ? '回退种子色' : '自定义主题色',
                    ),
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
                                width: 32,
                                height: 32,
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
                                          size: 16,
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
                ],
              ),

              // Haptics & Native Bridge
              generateSection(
                title: '交互与原生桥能力',
                items: [
                  DecorationListItem(
                    title: const Text('触觉反馈'),
                    subtitle: const Text('按钮点击、切换、队列添加与任务完成震动反馈'),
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
                  DecorationListItem(
                    title: const Text('系统分享接收桥'),
                    subtitle: const Text('支持单/多文件分享与外部「打开方式」自动入队'),
                    trailing: const StatusPill(
                      label: '已就绪',
                      tone: StatusTone.success,
                    ),
                  ),
                  DecorationListItem(
                    title: const Text('明文 HTTP 服务器支持'),
                    subtitle: const Text('已配置 Android Network Security & iOS ATS'),
                    trailing: StatusPill(
                      label: bridge.cleartextHttpEnabled ? '已启用' : '受限',
                      tone: bridge.cleartextHttpEnabled
                          ? StatusTone.success
                          : StatusTone.warning,
                    ),
                  ),
                  DecorationListItem(
                    title: const Text('运行平台'),
                    trailing: Text(
                      bridge.sdkInt > 0
                          ? '${bridge.platform} (API ${bridge.sdkInt})'
                          : bridge.platform,
                      style: context.listValueStyle,
                    ),
                  ),
                ],
              ),

              // Brand & About
              generateSection(
                title: '关于',
                last: true,
                items: [
                  DecorationListItem(
                    leading: const AppBrandMark(size: 44),
                    title: const Text('CUPS Web'),
                    subtitle: const Text('基于 hanxi/cups-web API Token 与 prism_ui 构建'),
                    trailing: const StatusPill(
                      label: 'v0.1.0',
                      tone: StatusTone.accent,
                    ),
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
  String? _testStatus;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _nameCtrl = TextEditingController(text: e?.name ?? '家用打印机');
    _urlCtrl = TextEditingController(text: e?.baseUrl ?? 'http://192.168.1.10:8080');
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
    name: _nameCtrl.text.trim().isEmpty ? 'CUPS Server' : _nameCtrl.text.trim(),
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
      setState(() => _testStatus = '请先填写服务器地址与 API Token');
      return;
    }
    setState(() {
      _testing = true;
      _testStatus = null;
    });
    try {
      final res = await widget.controller.testServerProfile(draft);
      AppHaptics.success();
      if (!mounted) return;
      setState(
        () => _testStatus =
            '连接成功：${res.user.username} (${res.user.role}) · ${res.version}',
      );
    } catch (e) {
      AppHaptics.error();
      if (!mounted) return;
      setState(() => _testStatus = '测试失败：$e');
    } finally {
      if (mounted) setState(() => _testing = false);
    }
  }

  Future<void> _save() async {
    final draft = _buildDraft();
    if (draft.normalizedBaseUrl.isEmpty) {
      setState(() => _testStatus = '服务器地址不能为空');
      return;
    }
    if (draft.apiToken.isEmpty) {
      setState(() => _testStatus = 'API Token 不能为空（以 cw_ 开头）');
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
      body: SectionsView(
        children: [
          generateSection(
            atTop: true,
            title: '连接信息',
            footer: '同时支持 http:// 与 https:// 地址。API Token 请在 cups-web 网页端「API 密钥」页面生成。',
            items: [
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: FilledInputTheme(
                  child: Column(
                    spacing: 12,
                    children: [
                      TextField(
                        controller: _nameCtrl,
                        decoration: const InputDecoration(
                          hintText: '名称（例如：家用打印机 / 办公室）',
                        ),
                      ),
                      TextField(
                        controller: _urlCtrl,
                        keyboardType: TextInputType.url,
                        decoration: const InputDecoration(
                          hintText: '服务器地址 (http://192.168.1.10:8080)',
                        ),
                      ),
                      SecretTextFormField(
                        controller: _tokenCtrl,
                        decoration: const InputDecoration(
                          hintText: 'API Token (cw_...)',
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              DecorationListItem(
                title: const Text('使用 X-API-Key 请求头'),
                subtitle: Text(
                  _useXApiKey
                      ? '当前：X-API-Key: <token>'
                      : '当前：Authorization: Bearer <token>（推荐）',
                ),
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
          if (_testStatus != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Card(
                inert: true,
                padding: const EdgeInsets.all(14),
                child: Text(_testStatus!),
              ),
            ),
          Padding(
            padding: const EdgeInsets.only(top: 16),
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
                  child: const Text('保存并使用'),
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
