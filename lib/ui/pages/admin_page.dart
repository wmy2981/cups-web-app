import 'dart:async';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:prism_ui/prism_ui.dart';

import '../../models/cups_models.dart';
import '../../services/haptics.dart';
import '../../services/native_bridge.dart';
import '../../state/app_controller.dart';
import '../app_glyphs.dart';
import '../widgets/common_widgets.dart';
import '../widgets/flclash_list_item.dart';

typedef _UserFormData = ({
  String username,
  String password,
  String role,
  String contactName,
  String phone,
  String email,
});

String _connectionLabel(DetectedPrinter p) {
  final conn = p.connection.toLowerCase();
  final scheme = p.scheme.toLowerCase();
  if (conn == 'usb' || scheme == 'usb') return 'USB';
  if (conn == 'network') return '网络';
  if (conn.isNotEmpty) return p.connection;
  if (scheme.isNotEmpty) return scheme.toUpperCase();
  return '未知连接';
}

bool _isExpiredIso(String iso) {
  if (iso.isEmpty) return false;
  final dt = DateTime.tryParse(iso);
  if (dt == null) return false;
  return dt.isBefore(DateTime.now());
}

String _driverStateLabel(DetectedPrinter p) {
  switch (p.driverState) {
    case 'ready':
      return '驱动就绪';
    case 'driverless':
      return 'IPP 免驱';
    case 'needsVendorDriver':
      return '需安装驱动';
    case 'unmatched':
      return '未匹配驱动';
  }
  if (p.hasDriver) return '驱动就绪';
  if (p.matchedDriverName.isNotEmpty) return '推荐安装';
  return '状态未知';
}

StatusTone _driverStateTone(DetectedPrinter p) {
  switch (p.driverState) {
    case 'ready':
      return StatusTone.success;
    case 'driverless':
      return StatusTone.accent;
    case 'needsVendorDriver':
      return StatusTone.warning;
    case 'unmatched':
      return StatusTone.error;
  }
  if (p.hasDriver) return StatusTone.success;
  if (p.matchedDriverName.isNotEmpty) return StatusTone.warning;
  return StatusTone.neutral;
}

String _confidenceLabel(String confidence) {
  switch (confidence.toLowerCase()) {
    case 'high':
      return '精确匹配';
    case 'medium':
      return '可能匹配';
    case 'low':
      return '通用回退';
  }
  return confidence;
}

StatusTone _confidenceTone(String confidence) {
  switch (confidence.toLowerCase()) {
    case 'high':
      return StatusTone.success;
    case 'medium':
      return StatusTone.warning;
  }
  return StatusTone.neutral;
}

String _restoreModeLabel(String mode) {
  switch (mode) {
    case 'package':
      return '包恢复';
    case 'hybrid':
      return '包 + 文件恢复';
    case 'files':
      return '文件恢复';
  }
  return mode;
}

String _jobKindLabel(String kind) {
  switch (kind) {
    case 'install':
      return '安装';
    case 'remove':
      return '卸载';
    case 'setup':
      return '配置打印机';
    case 'prepare':
      return '准备 HPLIP 插件';
  }
  return '驱动任务';
}

String _fnosSharingMessage(String state) {
  switch (state) {
    case 'on':
      return '队列共享已开启，局域网设备可通过 AirPrint / IPP 发现并打印这些队列。';
    case 'ipp-only':
      return '当前仅开放 IPP 共享（未开启 AirPrint 发现）。';
    case 'port-conflict':
      return '共享端口存在冲突，部分发现功能可能不可用。';
    case 'off':
      return '队列共享已关闭。';
  }
  return '';
}

String _driverSubtitle(DriverStatus d, String currentArch) {
  final lines = <String>[];
  if (d.description.isNotEmpty) lines.add(d.description);
  final meta = <String>[
    if (d.needCompile) '需要编译',
    if (d.arch.isNotEmpty) '架构：${d.arch.join(', ')}',
  ];
  if (meta.isNotEmpty) lines.add(meta.join(' · '));
  if (d.installed) {
    lines.add(
      '已安装${d.installedAt.isNotEmpty ? ' · ${formatIsoShort(d.installedAt)}' : ''}',
    );
    if (d.installedArch.isNotEmpty &&
        currentArch.isNotEmpty &&
        d.installedArch != currentArch) {
      lines.add('架构不匹配：已安装 ${d.installedArch}，当前 $currentArch，建议重新安装。');
    }
    if (d.restoreMode.isNotEmpty) {
      final packages = d.packageCount > 0 ? ' · ${d.packageCount} 个包' : '';
      lines.add('重启恢复：${_restoreModeLabel(d.restoreMode)}$packages');
    } else {
      lines.add('旧版快照，建议重新安装以启用重启自动恢复。');
    }
  } else {
    lines.add('未安装');
    if (!d.supported) {
      lines.add('当前架构 $currentArch 不支持该驱动。');
    } else if (!d.hasScript) {
      lines.add('镜像未包含该驱动的安装脚本，无法安装。');
    }
  }
  return lines.join('\n');
}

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
      title: '清理历史数据',
      message: '将清理已保存的打印历史与缓存文件，确定继续吗？',
      confirmLabel: '清理',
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
        showAppToast(context, '已清理 $deleted 条记录', level: BannerLevel.success);
      }
    } catch (e) {
      AppHaptics.error();
      if (mounted) showAppToast(context, '清理失败：$e', level: BannerLevel.error);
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

  Future<void> _openApiKeysSheet() async {
    AppHaptics.light();
    await showSheet<void>(
      context: context,
      props: const SheetProps(detents: [0.75, 0.93]),
      builder: (_) => _AdminApiKeysSheet(controller: c),
    );
  }

  Future<void> _openDocumentComponentSheet() async {
    AppHaptics.light();
    await showSheet<void>(
      context: context,
      props: const SheetProps(detents: [0.65, 0.9]),
      builder: (_) => _AdminDocumentComponentSheet(controller: c),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: c,
      builder: (context, _) {
        final vc = c.versionCheck;
        final driverManagement = c.authConfig.driverManagementEnabled;
        final docComp = c.documentComponent;
        return AppPageScaffold(
          title: '管理',
          loading: _busy,
          iconActions: [
            IconButtonData(
              glyph: AppGlyphs.refresh,
              tooltip: '刷新',
              onPressed: () {
                AppHaptics.light();
                _refresh();
              },
            ),
          ],
          body: AppContentView(
            onRefresh: () async {
              AppHaptics.light();
              await _refresh();
            },
            children: [
              if (c.activeServer == null)
                generateSection(
                  items: const [DecorationListItem(title: Text('未连接服务器'))],
                )
              else ...[
                generateSection(
                  title: '账户',
                  items: [
                    DecorationListItem(
                      leading: const AppIconBadge(
                        icon: AppIcons.users,
                        tone: GlyphTone.connection,
                      ),
                      title: Text(c.currentUser?.username ?? '未登录'),
                      subtitle: c.serverVersion.isNotEmpty
                          ? Text(c.serverVersion)
                          : null,
                      trailing: StatusPill(
                        label: c.isAdmin ? '管理员' : (c.isGuest ? '访客' : '成员'),
                        tone: c.isAdmin
                            ? StatusTone.accent
                            : (c.isGuest
                                  ? StatusTone.warning
                                  : StatusTone.neutral),
                      ),
                    ),
                    DecorationListItem(
                      leading: const AppIcon(
                        AppIcons.externalLink,
                        size: 20,
                      ),
                      title: const Text('打开网页管理'),
                      trailing: const AppIcon(AppIcons.chevronForward),
                      onPressed: () {
                        AppHaptics.selection();
                        NativeBridge.instance.openInAppBrowser(
                          c.activeServer!.normalizedBaseUrl,
                          toolbarColor: context.colorScheme.surface,
                        );
                      },
                    ),
                  ],
                ),
                if (c.isAdmin) ...[
                  generateSection(
                    title: '服务管理',
                    items: [
                      DecorationListItem(
                        leading: const AppIconBadge(
                          icon: AppIcons.key,
                          tone: GlyphTone.system,
                        ),
                        title: const Text('API 密钥'),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          spacing: 6,
                          children: [
                            if (c.apiKeys.isNotEmpty)
                              Text(
                                '${c.apiKeys.length}',
                                style: context.listValueStyle,
                              ),
                            const AppIcon(AppIcons.chevronForward),
                          ],
                        ),
                        onPressed: _openApiKeysSheet,
                      ),
                      DecorationListItem(
                        leading: const AppIconBadge(
                          icon: AppIcons.users,
                          tone: GlyphTone.data,
                        ),
                        title: const Text('用户'),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          spacing: 6,
                          children: [
                            if (c.adminUsers.isNotEmpty)
                              Text(
                                '${c.adminUsers.length}',
                                style: context.listValueStyle,
                              ),
                            const AppIcon(AppIcons.chevronForward),
                          ],
                        ),
                        onPressed: _openUsersSheet,
                      ),
                      DecorationListItem(
                        leading: const AppIconBadge(
                          icon: AppIcons.sliders,
                          tone: GlyphTone.settings,
                        ),
                        title: const Text('系统配置'),
                        trailing: const AppIcon(AppIcons.chevronForward),
                        onPressed: _openSystemSettingsSheet,
                      ),
                      if (driverManagement)
                        DecorationListItem(
                          leading: const AppIconBadge(
                            icon: AppIcons.printer,
                            tone: GlyphTone.connection,
                          ),
                          title: const Text('驱动与打印机'),
                          trailing: const AppIcon(AppIcons.chevronForward),
                          onPressed: _openDriversSheet,
                        )
                      else
                        const DecorationListItem(
                          leading: AppIconBadge(
                            icon: AppIcons.printer,
                            tone: GlyphTone.connection,
                          ),
                          title: Text('驱动与打印机'),
                          subtitle: Text(
                            '当前部署未启用驱动与打印机管理功能。',
                          ),
                        ),
                      DecorationListItem(
                        leading: const AppIconBadge(
                          icon: AppIcons.font,
                          tone: GlyphTone.system,
                        ),
                        title: const Text('字体'),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          spacing: 6,
                          children: [
                            if (c.fontList != null)
                              Text(
                                '${c.fontList!.customFonts.length}',
                                style: context.listValueStyle,
                              ),
                            const AppIcon(AppIcons.chevronForward),
                          ],
                        ),
                        onPressed: _openFontsSheet,
                      ),
                      if (docComp != null && docComp.sha256.isNotEmpty)
                        DecorationListItem(
                          leading: const AppIconBadge(
                            icon: AppIcons.document,
                            tone: GlyphTone.data,
                          ),
                          title: const Text('浏览器文档转换组件'),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            spacing: 6,
                            children: [
                              StatusPill(
                                label: docComp.installed ? '已安装' : '未安装',
                                tone: docComp.installed
                                    ? StatusTone.success
                                    : StatusTone.warning,
                              ),
                              const AppIcon(AppIcons.chevronForward),
                            ],
                          ),
                          onPressed: _openDocumentComponentSheet,
                        ),
                      DecorationListItem(
                        leading: const AppIconBadge(
                          icon: AppIcons.trash,
                          tone: GlyphTone.system,
                        ),
                        title: const Text('清理历史数据'),
                        trailing: const AppIcon(AppIcons.chevronForward),
                        onPressed: _runCleanup,
                      ),
                    ],
                  ),
                  if (vc != null)
                    generateSection(
                      title: '服务版本',
                      last: true,
                      items: [
                        DecorationListItem(
                          title: Text(c.serverVersion),
                          subtitle: vc.status == 'available'
                              ? Text('新版本 ${vc.targetVersion}')
                              : null,
                          trailing: StatusPill(
                            label: vc.status == 'available' ? '可更新' : '最新',
                            tone: vc.status == 'available'
                                ? StatusTone.warning
                                : StatusTone.success,
                          ),
                          onPressed: vc.releaseUrl.isNotEmpty
                              ? () =>
                                    NativeBridge.instance.openInAppBrowser(
                                      vc.releaseUrl,
                                      toolbarColor: context.colorScheme.surface,
                                    )
                              : null,
                        ),
                      ],
                    ),
                ],
              ],
            ],
          ),
        );
      },
    );
  }
}

class _AdminApiKeysSheet extends StatefulWidget {
  const _AdminApiKeysSheet({required this.controller});
  final AppController controller;

  @override
  State<_AdminApiKeysSheet> createState() => _AdminApiKeysSheetState();
}

class _AdminApiKeysSheetState extends State<_AdminApiKeysSheet> {
  bool _busy = false;
  AppController get c => widget.controller;

  Future<void> _refresh() async {
    setState(() => _busy = true);
    try {
      await c.refreshAdminData();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _keyRow(ApiKeyEntry key) {
    final expired = key.expiresAt.isNotEmpty && _isExpiredIso(key.expiresAt);
    final expiryText = formatIsoShort(key.expiresAt);
    final expiryDate = expiryText.contains(' ')
        ? expiryText.split(' ').first
        : expiryText;
    final lines = <String>[
      key.prefix,
      if (key.createdAt.isNotEmpty) '创建于 ${formatIsoShort(key.createdAt)}',
      if (key.lastUsedAt.isNotEmpty)
        '最近使用 ${formatIsoShort(key.lastUsedAt)}'
            '${key.lastUsedIp.isNotEmpty ? ' · ${key.lastUsedIp}' : ''}'
      else
        '尚未使用',
      if (expired) '已于 ${formatIsoShort(key.expiresAt)} 过期',
    ];
    return DecorationListItem(
      leading: const AppIcon(AppIcons.key, size: 20),
      title: Row(
        children: [
          Flexible(
            child: Text(key.name, maxLines: 1, overflow: TextOverflow.ellipsis),
          ),
          const SizedBox(width: 6),
          if (key.expiresAt.isEmpty)
            const StatusPill(label: '永不过期', tone: StatusTone.success)
          else if (expired)
            const StatusPill(label: '已过期', tone: StatusTone.error)
          else
            StatusPill(label: '有效期至 $expiryDate', tone: StatusTone.warning),
        ],
      ),
      subtitle: Text(lines.join('\n')),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: c,
      builder: (context, _) => AppPageScaffold(
        title: 'API 密钥',
        loading: _busy,
        actions: [
          IconButton(
            tooltip: '刷新',
            icon: const AppIcon(AppIcons.refresh),
            onPressed: _refresh,
          ),
          if (shouldShowSheetCloseButton(context))
            IconButton(
              tooltip: '关闭',
              icon: const AppIcon(AppIcons.close),
              onPressed: () => Navigator.of(context).pop(),
            ),
        ],
        body: AppContentView(
          children: [
            generateSection(
              title: '说明',
              items: [
                const DecorationListItem(
                  leading: AppIcon(AppIcons.info, size: 20),
                  title: Text('密钥管理方式'),
                  subtitle: Text('创建或撤销密钥需在浏览器登录后操作；服务端禁止通过 API 密钥创建或删除密钥。'),
                ),
                DecorationListItem(
                  leading: const AppIcon(AppIcons.externalLink, size: 20),
                  title: const Text('在浏览器中管理密钥'),
                  trailing: const AppIcon(AppIcons.chevronForward),
                  onPressed: () {
                    AppHaptics.selection();
                    NativeBridge.instance.openInAppBrowser(
                      c.activeServer!.normalizedBaseUrl,
                      toolbarColor: context.colorScheme.surface,
                    );
                  },
                ),
              ],
            ),
            generateSection(
              title: c.apiKeys.isEmpty ? '密钥列表' : '密钥列表 (${c.apiKeys.length})',
              last: true,
              items: [
                if (c.apiKeys.isEmpty)
                  const DecorationListItem(
                    leading: AppIcon(AppIcons.key, size: 20),
                    title: Text('暂无 API 密钥'),
                    subtitle: Text('可在浏览器登录后创建'),
                  )
                else
                  for (final key in c.apiKeys) _keyRow(key),
              ],
            ),
          ],
        ),
      ),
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

  bool _canEditUser(AdminUser user) =>
      !user.protected || user.username == 'admin';

  bool _canDeleteUser(AdminUser user) => !user.protected;

  Future<_UserFormData?> _showUserForm({AdminUser? user}) async {
    final editing = user != null;
    final protected = user?.protected ?? false;
    final usernameCtrl = TextEditingController(text: user?.username ?? '');
    final passwordCtrl = TextEditingController();
    final contactCtrl = TextEditingController(text: user?.contactName ?? '');
    final phoneCtrl = TextEditingController(text: user?.phone ?? '');
    final emailCtrl = TextEditingController(text: user?.email ?? '');
    var role = user?.role ?? 'user';
    String? error;

    final result = await showFloatingDialog<_UserFormData>(
      context: context,
      child: StatefulBuilder(
        builder: (ctx, setDlgState) {
          void submit() {
            final username = usernameCtrl.text.trim();
            final password = passwordCtrl.text;
            final email = emailCtrl.text.trim();
            String? validation;
            if (username.isEmpty) {
              validation = '请输入用户名';
            } else if (!editing && password.isEmpty) {
              validation = '请输入密码';
            } else if (email.isNotEmpty &&
                !RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(email)) {
              validation = '邮箱格式不正确';
            }
            if (validation != null) {
              setDlgState(() => error = validation);
              return;
            }
            AppHaptics.selection();
            Navigator.of(ctx).pop<_UserFormData>((
              username: username,
              password: password,
              role: protected ? (user?.role ?? 'admin') : role,
              contactName: contactCtrl.text.trim(),
              phone: phoneCtrl.text.trim(),
              email: email,
            ));
          }

          return AlertDialog(
            title: editing ? '编辑用户' : '新建用户',
            hasFields: true,
            actions: [
              TextButton(
                onPressed: () {
                  AppHaptics.selection();
                  Navigator.of(ctx).pop();
                },
                child: const Text('取消'),
              ),
              TextButton(onPressed: submit, child: Text(editing ? '保存' : '创建')),
            ],
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 10,
              children: [
                if (error != null)
                  Text(
                    error!,
                    style: AppTextStyle.footnote
                        .of(ctx)
                        .copyWith(color: ctx.colorScheme.error),
                  ),
                TextField(
                  controller: usernameCtrl,
                  enabled: !protected,
                  decoration: InputDecoration(
                    hintText: protected ? '用户名（系统账号不可修改）' : '用户名',
                  ),
                ),
                SecretTextFormField(
                  controller: passwordCtrl,
                  decoration: InputDecoration(
                    hintText: editing ? '新密码（留空则不修改）' : '密码',
                  ),
                ),
                Row(
                  children: [
                    Text('角色', style: AppTextStyle.subheadline.of(ctx)),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Align(
                        alignment: Alignment.centerRight,
                        child: protected
                            ? const OptionsValueButton(
                                label: '管理员',
                                onPressed: null,
                              )
                            : PopupAnchor(
                                bare: true,
                                targetBuilder: (open) => OptionsValueButton(
                                  label: role == 'admin' ? '管理员' : '成员',
                                  onPressed: () {
                                    AppHaptics.selection();
                                    open();
                                  },
                                ),
                                popupBuilder: (_) => PopupMenu(
                                  items: [
                                    PopupMenuItem(
                                      label: '成员',
                                      subtitle: '可打印、扫描并查看自己的任务',
                                      checked: role == 'user',
                                      onPressed: () {
                                        AppHaptics.selection();
                                        if (ctx.mounted) {
                                          setDlgState(() => role = 'user');
                                        }
                                      },
                                    ),
                                    PopupMenuItem(
                                      label: '管理员',
                                      subtitle: '可管理用户、驱动、字体与系统配置',
                                      checked: role == 'admin',
                                      onPressed: () {
                                        AppHaptics.selection();
                                        if (ctx.mounted) {
                                          setDlgState(() => role = 'admin');
                                        }
                                      },
                                    ),
                                  ],
                                ),
                              ),
                      ),
                    ),
                  ],
                ),
                TextField(
                  controller: contactCtrl,
                  decoration: const InputDecoration(hintText: '联系人姓名'),
                ),
                TextField(
                  controller: phoneCtrl,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(hintText: '联系电话'),
                ),
                TextField(
                  controller: emailCtrl,
                  keyboardType: TextInputType.emailAddress,
                  decoration: const InputDecoration(hintText: '邮箱'),
                ),
                if (protected)
                  Text(
                    '系统账号的用户名与角色不可修改。',
                    style: AppTextStyle.footnote.of(ctx),
                  ),
                if (editing)
                  Text('密码留空表示保持原密码不变。', style: AppTextStyle.footnote.of(ctx)),
              ],
            ),
          );
        },
      ),
    );

    usernameCtrl.dispose();
    passwordCtrl.dispose();
    contactCtrl.dispose();
    phoneCtrl.dispose();
    emailCtrl.dispose();
    return result;
  }

  Future<void> _createUser() async {
    final form = await _showUserForm();
    if (form == null || !mounted) return;
    final client = c.api;
    if (client == null) return;
    setState(() => _busy = true);
    try {
      await client.adminCreateUser(
        username: form.username,
        password: form.password,
        role: form.role,
        contactName: form.contactName,
        phone: form.phone,
        email: form.email,
      );
      await c.refreshAdminData();
      AppHaptics.success();
      if (mounted) {
        showAppToast(
          context,
          '已创建用户 ${form.username}',
          level: BannerLevel.success,
        );
      }
    } catch (e) {
      AppHaptics.error();
      if (mounted) showAppToast(context, '创建失败：$e', level: BannerLevel.error);
    } finally {
      client.close();
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _editUser(AdminUser user) async {
    if (!_canEditUser(user)) return;
    final form = await _showUserForm(user: user);
    if (form == null || !mounted) return;
    final client = c.api;
    if (client == null) return;
    setState(() => _busy = true);
    try {
      await client.adminUpdateUser(
        user.id,
        username: form.username,
        password: form.password,
        role: form.role,
        contactName: form.contactName,
        phone: form.phone,
        email: form.email,
      );
      await c.refreshAdminData();
      AppHaptics.success();
      if (mounted) {
        showAppToast(
          context,
          '已更新用户 ${form.username}',
          level: BannerLevel.success,
        );
      }
    } catch (e) {
      AppHaptics.error();
      if (mounted) showAppToast(context, '保存失败：$e', level: BannerLevel.error);
    } finally {
      client.close();
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _deleteUser(AdminUser user) async {
    if (!_canDeleteUser(user)) return;
    final ok = await showConfirmDialog(
      context: context,
      title: '删除用户',
      message: '确定删除「${user.username}」吗？此操作不可撤销。',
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
      if (mounted) {
        showAppToast(
          context,
          '已删除用户 ${user.username}',
          level: BannerLevel.success,
        );
      }
    } catch (e) {
      AppHaptics.error();
      if (mounted) showAppToast(context, '删除失败：$e', level: BannerLevel.error);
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
        title: '用户',
        loading: _busy,
        actions: [
          IconButton(
            tooltip: '新建',
            icon: const AppIcon(AppIcons.add),
            onPressed: _busy ? null : _createUser,
          ),
          if (shouldShowSheetCloseButton(context))
            IconButton(
              tooltip: '关闭',
              icon: const AppIcon(AppIcons.close),
              onPressed: () => Navigator.of(context).pop(),
            ),
        ],
        body: AppContentView(
          children: [
            generateSection(
              items: [
                for (final user in c.adminUsers)
                  DecorationListItem(
                    title: Row(
                      children: [
                        Flexible(
                          child: Text(
                            user.username,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 6),
                        StatusPill(
                          label: user.role == 'admin'
                              ? '管理员'
                              : (user.role == 'guest' ? '访客' : '成员'),
                          tone: user.role == 'admin'
                              ? StatusTone.accent
                              : StatusTone.neutral,
                        ),
                      ],
                    ),
                    subtitle: Text(
                      [
                        [
                          if (user.contactName.isNotEmpty) user.contactName,
                          if (user.phone.isNotEmpty) user.phone,
                          if (user.email.isNotEmpty) user.email,
                        ].join(' · ').ifEmpty('未填写联系方式'),
                        if (user.createdAt.isNotEmpty)
                          '创建于 ${formatIsoShort(user.createdAt)}',
                      ].join('\n'),
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      spacing: 2,
                      children: [
                        if (user.protected) const StatusPill(label: '系统'),
                        if (_canEditUser(user))
                          IconButton(
                            tooltip: '编辑',
                            icon: const AppIcon(AppIcons.compose),
                            onPressed: _busy ? null : () => _editUser(user),
                          ),
                        if (_canDeleteUser(user))
                          IconButton(
                            tooltip: '删除',
                            icon: const AppIcon(AppIcons.trash),
                            onPressed: _busy ? null : () => _deleteUser(user),
                          ),
                      ],
                    ),
                  ),
                if (c.adminUsers.isEmpty)
                  const DecorationListItem(title: Text('暂无用户')),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

extension on String {
  String ifEmpty(String fallback) => isEmpty ? fallback : this;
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
  late final TextEditingController _preprocessTimeoutCtrl;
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
    _preprocessTimeoutCtrl = TextEditingController(
      text: _draft.uploadPreprocessTimeoutSec.toString(),
    );
  }

  @override
  void dispose() {
    _retentionCtrl.dispose();
    _maxPagesCtrl.dispose();
    _maxMbCtrl.dispose();
    _cssCtrl.dispose();
    _preprocessCmdCtrl.dispose();
    _preprocessTimeoutCtrl.dispose();
    super.dispose();
  }

  int get _preprocessTimeout {
    final parsed = int.tryParse(_preprocessTimeoutCtrl.text.trim());
    if (parsed == null || parsed < 1) return 30;
    if (parsed > 60) return 60;
    return parsed;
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
        uploadPreprocessTimeoutSec: _preprocessTimeout,
      );
      await client.adminUpdateSettings(updated);
      await c.refreshAdminData();
      AppHaptics.success();
      if (mounted) {
        showAppToast(context, '已保存', level: BannerLevel.success);
        Navigator.of(context).pop();
      }
    } catch (e) {
      AppHaptics.error();
      if (mounted) showAppToast(context, '保存失败：$e', level: BannerLevel.error);
    } finally {
      client.close();
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AppPageScaffold(
      title: '系统配置',
      loading: _saving,
      actions: [
        IconButton(
          tooltip: '保存',
          icon: const AppIcon(AppIcons.check),
          onPressed: _save,
        ),
        if (shouldShowSheetCloseButton(context))
          IconButton(
            tooltip: '关闭',
            icon: const AppIcon(AppIcons.close),
            onPressed: () => Navigator.of(context).pop(),
          ),
      ],
      body: AppContentView(
        children: [
          generateSection(
            title: '常规',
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
                title: const Text('访客模式'),
                trailing: Switch(
                  value: _draft.guestMode,
                  onChanged: (v) =>
                      setState(() => _draft = _draft.copyWith(guestMode: v)),
                ),
              ),
              DecorationListItem(
                title: const Text('允许字体回退'),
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
            title: '配额',
            items: [
              AppInputListItem(
                label: '保留天数',
                controller: _retentionCtrl,
                hintText: '0 表示不限',
                keyboardType: TextInputType.number,
                textAlign: TextAlign.end,
              ),
              AppInputListItem(
                label: '单次页数上限',
                controller: _maxPagesCtrl,
                hintText: '0 表示不限',
                keyboardType: TextInputType.number,
                textAlign: TextAlign.end,
              ),
              AppInputListItem(
                label: '上传上限 (MB)',
                controller: _maxMbCtrl,
                hintText: '0 表示不限',
                keyboardType: TextInputType.number,
                textAlign: TextAlign.end,
              ),
            ],
          ),
          generateSection(
            title: '高级',
            last: true,
            items: [
              AppInputListItem(
                label: '预处理命令',
                controller: _preprocessCmdCtrl,
                hintText: '可选路径',
                textAlign: TextAlign.end,
              ),
              AppInputListItem(
                label: '预处理超时',
                controller: _preprocessTimeoutCtrl,
                hintText: '1-60 秒，默认 30',
                keyboardType: TextInputType.number,
                textAlign: TextAlign.end,
              ),
              AppInputListItem(
                label: '自定义样式',
                controller: _cssCtrl,
                hintText: 'CSS',
                maxLines: 3,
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
  bool _scanning = false;
  bool _scanDone = false;
  bool _queueUpdating = false;
  bool _polling = false;
  List<DetectedPrinter> _detected = [];
  DriverJobView? _activeJob;
  Timer? _jobTimer;

  // PPD candidate picker (rendered inline in this sheet, no nested sheet).
  DetectedPrinter? _pickerPrinter;
  PpdCandidatesResponse? _pickerData;
  String? _pickerError;
  bool _pickerLoading = false;
  String _pickerSelected = '';
  final TextEditingController _pickerNameCtrl = TextEditingController();

  AppController get c => widget.controller;

  @override
  void dispose() {
    _jobTimer?.cancel();
    _pickerNameCtrl.dispose();
    super.dispose();
  }

  // ── Job polling ──────────────────────────────────────────────────────────

  void _watchJob(String jobId, {void Function(DriverJobView job)? onFinished}) {
    _jobTimer?.cancel();
    _polling = false;
    if (mounted) setState(() => _activeJob = null);

    Future<void> poll() async {
      if (_polling) return;
      final client = c.api;
      if (client == null) {
        _jobTimer?.cancel();
        _jobTimer = null;
        return;
      }
      _polling = true;
      try {
        final view = await client.adminGetDriverJob(jobId);
        if (!mounted) return;
        setState(() => _activeJob = view);
        if (!view.isRunning) {
          _jobTimer?.cancel();
          _jobTimer = null;
          await c.refreshAdminData();
          await c.refreshServerOverview(silent: true);
          if (!mounted) return;
          if (view.isSucceeded) {
            AppHaptics.success();
          } else {
            AppHaptics.error();
            showAppToast(
              context,
              '任务失败：${view.error.isNotEmpty ? view.error : '未知错误'}',
              level: BannerLevel.error,
            );
          }
          onFinished?.call(view);
        }
      } catch (e) {
        _jobTimer?.cancel();
        _jobTimer = null;
        if (mounted) {
          showAppToast(context, '任务状态查询失败：$e', level: BannerLevel.error);
        }
      } finally {
        client.close();
        _polling = false;
      }
    }

    _jobTimer = Timer.periodic(const Duration(seconds: 2), (_) => poll());
    poll();
  }

  /// Submits a driver job. Returns its id, or `null` when a 409 busy response
  /// was attached to the already-running job instead.
  Future<String?> _submitDriverJob(Future<String> Function() submit) async {
    try {
      final jobId = await submit();
      if (jobId.isEmpty) {
        if (mounted) {
          showAppToast(context, '服务器未返回任务 ID', level: BannerLevel.error);
        }
        return null;
      }
      return jobId;
    } on CupsApiException catch (e) {
      final existing = e.jobId;
      if (existing != null && existing.isNotEmpty) {
        _watchJob(existing);
        if (mounted) {
          showAppToast(context, '已有驱动任务正在执行，已切换到该任务', level: BannerLevel.info);
        }
        return null;
      }
      rethrow;
    }
  }

  Future<void> _showLogDialog(String title, String log) async {
    final text = log.trim();
    if (text.isEmpty || !mounted) return;
    AppHaptics.light();
    await showFloatingDialog<void>(
      context: context,
      child: Builder(
        builder: (dialogCtx) => AlertDialog(
          title: title,
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogCtx).pop(),
              child: const Text('关闭'),
            ),
          ],
          child: Text(text, style: AppTextStyle.footnote.of(dialogCtx)),
        ),
      ),
    );
  }

  // ── Detected printers & PPD picker ───────────────────────────────────────

  Future<void> _detectPrinters({bool silent = false}) async {
    final client = c.api;
    if (client == null) return;
    if (!silent && mounted) {
      setState(() {
        _scanning = true;
        _scanDone = false;
        _detected = [];
      });
    }
    try {
      final list = await client.adminDetectPrinters();
      if (!mounted) return;
      setState(() {
        _detected = list;
        _scanDone = true;
        _scanning = false;
      });
      if (!silent) AppHaptics.success();
    } catch (e) {
      if (mounted) {
        setState(() {
          _scanning = false;
          _scanDone = true;
        });
        if (!silent) {
          showAppToast(context, '探测失败：$e', level: BannerLevel.error);
        }
      }
    } finally {
      client.close();
    }
  }

  Future<void> _openManualAdd() async {
    final uriCtrl = TextEditingController();
    final modelCtrl = TextEditingController();
    String? error;
    final result = await showFloatingDialog<({String uri, String model})>(
      context: context,
      child: StatefulBuilder(
        builder: (ctx, setDlgState) {
          void submit() {
            final uri = uriCtrl.text.trim();
            if (uri.isEmpty || !uri.contains('://')) {
              setDlgState(
                () => error = '请输入有效的设备 URI（例如 ipp://192.168.1.100/ipp/print）',
              );
              return;
            }
            AppHaptics.selection();
            Navigator.of(ctx).pop((uri: uri, model: modelCtrl.text.trim()));
          }

          return AlertDialog(
            title: '手动添加打印机',
            hasFields: true,
            actions: [
              TextButton(
                onPressed: () {
                  AppHaptics.selection();
                  Navigator.of(ctx).pop();
                },
                child: const Text('取消'),
              ),
              TextButton(onPressed: submit, child: const Text('下一步')),
            ],
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 10,
              children: [
                if (error != null)
                  Text(
                    error!,
                    style: AppTextStyle.footnote
                        .of(ctx)
                        .copyWith(color: ctx.colorScheme.error),
                  ),
                TextField(
                  controller: uriCtrl,
                  decoration: const InputDecoration(
                    hintText: '设备 URI，例如 ipp://192.168.1.100/ipp/print',
                  ),
                ),
                TextField(
                  controller: modelCtrl,
                  decoration: const InputDecoration(
                    hintText: '打印机型号（可选，用于匹配 PPD）',
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
    uriCtrl.dispose();
    modelCtrl.dispose();
    if (result == null || !mounted) return;
    await _openPicker(
      DetectedPrinter(deviceUri: result.uri, model: result.model),
    );
  }

  Future<void> _openPicker(DetectedPrinter p) async {
    AppHaptics.light();
    _pickerNameCtrl.text = p.suggestedName;
    setState(() {
      _pickerPrinter = p;
      _pickerData = null;
      _pickerError = null;
      _pickerSelected = '';
      _pickerLoading = true;
    });
    final client = c.api;
    if (client == null) {
      if (mounted) {
        setState(() {
          _pickerLoading = false;
          _pickerError = '未连接服务器';
        });
      }
      return;
    }
    try {
      final data = await client.adminListPpdCandidates(
        deviceUri: p.deviceUri,
        deviceId: p.deviceId,
        manufacturer: p.manufacturer,
        model: p.model,
      );
      if (!mounted || _pickerPrinter?.deviceUri != p.deviceUri) return;
      final candidates = data.candidates;
      PpdCandidate? preferred;
      for (final cand in candidates) {
        if (cand.recommended) {
          preferred = cand;
          break;
        }
      }
      preferred ??= candidates.isNotEmpty ? candidates.first : null;
      setState(() {
        _pickerData = data;
        _pickerLoading = false;
        _pickerSelected = preferred?.ppd ?? '';
        if (data.suggestedName.isNotEmpty) {
          _pickerNameCtrl.text = data.suggestedName;
        }
      });
    } catch (e) {
      if (!mounted || _pickerPrinter?.deviceUri != p.deviceUri) return;
      setState(() {
        _pickerLoading = false;
        _pickerError = e.toString();
      });
    } finally {
      client.close();
    }
  }

  void _closePicker() {
    AppHaptics.selection();
    setState(() {
      _pickerPrinter = null;
      _pickerData = null;
      _pickerError = null;
      _pickerSelected = '';
      _pickerLoading = false;
    });
  }

  Future<void> _submitPicker() async {
    final p = _pickerPrinter;
    if (p == null) return;
    final data = _pickerData;
    final existing = data?.existingQueue ?? p.existingQueue;
    if (existing.isNotEmpty) {
      showAppToast(
        context,
        '该设备已存在队列「$existing」，请先在 CUPS 中删除后再添加',
        level: BannerLevel.warning,
      );
      return;
    }
    final selected = _pickerSelected;
    final raw = selected == '__raw__';
    final ppdUri = _pickerError != null ? '' : (raw ? '__raw__' : selected);
    final queueName = _pickerNameCtrl.text.trim();
    final ov = c.driversOverview;
    final driverName = ((ov?.bundledOnly ?? false) || p.hasDriver)
        ? ''
        : p.matchedDriverName;
    AppHaptics.medium();
    _closePicker();
    await _runSetup(
      p,
      driverName: driverName,
      ppdUri: ppdUri,
      allowRaw: raw,
      printerName: queueName,
    );
  }

  Future<void> _runSetup(
    DetectedPrinter p, {
    required String driverName,
    required String ppdUri,
    required bool allowRaw,
    required String printerName,
  }) async {
    final client = c.api;
    if (client == null) return;
    setState(() => _busy = true);
    try {
      final jobId = await _submitDriverJob(
        () => client.adminSetupPrinter(
          deviceUri: p.deviceUri,
          driverName: driverName,
          manufacturer: p.manufacturer,
          model: p.model,
          deviceId: p.deviceId,
          ppdUri: ppdUri,
          printerName: printerName,
          allowRaw: allowRaw,
        ),
      );
      if (jobId != null) {
        _watchJob(
          jobId,
          onFinished: (job) {
            if (!job.isSucceeded || !mounted) return;
            final result = job.result;
            final addedName = (result?['printerName'] ?? '').toString();
            showAppToast(
              context,
              '已添加打印机 ${addedName.isNotEmpty ? addedName : p.displayName}',
              level: BannerLevel.success,
            );
            if (_detected.isNotEmpty) {
              unawaited(_detectPrinters(silent: true));
            }
          },
        );
      }
    } catch (e) {
      AppHaptics.error();
      if (mounted) showAppToast(context, '配置失败：$e', level: BannerLevel.error);
    } finally {
      client.close();
      if (mounted) setState(() => _busy = false);
    }
  }

  // ── Driver library & HPLIP ───────────────────────────────────────────────

  Future<void> _installOrRemoveDriver(DriverStatus d) async {
    final install = !d.installed;
    final ok = await showConfirmDialog(
      context: context,
      title: install ? '安装驱动' : '卸载驱动',
      message: install
          ? '确定安装「${d.displayName}」吗？'
                '${d.needCompile ? '\n该驱动需要现场编译，可能耗时数分钟。' : ''}'
                '\n安装进度会显示在任务面板。'
          : '确定卸载「${d.displayName}」吗？\n使用该驱动的打印机可能停止工作，此操作不可撤销。',
      confirmLabel: install ? '安装' : '卸载',
      destructive: !install,
    );
    if (!ok || !mounted) return;
    final client = c.api;
    if (client == null) return;
    setState(() => _busy = true);
    try {
      final jobId = await _submitDriverJob(
        () => install
            ? client.adminInstallDriver(d.name)
            : client.adminRemoveDriver(d.name),
      );
      if (jobId != null) {
        _watchJob(
          jobId,
          onFinished: (job) {
            if (!job.isSucceeded || !mounted) return;
            showAppToast(
              context,
              install ? '驱动安装完成' : '驱动已卸载',
              level: BannerLevel.success,
            );
          },
        );
      }
    } catch (e) {
      AppHaptics.error();
      if (mounted) showAppToast(context, '操作失败：$e', level: BannerLevel.error);
    } finally {
      client.close();
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _prepareHplip() async {
    final client = c.api;
    if (client == null) return;
    setState(() => _busy = true);
    try {
      final jobId = await _submitDriverJob(
        () => client.adminPrepareHplipPlugin(),
      );
      if (jobId != null) {
        _watchJob(
          jobId,
          onFinished: (job) {
            if (!job.isSucceeded || !mounted) return;
            final result = job.result;
            if (result == null) {
              showAppToast(context, '未获取到许可信息', level: BannerLevel.error);
              return;
            }
            unawaited(_showHplipLicense(result));
          },
        );
      }
    } catch (e) {
      AppHaptics.error();
      if (mounted) {
        showAppToast(context, '准备 HPLIP 插件失败：$e', level: BannerLevel.error);
      }
    } finally {
      client.close();
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _showHplipLicense(Map<String, dynamic> result) async {
    if (!mounted) return;
    final version = (result['version'] ?? '').toString();
    final license = (result['license'] ?? '').toString();
    final digest = (result['digest'] ?? '').toString();
    if (digest.isEmpty) {
      showAppToast(context, '服务器未返回许可摘要，无法安装', level: BannerLevel.error);
      return;
    }
    AppHaptics.light();
    final accepted = await showFloatingDialog<bool>(
      context: context,
      child: Builder(
        builder: (dialogCtx) => AlertDialog(
          title: 'HPLIP 插件许可协议',
          actions: [
            TextButton(
              onPressed: () {
                AppHaptics.selection();
                Navigator.of(dialogCtx).pop(false);
              },
              child: const Text('取消'),
            ),
            TextButton(
              onPressed: () {
                AppHaptics.medium();
                Navigator.of(dialogCtx).pop(true);
              },
              child: const Text('接受并安装'),
            ),
          ],
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            spacing: 8,
            children: [
              if (version.isNotEmpty)
                Text(
                  'HPLIP $version',
                  style: AppTextStyle.headline.of(dialogCtx),
                ),
              Text(
                license.isNotEmpty ? license : '服务器未提供许可文本。',
                style: AppTextStyle.footnote.of(dialogCtx),
              ),
            ],
          ),
        ),
      ),
    );
    if (accepted != true || !mounted) return;
    await _installHplip(digest);
  }

  Future<void> _installHplip(String digest) async {
    final client = c.api;
    if (client == null) return;
    setState(() => _busy = true);
    try {
      final jobId = await _submitDriverJob(
        () => client.adminInstallHplipPlugin(
          acceptedLicense: true,
          digest: digest,
        ),
      );
      if (jobId != null) {
        _watchJob(
          jobId,
          onFinished: (job) {
            if (!job.isSucceeded || !mounted) return;
            showAppToast(context, 'HPLIP 插件安装完成', level: BannerLevel.success);
          },
        );
      }
    } catch (e) {
      AppHaptics.error();
      if (mounted) {
        showAppToast(context, '安装 HPLIP 插件失败：$e', level: BannerLevel.error);
      }
    } finally {
      client.close();
      if (mounted) setState(() => _busy = false);
    }
  }

  // ── Upload & fnOS queues ─────────────────────────────────────────────────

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
      if (!mounted) return;
      AppHaptics.success();
      final name = res.filename.isNotEmpty
          ? res.filename
          : files.first.filename;
      if (res.warning.isNotEmpty) {
        showAppToast(
          context,
          '已安装 $name，但${res.warning}',
          level: BannerLevel.warning,
        );
      } else {
        showAppToast(context, '已上传并安装 $name', level: BannerLevel.success);
      }
      if (res.log.trim().isNotEmpty) {
        unawaited(_showLogDialog('安装日志', res.log));
      }
    } on CupsApiException catch (e) {
      final existing = e.jobId;
      if (existing != null && existing.isNotEmpty) {
        _watchJob(existing);
        if (mounted) {
          showAppToast(context, '已有驱动任务正在执行，已切换到该任务', level: BannerLevel.info);
        }
      } else {
        AppHaptics.error();
        if (mounted) showAppToast(context, '上传失败：$e', level: BannerLevel.error);
      }
    } catch (e) {
      AppHaptics.error();
      if (mounted) showAppToast(context, '上传失败：$e', level: BannerLevel.error);
    } finally {
      client.close();
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _updateQueueSharing(FnosQueueInfo q, bool shared) async {
    final client = c.api;
    if (client == null) return;
    setState(() => _queueUpdating = true);
    try {
      await client.adminSetFnosQueueSharing(q.name, shared);
      await c.refreshAdminData();
      if (mounted) AppHaptics.selection();
    } catch (e) {
      AppHaptics.error();
      if (mounted) {
        showAppToast(context, '更新队列共享失败：$e', level: BannerLevel.error);
      }
    } finally {
      client.close();
      if (mounted) setState(() => _queueUpdating = false);
    }
  }

  // ── Build ────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: c,
      builder: (context, _) {
        final picker = _pickerPrinter;
        if (picker != null) return _buildPicker(context, picker);
        return _buildOverview(context);
      },
    );
  }

  Future<void> _openSmbPrinterSheet() async {
    AppHaptics.light();
    final jobId = await showFormSheet<String>(
      context: context,
      props: const SheetProps(detents: [0.85, 0.96]),
      builder: (_) => _AdminSmbPrinterSheet(controller: c),
    );
    if (jobId != null && jobId.isNotEmpty && mounted) {
      _watchJob(
        jobId,
        onFinished: (job) {
          if (!job.isSucceeded || !mounted) return;
          final name = (job.result?['printerName'] ?? job.name).toString();
          showAppToast(
            context,
            '已添加 Windows 共享打印机 ${name.isNotEmpty ? name : ''}',
            level: BannerLevel.success,
          );
        },
      );
    }
  }

  Widget _buildOverview(BuildContext context) {
    final ov = c.driversOverview;
    final localDevices = c.authConfig.driverManagementEnabled;
    final caps = ov?.capabilities;
    final canDetect = caps?.detect ?? true;
    final canInstall = caps?.install ?? true;
    final canUploadPpd = caps?.uploadPpd ?? true;
    final canUploadDeb = caps?.uploadDeb ?? !(ov?.bundledOnly ?? false);
    final bundledOnly = ov?.bundledOnly ?? false;
    final job = _activeJob;
    final jobRunning = job?.isRunning ?? false;
    final fnos = c.fnosQueues;
    final hplip = ov?.hplipPlugin;
    final children = <Widget>[];

    if (!localDevices) {
      children.add(
        generateSection(
          title: '提示',
          items: const [
            DecorationListItem(
              leading: AppIcon(AppIcons.info, size: 20),
              title: Text('驱动与打印机管理不可用'),
              subtitle: Text('当前部署未启用驱动与打印机管理功能，请在服务端配置中启用后重试。'),
            ),
          ],
        ),
      );
    } else {
      children.add(
        generateSection(
          title: '操作',
          items: [
            DecorationListItem(
              leading: const AppIconBadge(
                icon: AppIcons.printer,
                tone: GlyphTone.connection,
              ),
              title: const Text('探测打印机'),
              subtitle: Text(
                !canDetect
                    ? '当前环境缺少 lpinfo 命令，无法探测打印机'
                    : _scanning
                    ? '正在扫描，请稍候…'
                    : _scanDone
                    ? (_detected.isEmpty
                          ? '未发现打印机，请检查连接后重试'
                          : '已发现 ${_detected.length} 台设备')
                    : '扫描 USB 与网络打印机',
              ),
              trailing: _scanning
                  ? const ActivityIndicator(size: 20)
                  : const AppIcon(AppIcons.chevronForward),
              onPressed: (_scanning || !canDetect)
                  ? null
                  : () {
                      AppHaptics.light();
                      unawaited(_detectPrinters());
                    },
            ),
            if (canUploadPpd || canUploadDeb)
              DecorationListItem(
                leading: const AppIconBadge(
                  icon: AppIcons.folder,
                  tone: GlyphTone.data,
                ),
                title: const Text('上传驱动包'),
                subtitle: Text(
                  canUploadDeb ? '支持 .ppd 与 .deb 文件' : '当前部署仅支持上传 .ppd 文件',
                ),
                trailing: const AppIcon(AppIcons.chevronForward),
                onPressed: _busy ? null : _uploadDriverFile,
              ),
            if (ov?.smb ?? false)
              DecorationListItem(
                leading: const AppIconBadge(
                  icon: AppIcons.server,
                  tone: GlyphTone.connection,
                ),
                title: const Text('添加 Windows 共享打印机 (SMB)'),
                subtitle: const Text('通过 SMB 协议连接局域网 Windows 共享打印机'),
                trailing: const AppIcon(AppIcons.chevronForward),
                onPressed: (_busy || jobRunning) ? null : _openSmbPrinterSheet,
              ),
            if (bundledOnly)
              DecorationListItem(
                leading: const AppIconBadge(
                  icon: AppIcons.add,
                  tone: GlyphTone.connection,
                ),
                title: const Text('手动添加打印机'),
                subtitle: const Text('自动探测不可用时，直接输入设备 URI 后选择 PPD'),
                trailing: const AppIcon(AppIcons.chevronForward),
                onPressed: _busy ? null : _openManualAdd,
              ),
          ],
        ),
      );

      if (caps != null && caps.reason.isNotEmpty) {
        final reasonText = switch (caps.reason) {
          'scripts-missing' =>
            '当前为单文件或无脚本部署，不支持一键安装驱动与上传 .deb；可上传 .ppd 或使用容器镜像部署。',
          'host-install-optin' =>
            '已启用宿主机 .deb 上传（CUPS_DRIVER_HOST_INSTALL=1），请注意包内脚本将以 root 权限运行。',
          'bundled-only' =>
            '当前部署仅支持内置与上传的 PPD，驱动库安装与 .deb 上传不可用；可在下方管理队列共享。',
          _ => '',
        };
        if (reasonText.isNotEmpty) {
          children.add(
            generateSection(
              title: '部署能力说明',
              items: [
                DecorationListItem(
                  leading: const AppIcon(AppIcons.info, size: 20),
                  title: Text(bundledOnly ? 'fnOS AIO 模式' : '环境提示'),
                  subtitle: Text(reasonText),
                ),
              ],
            ),
          );
        }
      } else if (bundledOnly) {
        children.add(
          generateSection(
            title: '部署模式',
            items: const [
              DecorationListItem(
                leading: AppIcon(AppIcons.info, size: 20),
                title: Text('fnOS AIO 模式'),
                subtitle: Text(
                  '当前部署仅支持内置与上传的 PPD，驱动库安装与 .deb 上传不可用；可在下方管理队列共享。',
                ),
              ),
            ],
          ),
        );
      }

      if (ov == null) {
        children.add(
          generateSection(
            title: '驱动信息',
            items: const [
              DecorationListItem(
                leading: AppIcon(AppIcons.info, size: 20),
                title: Text('暂无驱动信息'),
                subtitle: Text('请下拉刷新或检查服务器连接。'),
              ),
            ],
          ),
        );
      }
    }

    if (job != null) {
      final log = job.log.trim();
      children.add(
        generateSection(
          title: '任务进度',
          items: [
            DecorationListItem(
              leading: AppIcon(
                job.isRunning
                    ? AppIcons.refresh
                    : (job.isSucceeded ? AppIcons.check : AppIcons.close),
                size: 20,
              ),
              title: Row(
                children: [
                  Flexible(
                    child: Text(
                      '${_jobKindLabel(job.kind)}${job.name.isNotEmpty ? ' · ${job.name}' : ''}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: 6),
                  StatusPill(
                    label: job.isRunning
                        ? '执行中'
                        : (job.isSucceeded ? '成功' : '失败'),
                    tone: job.isRunning
                        ? StatusTone.accent
                        : (job.isSucceeded
                              ? StatusTone.success
                              : StatusTone.error),
                  ),
                ],
              ),
              subtitle: Text(
                [
                  if (job.isRunning) '需要编译的驱动可能耗时数分钟，请保持页面打开。',
                  if (job.error.isNotEmpty) '错误：${job.error}',
                  if (log.isNotEmpty) log,
                ].join('\n'),
                maxLines: 8,
                overflow: TextOverflow.ellipsis,
              ),
              trailing: log.isNotEmpty
                  ? AppTonalButton(
                      label: '日志',
                      onPressed: () {
                        unawaited(_showLogDialog('任务日志', job.log));
                      },
                    )
                  : null,
            ),
          ],
        ),
      );
    }

    if (localDevices && _detected.isNotEmpty) {
      children.add(
        generateSection(
          title: '已发现设备 (${_detected.length})',
          items: [
            for (final p in _detected)
              DecorationListItem(
                leading: const AppIconBadge(
                  icon: AppIcons.printer,
                  tone: GlyphTone.connection,
                ),
                title: Text(
                  p.displayName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                subtitle: Text(
                  [
                    p.deviceUri,
                    '${_connectionLabel(p)} · ${p.hasDriver ? '已有可用驱动' : '暂无可用驱动'}'
                        '${p.candidateCount > 0 ? ' · 候选 ${p.candidateCount}' : ''}',
                    if (p.makeAndModel.isNotEmpty &&
                        p.makeAndModel != p.displayName)
                      p.makeAndModel,
                    if (p.topCandidate != null)
                      '首选：${p.topCandidate!.makeAndModel.isNotEmpty ? p.topCandidate!.makeAndModel : p.topCandidate!.ppd}',
                    if (p.matchedDriverDisplayName.isNotEmpty)
                      '推荐驱动：${p.matchedDriverDisplayName}'
                          '${p.matchedDriverNeedCompile ? '（需编译）' : ''}',
                    if (p.existingQueue.isNotEmpty) '已存在队列：${p.existingQueue}',
                  ].join('\n'),
                ),
                trailing: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  spacing: 6,
                  children: [
                    StatusPill(
                      label: _driverStateLabel(p),
                      tone: _driverStateTone(p),
                    ),
                    if (p.existingQueue.isNotEmpty)
                      const StatusPill(label: '已添加', tone: StatusTone.success)
                    else
                      AppTonalButton(
                        label: '配置',
                        onPressed: (_busy || jobRunning)
                            ? null
                            : () => _openPicker(p),
                      ),
                  ],
                ),
              ),
          ],
        ),
      );
    }

    if (localDevices && (bundledOnly || (fnos?.queues.isNotEmpty ?? false))) {
      final queues = fnos?.queues ?? const <FnosQueueInfo>[];
      final sharingMsg = _fnosSharingMessage(fnos?.sharingState ?? '');
      children.add(
        generateSection(
          title: 'fnOS 队列共享',
          items: [
            if (sharingMsg.isNotEmpty)
              DecorationListItem(
                leading: const AppIcon(AppIcons.info, size: 20),
                title: Text(sharingMsg),
              ),
            if (queues.isEmpty)
              const DecorationListItem(title: Text('暂无 CUPS 队列'))
            else
              for (final q in queues)
                DecorationListItem(
                  leading: const AppIconBadge(
                    icon: AppIcons.queue,
                    tone: GlyphTone.data,
                  ),
                  title: Text(
                    q.info.isNotEmpty ? q.info : q.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle: Text(
                    [
                      if (q.info.isNotEmpty) q.name,
                      if (q.uri.isNotEmpty || q.deviceUri.isNotEmpty)
                        q.uri.isNotEmpty ? q.uri : q.deviceUri,
                      if (q.makeAndModel.isNotEmpty) q.makeAndModel,
                      if (q.location.isNotEmpty) q.location,
                    ].join('\n'),
                  ),
                  trailing: Switch(
                    value: q.shared,
                    semanticLabel: '共享队列 ${q.name}',
                    onChanged: _queueUpdating
                        ? null
                        : (v) {
                            AppHaptics.selection();
                            unawaited(_updateQueueSharing(q, v));
                          },
                  ),
                ),
          ],
        ),
      );
    }

    if (localDevices && hplip != null) {
      final canInstall = hplip.supported && !(hplip.installed && hplip.saved);
      children.add(
        generateSection(
          title: 'HPLIP 插件',
          items: [
            DecorationListItem(
              leading: const AppIconBadge(
                icon: AppIcons.printer,
                tone: GlyphTone.system,
              ),
              title: Row(
                children: [
                  Flexible(
                    child: Text(
                      hplip.version.isNotEmpty
                          ? 'HPLIP ${hplip.version}'
                          : 'HPLIP 插件',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: 6),
                  StatusPill(
                    label: hplip.installed ? '已安装' : '未安装',
                    tone: hplip.installed
                        ? StatusTone.success
                        : StatusTone.neutral,
                  ),
                  if (hplip.saved) ...[
                    const SizedBox(width: 6),
                    const StatusPill(label: '重启恢复', tone: StatusTone.accent),
                  ],
                ],
              ),
              subtitle: Text(
                [
                  '惠普专有插件，部分 HP 打印机需要安装后才能正常打印。',
                  if (hplip.installed && hplip.saved)
                    '已安装并已保存，容器重启后会自动恢复。'
                  else if (hplip.installed)
                    '已安装但尚未保存，容器重启后需要重新安装。'
                  else if (!hplip.supported)
                    '当前架构 ${ov?.currentArch ?? ''} 不支持该插件。',
                ].join('\n'),
              ),
              trailing: canInstall
                  ? AppTonalButton(
                      label: hplip.installed ? '重新安装' : '安装',
                      onPressed: (_busy || jobRunning)
                          ? null
                          : () {
                              AppHaptics.light();
                              unawaited(_prepareHplip());
                            },
                    )
                  : hplip.supported
                  ? null
                  : const StatusPill(label: '不支持'),
            ),
          ],
        ),
      );
    }

    if (localDevices && ov != null && !bundledOnly && ov.drivers.isNotEmpty) {
      children.add(
        generateSection(
          title:
              '驱动库${ov.currentArch.isNotEmpty ? ' · ${ov.currentArch}' : ''}',
          items: [
            for (final d in ov.drivers)
              DecorationListItem(
                title: Row(
                  children: [
                    Flexible(
                      child: Text(
                        d.displayName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (d.needCompile) ...[
                      const SizedBox(width: 6),
                      const StatusPill(label: '需编译', tone: StatusTone.warning),
                    ],
                  ],
                ),
                subtitle: Text(_driverSubtitle(d, ov.currentArch)),
                trailing: AppTonalButton(
                  label: d.installed ? '卸载' : '安装',
                  onPressed:
                      canInstall &&
                          (d.installed || (d.supported && d.hasScript)) &&
                          !_busy &&
                          !jobRunning
                      ? () => _installOrRemoveDriver(d)
                      : null,
                ),
              ),
          ],
        ),
      );
    }

    if (localDevices &&
        ov != null &&
        !bundledOnly &&
        ov.customDebs.isNotEmpty) {
      children.add(
        generateSection(
          title: '已上传的 .deb 包 (${ov.customDebs.length})',
          items: [
            if (ov.customDebNotice.isNotEmpty)
              DecorationListItem(
                leading: const AppIcon(AppIcons.info, size: 20),
                title: Text(ov.customDebNotice),
              ),
            for (final pkg in ov.customDebs)
              DecorationListItem(
                leading: const AppIcon(AppIcons.folder, size: 20),
                title: Text(pkg.filename),
                subtitle: Text(
                  [
                    if (pkg.installedAt.isNotEmpty)
                      '安装于 ${formatIsoShort(pkg.installedAt)}',
                    if (pkg.installedArch.isNotEmpty) '架构 ${pkg.installedArch}',
                    if (pkg.sizeBytes > 0) formatBytes(pkg.sizeBytes),
                  ].join(' · '),
                ),
              ),
          ],
        ),
      );
    }

    return AppPageScaffold(
      title: '驱动与打印机',
      loading: _busy || jobRunning,
      actions: [
        if (shouldShowSheetCloseButton(context))
          IconButton(
            tooltip: '关闭',
            icon: const AppIcon(AppIcons.close),
            onPressed: () => Navigator.of(context).pop(),
          ),
      ],
      body: AppContentView(children: children),
    );
  }

  Widget _buildPicker(BuildContext context, DetectedPrinter p) {
    final data = _pickerData;
    final loading = _pickerLoading;
    final error = _pickerError;
    final existing = data?.existingQueue ?? p.existingQueue;
    final candidates = data?.candidates ?? const <PpdCandidate>[];
    final uploaded = data?.uploadedPpds ?? const <String>[];
    final driverless = data?.driverless ?? false;
    final allowRaw = data?.allowRaw ?? false;
    final jobRunning = _activeJob?.isRunning ?? false;
    final canSubmit = !loading && existing.isEmpty && !_busy && !jobRunning;
    final autoOnly =
        !loading &&
        error == null &&
        candidates.isEmpty &&
        uploaded.isEmpty &&
        !driverless;
    final children = <Widget>[];

    children.add(
      generateSection(
        title: '设备',
        items: [
          DecorationListItem(
            leading: const AppIconBadge(
              icon: AppIcons.printer,
              tone: GlyphTone.connection,
            ),
            title: Text(p.displayName),
            subtitle: Text(
              [
                p.deviceUri,
                if (p.deviceId.isNotEmpty) '设备 ID：${p.deviceId}',
                if (p.makeAndModel.isNotEmpty) p.makeAndModel,
                '${_connectionLabel(p)} · ${p.hasDriver ? '已有可用驱动' : '暂无可用驱动'}',
              ].join('\n'),
            ),
          ),
        ],
      ),
    );

    if (existing.isNotEmpty) {
      children.add(
        generateSection(
          title: '提示',
          items: [
            DecorationListItem(
              leading: const AppIcon(AppIcons.info, size: 20),
              title: Text('该设备已存在队列「$existing」'),
              subtitle: const Text('如需重新配置，请先在 CUPS 中删除该队列。'),
            ),
          ],
        ),
      );
    }

    if (loading) {
      children.add(
        generateSection(
          title: '候选驱动',
          items: const [
            DecorationListItem(
              leading: ActivityIndicator(size: 20),
              title: Text('正在查询候选驱动…'),
              subtitle: Text('可能需要数秒，请稍候'),
            ),
          ],
        ),
      );
    } else if (error != null) {
      children.add(
        generateSection(
          title: '候选驱动',
          items: [
            DecorationListItem(
              leading: const AppIcon(AppIcons.info, size: 20),
              title: const Text('无法获取候选驱动'),
              subtitle: Text('$error\n仍可继续，由服务器自动匹配驱动。'),
            ),
          ],
        ),
      );
    } else {
      if (candidates.isNotEmpty) {
        children.add(
          generateSection(
            title: '推荐驱动 (${candidates.length})',
            items: [
              for (final cand in candidates)
                DecorationListItem(
                  title: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 4,
                    children: [
                      Text(
                        cand.makeAndModel.isNotEmpty
                            ? cand.makeAndModel
                            : cand.ppd,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        children: [
                          if (cand.recommended)
                            const StatusPill(
                              label: '推荐',
                              tone: StatusTone.accent,
                            ),
                          if (cand.confidence.isNotEmpty)
                            StatusPill(
                              label: _confidenceLabel(cand.confidence),
                              tone: _confidenceTone(cand.confidence),
                            ),
                          if (cand.driverdRank >= 1)
                            const StatusPill(
                              label: 'CUPS 推荐',
                              tone: StatusTone.accent,
                            ),
                          if (cand.language.isNotEmpty)
                            StatusPill(label: cand.language),
                        ],
                      ),
                    ],
                  ),
                  subtitle: Text(
                    [
                      if (cand.reason.isNotEmpty) cand.reason,
                      cand.ppd,
                    ].join('\n'),
                  ),
                  isSelected: _pickerSelected == cand.ppd,
                  trailing: _pickerSelected == cand.ppd
                      ? AppIcon(
                          AppIcons.check,
                          color: context.colorScheme.primary,
                          size: 20,
                        )
                      : null,
                  onPressed: () {
                    AppHaptics.selection();
                    setState(() => _pickerSelected = cand.ppd);
                  },
                ),
            ],
          ),
        );
      }

      children.add(
        generateSection(
          title: '其他选项',
          items: [
            DecorationListItem(
              title: const Text('IPP Everywhere（免驱）'),
              subtitle: Text(
                driverless
                    ? '使用打印机自身上报的能力，适合支持 IPP 的现代打印机'
                    : '当前连接或打印机不支持 IPP Everywhere',
              ),
              isSelected: _pickerSelected == 'everywhere',
              trailing: _pickerSelected == 'everywhere'
                  ? AppIcon(
                      AppIcons.check,
                      color: context.colorScheme.primary,
                      size: 20,
                    )
                  : null,
              onPressed: driverless
                  ? () {
                      AppHaptics.selection();
                      setState(() => _pickerSelected = 'everywhere');
                    }
                  : null,
            ),
            DecorationListItem(
              title: const Text('Raw 队列（无驱动）'),
              subtitle: Text(
                allowRaw
                    ? '不安装驱动，仅建立透传队列；无法选择纸盒/双面，多数打印机会输出乱码'
                    : '服务器未允许建立 Raw 队列',
              ),
              isSelected: _pickerSelected == '__raw__',
              trailing: _pickerSelected == '__raw__'
                  ? AppIcon(
                      AppIcons.check,
                      color: context.colorScheme.primary,
                      size: 20,
                    )
                  : null,
              onPressed: allowRaw
                  ? () {
                      AppHaptics.warning();
                      setState(() => _pickerSelected = '__raw__');
                    }
                  : null,
            ),
          ],
        ),
      );

      if (_pickerSelected == '__raw__') {
        children.add(
          generateSection(
            title: '警告',
            items: const [
              DecorationListItem(
                leading: AppIcon(AppIcons.info, size: 20),
                title: Text('仅当确认打印机能够直接解析 PDF 时才使用 Raw 队列'),
                subtitle: Text('纸盒、双面等选项将不可用。'),
              ),
            ],
          ),
        );
      }

      if (uploaded.isNotEmpty) {
        children.add(
          generateSection(
            title: '已上传的 PPD (${uploaded.length})',
            items: [
              for (final ppd in uploaded)
                DecorationListItem(
                  title: Text(
                    ppd,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle: const Text('自定义上传的 PPD 文件'),
                  isSelected: _pickerSelected == ppd,
                  trailing: _pickerSelected == ppd
                      ? AppIcon(
                          AppIcons.check,
                          color: context.colorScheme.primary,
                          size: 20,
                        )
                      : null,
                  onPressed: () {
                    AppHaptics.selection();
                    setState(() => _pickerSelected = ppd);
                  },
                ),
            ],
          ),
        );
      }

      if (autoOnly) {
        children.add(
          generateSection(
            title: '提示',
            items: const [
              DecorationListItem(
                leading: AppIcon(AppIcons.info, size: 20),
                title: Text('未找到匹配的候选驱动'),
                subtitle: Text('可继续由服务器自动匹配；若仍无法匹配，请上传 PPD 后重试。'),
              ),
            ],
          ),
        );
      }
    }

    if (!loading && existing.isEmpty) {
      children.add(
        generateSection(
          title: '队列名称',
          items: [
            AppInputListItem(
              label: '名称',
              controller: _pickerNameCtrl,
              hintText: p.suggestedName.isNotEmpty ? p.suggestedName : '自动生成',
            ),
          ],
        ),
      );
      children.add(
        Padding(
          padding: const EdgeInsets.only(top: 18),
          child: Row(
            children: [
              Expanded(
                child: AppTonalButton(
                  icon: AppIcons.check,
                  label: error != null
                      ? '继续自动选择'
                      : (_pickerSelected.isEmpty ? '自动匹配并添加' : '确认并添加'),
                  onPressed: canSubmit ? _submitPicker : null,
                ),
              ),
            ],
          ),
        ),
      );
    }

    return AppPageScaffold(
      title: '选择驱动',
      loading: _busy || jobRunning,
      leading: IconButton(
        tooltip: '返回',
        icon: const AppIcon(AppIcons.chevronBack),
        onPressed: _closePicker,
      ),
      actions: [
        if (shouldShowSheetCloseButton(context))
          IconButton(
            tooltip: '关闭',
            icon: const AppIcon(AppIcons.close),
            onPressed: () => Navigator.of(context).pop(),
          ),
      ],
      body: AppContentView(children: children),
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
  final TextEditingController _searchCtrl = TextEditingController();
  AppController get c => widget.controller;

  @override
  void initState() {
    super.initState();
    _searchCtrl.addListener(_onSearchChanged);
  }

  @override
  void dispose() {
    _searchCtrl.removeListener(_onSearchChanged);
    _searchCtrl.dispose();
    super.dispose();
  }

  void _onSearchChanged() {
    if (mounted) setState(() {});
  }

  Future<void> _uploadFonts() async {
    final files = await NativeBridge.instance.pickFiles(
      allowMultiple: true,
      allowedExtensions: const ['ttf', 'ttc', 'otf'],
    );
    if (files.isEmpty || !mounted) return;
    const allowed = {'ttf', 'ttc', 'otf'};
    for (final f in files) {
      final dot = f.filename.lastIndexOf('.');
      final ext = dot < 0 ? '' : f.filename.substring(dot + 1).toLowerCase();
      if (!allowed.contains(ext)) {
        if (mounted) {
          showAppToast(
            context,
            '仅支持 .ttf / .ttc / .otf 字体文件：${f.filename}',
            level: BannerLevel.error,
          );
        }
        return;
      }
    }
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
        showAppToast(context, '字体已上传', level: BannerLevel.success);
      }
    } catch (e) {
      AppHaptics.error();
      if (mounted) showAppToast(context, '上传失败：$e', level: BannerLevel.error);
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
        showAppToast(context, '已刷新 $total 个字体族', level: BannerLevel.success);
      }
    } catch (e) {
      AppHaptics.error();
      if (mounted) showAppToast(context, '刷新失败：$e', level: BannerLevel.error);
    } finally {
      client.close();
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _installCatalogFont(CatalogFont font) async {
    final client = c.api;
    if (client == null) return;
    setState(() => _busy = true);
    try {
      await client.installCatalogFont(font.id);
      await c.refreshAdminData();
      AppHaptics.success();
      if (mounted) {
        showAppToast(context, '已安装 ${font.name}', level: BannerLevel.success);
      }
    } catch (e) {
      AppHaptics.error();
      if (mounted) showAppToast(context, '安装失败：$e', level: BannerLevel.error);
    } finally {
      client.close();
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _deleteFont(CustomFontItem font) async {
    final message = font.displayName.isNotEmpty && font.displayName != font.name
        ? '确定删除「${font.displayName}」（${font.name}）吗？此操作不可撤销。'
        : '确定删除「${font.name}」吗？此操作不可撤销。';
    final ok = await showConfirmDialog(
      context: context,
      title: '删除字体',
      message: message,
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
      if (mounted) {
        showAppToast(context, '字体已删除', level: BannerLevel.success);
      }
    } catch (e) {
      AppHaptics.error();
      if (mounted) showAppToast(context, '删除失败：$e', level: BannerLevel.error);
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
        final list = c.fontList;
        final all = list?.customFonts ?? const <CustomFontItem>[];
        final query = _searchCtrl.text.trim().toLowerCase();
        final fonts = query.isEmpty
            ? all
            : all
                  .where(
                    (f) =>
                        f.displayName.toLowerCase().contains(query) ||
                        f.name.toLowerCase().contains(query) ||
                        f.family.toLowerCase().contains(query),
                  )
                  .toList();
        return AppPageScaffold(
          title: '字体',
          loading: _busy,
          actions: [
            IconButton(
              tooltip: '上传',
              icon: const AppIcon(AppIcons.add),
              onPressed: _busy ? null : _uploadFonts,
            ),
            IconButton(
              tooltip: '刷新缓存',
              icon: const AppIcon(AppIcons.refresh),
              onPressed: _busy ? null : _refreshCache,
            ),
            if (shouldShowSheetCloseButton(context))
              IconButton(
                tooltip: '关闭',
                icon: const AppIcon(AppIcons.close),
                onPressed: () => Navigator.of(context).pop(),
              ),
          ],
          body: AppContentView(
            children: [
              generateSection(
                title: '字体目录',
                items: [
                  DecorationListItem(
                    leading: const AppIconBadge(
                      icon: AppIcons.font,
                      tone: GlyphTone.system,
                    ),
                    title: Text(
                      (list?.fontDir.isNotEmpty ?? false)
                          ? list!.fontDir
                          : '/data/fonts',
                    ),
                    subtitle: Text(
                      '系统已识别 ${list?.totalSystemFamilies ?? 0} 个字体族',
                    ),
                  ),
                ],
              ),
              if (c.fontCatalog.isNotEmpty)
                generateSection(
                  title: '开源字体一键安装',
                  items: [
                    for (final cf in c.fontCatalog)
                      DecorationListItem(
                        leading: const AppIconBadge(
                          icon: AppIcons.font,
                          tone: GlyphTone.data,
                        ),
                        title: Text(
                          cf.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        subtitle: Text(
                          [
                            if (cf.license.isNotEmpty) cf.license,
                            if (cf.sizeBytes > 0) formatBytes(cf.sizeBytes),
                            if (cf.substitutes.isNotEmpty)
                              '可替代：${cf.substitutes.take(4).join('、')}',
                          ].join(' · '),
                        ),
                        trailing: cf.installed
                            ? const StatusPill(
                                label: '已安装',
                                tone: StatusTone.success,
                              )
                            : AppTonalButton(
                                label: '安装',
                                onPressed: _busy
                                    ? null
                                    : () => _installCatalogFont(cf),
                              ),
                      ),
                  ],
                ),
              generateSection(
                title: '搜索',
                items: [
                  AppInputListItem(
                    controller: _searchCtrl,
                    hintText: '搜索字体名称、文件名或字体族',
                  ),
                ],
              ),
              generateSection(
                title: '自定义字体 (${fonts.length}/${all.length})',
                last: true,
                items: [
                  if (all.isEmpty)
                    const DecorationListItem(title: Text('暂无自定义字体'))
                  else if (fonts.isEmpty)
                    const DecorationListItem(title: Text('无匹配的字体'))
                  else
                    for (final f in fonts)
                      DecorationListItem(
                        leading: const AppIcon(AppIcons.font, size: 20),
                        title: Row(
                          children: [
                            Flexible(
                              child: Text(
                                f.displayName.isNotEmpty
                                    ? f.displayName
                                    : f.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            if (f.subfamily.isNotEmpty &&
                                f.subfamily.toLowerCase() != 'regular') ...[
                              const SizedBox(width: 6),
                              StatusPill(label: f.subfamily),
                            ],
                            if (f.format.isNotEmpty) ...[
                              const SizedBox(width: 6),
                              StatusPill(
                                label: f.format,
                                tone: StatusTone.accent,
                              ),
                            ],
                          ],
                        ),
                        subtitle: Text(
                          [
                            f.name,
                            if (f.family.isNotEmpty) '字体族：${f.family}',
                            [
                              formatBytes(f.sizeBytes),
                              if (f.updatedAt.isNotEmpty)
                                '更新于 ${formatIsoShort(f.updatedAt)}',
                            ].join(' · '),
                          ].join('\n'),
                        ),
                        trailing: IconButton(
                          tooltip: '删除',
                          icon: const AppIcon(AppIcons.trash),
                          onPressed: _busy ? null : () => _deleteFont(f),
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

class _AdminSmbPrinterSheet extends StatefulWidget {
  const _AdminSmbPrinterSheet({required this.controller});
  final AppController controller;

  @override
  State<_AdminSmbPrinterSheet> createState() => _AdminSmbPrinterSheetState();
}

class _AdminSmbPrinterSheetState extends State<_AdminSmbPrinterSheet> {
  final _serverCtrl = TextEditingController();
  final _shareCtrl = TextEditingController();
  final _domainCtrl = TextEditingController();
  final _usernameCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  final _queueCtrl = TextEditingController();
  final _modelQueryCtrl = TextEditingController();

  bool _busy = false;
  bool _searching = false;
  List<SmbDriverModel> _models = const [];
  SmbDriverModel? _selectedModel;

  AppController get c => widget.controller;

  @override
  void dispose() {
    _serverCtrl.dispose();
    _shareCtrl.dispose();
    _domainCtrl.dispose();
    _usernameCtrl.dispose();
    _passwordCtrl.dispose();
    _queueCtrl.dispose();
    _modelQueryCtrl.dispose();
    super.dispose();
  }

  Future<void> _testConnection() async {
    final server = _serverCtrl.text.trim();
    final share = _shareCtrl.text.trim();
    final username = _usernameCtrl.text.trim();
    final password = _passwordCtrl.text;
    if (server.isEmpty ||
        share.isEmpty ||
        username.isEmpty ||
        password.isEmpty) {
      showAppToast(
        context,
        '请填写服务器、共享名、用户名与密码',
        level: BannerLevel.warning,
      );
      return;
    }
    final client = c.api;
    if (client == null) return;
    setState(() => _busy = true);
    try {
      await client.adminTestSmbPrinter(
        server: server,
        share: share,
        domain: _domainCtrl.text.trim(),
        username: username,
        password: password,
      );
      AppHaptics.success();
      if (mounted) {
        showAppToast(context, 'SMB 共享连接成功', level: BannerLevel.success);
      }
    } catch (e) {
      AppHaptics.error();
      if (mounted) {
        showAppToast(context, '连接测试失败：$e', level: BannerLevel.error);
      }
    } finally {
      client.close();
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _searchModels() async {
    final query = _modelQueryCtrl.text.trim();
    if (query.isEmpty) {
      showAppToast(context, '请输入打印机型号关键词', level: BannerLevel.warning);
      return;
    }
    final client = c.api;
    if (client == null) return;
    setState(() => _searching = true);
    try {
      final list = await client.adminSearchSmbModels(query);
      if (mounted) {
        setState(() {
          _models = list;
          if (list.isNotEmpty &&
              (_selectedModel == null ||
                  !list.any((m) => m.value == _selectedModel!.value))) {
            _selectedModel = list.first;
          }
        });
        if (list.isEmpty) {
          showAppToast(context, '未找到匹配的驱动型号', level: BannerLevel.warning);
        }
      }
    } catch (e) {
      if (mounted) {
        showAppToast(context, '搜索型号失败：$e', level: BannerLevel.error);
      }
    } finally {
      client.close();
      if (mounted) setState(() => _searching = false);
    }
  }

  Future<void> _submit() async {
    final server = _serverCtrl.text.trim();
    final share = _shareCtrl.text.trim();
    final username = _usernameCtrl.text.trim();
    final password = _passwordCtrl.text;
    final queue = _queueCtrl.text.trim();
    final model = _selectedModel?.value ?? '';
    if (server.isEmpty ||
        share.isEmpty ||
        username.isEmpty ||
        password.isEmpty ||
        queue.isEmpty ||
        model.isEmpty) {
      showAppToast(
        context,
        '请完整填写连接信息、队列名称并选择驱动型号',
        level: BannerLevel.warning,
      );
      return;
    }
    final client = c.api;
    if (client == null) return;
    setState(() => _busy = true);
    try {
      final jobId = await client.adminSetupSmbPrinter(
        server: server,
        share: share,
        domain: _domainCtrl.text.trim(),
        username: username,
        password: password,
        queue: queue,
        model: model,
      );
      AppHaptics.success();
      if (mounted) Navigator.of(context).pop(jobId);
    } catch (e) {
      AppHaptics.error();
      if (mounted) showAppToast(context, '添加失败：$e', level: BannerLevel.error);
    } finally {
      client.close();
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AppPageScaffold(
      title: 'Windows 共享打印机 (SMB)',
      loading: _busy || _searching,
      actions: [
        if (shouldShowSheetCloseButton(context))
          IconButton(
            tooltip: '关闭',
            icon: const AppIcon(AppIcons.close),
            onPressed: () => Navigator.of(context).pop(),
          ),
      ],
      body: AppContentView(
        children: [
          generateSection(
            title: '连接信息',
            items: [
              AppInputListItem(
                label: '主机地址',
                controller: _serverCtrl,
                hintText: 'IP 或主机名',
                textAlign: TextAlign.end,
              ),
              AppInputListItem(
                label: '共享名称',
                controller: _shareCtrl,
                hintText: 'Windows 打印机共享名',
                textAlign: TextAlign.end,
              ),
              AppInputListItem(
                label: '工作组 / 域',
                controller: _domainCtrl,
                hintText: '可选',
                textAlign: TextAlign.end,
              ),
              AppInputListItem(
                label: '用户名',
                controller: _usernameCtrl,
                hintText: 'SMB 账户',
                textAlign: TextAlign.end,
              ),
              AppInputListItem(
                label: '密码',
                controller: _passwordCtrl,
                hintText: 'SMB 密码',
                obscureText: true,
                textAlign: TextAlign.end,
              ),
              AppInputListItem(
                label: 'CUPS 队列名',
                controller: _queueCtrl,
                hintText: '字母、数字、下划线或短横线',
                textAlign: TextAlign.end,
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.only(top: 10, bottom: 4),
            child: Row(
              spacing: 10,
              children: [
                Expanded(
                  child: AppTonalButton(
                    label: '测试连接',
                    onPressed: _busy ? null : _testConnection,
                  ),
                ),
              ],
            ),
          ),
          generateSection(
            title: '驱动型号',
            items: [
              AppInputListItem(
                label: '关键词',
                controller: _modelQueryCtrl,
                hintText: '如 HP LaserJet / Epson',
                textAlign: TextAlign.end,
                onSubmitted: (_) => _searchModels(),
              ),
              DecorationListItem(
                title: const Text('搜索可用驱动型号'),
                trailing: _searching
                    ? const ActivityIndicator(size: 18)
                    : const AppIcon(AppIcons.chevronForward),
                onPressed: _searching ? null : _searchModels,
              ),
              for (final m in _models)
                DecorationListItem(
                  title: Text(
                    m.label.isNotEmpty ? m.label : m.value,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle: Text(m.value),
                  isSelected: _selectedModel?.value == m.value,
                  trailing: _selectedModel?.value == m.value
                      ? AppIcon(
                          AppIcons.check,
                          color: context.colorScheme.primary,
                          size: 20,
                        )
                      : null,
                  onPressed: () {
                    AppHaptics.selection();
                    setState(() => _selectedModel = m);
                  },
                ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.only(top: 16, bottom: 16),
            child: FilledButton.icon(
              onPressed: _busy ? null : _submit,
              icon: const AppIcon(AppIcons.check),
              label: const Text('添加打印机'),
            ),
          ),
        ],
      ),
    );
  }
}

class _AdminDocumentComponentSheet extends StatefulWidget {
  const _AdminDocumentComponentSheet({required this.controller});
  final AppController controller;

  @override
  State<_AdminDocumentComponentSheet> createState() =>
      _AdminDocumentComponentSheetState();
}

class _AdminDocumentComponentSheetState
    extends State<_AdminDocumentComponentSheet> {
  bool _busy = false;
  AppController get c => widget.controller;

  Future<void> _setAutomatic(bool value) async {
    final client = c.api;
    if (client == null) return;
    setState(() => _busy = true);
    try {
      final updated = await client.adminConfigureDocumentComponent(
        automatic: value,
      );
      c.updateDocumentComponent(updated);
      AppHaptics.selection();
    } catch (e) {
      AppHaptics.error();
      if (mounted) showAppToast(context, '更新失败：$e', level: BannerLevel.error);
    } finally {
      client.close();
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _download() async {
    final client = c.api;
    if (client == null) return;
    setState(() => _busy = true);
    try {
      final updated = await client.adminDownloadDocumentComponent();
      c.updateDocumentComponent(updated);
      AppHaptics.success();
      if (mounted) {
        showAppToast(context, '文档转换组件已下载并校验通过', level: BannerLevel.success);
      }
    } catch (e) {
      AppHaptics.error();
      if (mounted) showAppToast(context, '下载失败：$e', level: BannerLevel.error);
    } finally {
      client.close();
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _upload() async {
    final files = await NativeBridge.instance.pickFiles(allowMultiple: false);
    if (files.isEmpty || !mounted) return;
    final client = c.api;
    if (client == null) return;
    setState(() => _busy = true);
    try {
      final bytes = await File(files.first.path).readAsBytes();
      final updated = await client.adminUploadDocumentComponent(bytes);
      c.updateDocumentComponent(updated);
      AppHaptics.success();
      if (mounted) {
        showAppToast(context, '文档转换组件已上传并校验通过', level: BannerLevel.success);
      }
    } catch (e) {
      AppHaptics.error();
      if (mounted) showAppToast(context, '上传失败：$e', level: BannerLevel.error);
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
        final comp = c.documentComponent;
        return AppPageScaffold(
          title: '浏览器文档转换组件',
          loading: _busy,
          actions: [
            if (shouldShowSheetCloseButton(context))
              IconButton(
                tooltip: '关闭',
                icon: const AppIcon(AppIcons.close),
                onPressed: () => Navigator.of(context).pop(),
              ),
          ],
          body: AppContentView(
            children: [
              generateSection(
                title: '组件状态',
                items: [
                  DecorationListItem(
                    leading: const AppIconBadge(
                      icon: AppIcons.document,
                      tone: GlyphTone.data,
                    ),
                    title: const Text('docconvert.wasm.br'),
                    subtitle: Text(
                      [
                        if ((comp?.size ?? 0) > 0)
                          '大小：${formatBytes(comp!.size)}',
                        if (comp?.sha256.isNotEmpty ?? false)
                          'SHA-256：${comp!.sha256.substring(0, comp.sha256.length > 16 ? 16 : comp.sha256.length)}…',
                        if (comp?.offline ?? false) '离线模式（已禁用联网下载）',
                      ].join('\n'),
                    ),
                    trailing: StatusPill(
                      label: (comp?.installed ?? false) ? '已安装' : '未安装',
                      tone: (comp?.installed ?? false)
                          ? StatusTone.success
                          : StatusTone.warning,
                    ),
                  ),
                  if (comp != null && !comp.offline)
                    DecorationListItem(
                      title: const Text('按需自动下载'),
                      subtitle: const Text('客户端首次请求浏览器转换组件时自动从镜像拉取'),
                      trailing: Switch(
                        value: comp.automatic,
                        semanticLabel: '按需自动下载',
                        onChanged: _busy ? null : _setAutomatic,
                      ),
                    ),
                ],
              ),
              generateSection(
                title: '操作',
                last: true,
                items: [
                  if (comp != null && !comp.offline)
                    DecorationListItem(
                      leading: const AppIcon(AppIcons.refresh, size: 20),
                      title: Text(comp.installed ? '重新下载并校验' : '立即下载组件'),
                      trailing: const AppIcon(AppIcons.chevronForward),
                      onPressed: _busy ? null : _download,
                    ),
                  DecorationListItem(
                    leading: const AppIcon(AppIcons.folder, size: 20),
                    title: const Text('手动上传 .wasm.br 文件'),
                    subtitle: const Text('离线环境可手动上传匹配的组件包'),
                    trailing: const AppIcon(AppIcons.chevronForward),
                    onPressed: _busy ? null : _upload,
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
