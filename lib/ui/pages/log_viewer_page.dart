import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:prism_ui/prism_ui.dart';

import '../../services/app_logger.dart';
import '../../services/haptics.dart';
import '../app_glyphs.dart';
import '../widgets/common_widgets.dart';

/// Opens the FlClash-styled log viewer sheet: live list with multi-select level
/// filters, search, responsive desktop striped table / mobile grouped cards,
/// detail sheet with [DetailRow.text], and export/open/clear actions.
Future<void> showLogViewerSheet(BuildContext context, {AppLogger? logger}) {
  AppHaptics.light();
  final target = logger ?? AppLogger.instance;
  return showSheet<void>(
    context: context,
    props: const SheetProps(detents: [0.9, 0.97]),
    builder: (_) => _LogViewerSheet(logger: target),
  );
}

class _LogViewerSheet extends StatefulWidget {
  const _LogViewerSheet({required this.logger});

  final AppLogger logger;

  @override
  State<_LogViewerSheet> createState() => _LogViewerSheetState();
}

class _LogViewerSheetState extends State<_LogViewerSheet> {
  final TextEditingController _searchCtrl = TextEditingController();
  final Set<LogLevel> _levels = <LogLevel>{};
  bool _busy = false;

  AppLogger get _logger => widget.logger;

  @override
  void initState() {
    super.initState();
    _searchCtrl.addListener(_onQueryChanged);
  }

  @override
  void dispose() {
    _searchCtrl.removeListener(_onQueryChanged);
    _searchCtrl.dispose();
    super.dispose();
  }

  void _onQueryChanged() {
    if (mounted) setState(() {});
  }

  Future<void> _export() async {
    if (_busy) return;
    AppHaptics.selection();
    setState(() => _busy = true);
    try {
      final saved = await _logger.exportLogs(
        levels: _levels,
        query: _searchCtrl.text,
      );
      if (!mounted) return;
      showAppToast(
        context,
        saved != null ? '日志已导出到 $saved' : '导出日志失败',
        level: saved != null ? BannerLevel.success : BannerLevel.error,
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openDirectory() async {
    if (_busy) return;
    AppHaptics.selection();
    final ok = await _logger.openLogDirectory();
    if (!mounted) return;
    if (!ok) {
      showAppToast(context, '无法打开日志目录', level: BannerLevel.warning);
    }
  }

  Future<void> _clear() async {
    if (_busy) return;
    final confirmed = await showConfirmDialog(
      context: context,
      title: '清空日志',
      message: '将清空应用内的日志记录和已保存的日志文件，确定继续吗？',
      confirmLabel: '清空',
      destructive: true,
    );
    if (!confirmed || !mounted) return;
    AppHaptics.medium();
    setState(() => _busy = true);
    try {
      await _logger.clear();
      if (!mounted) return;
      showAppToast(context, '日志已清空', level: BannerLevel.success);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openDetail(LogEntry entry) async {
    AppHaptics.light();
    final copyText =
        '${entry.timeLabel} [${entry.level.displayName}] [${entry.tag}] '
        '${entry.message}${entry.detail.trim().isNotEmpty ? '\n${entry.detail.trim()}' : ''}';
    await showSheet<void>(
      context: context,
      props: const SheetProps(detents: [0.65, 0.9]),
      builder: (ctx) => AppPageScaffold(
        title: '日志详情',
        iconActions: [
          IconButtonData(
            glyph: AppGlyphs.share,
            tooltip: '复制',
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: copyText));
              if (ctx.mounted) {
                showAppToast(ctx, '已复制到剪贴板', level: BannerLevel.success);
              }
            },
          ),
        ],
        actions: [
          if (shouldShowSheetCloseButton(ctx))
            IconButton(
              tooltip: '关闭',
              icon: const AppIcon(AppIcons.close),
              onPressed: () => Navigator.of(ctx).pop(),
            ),
        ],
        body: ListTextScope(
          scale: ListTextScale.compact,
          child: AppContentView(
            children: [
              generateSection(
                title: '基本信息',
                items: [
                  DecorationListItem(
                    title: const Text('时间'),
                    trailing: Text(entry.timeLabel, style: ctx.listValueStyle),
                  ),
                  DecorationListItem(
                    title: const Text('级别'),
                    trailing: Text(
                      entry.level.displayName,
                      style: ctx.listValueStyle,
                    ),
                  ),
                  DecorationListItem(
                    title: const Text('模块'),
                    trailing: Text(entry.tag, style: ctx.listValueStyle),
                  ),
                ],
              ),
              generateSection(
                title: '内容',
                last: true,
                items: [
                  DecorationListItem(
                    minVerticalPadding: 14,
                    title: SelectableText(
                      entry.detail.trim().isEmpty
                          ? entry.message
                          : '${entry.message}\n\n${entry.detail.trim()}',
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  static StatusTone _toneFor(LogLevel level) => switch (level) {
    LogLevel.debug => StatusTone.neutral,
    LogLevel.info => StatusTone.accent,
    LogLevel.warn => StatusTone.warning,
    LogLevel.error => StatusTone.error,
  };

  StatusTone _filterTone(LogLevel? level) {
    if (level == null) return StatusTone.accent;
    if (level == LogLevel.warn) return StatusTone.warning;
    if (level == LogLevel.error) return StatusTone.error;
    return StatusTone.accent;
  }

  Widget _buildFilterPill(String label, LogLevel? level) {
    final selected = level == null
        ? _levels.isEmpty
        : _levels.contains(level);
    return StatusPill(
      key: ValueKey('log-filter-${level?.name ?? 'all'}'),
      label: label,
      tone: selected ? _filterTone(level) : StatusTone.neutral,
      onPressed: () {
        AppHaptics.selection();
        setState(() {
          if (level == null) {
            _levels.clear();
          } else if (!_levels.remove(level)) {
            _levels.add(level);
          }
        });
      },
    );
  }

  Widget _buildMobileEntry(BuildContext context, LogEntry entry) {
    final secondary = AppTextStyle.caption1
        .of(context)
        .copyWith(color: context.colorScheme.onSurfaceVariant);
    final detail = entry.detail.trim();
    return DecorationListItem(
      alignment: ListRowAlignment.top,
      onPressed: () => _openDetail(entry),
      title: Row(
        spacing: 8,
        children: [
          Text(entry.timeLabel, style: secondary.toTabular),
          StatusPill(
            label: entry.level.displayName,
            tone: _toneFor(entry.level),
          ),
          Expanded(
            child: Text(
              entry.tag,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.end,
              style: secondary,
            ),
          ),
        ],
      ),
      subtitle: Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Text(
          detail.isEmpty ? entry.message : '${entry.message}\n$detail',
          maxLines: detail.isEmpty ? 3 : 6,
          overflow: TextOverflow.ellipsis,
          style: AppTextStyle.subheadline
              .of(context)
              .copyWith(color: context.colorScheme.onSurface),
        ),
      ),
    );
  }

  Widget _buildDesktopRow(
    BuildContext context,
    LogEntry entry, {
    required bool striped,
  }) {
    final cs = context.colorScheme;
    final secondary = AppTextStyle.subheadline
        .of(context)
        .copyWith(color: cs.onSurfaceVariant);
    return PressSurface(
      fill: striped
          ? context.raisedSurfaceLevel.colorOf(cs)
          : const Color(0x00000000),
      shape: AppShape.all(12),
      onPressed: () => _openDetail(entry),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        child: Row(
          spacing: 10,
          children: [
            SizedBox(
              width: 82,
              child: Text(
                entry.timeLabel,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: secondary.toTabular,
              ),
            ),
            SizedBox(
              width: 58,
              child: Align(
                alignment: Alignment.centerLeft,
                child: StatusPill(
                  label: entry.level.displayName,
                  tone: _toneFor(entry.level),
                ),
              ),
            ),
            SizedBox(
              width: 72,
              child: Text(
                entry.tag,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: secondary,
              ),
            ),
            Expanded(
              child: Text(
                entry.message,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyle.subheadline
                    .of(context)
                    .copyWith(color: cs.onSurface),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _logger,
      builder: (context, _) {
        final query = _searchCtrl.text;
        final filtered = _logger.filter(levels: _levels, query: query);
        final visible = filtered.reversed.take(300).toList(growable: false);
        final total = _logger.entries.length;
        final location = _logger.logDirectory ?? '仅保存在内存中（尚未初始化）';
        final sectionTitle = visible.length < filtered.length
            ? '日志记录（显示最近 ${visible.length} / 共 ${filtered.length} 条）'
            : '日志记录（${filtered.length} 条）';
        final isDesktopTable = !ViewScope.isMobileOf(context);
        final cs = context.colorScheme;
        final headerStyle = AppTextStyle.footnote
            .of(context, emphasized: true)
            .copyWith(color: cs.onSurfaceVariant);

        return AppPageScaffold(
          title: '运行日志',
          menuItems: [
            PopupMenuItem(
              glyph: AppGlyphs.download,
              label: '导出日志',
              onPressed: _busy ? null : _export,
            ),
            PopupMenuItem(
              glyph: AppGlyphs.folder,
              label: '打开目录',
              onPressed: _busy ? null : _openDirectory,
            ),
            PopupMenuItem(
              danger: true,
              glyph: AppGlyphs.trash,
              label: '清空日志',
              onPressed: _busy ? null : _clear,
            ),
          ],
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
                title: '日志概况',
                items: [
                  DecorationListItem(
                    leading: const AppIconBadge(
                      icon: AppIcons.document,
                      tone: GlyphTone.data,
                    ),
                    title: const Text('日志存储'),
                    subtitle: Text(
                      location,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    trailing: StatusPill(label: '共 $total 条'),
                  ),
                ],
              ),
              generateSection(
                title: '搜索与筛选',
                items: [
                  AppInputListItem(
                    controller: _searchCtrl,
                    hintText: '搜索日志内容、模块或错误信息',
                  ),
                ],
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    _buildFilterPill('全部', null),
                    for (final level in LogLevel.values)
                      _buildFilterPill(level.displayName, level),
                  ],
                ),
              ),
              if (isDesktopTable && visible.isNotEmpty) ...[
                ListHeader(title: sectionTitle),
                DecoratedBox(
                  decoration: ShapeDecoration(
                    color: context.raisedSurfaceLevel.colorOf(cs),
                    shape: AppShape.all(12),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 9,
                    ),
                    child: Row(
                      spacing: 10,
                      children: [
                        SizedBox(width: 82, child: Text('时间', style: headerStyle)),
                        SizedBox(width: 58, child: Text('级别', style: headerStyle)),
                        SizedBox(width: 72, child: Text('模块', style: headerStyle)),
                        Expanded(child: Text('内容', style: headerStyle)),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 2),
                for (final (i, entry) in visible.indexed)
                  _buildDesktopRow(context, entry, striped: i.isOdd),
              ] else
                generateSection(
                  title: sectionTitle,
                  last: true,
                  items: [
                    if (filtered.isEmpty)
                      const DecorationListItem(title: Text('暂无匹配的日志'))
                    else
                      for (final entry in visible)
                        _buildMobileEntry(context, entry),
                  ],
                ),
            ],
          ),
        );
      },
    );
  }
}
