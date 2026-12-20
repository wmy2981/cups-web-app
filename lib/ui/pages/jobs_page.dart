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
            source: '历史',
          );
        },
      );
    } catch (e) {
      if (mounted) showAppToast(context, '下载失败：$e', level: BannerLevel.error);
    } finally {
      client.close();
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _reprintRecord(PrintRecord rec) async {
    final ok = await showConfirmDialog(
      context: context,
      title: '重新打印',
      message: '确定重新打印「${rec.filename}」吗？',
      confirmLabel: '打印',
    );
    if (!ok || !mounted) return;
    final client = c.api;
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
      c.trackSubmittedJob(
        jobId: res.jobId,
        filename: rec.filename,
      );
      if (mounted) {
        showAppToast(context, '已提交（${res.pages} 页）', level: BannerLevel.success);
      }
      await c.refreshPrintRecords(adminAll: c.isAdmin && _adminAllRecords);
    } catch (e) {
      AppHaptics.error();
      if (mounted) showAppToast(context, '打印失败：$e', level: BannerLevel.error);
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
        (value: 'reprint', label: '重新打印', subtitle: null),
        (value: 'preview', label: '预览原文件', subtitle: null),
        if (rec.hasRenderedPdf)
          (value: 'rendered', label: '预览排版 PDF', subtitle: null),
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
            source: '壁纸',
          );
        },
      );
    } catch (e) {
      if (mounted) showAppToast(context, '加载失败：$e', level: BannerLevel.error);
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
      if (mounted) showAppToast(context, '更新失败：$e', level: BannerLevel.error);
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
        showAppToast(context, '已执行「${task.name}」', level: BannerLevel.success);
      }
      await c.refreshScheduledPrints();
    } catch (e) {
      AppHaptics.error();
      if (mounted) showAppToast(context, '执行失败：$e', level: BannerLevel.error);
    } finally {
      client.close();
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _deleteScheduled(ScheduledPrint task) async {
    final ok = await showConfirmDialog(
      context: context,
      title: '删除定时任务',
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
      if (mounted) showAppToast(context, '删除失败：$e', level: BannerLevel.error);
    } finally {
      client.close();
      if (mounted) setState(() => _busy = false);
    }
  }

  String _scheduleTypeLabel(String type) => switch (type) {
    'daily' => '每天',
    'weekly' => '每周',
    'monthly' => '每月',
    'once' => '单次',
    _ => type,
  };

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
        body: AppContentView(
          onRefresh: () async {
            AppHaptics.light();
            await _refreshCurrentTab();
          },
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(
                vertical: segmentedControlOverhangY,
              ),
              child: SegmentedControl<_JobsTab>(
                value: _tab,
                segments: const [
                  (_JobsTab.active, '进行中'),
                  (_JobsTab.records, '历史'),
                  (_JobsTab.scheduled, '定时'),
                ],
                onChanged: (next) {
                  AppHaptics.selection();
                  setState(() => _tab = next);
                  _refreshCurrentTab();
                },
              ),
            ),
            PageTransitionSwitcher(
              duration: context.motionDuration(
                const Duration(milliseconds: 200),
              ),
              layoutBuilder: (entries) =>
                  Stack(alignment: Alignment.topCenter, children: entries),
              transitionBuilder: (child, primary, secondary) =>
                  FadeThroughTransition(
                    animation: primary,
                    secondaryAnimation: secondary,
                    child: child,
                  ),
              child: KeyedSubtree(
                key: ValueKey(_tab),
                child: switch (_tab) {
                  _JobsTab.active => _buildActiveJobs(),
                  _JobsTab.records => _buildPrintRecords(),
                  _JobsTab.scheduled => _buildScheduledPrints(),
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildActiveJobs() {
    return generateSection(
      atTop: true,
      title: c.cupsJobs.isEmpty ? null : '进行中 (${c.cupsJobs.length})',
      items: [
        if (c.cupsJobs.isEmpty)
          const DecorationListItem(title: Text('暂无进行中的任务'))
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
                  if (job.sheetsCompleted > 0) '${job.sheetsCompleted} 页',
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
                    tooltip: '取消',
                    icon: const GlyphIcon(Glyphs.close, size: 18),
                    onPressed: () async {
                      final ok = await showConfirmDialog(
                        context: context,
                        title: '取消任务 #${job.id}',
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
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (c.isAdmin) ...[
          generateSection(
            atTop: true,
            items: [
              DecorationListItem(
                title: const Text('全部用户记录'),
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
        ],
        generateSection(
          atTop: !c.isAdmin,
          title: c.printRecords.isEmpty
              ? null
              : '打印记录 (${c.printRecords.length})',
          items: [
            if (c.printRecords.isEmpty)
              const DecorationListItem(title: Text('暂无打印记录'))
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
                      '${rec.pages} 页 × ${rec.copies} 份',
                      rec.isColor ? '彩色' : '黑白',
                      formatIsoShort(rec.createdAt),
                    ].join(' · '),
                  ),
                  trailing: StatusPill(
                    label: rec.status == 'printed' ? '已完成' : rec.status,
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
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        generateSection(
          atTop: true,
          items: [
            DecorationListItem(
              leading: const GlyphBadge(
                glyph: AppGlyphs.image,
                tone: GlyphTone.data,
              ),
              title: const Text('每日壁纸'),
              trailing: const GlyphIcon(Glyphs.chevronForward),
              onPressed: _previewBingWallpaper,
            ),
            DecorationListItem(
              leading: const GlyphBadge(
                glyph: AppGlyphs.calendar,
                tone: GlyphTone.connection,
              ),
              title: const Text('新建定时任务'),
              trailing: const GlyphIcon(Glyphs.chevronForward),
              onPressed: _createScheduledTaskSheet,
            ),
          ],
        ),
        generateSection(
          title: c.scheduledPrints.isEmpty
              ? '定时任务'
              : '定时任务 (${c.scheduledPrints.length})',
          items: [
            if (c.scheduledPrints.isEmpty)
              const DecorationListItem(title: Text('暂无定时任务'))
            else
              for (final task in c.scheduledPrints)
                DecorationListItem(
                  title: Text(task.name.isNotEmpty ? task.name : task.filename),
                  subtitle: Text(
                    [
                      task.source == 'bing'
                          ? '每日壁纸'
                          : (task.files.isNotEmpty
                                ? '照片队列 (${task.submittedCount}/${task.files.length})'
                                : task.filename),
                      '${_scheduleTypeLabel(task.scheduleType)} ${task.scheduleTime}',
                      if (task.nextRunAt.isNotEmpty)
                        '下次 ${formatIsoShort(task.nextRunAt)}',
                      if (task.lastError.isNotEmpty) task.lastError,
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
                        (value: 'run', label: '立即执行', subtitle: null),
                        (value: 'delete', label: '删除', subtitle: null),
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

  String _scheduleTypeLabel(String type) => switch (type) {
    'daily' => '每天',
    'weekly' => '每周',
    'monthly' => '每月',
    'once' => '单次',
    _ => type,
  };

  Future<void> _submit() async {
    final client = c.api;
    if (client == null) return;
    if (c.printSettings.printerUri.isEmpty) {
      showAppToast(context, '请先选择打印机', level: BannerLevel.warning);
      return;
    }
    if (_source != 'bing' && _pickedFiles.isEmpty) {
      showAppToast(context, '请选择文件', level: BannerLevel.warning);
      return;
    }
    setState(() => _submitting = true);
    try {
      await client.createScheduledPrint(
        name: _nameCtrl.text.trim().isEmpty
            ? (_source == 'bing' ? '每日壁纸' : _pickedFiles.first.filename)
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
      if (mounted) showAppToast(context, '创建失败：$e', level: BannerLevel.error);
    } finally {
      client.close();
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AppPageScaffold(
      title: '新建定时任务',
      loading: _submitting,
      actions: [
        IconButton(
          tooltip: '关闭',
          icon: const GlyphIcon(Glyphs.close),
          onPressed: () => Navigator.of(context).pop(false),
        ),
      ],
      body: AppContentView(
        children: [
          Padding(
            padding: const EdgeInsets.only(
              bottom: segmentedControlOverhangY + 4,
            ),
            child: SegmentedControl<String>(
              value: _source,
              segments: const [('upload', '上传文件'), ('bing', '每日壁纸')],
              onChanged: (v) {
                AppHaptics.selection();
                setState(() => _source = v);
              },
            ),
          ),
          generateSection(
            atTop: true,
            items: [
              AppInputListItem(
                label: '名称',
                controller: _nameCtrl,
                hintText: '可选',
                textAlign: TextAlign.end,
              ),
              if (_source == 'upload')
                DecorationListItem(
                  title: const Text('文件'),
                  subtitle: _pickedFiles.isNotEmpty
                      ? Text(
                          _pickedFiles.map((e) => e.filename).join(', '),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        )
                      : null,
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    spacing: 6,
                    children: [
                      Text(
                        _pickedFiles.isEmpty
                            ? '选择'
                            : '${_pickedFiles.length} 个',
                        style: context.listValueStyle,
                      ),
                      const GlyphIcon(Glyphs.chevronForward),
                    ],
                  ),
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
                  title: const Text('循环打印'),
                  trailing: Switch(
                    value: _loop,
                    onChanged: (v) => setState(() => _loop = v),
                  ),
                ),
            ],
          ),
          generateSection(
            title: '计划',
            items: [
              DecorationListItem(
                title: const Text('频率'),
                trailing: Text(
                  _scheduleTypeLabel(_scheduleType),
                  style: context.listValueStyle,
                ),
                onPressed: () async {
                  final v = await showOptionPickerSheet<String>(
                    context: context,
                    title: '频率',
                    selected: _scheduleType,
                    options: const [
                      (value: 'daily', label: '每天', subtitle: null),
                      (value: 'weekly', label: '每周', subtitle: null),
                      (value: 'monthly', label: '每月', subtitle: null),
                      (value: 'once', label: '单次', subtitle: null),
                    ],
                  );
                  if (v != null) setState(() => _scheduleType = v);
                },
              ),
              if (_scheduleType == 'weekly')
                DecorationListItem(
                  title: const Text('星期'),
                  trailing: Text(
                    _weekday == 0 ? '周日' : '周 $_weekday',
                    style: context.listValueStyle,
                  ),
                  onPressed: () async {
                    final v = await showOptionPickerSheet<int>(
                      context: context,
                      title: '星期',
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
                  title: const Text('日期'),
                  trailing: Text('$_day 日', style: context.listValueStyle),
                  onPressed: () async {
                    final v = await showOptionPickerSheet<int>(
                      context: context,
                      title: '日期',
                      selected: _day,
                      options: [
                        for (var d = 1; d <= 28; d++)
                          (value: d, label: '$d 日', subtitle: null),
                      ],
                    );
                    if (v != null) setState(() => _day = v);
                  },
                ),
              AppInputListItem(
                label: '时间',
                controller: _timeCtrl,
                hintText: '08:00',
                textAlign: TextAlign.end,
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.only(top: 20),
            child: FilledButton(
              onPressed: _submitting ? null : _submit,
              child: const Text('创建'),
            ),
          ),
        ],
      ),
    );
  }
}
