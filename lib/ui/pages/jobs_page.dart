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

enum _JobsTab { active, records, scheduled }

class JobsPage extends StatefulWidget {
  const JobsPage({super.key, required this.controller});

  final AppController controller;

  @override
  State<JobsPage> createState() => _JobsPageState();
}

class _JobsPageState extends State<JobsPage> {
  _JobsTab _tab = _JobsTab.active;
  bool _busy = false;
  bool _adminAllRecords = false;

  AppController get c => widget.controller;

  @override
  void initState() {
    super.initState();
    Future.microtask(_refreshCurrentTab);
  }

  Future<void> _refreshCurrentTab() async {
    if (c.activeServer == null) return;
    setState(() => _busy = true);
    try {
      switch (_tab) {
        case _JobsTab.active:
          await c.refreshCupsJobs();
        case _JobsTab.records:
          await c.refreshPrintRecords(adminAll: c.isAdmin && _adminAllRecords);
        case _JobsTab.scheduled:
          await c.refreshScheduledPrints();
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openRecordFile(PrintRecord rec, {bool rendered = false}) async {
    final client = c.api;
    final banner = BannerHost.maybeOf(context);
    if (client == null) return;
    setState(() => _busy = true);
    try {
      final dl = await client.downloadPrintRecordFile(
        rec.id,
        fallbackFilename: rec.filename,
        renderedVariant: rendered,
      );
      if (!mounted) return;
      await showFilePreviewSheet(
        context: context,
        filename: dl.filename,
        bytes: dl.bytes,
        mimeType: dl.contentType,
        apiClient: client,
        onAddToQueue: () async {
          await c.addBytesToQueue(
            dl.bytes,
            dl.filename,
            mimeType: dl.contentType,
            source: '历史记录',
          );
        },
      );
    } catch (e) {
      banner?.show('下载失败：$e', level: BannerLevel.error);
    } finally {
      client.close();
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _reprintRecord(PrintRecord rec) async {
    final ok = await showConfirmDialog(
      context: context,
      title: '重新打印',
      message:
          '确定将「${rec.filename}」按原参数（${rec.isColor ? "彩色" : "黑白"} · ${rec.copies} 份）重新提交打印吗？',
      confirmLabel: '立即重打',
    );
    if (!ok || !mounted) return;
    final client = c.api;
    final banner = BannerHost.maybeOf(context);
    if (client == null) return;
    setState(() => _busy = true);
    try {
      final printer = rec.printerUri.isNotEmpty
          ? rec.printerUri
          : c.printSettings.printerUri;
      final res = await client.reprintRecord(
        rec.id,
        settings: PrintSettings(
          printerUri: printer,
          sides: rec.sides,
          isColor: rec.isColor,
          copies: rec.copies < 1 ? 1 : rec.copies,
          orientation: rec.orientation.isEmpty ? 'auto' : rec.orientation,
          paperSize: rec.paperSize.isEmpty ? 'A4' : rec.paperSize,
          paperType: rec.paperType,
          mediaSource: rec.mediaSource,
          printScaling: rec.printScaling,
          pageRange: rec.pageRange,
          pageSet: rec.pageSet,
          mirror: rec.mirror,
          photoDateWatermark: rec.photoDateWatermark,
          watermarkText: rec.watermarkText,
          numberUp: rec.numberUp < 1 ? 1 : rec.numberUp,
          numberUpLayout: rec.numberUpLayout,
          pageBorder: rec.pageBorder,
          imagesPerPage: rec.imagesPerPage,
          invert: rec.invert,
          compressImages: rec.compressImages,
          driverOptions: rec.driverOptions,
        ),
      );
      AppHaptics.success();
      banner?.show('重打已提交（${res.pages} 页）', level: BannerLevel.success);
      await c.refreshPrintRecords(adminAll: c.isAdmin && _adminAllRecords);
    } catch (e) {
      AppHaptics.error();
      banner?.show('重打失败：$e', level: BannerLevel.error);
    } finally {
      client.close();
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _showRecordActions(PrintRecord rec) async {
    final action = await showOptionPickerSheet<String>(
      context: context,
      title: rec.filename,
      selected: null,
      options: [
        (value: 'reprint', label: '一键重新打印', subtitle: '保留原打印参数'),
        (value: 'preview', label: '预览 / 保存原文件', subtitle: '可分享或重新加入队列'),
        if (rec.hasRenderedPdf)
          (value: 'rendered', label: '预览渲染后的 PDF', subtitle: '包含排版与水印'),
      ],
    );
    if (action == null || !mounted) return;
    switch (action) {
      case 'reprint':
        await _reprintRecord(rec);
      case 'preview':
        await _openRecordFile(rec);
      case 'rendered':
        await _openRecordFile(rec, rendered: true);
    }
  }

  Future<void> _previewBingWallpaper() async {
    final client = c.api;
    final banner = BannerHost.maybeOf(context);
    if (client == null) return;
    setState(() => _busy = true);
    try {
      final wp = await client.getBingPreview();
      final bytes = await client.getBingImage(wp.imageUrl);
      if (!mounted) return;
      AppHaptics.success();
      await showFilePreviewSheet(
        context: context,
        filename: 'Bing_${wp.date}_${wp.title}.jpg',
        bytes: bytes,
        mimeType: 'image/jpeg',
        onAddToQueue: () async {
          await c.addBytesToQueue(
            bytes,
            'Bing_${wp.date}.jpg',
            mimeType: 'image/jpeg',
            source: 'Bing壁纸',
          );
        },
      );
    } catch (e) {
      banner?.show('获取 Bing 壁纸失败：$e', level: BannerLevel.error);
    } finally {
      client.close();
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _createScheduledTaskSheet() async {
    AppHaptics.light();
    final created = await showSheet<bool>(
      context: context,
      props: const SheetProps(detents: [0.85, 0.95]),
      builder: (ctx) => _CreateScheduledSheet(controller: c),
    );
    if (created == true) {
      await c.refreshScheduledPrints();
    }
  }

  Future<void> _toggleScheduled(ScheduledPrint task, bool enabled) async {
    final client = c.api;
    if (client == null) return;
    setState(() => _busy = true);
    try {
      await client.updateScheduledPrint(
        task.id,
        task.toUpdatePayload(enabledOverride: enabled),
      );
      AppHaptics.selection();
      await c.refreshScheduledPrints();
    } catch (e) {
      if (mounted) {
        BannerHost.maybeOf(context)?.show('更新失败：$e', level: BannerLevel.error);
      }
    } finally {
      client.close();
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _runScheduledNow(ScheduledPrint task) async {
    final client = c.api;
    if (client == null) return;
    setState(() => _busy = true);
    try {
      await client.runScheduledPrintNow(task.id);
      AppHaptics.success();
      if (mounted) {
        BannerHost.maybeOf(context)?.show(
          '已触发定时任务「${task.name}」',
          level: BannerLevel.success,
        );
      }
      await c.refreshScheduledPrints();
    } catch (e) {
      AppHaptics.error();
      if (mounted) {
        BannerHost.maybeOf(context)?.show('执行失败：$e', level: BannerLevel.error);
      }
    } finally {
      client.close();
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _deleteScheduled(ScheduledPrint task) async {
    final ok = await showConfirmDialog(
      context: context,
      title: '删除定时打印',
      message: '确定删除「${task.name}」吗？',
      confirmLabel: '删除',
      destructive: true,
    );
    if (!ok || !mounted) return;
    final client = c.api;
    if (client == null) return;
    setState(() => _busy = true);
    try {
      await client.deleteScheduledPrint(task.id);
      AppHaptics.success();
      await c.refreshScheduledPrints();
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
        title: '任务',
        loading: _busy,
        actions: [
          if (_tab == _JobsTab.scheduled && c.activeServer != null)
            IconButton(
              tooltip: '新建定时任务',
              icon: const GlyphIcon(AppGlyphs.add),
              onPressed: _createScheduledTaskSheet,
            ),
          IconButton(
            tooltip: '刷新',
            icon: const GlyphIcon(AppGlyphs.refresh),
            onPressed: () {
              AppHaptics.light();
              _refreshCurrentTab();
            },
          ),
        ],
        body: PullRefresh(
          refreshing: _busy,
          onRefresh: _refreshCurrentTab,
          child: SectionsView(
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(
                  vertical: segmentedControlOverhangY,
                ),
                child: SegmentedControl<_JobsTab>(
                  value: _tab,
                  segments: const [
                    (_JobsTab.active, '活动队列'),
                    (_JobsTab.records, '打印记录'),
                    (_JobsTab.scheduled, '定时打印'),
                  ],
                  onChanged: (next) {
                    AppHaptics.selection();
                    setState(() => _tab = next);
                    _refreshCurrentTab();
                  },
                ),
              ),
              if (_tab == _JobsTab.active) _buildActiveJobs(),
              if (_tab == _JobsTab.records) _buildPrintRecords(),
              if (_tab == _JobsTab.scheduled) _buildScheduledPrints(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildActiveJobs() {
    return generateSection(
      title: 'CUPS 活动任务 (${c.cupsJobs.length})',
      items: [
        if (c.cupsJobs.isEmpty)
          const DecorationListItem(
            title: Text('当前没有活动打印任务'),
            subtitle: Text('下拉可刷新 CUPS 实时队列'),
          )
        else
          for (final job in c.cupsJobs)
            DecorationListItem(
              leading: const GlyphBadge(
                glyph: AppGlyphs.printer,
                tone: GlyphTone.connection,
              ),
              title: Text('#${job.id} ${job.name}'),
              subtitle: Text(
                [
                  job.printerName,
                  job.user,
                  '${job.sizeKb} KB',
                  if (job.sheetsCompleted > 0) '已完成 ${job.sheetsCompleted} 页',
                  if (job.stateReasons.isNotEmpty) job.stateReasons.join(', '),
                ].join(' · '),
              ),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                spacing: 6,
                children: [
                  StatusPill(
                    label: job.stateText,
                    tone: job.state == 6
                        ? StatusTone.error
                        : StatusTone.accent,
                  ),
                  IconButton(
                    tooltip: '取消任务',
                    icon: const GlyphIcon(Glyphs.close, size: 18),
                    onPressed: () async {
                      final ok = await showConfirmDialog(
                        context: context,
                        title: '取消 CUPS 任务 #${job.id}',
                        message: '确定取消「${job.name}」吗？',
                        confirmLabel: '取消任务',
                        destructive: true,
                      );
                      if (ok) await c.cancelCupsJob(job);
                    },
                  ),
                ],
              ),
            ),
      ],
    );
  }

  Widget _buildPrintRecords() {
    return SectionColumn(
      children: [
        if (c.isAdmin)
          generateSection(
            items: [
              DecorationListItem(
                title: const Text('查看全部用户记录（管理员）'),
                trailing: Switch(
                  value: _adminAllRecords,
                  onChanged: (v) {
                    AppHaptics.selection();
                    setState(() => _adminAllRecords = v);
                    _refreshCurrentTab();
                  },
                ),
              ),
            ],
          ),
        generateSection(
          title: '历史记录 (${c.printRecords.length})',
          items: [
            if (c.printRecords.isEmpty)
              const DecorationListItem(
                title: Text('暂无打印历史记录'),
                subtitle: Text('提交打印后记录将显示在此处，支持下载原件与一键重打'),
              )
            else
              for (final rec in c.printRecords)
                DecorationListItem(
                  leading: const GlyphBadge(
                    glyph: AppGlyphs.document,
                    tone: GlyphTone.data,
                  ),
                  title: Text(
                    rec.filename,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle: Text(
                    [
                      if (_adminAllRecords && rec.username.isNotEmpty)
                        rec.username,
                      '${rec.pages}页 × ${rec.copies}份',
                      rec.isColor ? '彩色' : '黑白',
                      formatIsoShort(rec.createdAt),
                    ].join(' · '),
                  ),
                  trailing: StatusPill(
                    label: rec.status == 'printed' ? '已打印' : rec.status,
                    tone: rec.status == 'printed'
                        ? StatusTone.success
                        : StatusTone.neutral,
                  ),
                  onPressed: () => _showRecordActions(rec),
                ),
          ],
        ),
      ],
    );
  }

  Widget _buildScheduledPrints() {
    return SectionColumn(
      children: [
        generateSection(
          items: [
            DecorationListItem(
              leading: const GlyphBadge(
                glyph: AppGlyphs.image,
                tone: GlyphTone.data,
              ),
              title: const Text('今日 Bing 每日壁纸'),
              subtitle: const Text('预览今日壁纸或添加到打印候选队列'),
              trailing: const GlyphIcon(Glyphs.chevronForward),
              onPressed: _previewBingWallpaper,
            ),
            DecorationListItem(
              leading: const GlyphBadge(
                glyph: AppGlyphs.calendar,
                tone: GlyphTone.connection,
              ),
              title: const Text('新建定时打印任务'),
              subtitle: const Text('支持单文件、多图照片队列或 Bing 每日壁纸'),
              trailing: const GlyphIcon(Glyphs.chevronForward),
              onPressed: _createScheduledTaskSheet,
            ),
          ],
        ),
        generateSection(
          title: '已配置的定时任务 (${c.scheduledPrints.length})',
          items: [
            if (c.scheduledPrints.isEmpty)
              const DecorationListItem(
                title: Text('暂无定时打印任务'),
              )
            else
              for (final task in c.scheduledPrints)
                DecorationListItem(
                  title: Text(task.name.isNotEmpty ? task.name : task.filename),
                  subtitle: Text(
                    [
                      task.source == 'bing'
                          ? 'Bing 每日壁纸'
                          : (task.files.isNotEmpty
                                ? '照片队列 (${task.submittedCount}/${task.files.length})'
                                : task.filename),
                      '${task.scheduleType} ${task.scheduleTime}',
                      if (task.nextRunAt.isNotEmpty)
                        '下次：${formatIsoShort(task.nextRunAt)}',
                      if (task.lastError.isNotEmpty) '错误：${task.lastError}',
                    ].join(' · '),
                  ),
                  trailing: Switch(
                    value: task.enabled,
                    onChanged: (v) => _toggleScheduled(task, v),
                  ),
                  onPressed: () async {
                    final op = await showOptionPickerSheet<String>(
                      context: context,
                      title: task.name.isNotEmpty ? task.name : '定时任务',
                      selected: null,
                      options: const [
                        (value: 'run', label: '立即执行一次', subtitle: '异步触发打印'),
                        (value: 'delete', label: '删除任务', subtitle: null),
                      ],
                    );
                    if (op == 'run') await _runScheduledNow(task);
                    if (op == 'delete') await _deleteScheduled(task);
                  },
                ),
          ],
        ),
      ],
    );
  }
}

class _CreateScheduledSheet extends StatefulWidget {
  const _CreateScheduledSheet({required this.controller});

  final AppController controller;

  @override
  State<_CreateScheduledSheet> createState() => _CreateScheduledSheetState();
}

class _CreateScheduledSheetState extends State<_CreateScheduledSheet> {
  final _nameCtrl = TextEditingController();
  final _timeCtrl = TextEditingController(text: '08:00');
  String _source = 'upload';
  String _scheduleType = 'daily';
  int _weekday = 1;
  int _day = 1;
  bool _loop = false;
  List<NativeFileInfo> _pickedFiles = [];
  bool _submitting = false;

  AppController get c => widget.controller;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _timeCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final client = c.api;
    final banner = BannerHost.maybeOf(context);
    if (client == null) return;
    if (c.printSettings.printerUri.isEmpty) {
      banner?.show('请先在打印页选择打印机', level: BannerLevel.warning);
      return;
    }
    if (_source != 'bing' && _pickedFiles.isEmpty) {
      banner?.show('请选择至少一个文件', level: BannerLevel.warning);
      return;
    }
    setState(() => _submitting = true);
    try {
      await client.createScheduledPrint(
        name: _nameCtrl.text.trim().isEmpty
            ? (_source == 'bing' ? 'Bing 每日壁纸' : _pickedFiles.first.filename)
            : _nameCtrl.text.trim(),
        printSettings: c.printSettings,
        scheduleType: _scheduleType,
        scheduleTime: _timeCtrl.text.trim(),
        scheduleWeekday: _weekday,
        scheduleDay: _day,
        source: _source,
        loop: _loop,
        files: [
          for (final f in _pickedFiles)
            (file: File(f.path), filename: f.filename),
        ],
      );
      AppHaptics.success();
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      AppHaptics.error();
      banner?.show('创建失败：$e', level: BannerLevel.error);
    } finally {
      client.close();
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AppPageScaffold(
      title: '新建定时打印',
      loading: _submitting,
      actions: [
        IconButton(
          tooltip: '关闭',
          icon: const GlyphIcon(Glyphs.close),
          onPressed: () => Navigator.of(context).pop(false),
        ),
      ],
      body: SectionsView(
        children: [
          generateSection(
            atTop: true,
            title: '任务来源',
            items: [
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: SegmentedControl<String>(
                  value: _source,
                  segments: const [
                    ('upload', '上传文件'),
                    ('bing', 'Bing 每日壁纸'),
                  ],
                  onChanged: (v) {
                    AppHaptics.selection();
                    setState(() => _source = v);
                  },
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: FilledInputTheme(
                  child: TextField(
                    controller: _nameCtrl,
                    decoration: const InputDecoration(hintText: '任务名称'),
                  ),
                ),
              ),
              if (_source == 'upload')
                DecorationListItem(
                  title: Text(
                    _pickedFiles.isEmpty
                        ? '选择文件（单文件或多张照片队列）'
                        : '已选 ${_pickedFiles.length} 个文件',
                  ),
                  subtitle: _pickedFiles.isNotEmpty
                      ? Text(_pickedFiles.map((e) => e.filename).join(', '))
                      : null,
                  trailing: const GlyphIcon(Glyphs.chevronForward),
                  onPressed: () async {
                    final files = await NativeBridge.instance.pickFiles(
                      allowMultiple: true,
                    );
                    if (files.isNotEmpty && mounted) {
                      setState(() => _pickedFiles = files);
                    }
                  },
                ),
              if (_source == 'upload' && _pickedFiles.length > 1)
                DecorationListItem(
                  title: const Text('照片队列循环打印'),
                  trailing: Switch(
                    value: _loop,
                    onChanged: (v) => setState(() => _loop = v),
                  ),
                ),
            ],
          ),
          generateSection(
            title: '执行计划',
            items: [
              DecorationListItem(
                title: const Text('周期类型'),
                trailing: Text(_scheduleType, style: context.listValueStyle),
                onPressed: () async {
                  final v = await showOptionPickerSheet<String>(
                    context: context,
                    title: '周期类型',
                    selected: _scheduleType,
                    options: const [
                      (value: 'daily', label: '每天 (daily)', subtitle: null),
                      (value: 'weekly', label: '每周 (weekly)', subtitle: null),
                      (value: 'monthly', label: '每月 (monthly)', subtitle: null),
                      (value: 'once', label: '单次 (once)', subtitle: null),
                    ],
                  );
                  if (v != null) setState(() => _scheduleType = v);
                },
              ),
              if (_scheduleType == 'weekly')
                DecorationListItem(
                  title: const Text('每周几执行'),
                  trailing: Text('周 $_weekday', style: context.listValueStyle),
                  onPressed: () async {
                    final v = await showOptionPickerSheet<int>(
                      context: context,
                      title: '选择星期',
                      selected: _weekday,
                      options: const [
                        (value: 1, label: '周一', subtitle: null),
                        (value: 2, label: '周二', subtitle: null),
                        (value: 3, label: '周三', subtitle: null),
                        (value: 4, label: '周四', subtitle: null),
                        (value: 5, label: '周五', subtitle: null),
                        (value: 6, label: '周六', subtitle: null),
                        (value: 0, label: '周日', subtitle: null),
                      ],
                    );
                    if (v != null) setState(() => _weekday = v);
                  },
                ),
              if (_scheduleType == 'monthly')
                DecorationListItem(
                  title: const Text('每月几号执行'),
                  trailing: Text('$_day 日', style: context.listValueStyle),
                  onPressed: () async {
                    final v = await showOptionPickerSheet<int>(
                      context: context,
                      title: '选择日期',
                      selected: _day,
                      options: [
                        for (var d = 1; d <= 28; d++)
                          (value: d, label: '每月 $d 日', subtitle: null),
                      ],
                    );
                    if (v != null) setState(() => _day = v);
                  },
                ),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: FilledInputTheme(
                  child: TextField(
                    controller: _timeCtrl,
                    decoration: const InputDecoration(
                      hintText: '执行时间（HH:MM，如 08:30）',
                    ),
                  ),
                ),
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.only(top: 16),
            child: FilledButton(
              onPressed: _submitting ? null : _submit,
              child: const Text('创建定时任务'),
            ),
          ),
        ],
      ),
    );
  }
}
