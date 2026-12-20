import 'dart:async';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';

import '../../models/cups_models.dart';
import '../../services/haptics.dart';
import '../../services/native_bridge.dart';
import '../../state/app_controller.dart';
import '../app_glyphs.dart';
import '../widgets/common_widgets.dart';

class AdminPage extends StatefulWidget {
  const AdminPage({super.key, required this.controller});

  final AppController controller;

  @override
  State<AdminPage> createState() => _AdminPageState();
}

class _AdminPageState extends State<AdminPage> {
  bool _busy = false;
  AppController get c => widget.controller;

  @override
  void initState() {
    super.initState();
    Future.microtask(_refresh);
  }

  Future<void> _refresh() async {
    if (c.activeServer == null) return;
    setState(() => _busy = true);
    try {
      await c.refreshAdminData();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _runCleanup() async {
    final ok = await showConfirmDialog(
      context: context,
      title: '清理历史打印文件',
      message: '将清理服务端已保存的历史打印记录与上传文件，确定执行吗？',
      confirmLabel: '立即清理',
      destructive: true,
    );
    if (!ok || !mounted) return;
    final client = c.api;
    if (client == null) return;
    setState(() => _busy = true);
    try {
      final deleted = await client.adminCleanup();
      AppHaptics.success();
      if (mounted) {
        BannerHost.maybeOf(context)?.show(
          '清理完成，删除 $deleted 条记录',
          level: BannerLevel.success,
        );
      }
    } catch (e) {
      AppHaptics.error();
      if (mounted) {
        BannerHost.maybeOf(context)?.show('清理失败：$e', level: BannerLevel.error);
      }
    } finally {
      client.close();
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openUsersSheet() async {
    AppHaptics.light();
    await showSheet<void>(
      context: context,
      props: const SheetProps(detents: [0.8, 0.95]),
      builder: (_) => _AdminUsersSheet(controller: c),
    );
  }

  Future<void> _openSystemSettingsSheet() async {
    AppHaptics.light();
    await showSheet<void>(
      context: context,
      props: const SheetProps(detents: [0.85, 0.95]),
      builder: (_) => _AdminSettingsSheet(controller: c),
    );
  }

  Future<void> _openDriversSheet() async {
    AppHaptics.light();
    await showSheet<void>(
      context: context,
      props: const SheetProps(detents: [0.85, 0.96]),
      builder: (_) => _AdminDriversSheet(controller: c),
    );
  }

  Future<void> _openFontsSheet() async {
    AppHaptics.light();
    await showSheet<void>(
      context: context,
      props: const SheetProps(detents: [0.8, 0.95]),
      builder: (_) => _AdminFontsSheet(controller: c),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: c,
      builder: (context, _) {
        final vc = c.versionCheck;
        return AppPageScaffold(
          title: '管理',
          loading: _busy,
          actions: [
            IconButton(
              tooltip: '刷新',
              icon: const GlyphIcon(AppGlyphs.refresh),
              onPressed: () {
                AppHaptics.light();
                _refresh();
              },
            ),
          ],
          body: PullRefresh(
            refreshing: _busy,
            onRefresh: _refresh,
            child: SectionsView(
              children: [
                if (c.activeServer == null)
                  generateSection(
                    atTop: true,
                    items: const [
                      DecorationListItem(
                        title: Text('尚未连接服务器'),
                        subtitle: Text('请先在设置页添加并连接 cups-web 服务器'),
                      ),
                    ],
                  )
                else ...[
                  generateSection(
                    atTop: true,
                    title: '账户与 API 密钥',
                    footer: 'cups-web 安全策略限制 API 密钥通道不能签发/删除密钥，可在浏览器打开服务端网页进行管理。',
                    items: [
                      DecorationListItem(
                        leading: const GlyphBadge(
                          glyph: AppGlyphs.users,
                          tone: GlyphTone.connection,
                        ),
                        title: Text(c.currentUser?.username ?? '未验证'),
                        subtitle: Text(
                          '角色：${c.isAdmin ? "管理员" : "普通用户"} · 服务端 ${c.serverVersion}',
                        ),
                        trailing: StatusPill(
                          label: c.isAdmin ? 'Admin' : 'User',
                          tone: c.isAdmin
                              ? StatusTone.accent
                              : StatusTone.neutral,
                        ),
                      ),
                      for (final key in c.apiKeys)
                        DecorationListItem(
                          leading: const GlyphIcon(AppGlyphs.key, size: 20),
                          title: Text(key.name),
                          subtitle: Text(
                            [
                              key.prefix,
                              if (key.lastUsedAt.isNotEmpty)
                                '最近：${formatIsoShort(key.lastUsedAt)}',
                              if (key.expiresAt.isNotEmpty)
                                '到期：${formatIsoShort(key.expiresAt)}',
                            ].join(' · '),
                          ),
                        ),
                      DecorationListItem(
                        leading: const GlyphIcon(AppGlyphs.server, size: 20),
                        title: const Text('在浏览器中打开 cups-web 管理页'),
                        subtitle: Text(c.activeServer!.normalizedBaseUrl),
                        trailing: const GlyphIcon(Glyphs.chevronForward),
                        onPressed: () {
                          AppHaptics.selection();
                          NativeBridge.instance.openUrl(
                            c.activeServer!.normalizedBaseUrl,
                          );
                        },
                      ),
                    ],
                  ),
                  if (c.isAdmin) ...[
                    generateSection(
                      title: '服务端管理',
                      items: [
                        DecorationListItem(
                          leading: const GlyphBadge(
                            glyph: AppGlyphs.users,
                            tone: GlyphTone.data,
                          ),
                          title: const Text('用户管理'),
                          subtitle: Text('共 ${c.adminUsers.length} 个用户'),
                          trailing: const GlyphIcon(Glyphs.chevronForward),
                          onPressed: _openUsersSheet,
                        ),
                        DecorationListItem(
                          leading: const GlyphBadge(
                            glyph: AppGlyphs.sliders,
                            tone: GlyphTone.settings,
                          ),
                          title: const Text('系统参数与限制'),
                          subtitle: Text(
                            c.adminSettings != null
                                ? '历史保留 ${c.adminSettings!.retentionDays} 天 · 访客模式 ${c.adminSettings!.guestMode ? "开" : "关"}'
                                : '配置保留期、单次页数/上传上限、自定义 CSS、预处理命令',
                          ),
                          trailing: const GlyphIcon(Glyphs.chevronForward),
                          onPressed: _openSystemSettingsSheet,
                        ),
                        DecorationListItem(
                          leading: const GlyphBadge(
                            glyph: AppGlyphs.printer,
                            tone: GlyphTone.connection,
                          ),
                          title: const Text('驱动与打印机配置'),
                          subtitle: Text(
                            c.driversOverview != null
                                ? '架构 ${c.driversOverview!.currentArch} · 可用驱动 ${c.driversOverview!.drivers.length} 个'
                                : '检测 USB/网络打印机、安装驱动、上传 PPD/DEB、共享队列',
                          ),
                          trailing: const GlyphIcon(Glyphs.chevronForward),
                          onPressed: _openDriversSheet,
                        ),
                        DecorationListItem(
                          leading: const GlyphBadge(
                            glyph: AppGlyphs.font,
                            tone: GlyphTone.system,
                          ),
                          title: const Text('自定义字体管理'),
                          subtitle: Text(
                            c.fontList != null
                                ? '自定义 ${c.fontList!.customFonts.length} 个 · 系统字体族 ${c.fontList!.totalSystemFamilies}'
                                : '上传 TTF/TTC/OTF 字体解决中文打印排版问题',
                          ),
                          trailing: const GlyphIcon(Glyphs.chevronForward),
                          onPressed: _openFontsSheet,
                        ),
                        DecorationListItem(
                          leading: const GlyphBadge(
                            glyph: AppGlyphs.trash,
                            tone: GlyphTone.system,
                          ),
                          title: const Text('立即清理历史打印数据'),
                          subtitle: const Text('调用 POST /api/admin/cleanup'),
                          trailing: const GlyphIcon(Glyphs.chevronForward),
                          onPressed: _runCleanup,
                        ),
                      ],
                    ),
                    if (vc != null)
                      generateSection(
                        title: '版本更新检查',
                        items: [
                          DecorationListItem(
                            title: Text('当前版本：${c.serverVersion}'),
                            subtitle: Text(
                              vc.status == 'available'
                                  ? '发现新版本：${vc.targetVersion}'
                                  : '通道：${vc.channel} · 状态：${vc.status}',
                            ),
                            trailing: StatusPill(
                              label: vc.status == 'available'
                                  ? '可更新'
                                  : (vc.status == 'current' ? '最新' : vc.status),
                              tone: vc.status == 'available'
                                  ? StatusTone.warning
                                  : StatusTone.success,
                            ),
                            onPressed: vc.releaseUrl.isNotEmpty
                                ? () => NativeBridge.instance.openUrl(
                                    vc.releaseUrl,
                                  )
                                : null,
                          ),
                        ],
                      ),
                  ] else
                    generateSection(
                      title: '管理员权限',
                      items: const [
                        DecorationListItem(
                          title: Text('当前 API Token 非管理员角色'),
                          subtitle: Text('使用管理员账号签发的 API Token 即可解锁全部服务端管理能力'),
                        ),
                      ],
                    ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}

class _AdminUsersSheet extends StatefulWidget {
  const _AdminUsersSheet({required this.controller});
  final AppController controller;

  @override
  State<_AdminUsersSheet> createState() => _AdminUsersSheetState();
}

class _AdminUsersSheetState extends State<_AdminUsersSheet> {
  bool _busy = false;
  AppController get c => widget.controller;

  Future<void> _createUser() async {
    final usernameCtrl = TextEditingController();
    final passwordCtrl = TextEditingController();
    var role = 'user';
    final ok = await showFloatingDialog<bool>(
      context: context,
      child: StatefulBuilder(
        builder: (ctx, setDlgState) => AlertDialog(
          title: '新建用户',
          hasFields: true,
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('取消'),
            ),
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('创建'),
            ),
          ],
          child: Column(
            mainAxisSize: MainAxisSize.min,
            spacing: 10,
            children: [
              TextField(
                controller: usernameCtrl,
                decoration: const InputDecoration(hintText: '用户名'),
              ),
              SecretTextFormField(
                controller: passwordCtrl,
                decoration: const InputDecoration(hintText: '密码'),
              ),
              SegmentedControl<String>(
                value: role,
                segments: const [('user', '普通用户'), ('admin', '管理员')],
                onChanged: (v) => setDlgState(() => role = v),
              ),
            ],
          ),
        ),
      ),
    );
    final username = usernameCtrl.text.trim();
    final password = passwordCtrl.text;
    usernameCtrl.dispose();
    passwordCtrl.dispose();
    if (ok != true || username.isEmpty || password.isEmpty || !mounted) return;
    final client = c.api;
    if (client == null) return;
    setState(() => _busy = true);
    try {
      await client.adminCreateUser(
        username: username,
        password: password,
        role: role,
      );
      await c.refreshAdminData();
      AppHaptics.success();
    } catch (e) {
      if (mounted) {
        BannerHost.maybeOf(context)?.show('创建失败：$e', level: BannerLevel.error);
      }
    } finally {
      client.close();
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _deleteUser(AdminUser user) async {
    final ok = await showConfirmDialog(
      context: context,
      title: '删除用户',
      message: '确定删除用户「${user.username}」吗？',
      confirmLabel: '删除',
      destructive: true,
    );
    if (!ok || !mounted) return;
    final client = c.api;
    if (client == null) return;
    setState(() => _busy = true);
    try {
      await client.adminDeleteUser(user.id);
      await c.refreshAdminData();
      AppHaptics.success();
    } catch (e) {
      if (mounted) {
        BannerHost.maybeOf(context)?.show('删除失败：$e', level: BannerLevel.error);
      }
    } finally {
      client.close();
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: c,
      builder: (context, _) => AppPageScaffold(
        title: '用户管理',
        loading: _busy,
        actions: [
          IconButton(
            tooltip: '新建用户',
            icon: const GlyphIcon(AppGlyphs.add),
            onPressed: _createUser,
          ),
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
              items: [
                for (final user in c.adminUsers)
                  DecorationListItem(
                    title: Text(user.username),
                    subtitle: Text(
                      [
                        user.role,
                        if (user.email.isNotEmpty) user.email,
                        if (user.protected) '受保护账号',
                      ].join(' · '),
                    ),
                    trailing: user.protected
                        ? const StatusPill(label: '系统')
                        : IconButton(
                            tooltip: '删除用户',
                            icon: const GlyphIcon(AppGlyphs.trash, size: 18),
                            onPressed: () => _deleteUser(user),
                          ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _AdminSettingsSheet extends StatefulWidget {
  const _AdminSettingsSheet({required this.controller});
  final AppController controller;

  @override
  State<_AdminSettingsSheet> createState() => _AdminSettingsSheetState();
}

class _AdminSettingsSheetState extends State<_AdminSettingsSheet> {
  late AdminSettings _draft;
  late final TextEditingController _retentionCtrl;
  late final TextEditingController _maxPagesCtrl;
  late final TextEditingController _maxMbCtrl;
  late final TextEditingController _cssCtrl;
  late final TextEditingController _preprocessCmdCtrl;
  bool _saving = false;

  AppController get c => widget.controller;

  @override
  void initState() {
    super.initState();
    _draft = c.adminSettings ?? const AdminSettings();
    _retentionCtrl = TextEditingController(
      text: _draft.retentionDays.toString(),
    );
    _maxPagesCtrl = TextEditingController(
      text: _draft.maxPagesPerJob.toString(),
    );
    _maxMbCtrl = TextEditingController(
      text: (_draft.maxUploadBytes ~/ (1024 * 1024)).toString(),
    );
    _cssCtrl = TextEditingController(text: _draft.customCss);
    _preprocessCmdCtrl = TextEditingController(
      text: _draft.uploadPreprocessCmd,
    );
  }

  @override
  void dispose() {
    _retentionCtrl.dispose();
    _maxPagesCtrl.dispose();
    _maxMbCtrl.dispose();
    _cssCtrl.dispose();
    _preprocessCmdCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final client = c.api;
    if (client == null) return;
    setState(() => _saving = true);
    try {
      final updated = _draft.copyWith(
        retentionDays: int.tryParse(_retentionCtrl.text.trim()) ?? 0,
        maxPagesPerJob: int.tryParse(_maxPagesCtrl.text.trim()) ?? 0,
        maxUploadBytes:
            (int.tryParse(_maxMbCtrl.text.trim()) ?? 0) * 1024 * 1024,
        customCss: _cssCtrl.text,
        uploadPreprocessCmd: _preprocessCmdCtrl.text.trim(),
      );
      await client.adminUpdateSettings(updated);
      await c.refreshAdminData();
      AppHaptics.success();
      if (mounted) {
        BannerHost.maybeOf(context)?.show('系统设置已保存', level: BannerLevel.success);
        Navigator.of(context).pop();
      }
    } catch (e) {
      AppHaptics.error();
      if (mounted) {
        BannerHost.maybeOf(context)?.show('保存失败：$e', level: BannerLevel.error);
      }
    } finally {
      client.close();
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AppPageScaffold(
      title: '系统参数设置',
      loading: _saving,
      actions: [
        IconButton(
          tooltip: '保存',
          icon: const GlyphIcon(Glyphs.check),
          onPressed: _save,
        ),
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
            title: '开关项',
            items: [
              DecorationListItem(
                title: const Text('保存打印历史'),
                trailing: Switch(
                  value: _draft.saveHistory,
                  onChanged: (v) =>
                      setState(() => _draft = _draft.copyWith(saveHistory: v)),
                ),
              ),
              DecorationListItem(
                title: const Text('访客免登录模式'),
                trailing: Switch(
                  value: _draft.guestMode,
                  onChanged: (v) =>
                      setState(() => _draft = _draft.copyWith(guestMode: v)),
                ),
              ),
              DecorationListItem(
                title: const Text('全局允许字体缺失回退'),
                trailing: Switch(
                  value: _draft.allowFontFallback,
                  onChanged: (v) => setState(
                    () => _draft = _draft.copyWith(allowFontFallback: v),
                  ),
                ),
              ),
            ],
          ),
          generateSection(
            title: '配额与扩展',
            items: [
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: FilledInputTheme(
                  child: Column(
                    spacing: 10,
                    children: [
                      TextField(
                        controller: _retentionCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          hintText: '记录保留天数（0 = 不限）',
                        ),
                      ),
                      TextField(
                        controller: _maxPagesCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          hintText: '单任务最大页数（0 = 不限）',
                        ),
                      ),
                      TextField(
                        controller: _maxMbCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          hintText: '最大上传大小 MB（0 = 不限）',
                        ),
                      ),
                      TextField(
                        controller: _preprocessCmdCtrl,
                        decoration: const InputDecoration(
                          hintText: '上传预处理可执行文件绝对路径',
                        ),
                      ),
                      TextField(
                        controller: _cssCtrl,
                        maxLines: 3,
                        decoration: const InputDecoration(
                          hintText: 'Web 端自定义 CSS',
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _AdminDriversSheet extends StatefulWidget {
  const _AdminDriversSheet({required this.controller});
  final AppController controller;

  @override
  State<_AdminDriversSheet> createState() => _AdminDriversSheetState();
}

class _AdminDriversSheetState extends State<_AdminDriversSheet> {
  bool _busy = false;
  List<DetectedPrinter> _detected = [];
  DriverJobView? _activeJob;
  Timer? _jobTimer;

  AppController get c => widget.controller;

  @override
  void dispose() {
    _jobTimer?.cancel();
    super.dispose();
  }

  void _pollJob(String jobId) {
    _jobTimer?.cancel();
    _jobTimer = Timer.periodic(const Duration(seconds: 2), (_) async {
      final client = c.api;
      if (client == null) {
        _jobTimer?.cancel();
        return;
      }
      try {
        final view = await client.adminGetDriverJob(jobId);
        if (!mounted) return;
        setState(() => _activeJob = view);
        if (!view.isRunning) {
          _jobTimer?.cancel();
          await c.refreshAdminData();
          await c.refreshServerOverview(silent: true);
          if (view.isSucceeded) {
            AppHaptics.success();
          } else {
            AppHaptics.error();
          }
        }
      } catch (_) {
        _jobTimer?.cancel();
      } finally {
        client.close();
      }
    });
  }

  Future<void> _detectPrinters() async {
    final client = c.api;
    if (client == null) return;
    setState(() => _busy = true);
    try {
      final list = await client.adminDetectPrinters();
      if (mounted) setState(() => _detected = list);
      AppHaptics.success();
    } catch (e) {
      if (mounted) {
        BannerHost.maybeOf(context)?.show('检测失败：$e', level: BannerLevel.error);
      }
    } finally {
      client.close();
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _uploadDriverFile() async {
    final files = await NativeBridge.instance.pickFiles(allowMultiple: false);
    if (files.isEmpty || !mounted) return;
    final client = c.api;
    if (client == null) return;
    setState(() => _busy = true);
    try {
      final res = await client.adminUploadDriver(
        File(files.first.path),
        filename: files.first.filename,
      );
      await c.refreshAdminData();
      AppHaptics.success();
      if (mounted) {
        BannerHost.maybeOf(context)?.show(
          '驱动上传成功：${res['filename'] ?? files.first.filename}',
          level: BannerLevel.success,
        );
      }
    } catch (e) {
      AppHaptics.error();
      if (mounted) {
        BannerHost.maybeOf(context)?.show('上传失败：$e', level: BannerLevel.error);
      }
    } finally {
      client.close();
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _installOrRemoveDriver(DriverStatus d) async {
    final client = c.api;
    if (client == null) return;
    setState(() => _busy = true);
    try {
      final jobId = d.installed
          ? await client.adminRemoveDriver(d.name)
          : await client.adminInstallDriver(d.name);
      if (jobId.isNotEmpty) {
        _pollJob(jobId);
      }
    } catch (e) {
      if (mounted) {
        BannerHost.maybeOf(context)?.show('提交失败：$e', level: BannerLevel.error);
      }
    } finally {
      client.close();
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _setupDetected(DetectedPrinter p) async {
    final client = c.api;
    if (client == null) return;
    setState(() => _busy = true);
    try {
      final jobId = await client.adminSetupPrinter(
        deviceUri: p.deviceUri,
        driverName: p.matchedDriverName,
        manufacturer: p.manufacturer,
        model: p.model,
        deviceId: p.deviceId,
        printerName: p.suggestedName,
      );
      if (jobId.isNotEmpty) {
        _pollJob(jobId);
        if (mounted) {
          BannerHost.maybeOf(context)?.show('已提交一键配置任务', level: BannerLevel.info);
        }
      }
    } catch (e) {
      if (mounted) {
        BannerHost.maybeOf(context)?.show('配置失败：$e', level: BannerLevel.error);
      }
    } finally {
      client.close();
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: c,
      builder: (context, _) {
        final ov = c.driversOverview;
        return AppPageScaffold(
          title: '驱动与打印机配置',
          loading: _busy || (_activeJob?.isRunning ?? false),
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
                title: '快捷操作',
                items: [
                  DecorationListItem(
                    leading: const GlyphBadge(
                      glyph: AppGlyphs.printer,
                      tone: GlyphTone.connection,
                    ),
                    title: const Text('扫描已连接的 USB / 网络打印机'),
                    subtitle: Text(
                      _detected.isEmpty
                          ? '调用 lpinfo 探测设备并推荐 PPD 驱动'
                          : '已发现 ${_detected.length} 台设备',
                    ),
                    trailing: const GlyphIcon(Glyphs.chevronForward),
                    onPressed: _detectPrinters,
                  ),
                  DecorationListItem(
                    leading: const GlyphBadge(
                      glyph: AppGlyphs.folder,
                      tone: GlyphTone.data,
                    ),
                    title: const Text('上传自定义 .ppd / .deb 驱动包'),
                    trailing: const GlyphIcon(Glyphs.chevronForward),
                    onPressed: _uploadDriverFile,
                  ),
                ],
              ),
              if (_activeJob != null)
                generateSection(
                  title: '驱动任务日志 (${_activeJob!.status})',
                  items: [
                    DecorationListItem(
                      title: Text('${_activeJob!.kind} · ${_activeJob!.name}'),
                      subtitle: Text(
                        _activeJob!.log.isNotEmpty
                            ? _activeJob!.log
                            : _activeJob!.error,
                        maxLines: 10,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              if (_detected.isNotEmpty)
                generateSection(
                  title: '已检测到的打印机 (${_detected.length})',
                  items: [
                    for (final p in _detected)
                      DecorationListItem(
                        title: Text(p.displayName),
                        subtitle: Text(
                          [
                            p.driverState,
                            if (p.existingQueue.isNotEmpty)
                              '已有队列：${p.existingQueue}',
                            if (p.topCandidate != null)
                              p.topCandidate!.makeAndModel,
                          ].join(' · '),
                        ),
                        trailing: p.existingQueue.isNotEmpty
                            ? const StatusPill(
                                label: '已配置',
                                tone: StatusTone.success,
                              )
                            : TonalButton(
                                label: '一键配置',
                                onPressed: () => _setupDetected(p),
                              ),
                      ),
                  ],
                ),
              if (ov != null && ov.drivers.isNotEmpty)
                generateSection(
                  title: '内置驱动库 (${ov.currentArch})',
                  items: [
                    for (final d in ov.drivers)
                      DecorationListItem(
                        title: Text(d.displayName),
                        subtitle: Text(
                          d.description.isNotEmpty ? d.description : d.name,
                        ),
                        trailing: TonalButton(
                          label: d.installed ? '卸载' : '安装',
                          onPressed: d.supported
                              ? () => _installOrRemoveDriver(d)
                              : null,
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
}

class _AdminFontsSheet extends StatefulWidget {
  const _AdminFontsSheet({required this.controller});
  final AppController controller;

  @override
  State<_AdminFontsSheet> createState() => _AdminFontsSheetState();
}

class _AdminFontsSheetState extends State<_AdminFontsSheet> {
  bool _busy = false;
  AppController get c => widget.controller;

  Future<void> _uploadFonts() async {
    final files = await NativeBridge.instance.pickFiles(allowMultiple: true);
    if (files.isEmpty || !mounted) return;
    final client = c.api;
    if (client == null) return;
    setState(() => _busy = true);
    try {
      await client.adminUploadFonts([
        for (final f in files) (file: File(f.path), filename: f.filename),
      ]);
      await c.refreshAdminData();
      AppHaptics.success();
      if (mounted) {
        BannerHost.maybeOf(context)?.show('字体已上传并刷新缓存', level: BannerLevel.success);
      }
    } catch (e) {
      AppHaptics.error();
      if (mounted) {
        BannerHost.maybeOf(context)?.show('上传失败：$e', level: BannerLevel.error);
      }
    } finally {
      client.close();
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _refreshCache() async {
    final client = c.api;
    if (client == null) return;
    setState(() => _busy = true);
    try {
      final total = await client.adminRefreshFonts();
      await c.refreshAdminData();
      AppHaptics.success();
      if (mounted) {
        BannerHost.maybeOf(context)?.show(
          '字体缓存已刷新，共 $total 个字体族',
          level: BannerLevel.success,
        );
      }
    } catch (e) {
      if (mounted) {
        BannerHost.maybeOf(context)?.show('刷新失败：$e', level: BannerLevel.error);
      }
    } finally {
      client.close();
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _deleteFont(CustomFontItem font) async {
    final ok = await showConfirmDialog(
      context: context,
      title: '删除字体',
      message: '确定删除「${font.displayName}」吗？',
      confirmLabel: '删除',
      destructive: true,
    );
    if (!ok || !mounted) return;
    final client = c.api;
    if (client == null) return;
    setState(() => _busy = true);
    try {
      await client.adminDeleteFont(font.name);
      await c.refreshAdminData();
      AppHaptics.success();
    } catch (e) {
      if (mounted) {
        BannerHost.maybeOf(context)?.show('删除失败：$e', level: BannerLevel.error);
      }
    } finally {
      client.close();
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: c,
      builder: (context, _) {
        final fonts = c.fontList?.customFonts ?? const <CustomFontItem>[];
        return AppPageScaffold(
          title: '字体管理',
          loading: _busy,
          actions: [
            IconButton(
              tooltip: '上传字体 (.ttf/.ttc/.otf)',
              icon: const GlyphIcon(AppGlyphs.add),
              onPressed: _uploadFonts,
            ),
            IconButton(
              tooltip: '刷新字体缓存',
              icon: const GlyphIcon(AppGlyphs.refresh),
              onPressed: _refreshCache,
            ),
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
                title:
                    '自定义字体 (${fonts.length}) · 系统字体族 ${c.fontList?.totalSystemFamilies ?? 0}',
                items: [
                  if (fonts.isEmpty)
                    const DecorationListItem(
                      title: Text('暂无自定义字体'),
                      subtitle: Text('点击右上角 + 上传 TTF / TTC / OTF 字体'),
                    )
                  else
                    for (final f in fonts)
                      DecorationListItem(
                        title: Text(f.displayName),
                        subtitle: Text(
                          '${f.name} · ${f.format} · ${formatBytes(f.sizeBytes)}',
                        ),
                        trailing: IconButton(
                          tooltip: '删除字体',
                          icon: const GlyphIcon(AppGlyphs.trash, size: 18),
                          onPressed: () => _deleteFont(f),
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
}
