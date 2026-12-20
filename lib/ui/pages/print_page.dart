import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';

import '../../models/cups_models.dart';
import '../../services/haptics.dart';
import '../../state/app_controller.dart';
import '../app_glyphs.dart';
import '../widgets/common_widgets.dart';

class PrintPage extends StatefulWidget {
  const PrintPage({
    super.key,
    required this.controller,
    required this.onOpenSettings,
  });

  final AppController controller;
  final VoidCallback onOpenSettings;

  @override
  State<PrintPage> createState() => _PrintPageState();
}

class _PrintPageState extends State<PrintPage> {
  bool _busyAction = false;

  AppController get c => widget.controller;

  Future<void> _handlePrintAll() async {
    AppHaptics.medium();
    final res = await c.printAllPending();
    if (!mounted) return;
    if (res.missingFonts != null && res.missingItem != null) {
      final force = await showMissingFontsDialog(
        context: context,
        missingFonts: res.missingFonts!.missingFonts,
      );
      if (force && mounted) {
        await c.printAllPending(allowFontFallbackOverride: true);
      }
    }
  }

  Future<void> _handlePrintSingle(QueuedFileItem item) async {
    AppHaptics.medium();
    final banner = BannerHost.maybeOf(context);
    try {
      final res = await c.printSingleItem(item);
      banner?.show(
        '已提交 ${item.filename}（${res.pages} 页 × ${res.copies} 份）',
        level: BannerLevel.success,
      );
    } on MissingFontsException catch (mf) {
      if (!mounted) return;
      final force = await showMissingFontsDialog(
        context: context,
        missingFonts: mf.missingFonts,
      );
      if (force && mounted) {
        try {
          final res = await c.printSingleItem(
            item,
            allowFontFallbackOverride: true,
          );
          banner?.show(
            '已使用回退字体提交 ${item.filename}（${res.pages} 页）',
            level: BannerLevel.success,
          );
        } catch (e) {
          banner?.show('打印失败：$e', level: BannerLevel.error);
        }
      }
    } catch (e) {
      banner?.show('打印失败：$e', level: BannerLevel.error);
    }
  }

  Future<void> _previewQueuedItem(QueuedFileItem item) async {
    final banner = BannerHost.maybeOf(context);
    final file = File(item.path);
    if (!await file.exists()) {
      banner?.show('本地文件已不存在', level: BannerLevel.error);
      return;
    }
    if (item.isImage) {
      final bytes = await file.readAsBytes();
      if (!mounted) return;
      await showFilePreviewSheet(
        context: context,
        filename: item.filename,
        bytes: bytes,
        mimeType: item.mimeType.isNotEmpty ? item.mimeType : 'image/jpeg',
      );
      return;
    }
    final client = c.api;
    if (client == null) {
      banner?.show('请先连接服务器以预览文档', level: BannerLevel.warning);
      return;
    }
    setState(() => _busyAction = true);
    try {
      var pdfBytes = await file.readAsBytes();
      var previewName = item.filename;
      if (!item.isPdf) {
        final converted = await client.convertFile(
          file: file,
          filename: item.filename,
          orientation: c.printSettings.orientation,
          paperSize: c.printSettings.paperSize,
          allowFontFallback: c.printSettings.allowFontFallback,
          preprocess: c.printSettings.preprocess,
        );
        pdfBytes = converted.bytes;
        previewName = converted.filename;
      }
      if (!mounted) return;
      await showFilePreviewSheet(
        context: context,
        filename: previewName,
        bytes: pdfBytes,
        mimeType: 'application/pdf',
        apiClient: client,
      );
    } catch (e) {
      banner?.show('预览失败：$e', level: BannerLevel.error);
    } finally {
      client.close();
      if (mounted) setState(() => _busyAction = false);
    }
  }

  Future<void> _convertQueuedItem(
    QueuedFileItem item, {
    bool normalize = false,
  }) async {
    final client = c.api;
    final banner = BannerHost.maybeOf(context);
    if (client == null) {
      banner?.show('请先配置服务器', level: BannerLevel.warning);
      return;
    }
    setState(() => _busyAction = true);
    try {
      final res = await client.convertFile(
        file: File(item.path),
        filename: item.filename,
        orientation: c.printSettings.orientation,
        paperSize: c.printSettings.paperSize,
        normalize: normalize,
        invert: c.printSettings.invert,
        compressImages: c.printSettings.compressImages,
        photoDateWatermark: c.printSettings.photoDateWatermark,
        borderless: c.printSettings.driverOptions.pageSize?.borderless ?? false,
        printScaling: c.printSettings.effectivePrintScaling,
        allowFontFallback: c.printSettings.allowFontFallback,
        preprocess: c.printSettings.preprocess,
      );
      if (!mounted) return;
      AppHaptics.success();
      await showFilePreviewSheet(
        context: context,
        filename: res.filename,
        bytes: res.bytes,
        mimeType: 'application/pdf',
        apiClient: client,
        onAddToQueue: () async {
          await c.addBytesToQueue(
            res.bytes,
            res.filename,
            mimeType: 'application/pdf',
            source: normalize ? 'GS规范化' : 'PDF转换',
          );
        },
      );
    } catch (e) {
      AppHaptics.error();
      banner?.show('转换失败：$e', level: BannerLevel.error);
    } finally {
      client.close();
      if (mounted) setState(() => _busyAction = false);
    }
  }

  Future<void> _runCompose(String mode) async {
    final client = c.api;
    final banner = BannerHost.maybeOf(context);
    if (client == null) {
      banner?.show('请先配置服务器', level: BannerLevel.warning);
      return;
    }
    final pending = c.queue.toList();
    if (pending.isEmpty) {
      banner?.show('请先添加文件到候选队列', level: BannerLevel.warning);
      return;
    }
    setState(() => _busyAction = true);
    try {
      final res = await client.compose(
        mode: mode,
        files: [
          for (final item in pending)
            (file: File(item.path), filename: item.filename),
        ],
        paper: c.printSettings.paperSize.startsWith('custom:')
            ? 'A4'
            : c.printSettings.paperSize,
      );
      if (!mounted) return;
      AppHaptics.success();
      await showFilePreviewSheet(
        context: context,
        filename: res.filename,
        bytes: res.bytes,
        mimeType: 'application/pdf',
        apiClient: client,
        onAddToQueue: () async {
          await c.addBytesToQueue(
            res.bytes,
            res.filename,
            mimeType: 'application/pdf',
            source: mode == 'invoice' ? '发票拼版' : '证件排版',
          );
        },
      );
    } catch (e) {
      AppHaptics.error();
      banner?.show('拼版失败：$e', level: BannerLevel.error);
    } finally {
      client.close();
      if (mounted) setState(() => _busyAction = false);
    }
  }

  Future<void> _showItemActions(QueuedFileItem item) async {
    final choice = await showOptionPickerSheet<String>(
      context: context,
      title: item.filename,
      selected: null,
      options: [
        (value: 'print', label: '立即打印此文件', subtitle: '按当前打印参数提交'),
        (value: 'preview', label: '预览与导出', subtitle: '图片直览 / PDF 服务端渲染预览'),
        (value: 'estimate', label: '预估页数', subtitle: '调用 /api/estimate 统计页数'),
        if (item.isImage)
          (value: 'rotate', label: '顺时针旋转 90°', subtitle: '当前 ${item.rotation}°'),
        (value: 'convert', label: '转换为 PDF', subtitle: '通过服务端转换为标准 PDF'),
        if (item.isPdf)
          (
            value: 'normalize',
            label: 'Ghostscript 规范化 PDF',
            subtitle: '修复 CJK 字体缺失/乱码问题',
          ),
        if (item.status != QueuedItemStatus.pending)
          (value: 'reset', label: '重置为待打印', subtitle: '允许再次批量打印'),
        (value: 'remove', label: '移出候选队列', subtitle: null),
      ],
    );
    if (choice == null || !mounted) return;
    switch (choice) {
      case 'print':
        await _handlePrintSingle(item);
      case 'preview':
        await _previewQueuedItem(item);
      case 'estimate':
        setState(() => _busyAction = true);
        final est = await c.estimateQueuedItem(item);
        if (mounted) {
          setState(() => _busyAction = false);
          if (est != null) {
            BannerHost.maybeOf(context)?.show(
              '预估 ${est.pages} 页${est.estimated ? '（估算）' : ''}',
              level: BannerLevel.info,
            );
          }
        }
      case 'rotate':
        c.rotateQueuedItem(item.id);
      case 'convert':
        await _convertQueuedItem(item, normalize: false);
      case 'normalize':
        await _convertQueuedItem(item, normalize: true);
      case 'reset':
        c.resetQueuedItemStatus(item.id);
      case 'remove':
        c.removeQueuedItem(item.id);
    }
  }

  Future<void> _showPrinterPicker() async {
    if (c.printers.isEmpty) {
      await c.refreshServerOverview();
      if (c.printers.isEmpty || !mounted) return;
    }
    final picked = await showOptionPickerSheet<String>(
      context: context,
      title: '选择打印机',
      selected: c.printSettings.printerUri,
      options: [
        for (final p in c.printers)
          (
            value: p.uri,
            label: p.displayName,
            subtitle: [
              if (p.makeAndModel.isNotEmpty) p.makeAndModel,
              if (p.location.isNotEmpty) p.location,
            ].join(' · '),
          ),
      ],
    );
    if (picked != null) {
      c.updatePrintSettings(
        c.printSettings.copyWith(
          printerUri: picked,
          driverOptions: const DriverOptions(),
        ),
        reloadPrinter: true,
      );
    }
  }

  Future<void> _showPrinterInfoSheet() async {
    final info = c.selectedPrinterInfo;
    if (info == null) return;
    AppHaptics.light();
    await showSheet<void>(
      context: context,
      props: const SheetProps(detents: [0.75, 0.94]),
      builder: (ctx) => AppPageScaffold(
        title: info.name.isNotEmpty ? info.name : '打印机详情',
        actions: [
          IconButton(
            tooltip: '关闭',
            icon: const GlyphIcon(Glyphs.close),
            onPressed: () => Navigator.of(ctx).pop(),
          ),
        ],
        body: SectionsView(
          children: [
            generateSection(
              atTop: true,
              title: '运行状态',
              items: [
                DecorationListItem(
                  title: const Text('当前状态'),
                  trailing: StatusPill(
                    label: _printerStateLabel(info.state),
                    tone: switch (info.state) {
                      'idle' => StatusTone.success,
                      'processing' => StatusTone.accent,
                      'stopped' => StatusTone.error,
                      _ => StatusTone.neutral,
                    },
                  ),
                ),
                DecorationListItem(
                  title: const Text('排队任务'),
                  trailing: Text('${info.queuedJobs}', style: ctx.listValueStyle),
                ),
                if (info.stateMessage.isNotEmpty)
                  DecorationListItem(
                    title: const Text('状态说明'),
                    subtitle: Text(info.stateMessage),
                  ),
                if (info.stateReasons.isNotEmpty)
                  DecorationListItem(
                    title: const Text('状态原因'),
                    subtitle: Text(info.stateReasons.join(', ')),
                  ),
                if (info.firmwareVersion.isNotEmpty)
                  DecorationListItem(
                    title: const Text('固件版本'),
                    trailing: Text(
                      info.firmwareVersion,
                      style: ctx.listValueStyle,
                    ),
                  ),
              ],
            ),
            if (info.markerNames.isNotEmpty)
              generateSection(
                title: '耗材 / 墨量',
                items: [
                  for (var i = 0; i < info.markerNames.length; i++)
                    DecorationListItem(
                      title: Text(info.markerNames[i]),
                      subtitle: i < info.markerLevels.length
                          ? Padding(
                              padding: const EdgeInsets.only(top: 6),
                              child: LinearProgressIndicator(
                                value: (info.markerLevels[i].clamp(0, 100)) / 100,
                              ),
                            )
                          : null,
                      trailing: Text(
                        i < info.markerLevels.length && info.markerLevels[i] >= 0
                            ? '${info.markerLevels[i]}%'
                            : '未知',
                        style: ctx.listValueStyle,
                      ),
                    ),
                ],
              ),
            if (info.mediaSourceSupported.isNotEmpty ||
                info.mediaReady.isNotEmpty)
              generateSection(
                title: '纸盒与介质',
                items: [
                  if (info.mediaSourceSupported.isNotEmpty)
                    DecorationListItem(
                      title: const Text('支持纸盒'),
                      subtitle: Text(info.mediaSourceSupported.join(', ')),
                    ),
                  if (info.mediaReady.isNotEmpty)
                    DecorationListItem(
                      title: const Text('就绪纸张'),
                      subtitle: Text(info.mediaReady.join(', ')),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _showPrintOptionsSheet() async {
    AppHaptics.light();
    await showSheet<void>(
      context: context,
      props: const SheetProps(detents: [0.85, 0.96]),
      builder: (ctx) => _PrintOptionsSheet(controller: c),
    );
  }

  Future<void> _showPresetsSheet() async {
    AppHaptics.light();
    await showSheet<void>(
      context: context,
      props: const SheetProps(detents: [0.7, 0.9]),
      builder: (ctx) => _PrintPresetsSheet(controller: c),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: c,
      builder: (context, _) {
        final cs = context.colorScheme;
        final activePrinter = c.printers.where(
          (p) => p.uri == c.printSettings.printerUri,
        ).firstOrNull;
        final pending = c.queue
            .where((e) => e.status != QueuedItemStatus.printed)
            .toList();
        final canMergePhotos =
            pending.length > 1 && pending.every((e) => e.isImage);

        return AppPageScaffold(
          title: '打印',
          loading: c.loading || _busyAction || c.isPrintingQueue,
          actions: [
            IconButton(
              tooltip: '选择文件',
              icon: const GlyphIcon(AppGlyphs.add),
              onPressed: c.pickFilesToQueue,
            ),
            IconButton(
              tooltip: '刷新服务器',
              icon: const GlyphIcon(AppGlyphs.refresh),
              onPressed: () {
                AppHaptics.light();
                c.refreshServerOverview();
              },
            ),
          ],
          body: PullRefresh(
            refreshing: c.loading,
            onRefresh: () => c.refreshServerOverview(),
            child: SectionsView(
              children: [
                if (c.activeServer == null)
                  generateSection(
                    atTop: true,
                    title: '开始使用',
                    items: [
                      DecorationListItem(
                        leading: const GlyphBadge(
                          glyph: AppGlyphs.server,
                          tone: GlyphTone.connection,
                        ),
                        title: const Text('连接 cups-web 服务器'),
                        subtitle: const Text(
                          '支持 HTTP / HTTPS 与 API Token（cw_...）',
                        ),
                        trailing: const GlyphIcon(Glyphs.chevronForward),
                        onPressed: widget.onOpenSettings,
                      ),
                    ],
                  )
                else ...[
                  // Printer & Live Status section
                  generateSection(
                    atTop: true,
                    title: '目标打印机',
                    actions: [
                      if (c.selectedPrinterInfo != null)
                        IconButtonData(
                          glyph: AppGlyphs.info,
                          tooltip: '打印机状态与墨量',
                          onPressed: _showPrinterInfoSheet,
                        ),
                    ],
                    items: [
                      DecorationListItem(
                        leading: const GlyphBadge(
                          glyph: AppGlyphs.printer,
                          tone: GlyphTone.connection,
                        ),
                        title: Text(
                          activePrinter?.displayName ??
                              (c.printers.isEmpty ? '暂无可用打印机' : '选择打印机'),
                        ),
                        subtitle: Text(
                          c.selectedPrinterInfo != null
                              ? '${_printerStateLabel(c.selectedPrinterInfo!.state)} · 排队 ${c.selectedPrinterInfo!.queuedJobs} 个'
                              : (c.connectionError ??
                                    '${c.activeServer!.name} · ${c.currentUser?.username ?? "未验证"}'),
                        ),
                        trailing: const GlyphIcon(Glyphs.chevronForward),
                        onPressed: _showPrinterPicker,
                      ),
                      DecorationListItem(
                        leading: const GlyphBadge(
                          glyph: AppGlyphs.sliders,
                          tone: GlyphTone.settings,
                        ),
                        title: const Text('打印参数'),
                        subtitle: Text(_settingsSummary(c.printSettings)),
                        trailing: const GlyphIcon(Glyphs.chevronForward),
                        onPressed: _showPrintOptionsSheet,
                      ),
                      DecorationListItem(
                        leading: const GlyphBadge(
                          glyph: AppGlyphs.bookmark,
                          tone: GlyphTone.data,
                        ),
                        title: const Text('打印预置'),
                        subtitle: Text(
                          c.presets.isEmpty
                              ? '管理跨设备同步的参数方案'
                              : '已保存 ${c.presets.length} 组预置${c.defaultPreset != null ? " · 默认：${c.defaultPreset!.name}" : ""}',
                        ),
                        trailing: const GlyphIcon(Glyphs.chevronForward),
                        onPressed: _showPresetsSheet,
                      ),
                    ],
                  ),
                ],

                // Quick Add & Native Bridges Bar
                generateSection(
                  title: '快速添加与拼版',
                  items: [
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          TonalButton(
                            glyph: AppGlyphs.folder,
                            label: '选择文件',
                            onPressed: c.pickFilesToQueue,
                          ),
                          TonalButton(
                            glyph: AppGlyphs.camera,
                            label: '拍照添加',
                            onPressed: c.capturePhotoToQueue,
                          ),
                          TonalButton(
                            glyph: AppGlyphs.compose,
                            label: '发票二合一',
                            onPressed: c.queue.isNotEmpty && !_busyAction
                                ? () => _runCompose('invoice')
                                : null,
                          ),
                          TonalButton(
                            glyph: AppGlyphs.image,
                            label: '证件照拼版',
                            onPressed: c.queue.isNotEmpty && !_busyAction
                                ? () => _runCompose('id_card')
                                : null,
                          ),
                        ],
                      ),
                    ),
                  ],
                  footer: '也支持从系统相册、微信、文件管理器直接「分享」一个或多个文件到本 App 自动加入候选队列。',
                ),

                // Print Candidate Queue
                generateSection(
                  title: '打印候选队列 (${c.queue.length})',
                  actions: [
                    if (c.queue.isNotEmpty)
                      IconButtonData(
                        glyph: AppGlyphs.trash,
                        tooltip: '清空队列',
                        onPressed: () async {
                          final ok = await showConfirmDialog(
                            context: context,
                            title: '清空候选队列',
                            message: '确定要移除所有 ${c.queue.length} 个候选文件吗？',
                            confirmLabel: '清空',
                            destructive: true,
                          );
                          if (ok) c.clearQueue();
                        },
                      ),
                  ],
                  items: [
                    if (c.queue.isEmpty)
                      DecorationListItem(
                        leading: GlyphIcon(
                          AppGlyphs.queue,
                          color: cs.onSurfaceVariant,
                        ),
                        title: const Text('候选队列为空'),
                        subtitle: const Text(
                          '点击上方选择/拍照，或在任意应用中分享文件到 CUPS Web',
                        ),
                      )
                    else ...[
                      if (canMergePhotos)
                        DecorationListItem(
                          leading: const GlyphIcon(AppGlyphs.image),
                          title: const Text('合并多张照片为单次排版任务'),
                          subtitle: Text(
                            '每页 ${c.printSettings.imagesPerPage} 张 · 保留逐图旋转角度',
                          ),
                          trailing: Switch(
                            value: c.mergeQueuePhotos,
                            onChanged: c.setMergeQueuePhotos,
                          ),
                        ),
                      for (final item in c.queue)
                        DecorationListItem(
                          leading: GlyphBadge(
                            glyph: item.isImage
                                ? AppGlyphs.image
                                : AppGlyphs.document,
                            tone: item.isImage
                                ? GlyphTone.data
                                : GlyphTone.system,
                          ),
                          title: Text(
                            item.filename,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          subtitle: Text(
                            [
                              _sourceLabel(item.source),
                              if (item.sizeBytes > 0)
                                formatBytes(item.sizeBytes),
                              if (item.estimatedPages != null)
                                '${item.estimatedPages} 页',
                              if (item.isImage && item.rotation != 0)
                                '旋转 ${item.rotation}°',
                              if (item.errorMessage.isNotEmpty)
                                item.errorMessage,
                            ].join(' · '),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          invalid: item.status == QueuedItemStatus.failed,
                          trailing: _queueStatusPill(item.status),
                          onPressed: () => _showItemActions(item),
                        ),
                    ],
                  ],
                ),

                if (c.queue.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 16, bottom: 24),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: 10,
                      children: [
                        FilledButton.icon(
                          onPressed:
                              pending.isNotEmpty &&
                                  !c.isPrintingQueue &&
                                  c.activeServer != null
                              ? _handlePrintAll
                              : null,
                          icon: const GlyphIcon(AppGlyphs.printer, size: 20),
                          label: Text(
                            c.isPrintingQueue
                                ? '正在提交打印…'
                                : (canMergePhotos && c.mergeQueuePhotos
                                      ? '合并打印 ${pending.length} 张照片'
                                      : '打印待处理文件 (${pending.length})'),
                          ),
                        ),
                        if (c.queue.any(
                          (e) => e.status == QueuedItemStatus.printed,
                        ))
                          OutlinedButton(
                            onPressed: () =>
                                c.clearQueue(onlyCompleted: true),
                            child: const Text('清除已提交条目'),
                          ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _queueStatusPill(QueuedItemStatus status) => switch (status) {
    QueuedItemStatus.pending => const StatusPill(
      label: '待打印',
      tone: StatusTone.accent,
    ),
    QueuedItemStatus.printing => const StatusPill(
      label: '打印中',
      tone: StatusTone.warning,
    ),
    QueuedItemStatus.printed => const StatusPill(
      label: '已提交',
      tone: StatusTone.success,
    ),
    QueuedItemStatus.failed => const StatusPill(
      label: '失败',
      tone: StatusTone.error,
    ),
  };

  String _sourceLabel(String source) => switch (source) {
    'share' => '系统分享',
    'view' => '外部打开',
    'camera' => '相机拍摄',
    'picker' => '文件选择',
    'scan' => '扫描件',
    _ => source,
  };

  String _printerStateLabel(String state) => switch (state) {
    'idle' => '空闲就绪',
    'processing' => '打印中',
    'stopped' => '已暂停/异常',
    _ => state.isEmpty ? '未知' : state,
  };

  String _settingsSummary(PrintSettings s) {
    final sidesText = switch (s.sides) {
      'two-sided-long-edge' => '双面长边',
      'two-sided-short-edge' => '双面短边',
      _ => '单面',
    };
    final parts = [
      s.isColor ? '彩色' : '黑白',
      sidesText,
      '${s.copies}份',
      s.driverOptions.pageSize?.label ?? s.paperSize,
      if (s.numberUp > 1) '${s.numberUp}合1',
      if (s.pageRange.isNotEmpty) '页:${s.pageRange}',
      if (s.watermarkText.isNotEmpty) '水印',
    ];
    return parts.join(' · ');
  }
}

class _PrintOptionsSheet extends StatefulWidget {
  const _PrintOptionsSheet({required this.controller});

  final AppController controller;

  @override
  State<_PrintOptionsSheet> createState() => _PrintOptionsSheetState();
}

class _PrintOptionsSheetState extends State<_PrintOptionsSheet> {
  late final TextEditingController _pageRangeCtrl;
  late final TextEditingController _watermarkCtrl;

  AppController get c => widget.controller;

  @override
  void initState() {
    super.initState();
    _pageRangeCtrl = TextEditingController(text: c.printSettings.pageRange);
    _watermarkCtrl = TextEditingController(text: c.printSettings.watermarkText);
  }

  @override
  void dispose() {
    _pageRangeCtrl.dispose();
    _watermarkCtrl.dispose();
    super.dispose();
  }

  void _update(PrintSettings next) {
    c.updatePrintSettings(next);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: c,
      builder: (context, _) {
        final s = c.printSettings;
        final opts = c.selectedPrinterOptions;
        final trays = c.selectedPrinterInfo?.mediaSourceSupported ?? const [];

        return AppPageScaffold(
          title: '打印参数设置',
          actions: [
            IconButton(
              tooltip: '重置默认',
              icon: const GlyphIcon(AppGlyphs.refresh),
              onPressed: () {
                AppHaptics.medium();
                final reset = PrintSettings(printerUri: s.printerUri);
                _pageRangeCtrl.text = '';
                _watermarkCtrl.text = '';
                _update(reset);
              },
            ),
            IconButton(
              tooltip: '完成',
              icon: const GlyphIcon(Glyphs.check),
              onPressed: () {
                AppHaptics.selection();
                _update(
                  s.copyWith(
                    pageRange: _pageRangeCtrl.text.trim(),
                    watermarkText: _watermarkCtrl.text.trim(),
                  ),
                );
                Navigator.of(context).pop();
              },
            ),
          ],
          body: SectionsView(
            children: [
              generateSection(
                atTop: true,
                title: '基础设置',
                items: [
                  DecorationListItem(
                    title: const Text('彩色打印'),
                    subtitle: Text(s.isColor ? '彩色模式' : '黑白/灰度模式'),
                    trailing: Switch(
                      value: s.isColor,
                      onChanged: (v) {
                        AppHaptics.selection();
                        _update(s.copyWith(isColor: v));
                      },
                    ),
                  ),
                  DecorationListItem(
                    title: const Text('双面模式'),
                    trailing: Text(
                      switch (s.sides) {
                        'two-sided-long-edge' => '双面长边',
                        'two-sided-short-edge' => '双面短边',
                        _ => '单面',
                      },
                      style: context.listValueStyle,
                    ),
                    onPressed: () async {
                      final v = await showOptionPickerSheet<String>(
                        context: context,
                        title: '双面模式',
                        selected: s.sides,
                        options: const [
                          (
                            value: 'one-sided',
                            label: '单面打印',
                            subtitle: 'one-sided',
                          ),
                          (
                            value: 'two-sided-long-edge',
                            label: '双面（长边翻转）',
                            subtitle: '适合纵向装订',
                          ),
                          (
                            value: 'two-sided-short-edge',
                            label: '双面（短边翻转）',
                            subtitle: '适合日历/横向翻页',
                          ),
                        ],
                      );
                      if (v != null) _update(s.copyWith(sides: v));
                    },
                  ),
                  DecorationListItem(
                    title: const Text('打印份数'),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      spacing: 8,
                      children: [
                        TonalButton(
                          label: '−',
                          onPressed: s.copies > 1
                              ? () {
                                  AppHaptics.selection();
                                  _update(s.copyWith(copies: s.copies - 1));
                                }
                              : null,
                        ),
                        Text(
                          '${s.copies}',
                          style: AppTextStyle.headline.of(context),
                        ),
                        TonalButton(
                          label: '+',
                          onPressed: s.copies < 99
                              ? () {
                                  AppHaptics.selection();
                                  _update(s.copyWith(copies: s.copies + 1));
                                }
                              : null,
                        ),
                      ],
                    ),
                  ),
                  DecorationListItem(
                    title: const Text('页面方向'),
                    trailing: Text(
                      switch (s.orientation) {
                        'portrait' => '纵向',
                        'landscape' => '横向',
                        _ => '自动',
                      },
                      style: context.listValueStyle,
                    ),
                    onPressed: () async {
                      final v = await showOptionPickerSheet<String>(
                        context: context,
                        title: '页面方向',
                        selected: s.orientation,
                        options: const [
                          (value: 'auto', label: '自动', subtitle: null),
                          (value: 'portrait', label: '纵向', subtitle: null),
                          (value: 'landscape', label: '横向', subtitle: null),
                        ],
                      );
                      if (v != null) _update(s.copyWith(orientation: v));
                    },
                  ),
                ],
              ),
              generateSection(
                title: '纸张与驱动选项',
                items: [
                  DecorationListItem(
                    title: const Text('纸张尺寸'),
                    trailing: Text(
                      s.driverOptions.pageSize?.label ?? s.paperSize,
                      style: context.listValueStyle,
                    ),
                    onPressed: () async {
                      if (opts != null && opts.paperSizes.isNotEmpty) {
                        final picked =
                            await showOptionPickerSheet<PrinterChoice?>(
                              context: context,
                              title: '纸张尺寸（驱动支持）',
                              selected: s.driverOptions.pageSize,
                              options: [
                                (value: null, label: '标准 A4', subtitle: '默认'),
                                for (final ps in opts.paperSizes)
                                  (
                                    value: ps,
                                    label: ps.label,
                                    subtitle: ps.borderless ? '无边距' : ps.value,
                                  ),
                              ],
                            );
                        if (picked == null) {
                          _update(
                            s.copyWith(
                              paperSize: 'A4',
                              driverOptions: s.driverOptions.copyWith(
                                clearPageSize: true,
                              ),
                            ),
                          );
                        } else {
                          _update(
                            s.copyWith(
                              paperSize:
                                  picked.widthMM != null &&
                                      picked.heightMM != null
                                  ? 'custom:${picked.widthMM}x${picked.heightMM}'
                                  : s.paperSize,
                              driverOptions: s.driverOptions.copyWith(
                                pageSize: picked,
                              ),
                            ),
                          );
                        }
                      } else {
                        final v = await showOptionPickerSheet<String>(
                          context: context,
                          title: '纸张尺寸',
                          selected: s.paperSize,
                          options: const [
                            (value: 'A4', label: 'A4', subtitle: '210×297mm'),
                            (value: 'A5', label: 'A5', subtitle: '148×210mm'),
                            (value: 'A3', label: 'A3', subtitle: '297×420mm'),
                            (value: 'Letter', label: 'Letter', subtitle: null),
                            (value: 'Legal', label: 'Legal', subtitle: null),
                            (value: '6inch', label: '6寸照片', subtitle: '4×6"'),
                            (value: '5inch', label: '5寸照片', subtitle: '5×7"'),
                            (value: '7inch', label: '7寸照片', subtitle: null),
                          ],
                        );
                        if (v != null) _update(s.copyWith(paperSize: v));
                      }
                    },
                  ),
                  DecorationListItem(
                    title: const Text('纸张类型'),
                    trailing: Text(
                      s.driverOptions.mediaType?.label ?? s.paperType,
                      style: context.listValueStyle,
                    ),
                    onPressed: () async {
                      if (opts != null && opts.mediaTypes.isNotEmpty) {
                        final picked =
                            await showOptionPickerSheet<PrinterChoice?>(
                              context: context,
                              title: '介质类型（驱动支持）',
                              selected: s.driverOptions.mediaType,
                              options: [
                                (value: null, label: '自动/普通纸', subtitle: null),
                                for (final m in opts.mediaTypes)
                                  (value: m, label: m.label, subtitle: m.value),
                              ],
                            );
                        _update(
                          s.copyWith(
                            driverOptions: picked == null
                                ? s.driverOptions.copyWith(clearMediaType: true)
                                : s.driverOptions.copyWith(mediaType: picked),
                          ),
                        );
                      } else {
                        final v = await showOptionPickerSheet<String>(
                          context: context,
                          title: '纸张类型',
                          selected: s.paperType,
                          options: const [
                            (value: 'plain', label: '普通纸', subtitle: null),
                            (value: 'photo', label: '相纸', subtitle: null),
                            (value: 'glossy', label: '高光相纸', subtitle: null),
                            (value: 'matte', label: '哑光相纸', subtitle: null),
                            (value: 'cardstock', label: '卡纸', subtitle: null),
                            (value: 'envelope', label: '信封', subtitle: null),
                            (value: 'labels', label: '标签纸', subtitle: null),
                            (value: 'auto', label: '自动', subtitle: null),
                          ],
                        );
                        if (v != null) _update(s.copyWith(paperType: v));
                      }
                    },
                  ),
                  if (opts != null && opts.qualities.isNotEmpty)
                    DecorationListItem(
                      title: const Text('打印质量'),
                      trailing: Text(
                        s.driverOptions.quality?.label ?? '默认',
                        style: context.listValueStyle,
                      ),
                      onPressed: () async {
                        final picked =
                            await showOptionPickerSheet<PrinterChoice?>(
                              context: context,
                              title: '打印质量',
                              selected: s.driverOptions.quality,
                              options: [
                                (value: null, label: '驱动默认', subtitle: null),
                                for (final q in opts.qualities)
                                  (value: q, label: q.label, subtitle: q.value),
                              ],
                            );
                        _update(
                          s.copyWith(
                            driverOptions: picked == null
                                ? s.driverOptions.copyWith(clearQuality: true)
                                : s.driverOptions.copyWith(quality: picked),
                          ),
                        );
                      },
                    ),
                  if (trays.isNotEmpty)
                    DecorationListItem(
                      title: const Text('进纸盒'),
                      trailing: Text(
                        s.mediaSource == 'auto' ? '自动' : s.mediaSource,
                        style: context.listValueStyle,
                      ),
                      onPressed: () async {
                        final v = await showOptionPickerSheet<String>(
                          context: context,
                          title: '选择进纸盒',
                          selected: s.mediaSource,
                          options: [
                            (value: 'auto', label: '自动选择', subtitle: null),
                            for (final t in trays)
                              (value: t, label: t, subtitle: null),
                          ],
                        );
                        if (v != null) _update(s.copyWith(mediaSource: v));
                      },
                    ),
                  DecorationListItem(
                    title: const Text('缩放方式'),
                    trailing: Text(
                      s.printScaling == 'custom'
                          ? '自定义 ${s.scalePercent}%'
                          : s.printScaling,
                      style: context.listValueStyle,
                    ),
                    onPressed: () async {
                      final v = await showOptionPickerSheet<String>(
                        context: context,
                        title: '缩放方式',
                        selected: s.printScaling,
                        options: const [
                          (value: 'auto', label: '自动 (auto)', subtitle: null),
                          (
                            value: 'auto-fit',
                            label: '自动适应 (auto-fit)',
                            subtitle: null,
                          ),
                          (value: 'fit', label: '适应页面 (fit)', subtitle: null),
                          (value: 'fill', label: '铺满裁剪 (fill)', subtitle: null),
                          (value: 'none', label: '原始尺寸 (none)', subtitle: null),
                          (
                            value: 'custom',
                            label: '自定义比例 (10–400%)',
                            subtitle: null,
                          ),
                        ],
                      );
                      if (v != null) _update(s.copyWith(printScaling: v));
                    },
                  ),
                  if (s.printScaling == 'custom')
                    DecorationListItem(
                      title: Text('缩放比例：${s.scalePercent}%'),
                      subtitle: Slider(
                        value: s.scalePercent.toDouble().clamp(10, 400),
                        min: 10,
                        max: 400,
                        divisions: 39,
                        onChanged: (v) {
                          _update(s.copyWith(scalePercent: v.round()));
                        },
                      ),
                    ),
                ],
              ),
              generateSection(
                title: '页码、多页合一与手动双面',
                items: [
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: FilledInputTheme(
                      child: TextField(
                        controller: _pageRangeCtrl,
                        decoration: const InputDecoration(
                          hintText: '页码范围（例如 1-5 8 10-12，留空为全部）',
                        ),
                      ),
                    ),
                  ),
                  DecorationListItem(
                    title: const Text('奇偶页筛选（手动双面）'),
                    trailing: Text(
                      switch (s.pageSet) {
                        'odd' => '仅奇数页',
                        'even' => '仅偶数页',
                        'even-reverse' => '偶数页倒序',
                        _ => '全部页面',
                      },
                      style: context.listValueStyle,
                    ),
                    onPressed: () async {
                      final v = await showOptionPickerSheet<String>(
                        context: context,
                        title: '奇偶页筛选',
                        selected: s.pageSet,
                        options: const [
                          (value: 'all', label: '全部页面', subtitle: null),
                          (value: 'odd', label: '仅奇数页', subtitle: '手动双面第一步'),
                          (value: 'even', label: '仅偶数页', subtitle: null),
                          (
                            value: 'even-reverse',
                            label: '偶数页倒序（补空白页）',
                            subtitle: '翻面后直接放入纸盒',
                          ),
                        ],
                      );
                      if (v != null) _update(s.copyWith(pageSet: v));
                    },
                  ),
                  DecorationListItem(
                    title: const Text('多页合一 (N-up)'),
                    trailing: Text(
                      s.numberUp == 1 ? '关闭 (1页/张)' : '${s.numberUp} 页/张',
                      style: context.listValueStyle,
                    ),
                    onPressed: () async {
                      final v = await showOptionPickerSheet<int>(
                        context: context,
                        title: '每张纸版数',
                        selected: s.numberUp,
                        options: const [
                          (value: 1, label: '关闭（1页/张）', subtitle: null),
                          (value: 2, label: '2 合 1', subtitle: null),
                          (value: 4, label: '4 合 1', subtitle: null),
                          (value: 6, label: '6 合 1', subtitle: null),
                          (value: 9, label: '9 合 1', subtitle: null),
                          (value: 16, label: '16 合 1', subtitle: null),
                        ],
                      );
                      if (v != null) _update(s.copyWith(numberUp: v));
                    },
                  ),
                  if (s.numberUp > 1) ...[
                    DecorationListItem(
                      title: const Text('多页排列方向'),
                      trailing: Text(s.numberUpLayout, style: context.listValueStyle),
                      onPressed: () async {
                        final v = await showOptionPickerSheet<String>(
                          context: context,
                          title: '排列方向',
                          selected: s.numberUpLayout,
                          options: const [
                            (value: 'lrtb', label: '从左到右、从上到下 (lrtb)', subtitle: null),
                            (value: 'rltb', label: '从右到左、从上到下 (rltb)', subtitle: null),
                            (value: 'tblr', label: '从上到下、从左到右 (tblr)', subtitle: null),
                            (value: 'tbrl', label: '从上到下、从右到左 (tbrl)', subtitle: null),
                          ],
                        );
                        if (v != null) _update(s.copyWith(numberUpLayout: v));
                      },
                    ),
                    DecorationListItem(
                      title: const Text('子页边框'),
                      trailing: Switch(
                        value: s.pageBorder == 'single',
                        onChanged: (v) {
                          AppHaptics.selection();
                          _update(
                            s.copyWith(pageBorder: v ? 'single' : 'none'),
                          );
                        },
                      ),
                    ),
                  ],
                ],
              ),
              generateSection(
                title: '水印、照片与高级选项',
                items: [
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: FilledInputTheme(
                      child: TextField(
                        controller: _watermarkCtrl,
                        decoration: const InputDecoration(
                          hintText: '文字水印（留空不添加）',
                        ),
                      ),
                    ),
                  ),
                  DecorationListItem(
                    title: const Text('多图每页拼图数'),
                    trailing: Text(
                      '${s.imagesPerPage} 张/页',
                      style: context.listValueStyle,
                    ),
                    onPressed: () async {
                      final v = await showOptionPickerSheet<int>(
                        context: context,
                        title: '多张照片每页拼图数',
                        selected: s.imagesPerPage,
                        options: const [
                          (value: 1, label: '1 张/页', subtitle: null),
                          (value: 2, label: '2 张/页', subtitle: null),
                          (value: 4, label: '4 张/页', subtitle: null),
                          (value: 6, label: '6 张/页', subtitle: null),
                          (value: 9, label: '9 张/页', subtitle: null),
                        ],
                      );
                      if (v != null) _update(s.copyWith(imagesPerPage: v));
                    },
                  ),
                  DecorationListItem(
                    title: const Text('照片日期水印'),
                    trailing: Switch(
                      value: s.photoDateWatermark,
                      onChanged: (v) {
                        AppHaptics.selection();
                        _update(s.copyWith(photoDateWatermark: v));
                      },
                    ),
                  ),
                  DecorationListItem(
                    title: const Text('图片反色（省墨/黑底白字反转）'),
                    trailing: Switch(
                      value: s.invert,
                      onChanged: (v) {
                        AppHaptics.selection();
                        _update(s.copyWith(invert: v));
                      },
                    ),
                  ),
                  DecorationListItem(
                    title: const Text('压缩大图'),
                    trailing: Switch(
                      value: s.compressImages,
                      onChanged: (v) {
                        AppHaptics.selection();
                        _update(s.copyWith(compressImages: v));
                      },
                    ),
                  ),
                  DecorationListItem(
                    title: const Text('镜像翻转'),
                    trailing: Switch(
                      value: s.mirror,
                      onChanged: (v) {
                        AppHaptics.selection();
                        _update(s.copyWith(mirror: v));
                      },
                    ),
                  ),
                  DecorationListItem(
                    title: const Text('允许缺失字体自动回退'),
                    trailing: Switch(
                      value: s.allowFontFallback,
                      onChanged: (v) {
                        AppHaptics.selection();
                        _update(s.copyWith(allowFontFallback: v));
                      },
                    ),
                  ),
                  if (c.publicSettings.preprocessAvailable)
                    DecorationListItem(
                      title: const Text('启用服务端上传预处理'),
                      trailing: Switch(
                        value: s.preprocess,
                        onChanged: (v) {
                          AppHaptics.selection();
                          _update(s.copyWith(preprocess: v));
                        },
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

class _PrintPresetsSheet extends StatefulWidget {
  const _PrintPresetsSheet({required this.controller});

  final AppController controller;

  @override
  State<_PrintPresetsSheet> createState() => _PrintPresetsSheetState();
}

class _PrintPresetsSheetState extends State<_PrintPresetsSheet> {
  bool _busy = false;
  AppController get c => widget.controller;

  Future<void> _saveCurrentAsPreset() async {
    final name = await showTextInputDialog(
      context: context,
      title: '保存当前参数为预置',
      hintText: '例如：双面黑白草稿',
      confirmLabel: '保存',
    );
    if (name == null || name.isEmpty || !mounted) return;
    final client = c.api;
    if (client == null) return;
    setState(() => _busy = true);
    try {
      await client.createPrintPreset(
        name: name,
        settings: c.printSettings.toPresetJson(),
      );
      await c.refreshPresets();
      AppHaptics.success();
      if (mounted) {
        BannerHost.maybeOf(context)?.show('已保存预置「$name」', level: BannerLevel.success);
      }
    } catch (e) {
      AppHaptics.error();
      if (mounted) {
        BannerHost.maybeOf(context)?.show('保存失败：$e', level: BannerLevel.error);
      }
    } finally {
      client.close();
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _deletePreset(PrintPreset preset) async {
    final ok = await showConfirmDialog(
      context: context,
      title: '删除预置',
      message: '确定删除「${preset.name}」吗？',
      confirmLabel: '删除',
      destructive: true,
    );
    if (!ok || !mounted) return;
    final client = c.api;
    if (client == null) return;
    setState(() => _busy = true);
    try {
      await client.deletePrintPreset(preset.id);
      await c.refreshPresets();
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

  Future<void> _setServerDefault(int presetId) async {
    final client = c.api;
    if (client == null) return;
    setState(() => _busy = true);
    try {
      await client.adminSetDefaultPrintPreset(presetId);
      await c.refreshPresets();
      AppHaptics.success();
      if (mounted) {
        BannerHost.maybeOf(context)?.show('已更新全局默认预置', level: BannerLevel.success);
      }
    } catch (e) {
      if (mounted) {
        BannerHost.maybeOf(context)?.show('更新失败：$e', level: BannerLevel.error);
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
        title: '打印预置',
        loading: _busy,
        actions: [
          IconButton(
            tooltip: '保存当前设置',
            icon: const GlyphIcon(AppGlyphs.add),
            onPressed: _saveCurrentAsPreset,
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
              title: '我的预置（点击套用）',
              items: [
                if (c.presets.isEmpty)
                  const DecorationListItem(
                    title: Text('暂无打印预置'),
                    subtitle: Text('点击右上角 + 保存当前打印参数'),
                  )
                else
                  for (final preset in c.presets)
                    DecorationListItem(
                      title: Text(preset.name),
                      subtitle: Text(
                        c.defaultPreset?.id == preset.id
                            ? '当前服务器全局默认预置'
                            : formatIsoShort(preset.updatedAt),
                      ),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (c.isAdmin)
                            IconButton(
                              tooltip: c.defaultPreset?.id == preset.id
                                  ? '取消全局默认'
                                  : '设为全局默认',
                              icon: GlyphIcon(
                                AppGlyphs.sparkles,
                                size: 20,
                                color: c.defaultPreset?.id == preset.id
                                    ? context.colorScheme.primary
                                    : context.colorScheme.onSurfaceVariant,
                              ),
                              onPressed: () => _setServerDefault(
                                c.defaultPreset?.id == preset.id ? 0 : preset.id,
                              ),
                            ),
                          IconButton(
                            tooltip: '删除',
                            icon: const GlyphIcon(AppGlyphs.trash, size: 20),
                            onPressed: () => _deletePreset(preset),
                          ),
                        ],
                      ),
                      onPressed: () {
                        AppHaptics.success();
                        c.updatePrintSettings(
                          PrintSettings.fromPresetJson(
                            preset.settings,
                            base: c.printSettings,
                          ),
                        );
                        Navigator.of(context).pop();
                        BannerHost.maybeOf(context)?.show(
                          '已套用预置「${preset.name}」',
                          level: BannerLevel.success,
                        );
                      },
                    ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
