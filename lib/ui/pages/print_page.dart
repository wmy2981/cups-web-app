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
    try {
      final res = await c.printSingleItem(item);
      if (!mounted) return;
      showAppToast(
        context,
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
          if (!mounted) return;
          showAppToast(
            context,
            '已提交 ${item.filename}（${res.pages} 页）',
            level: BannerLevel.success,
          );
        } catch (e) {
          if (mounted) {
            showAppToast(context, '打印失败：$e', level: BannerLevel.error);
          }
        }
      }
    } catch (e) {
      if (mounted) {
        showAppToast(context, '打印失败：$e', level: BannerLevel.error);
      }
    }
  }

  Future<void> _previewQueuedItem(QueuedFileItem item) async {
    final file = File(item.path);
    if (!await file.exists()) {
      if (mounted) showAppToast(context, '文件已不存在', level: BannerLevel.error);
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
      if (mounted) showAppToast(context, '请先连接服务器', level: BannerLevel.warning);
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
      if (mounted) showAppToast(context, '预览失败：$e', level: BannerLevel.error);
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
    if (client == null) {
      showAppToast(context, '请先连接服务器', level: BannerLevel.warning);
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
            source: normalize ? '优化' : '转换',
          );
        },
      );
    } catch (e) {
      AppHaptics.error();
      if (mounted) showAppToast(context, '转换失败：$e', level: BannerLevel.error);
    } finally {
      client.close();
      if (mounted) setState(() => _busyAction = false);
    }
  }

  Future<void> _runCompose(String mode) async {
    final client = c.api;
    if (client == null) {
      showAppToast(context, '请先连接服务器', level: BannerLevel.warning);
      return;
    }
    final pending = c.queue.toList();
    if (pending.isEmpty) {
      showAppToast(context, '请先添加文件', level: BannerLevel.warning);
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
            source: mode == 'invoice' ? '发票拼版' : '证件拼版',
          );
        },
      );
    } catch (e) {
      AppHaptics.error();
      if (mounted) showAppToast(context, '拼版失败：$e', level: BannerLevel.error);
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
        (value: 'print', label: '立即打印', subtitle: null),
        (value: 'preview', label: '预览与导出', subtitle: null),
        (value: 'estimate', label: '估算页数', subtitle: null),
        if (item.isImage)
          (
            value: 'rotate',
            label: '旋转 90°',
            subtitle: item.rotation > 0 ? '当前 ${item.rotation}°' : null,
          ),
        (value: 'convert', label: '转为 PDF', subtitle: null),
        if (item.isPdf) (value: 'normalize', label: '优化兼容 PDF', subtitle: null),
        if (item.status != QueuedItemStatus.pending)
          (value: 'reset', label: '重置为待打印', subtitle: null),
        (value: 'remove', label: '移出队列', subtitle: null),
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
            showAppToast(
              context,
              '共 ${est.pages} 页${est.estimated ? '（估算）' : ''}',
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
        body: AppContentView(
          children: [
            generateSection(
              atTop: true,
              title: '状态',
              items: [
                DecorationListItem(
                  title: const Text('运行状态'),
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
                  trailing: Text(
                    '${info.queuedJobs}',
                    style: ctx.listValueStyle,
                  ),
                ),
                if (info.stateMessage.isNotEmpty)
                  DecorationListItem(
                    title: const Text('状态信息'),
                    subtitle: Text(info.stateMessage),
                  ),
                if (info.stateReasons.isNotEmpty)
                  DecorationListItem(
                    title: const Text('提示'),
                    subtitle: Text(info.stateReasons.join(', ')),
                  ),
                if (info.firmwareVersion.isNotEmpty)
                  DecorationListItem(
                    title: const Text('固件'),
                    trailing: Text(
                      info.firmwareVersion,
                      style: ctx.listValueStyle,
                    ),
                  ),
              ],
            ),
            if (info.markerNames.isNotEmpty)
              generateSection(
                title: '耗材',
                items: [
                  for (var i = 0; i < info.markerNames.length; i++)
                    DecorationListItem(
                      title: Text(info.markerNames[i]),
                      subtitle: i < info.markerLevels.length
                          ? Padding(
                              padding: const EdgeInsets.only(top: 6),
                              child: LinearProgressIndicator(
                                value:
                                    (info.markerLevels[i].clamp(0, 100)) / 100,
                              ),
                            )
                          : null,
                      trailing: Text(
                        i < info.markerLevels.length &&
                                info.markerLevels[i] >= 0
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
                title: '纸盒',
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
        final activePrinter = c.printers
            .where((p) => p.uri == c.printSettings.printerUri)
            .firstOrNull;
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
              tooltip: '添加文件',
              icon: const GlyphIcon(AppGlyphs.add),
              onPressed: c.pickFilesToQueue,
            ),
            IconButton(
              tooltip: '刷新',
              icon: const GlyphIcon(AppGlyphs.refresh),
              onPressed: () {
                AppHaptics.light();
                c.refreshServerOverview();
              },
            ),
          ],
          body: AppContentView(
            refreshing: c.loading,
            onRefresh: () {
              AppHaptics.light();
              c.refreshServerOverview();
            },
            children: [
              if (c.activeServer == null)
                generateSection(
                  atTop: true,
                  title: '服务器',
                  items: [
                    DecorationListItem(
                      leading: const GlyphBadge(
                        glyph: AppGlyphs.server,
                        tone: GlyphTone.connection,
                      ),
                      title: const Text('连接服务器'),
                      trailing: const GlyphIcon(Glyphs.chevronForward),
                      onPressed: widget.onOpenSettings,
                    ),
                  ],
                )
              else
                generateSection(
                  atTop: true,
                  title: '打印机',
                  actions: [
                    if (c.selectedPrinterInfo != null)
                      IconButtonData(
                        glyph: AppGlyphs.info,
                        tooltip: '详情',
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
                            (c.printers.isEmpty ? '暂无打印机' : '选择打印机'),
                      ),
                      subtitle: Text(
                        c.selectedPrinterInfo != null
                            ? '${_printerStateLabel(c.selectedPrinterInfo!.state)} · 排队 ${c.selectedPrinterInfo!.queuedJobs}'
                            : (c.connectionError ?? c.activeServer!.name),
                      ),
                      trailing: const GlyphIcon(Glyphs.chevronForward),
                      onPressed: _showPrinterPicker,
                    ),
                    DecorationListItem(
                      leading: const GlyphBadge(
                        glyph: AppGlyphs.sliders,
                        tone: GlyphTone.settings,
                      ),
                      title: const Text('打印选项'),
                      subtitle: Text(_settingsSummary(c.printSettings)),
                      trailing: const GlyphIcon(Glyphs.chevronForward),
                      onPressed: _showPrintOptionsSheet,
                    ),
                    DecorationListItem(
                      leading: const GlyphBadge(
                        glyph: AppGlyphs.bookmark,
                        tone: GlyphTone.data,
                      ),
                      title: const Text('预置方案'),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        spacing: 6,
                        children: [
                          if (c.presets.isNotEmpty)
                            Text(
                              '${c.presets.length}',
                              style: context.listValueStyle,
                            ),
                          const GlyphIcon(Glyphs.chevronForward),
                        ],
                      ),
                      onPressed: _showPresetsSheet,
                    ),
                  ],
                ),

              // Quick Actions
              const ListHeader(title: '快捷操作'),
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    TonalButton(
                      glyph: AppGlyphs.folder,
                      label: '文件',
                      onPressed: c.pickFilesToQueue,
                    ),
                    if (!Platform.isWindows)
                      TonalButton(
                        glyph: AppGlyphs.camera,
                        label: '拍照',
                        onPressed: c.capturePhotoToQueue,
                      ),
                    TonalButton(
                      glyph: AppGlyphs.compose,
                      label: '发票拼版',
                      onPressed: c.queue.isNotEmpty && !_busyAction
                          ? () => _runCompose('invoice')
                          : null,
                    ),
                    TonalButton(
                      glyph: AppGlyphs.image,
                      label: '证件拼版',
                      onPressed: c.queue.isNotEmpty && !_busyAction
                          ? () => _runCompose('id_card')
                          : null,
                    ),
                  ],
                ),
              ),

              // Print Candidate Queue
              generateSection(
                title: c.queue.isEmpty ? '待打印' : '待打印 (${c.queue.length})',
                actions: [
                  if (c.queue.isNotEmpty)
                    IconButtonData(
                      glyph: AppGlyphs.trash,
                      tooltip: '清空',
                      onPressed: () async {
                        final ok = await showConfirmDialog(
                          context: context,
                          title: '清空队列',
                          message: '确定移除全部 ${c.queue.length} 个文件吗？',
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
                      title: const Text('暂无文件'),
                    )
                  else ...[
                    if (canMergePhotos)
                      DecorationListItem(
                        leading: const GlyphIcon(AppGlyphs.image),
                        title: const Text('合并照片排版'),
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
                            if (item.sizeBytes > 0) formatBytes(item.sizeBytes),
                            if (item.estimatedPages != null)
                              '${item.estimatedPages} 页',
                            if (item.isImage && item.rotation != 0)
                              '${item.rotation}°',
                            if (item.errorMessage.isNotEmpty) item.errorMessage,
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
                  padding: const EdgeInsets.only(top: 16, bottom: 8),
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
                              ? '正在打印…'
                              : (canMergePhotos && c.mergeQueuePhotos
                                    ? '合并打印 ${pending.length} 张照片'
                                    : '开始打印 (${pending.length})'),
                        ),
                      ),
                      if (c.queue.any(
                        (e) => e.status == QueuedItemStatus.printed,
                      ))
                        OutlinedButton(
                          onPressed: () => c.clearQueue(onlyCompleted: true),
                          child: const Text('清除已完成'),
                        ),
                    ],
                  ),
                ),
            ],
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
    'share' => '分享',
    'view' => '打开',
    'camera' => '拍照',
    'picker' => '本地',
    'scan' => '扫描',
    _ => source,
  };

  String _printerStateLabel(String state) => switch (state) {
    'idle' => '就绪',
    'processing' => '打印中',
    'stopped' => '异常',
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
      '${s.copies} 份',
      s.driverOptions.pageSize?.label ?? s.paperSize,
      if (s.numberUp > 1) '${s.numberUp} 合 1',
      if (s.pageRange.isNotEmpty) '页 ${s.pageRange}',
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

  String _scalingLabel(PrintSettings s) => switch (s.printScaling) {
    'auto' => '自动',
    'auto-fit' => '自动适应',
    'fit' => '适应页面',
    'fill' => '铺满裁剪',
    'none' => '原始尺寸',
    'custom' => '${s.scalePercent}%',
    _ => s.printScaling,
  };

  String _layoutLabel(String layout) => switch (layout) {
    'lrtb' => '从左到右',
    'rltb' => '从右到左',
    'tblr' => '从上到下',
    'tbrl' => '从上到下（右起）',
    _ => layout,
  };

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: c,
      builder: (context, _) {
        final s = c.printSettings;
        final opts = c.selectedPrinterOptions;
        final trays = c.selectedPrinterInfo?.mediaSourceSupported ?? const [];

        return AppPageScaffold(
          title: '打印选项',
          actions: [
            IconButton(
              tooltip: '重置',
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
          body: AppContentView(
            children: [
              generateSection(
                atTop: true,
                title: '基础',
                items: [
                  DecorationListItem(
                    title: const Text('彩色打印'),
                    trailing: Switch(
                      value: s.isColor,
                      onChanged: (v) {
                        AppHaptics.selection();
                        _update(s.copyWith(isColor: v));
                      },
                    ),
                  ),
                  DecorationListItem(
                    title: const Text('双面打印'),
                    trailing: Text(
                      switch (s.sides) {
                        'two-sided-long-edge' => '长边翻转',
                        'two-sided-short-edge' => '短边翻转',
                        _ => '单面',
                      },
                      style: context.listValueStyle,
                    ),
                    onPressed: () async {
                      final v = await showOptionPickerSheet<String>(
                        context: context,
                        title: '双面打印',
                        selected: s.sides,
                        options: const [
                          (value: 'one-sided', label: '单面', subtitle: null),
                          (
                            value: 'two-sided-long-edge',
                            label: '长边翻转',
                            subtitle: null,
                          ),
                          (
                            value: 'two-sided-short-edge',
                            label: '短边翻转',
                            subtitle: null,
                          ),
                        ],
                      );
                      if (v != null) _update(s.copyWith(sides: v));
                    },
                  ),
                  DecorationListItem(
                    title: const Text('份数'),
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
                    title: const Text('方向'),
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
                        title: '方向',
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
                title: '纸张',
                items: [
                  DecorationListItem(
                    title: const Text('尺寸'),
                    trailing: Text(
                      s.driverOptions.pageSize?.label ?? s.paperSize,
                      style: context.listValueStyle,
                    ),
                    onPressed: () async {
                      if (opts != null && opts.paperSizes.isNotEmpty) {
                        final picked =
                            await showOptionPickerSheet<PrinterChoice?>(
                              context: context,
                              title: '纸张尺寸',
                              selected: s.driverOptions.pageSize,
                              options: [
                                (value: null, label: 'A4', subtitle: null),
                                for (final ps in opts.paperSizes)
                                  (
                                    value: ps,
                                    label: ps.label,
                                    subtitle: ps.borderless ? '无边距' : null,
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
                            (value: 'A4', label: 'A4', subtitle: null),
                            (value: 'A5', label: 'A5', subtitle: null),
                            (value: 'A3', label: 'A3', subtitle: null),
                            (value: 'Letter', label: 'Letter', subtitle: null),
                            (value: 'Legal', label: 'Legal', subtitle: null),
                            (value: '6inch', label: '6 寸照片', subtitle: null),
                            (value: '5inch', label: '5 寸照片', subtitle: null),
                            (value: '7inch', label: '7 寸照片', subtitle: null),
                          ],
                        );
                        if (v != null) _update(s.copyWith(paperSize: v));
                      }
                    },
                  ),
                  DecorationListItem(
                    title: const Text('介质'),
                    trailing: Text(
                      s.driverOptions.mediaType?.label ??
                          _paperTypeLabel(s.paperType),
                      style: context.listValueStyle,
                    ),
                    onPressed: () async {
                      if (opts != null && opts.mediaTypes.isNotEmpty) {
                        final picked =
                            await showOptionPickerSheet<PrinterChoice?>(
                              context: context,
                              title: '纸张介质',
                              selected: s.driverOptions.mediaType,
                              options: [
                                (value: null, label: '普通纸', subtitle: null),
                                for (final m in opts.mediaTypes)
                                  (value: m, label: m.label, subtitle: null),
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
                          title: '纸张介质',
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
                                (value: null, label: '默认', subtitle: null),
                                for (final q in opts.qualities)
                                  (value: q, label: q.label, subtitle: null),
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
                          title: '进纸盒',
                          selected: s.mediaSource,
                          options: [
                            (value: 'auto', label: '自动', subtitle: null),
                            for (final t in trays)
                              (value: t, label: t, subtitle: null),
                          ],
                        );
                        if (v != null) _update(s.copyWith(mediaSource: v));
                      },
                    ),
                  DecorationListItem(
                    title: const Text('缩放'),
                    trailing: Text(
                      _scalingLabel(s),
                      style: context.listValueStyle,
                    ),
                    onPressed: () async {
                      final v = await showOptionPickerSheet<String>(
                        context: context,
                        title: '缩放',
                        selected: s.printScaling,
                        options: const [
                          (value: 'auto', label: '自动', subtitle: null),
                          (value: 'auto-fit', label: '自动适应', subtitle: null),
                          (value: 'fit', label: '适应页面', subtitle: null),
                          (value: 'fill', label: '铺满裁剪', subtitle: null),
                          (value: 'none', label: '原始尺寸', subtitle: null),
                          (value: 'custom', label: '自定义比例', subtitle: null),
                        ],
                      );
                      if (v != null) _update(s.copyWith(printScaling: v));
                    },
                  ),
                  if (s.printScaling == 'custom')
                    DecorationListItem(
                      title: Text('缩放比例 · ${s.scalePercent}%'),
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
                title: '布局',
                items: [
                  AppInputListItem(
                    label: '页码范围',
                    controller: _pageRangeCtrl,
                    hintText: '全部，如 1-5, 8',
                    textAlign: TextAlign.end,
                  ),
                  DecorationListItem(
                    title: const Text('奇偶页'),
                    trailing: Text(
                      switch (s.pageSet) {
                        'odd' => '仅奇数页',
                        'even' => '仅偶数页',
                        'even-reverse' => '偶数页倒序',
                        _ => '全部',
                      },
                      style: context.listValueStyle,
                    ),
                    onPressed: () async {
                      final v = await showOptionPickerSheet<String>(
                        context: context,
                        title: '奇偶页',
                        selected: s.pageSet,
                        options: const [
                          (value: 'all', label: '全部', subtitle: null),
                          (value: 'odd', label: '仅奇数页', subtitle: null),
                          (value: 'even', label: '仅偶数页', subtitle: null),
                          (
                            value: 'even-reverse',
                            label: '偶数页倒序',
                            subtitle: null,
                          ),
                        ],
                      );
                      if (v != null) _update(s.copyWith(pageSet: v));
                    },
                  ),
                  DecorationListItem(
                    title: const Text('每张页数'),
                    trailing: Text(
                      s.numberUp == 1 ? '1 页' : '${s.numberUp} 合 1',
                      style: context.listValueStyle,
                    ),
                    onPressed: () async {
                      final v = await showOptionPickerSheet<int>(
                        context: context,
                        title: '每张页数',
                        selected: s.numberUp,
                        options: const [
                          (value: 1, label: '1 页', subtitle: null),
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
                      title: const Text('排列顺序'),
                      trailing: Text(
                        _layoutLabel(s.numberUpLayout),
                        style: context.listValueStyle,
                      ),
                      onPressed: () async {
                        final v = await showOptionPickerSheet<String>(
                          context: context,
                          title: '排列顺序',
                          selected: s.numberUpLayout,
                          options: const [
                            (value: 'lrtb', label: '从左到右', subtitle: null),
                            (value: 'rltb', label: '从右到左', subtitle: null),
                            (value: 'tblr', label: '从上到下', subtitle: null),
                            (value: 'tbrl', label: '从上到下（右起）', subtitle: null),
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
                title: '高级',
                last: true,
                items: [
                  AppInputListItem(
                    label: '文字水印',
                    controller: _watermarkCtrl,
                    hintText: '无',
                    textAlign: TextAlign.end,
                  ),
                  DecorationListItem(
                    title: const Text('照片拼图'),
                    trailing: Text(
                      '${s.imagesPerPage} 张/页',
                      style: context.listValueStyle,
                    ),
                    onPressed: () async {
                      final v = await showOptionPickerSheet<int>(
                        context: context,
                        title: '照片拼图',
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
                    title: const Text('日期水印'),
                    trailing: Switch(
                      value: s.photoDateWatermark,
                      onChanged: (v) {
                        AppHaptics.selection();
                        _update(s.copyWith(photoDateWatermark: v));
                      },
                    ),
                  ),
                  DecorationListItem(
                    title: const Text('反色打印'),
                    trailing: Switch(
                      value: s.invert,
                      onChanged: (v) {
                        AppHaptics.selection();
                        _update(s.copyWith(invert: v));
                      },
                    ),
                  ),
                  DecorationListItem(
                    title: const Text('压缩图片'),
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
                    title: const Text('缺失字体回退'),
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
                      title: const Text('上传预处理'),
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

  String _paperTypeLabel(String type) => switch (type) {
    'plain' => '普通纸',
    'photo' => '相纸',
    'glossy' => '高光相纸',
    'matte' => '哑光相纸',
    'cardstock' => '卡纸',
    'envelope' => '信封',
    'labels' => '标签纸',
    'auto' => '自动',
    _ => type,
  };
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
      title: '保存预置',
      hintText: '预置名称',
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
        showAppToast(context, '已保存「$name」', level: BannerLevel.success);
      }
    } catch (e) {
      AppHaptics.error();
      if (mounted) {
        showAppToast(context, '保存失败：$e', level: BannerLevel.error);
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
        showAppToast(context, '删除失败：$e', level: BannerLevel.error);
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
        showAppToast(context, '已更新默认预置', level: BannerLevel.success);
      }
    } catch (e) {
      if (mounted) {
        showAppToast(context, '更新失败：$e', level: BannerLevel.error);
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
        title: '预置方案',
        loading: _busy,
        actions: [
          IconButton(
            tooltip: '保存当前',
            icon: const GlyphIcon(AppGlyphs.add),
            onPressed: _saveCurrentAsPreset,
          ),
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
                if (c.presets.isEmpty)
                  const DecorationListItem(title: Text('暂无预置'))
                else
                  for (final preset in c.presets)
                    DecorationListItem(
                      title: Text(preset.name),
                      subtitle: c.defaultPreset?.id == preset.id
                          ? const Text('默认')
                          : null,
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (c.isAdmin)
                            IconButton(
                              tooltip: c.defaultPreset?.id == preset.id
                                  ? '取消默认'
                                  : '设为默认',
                              icon: GlyphIcon(
                                AppGlyphs.sparkles,
                                size: 20,
                                color: c.defaultPreset?.id == preset.id
                                    ? context.colorScheme.primary
                                    : context.colorScheme.onSurfaceVariant,
                              ),
                              onPressed: () => _setServerDefault(
                                c.defaultPreset?.id == preset.id
                                    ? 0
                                    : preset.id,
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
                        showAppToast(
                          context,
                          '已应用「${preset.name}」',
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
