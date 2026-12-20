import 'package:flutter/widgets.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';

import '../../services/app_logger.dart';
import '../../services/haptics.dart';
import '../app_glyphs.dart';
import '../widgets/common_widgets.dart';

/// Opens the log viewer sheet: live list of entries with level filters, search,
/// export, open directory and clear actions.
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

  Widget _buildEntry(LogEntry entry) {
    final detail = entry.detail.trim();
    final subtitle = StringBuffer('${entry.timeLabel} · ${entry.tag}');
    if (detail.isNotEmpty) subtitle.write('\n$detail');
    return DecorationListItem(
      title: Text(entry.message, maxLines: 3, overflow: TextOverflow.ellipsis),
      subtitle: Text(
        subtitle.toString(),
        maxLines: detail.isEmpty ? 1 : 6,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: StatusPill(
        label: entry.level.displayName,
        tone: _toneFor(entry.level),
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

        return AppPageScaffold(
          title: '运行日志',
          actions: [
            IconButton(
              tooltip: '关闭',
              icon: const AppGlyphIcon(Glyphs.close),
              onPressed: () => Navigator.of(context).pop(),
            ),
          ],
          body: AppContentView(
            children: [
              generateSection(
                atTop: true,
                title: '日志概况',
                items: [
                  DecorationListItem(
                    leading: const AppGlyphBadge(
                      glyph: AppGlyphs.document,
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
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _buildFilterPill('全部', null),
                    for (final level in LogLevel.values)
                      _buildFilterPill(level.displayName, level),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    AppTonalButton(
                      glyph: AppGlyphs.download,
                      label: '导出日志',
                      onPressed: _busy ? null : _export,
                    ),
                    AppTonalButton(
                      glyph: AppGlyphs.folder,
                      label: '打开目录',
                      onPressed: _busy ? null : _openDirectory,
                    ),
                    AppTonalButton(
                      glyph: AppGlyphs.trash,
                      label: '清空',
                      onPressed: _busy ? null : _clear,
                    ),
                  ],
                ),
              ),
              generateSection(
                title: sectionTitle,
                last: true,
                items: [
                  if (filtered.isEmpty)
                    const DecorationListItem(title: Text('暂无匹配的日志'))
                  else
                    for (final entry in visible) _buildEntry(entry),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}
