import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';

import '../../models/cups_models.dart';
import '../../services/haptics.dart';
import '../../services/native_bridge.dart';
import '../../state/app_controller.dart';
import '../app_glyphs.dart';
import '../widgets/common_widgets.dart';

/// Legacy paper sizes and their labels (upstream `paperSizeItems`).
const _legacyPaperSizeLabels = <String, String>{
  'A4': 'A4',
  'A5': 'A5',
  'A3': 'A3',
  'A2': 'A2',
  'A1': 'A1',
  'Letter': 'Letter',
  'Legal': 'Legal',
  '5inch': '5 寸照片',
  '6inch': '6 寸照片',
  '7inch': '7 寸照片',
  '8inch': '8 寸照片',
  '10inch': '10 寸照片',
};

const _mediaTypeAliases = <String, String>{
  'plain': 'stationery',
  'photo': 'photographic',
  'glossy': 'photographic-glossy',
  'matte': 'photographic-matte',
};

final _pageRangePattern = RegExp(r'^(\d+(-\d+)?)(\s+\d+(-\d+)?)*$');

String _formatMm(double value) => value == value.roundToDouble()
    ? value.toStringAsFixed(0)
    : value.toString();

/// Paper dimensions in millimetres, mirroring upstream `paperDimensions`.
({double width, double height})? _paperDimensions(String size) {
  final match = RegExp(r'^custom:([0-9.]+)x([0-9.]+)$').firstMatch(size);
  if (match != null) {
    final width = double.tryParse(match.group(1)!);
    final height = double.tryParse(match.group(2)!);
    if (width != null &&
        height != null &&
        width > 0 &&
        height > 0 &&
        width <= 2000 &&
        height <= 2000) {
      return (width: width, height: height);
    }
  }
  final pair = switch (size) {
    'A5' => (148.0, 210.0),
    'A4' => (210.0, 297.0),
    'A3' => (297.0, 420.0),
    'A2' => (420.0, 594.0),
    'A1' => (594.0, 841.0),
    '5inch' => (89.0, 127.0),
    '6inch' => (102.0, 152.0),
    '7inch' => (127.0, 178.0),
    '8inch' => (152.0, 203.0),
    '10inch' => (203.0, 254.0),
    'Letter' => (216.0, 279.0),
    'Legal' => (216.0, 356.0),
    _ => null,
  };
  return pair == null ? null : (width: pair.$1, height: pair.$2);
}

String? _customPaperSize(PrinterChoice choice) {
  final width = choice.widthMM;
  final height = choice.heightMM;
  if (width == null || height == null || width <= 0 || height <= 0) {
    return null;
  }
  return 'custom:${_formatMm(width)}x${_formatMm(height)}';
}

String _paperSizeLabel(String size) {
  final legacy = _legacyPaperSizeLabels[size];
  if (legacy != null) return legacy;
  final dim = _paperDimensions(size);
  if (dim != null && size.startsWith('custom:')) {
    return '自定义 ${_formatMm(dim.width)}×${_formatMm(dim.height)}mm';
  }
  return size;
}

String _trayLabel(String raw) {
  final mapped = switch (raw.trim().toLowerCase()) {
    'auto-select' => '自动',
    'bypass' || 'bypass-tray' => '手动进纸',
    'multipurpose' => '多功能纸盒',
    'center' => '中央纸盒',
    'side' => '侧边纸盒',
    'hagaki' => '明信片纸盒',
    'disc' => '光盘纸盒',
    _ => null,
  };
  return mapped ?? localizeTrayName(raw);
}

String _choiceKey(PrinterChoice choice) =>
    '${choice.attribute}:${choice.value}';

bool _sameChoice(PrinterChoice? a, PrinterChoice? b) {
  if (identical(a, b)) return true;
  if (a == null || b == null) return false;
  if (a.attribute != b.attribute ||
      a.value != b.value ||
      a.label != b.label ||
      a.widthMM != b.widthMM ||
      a.heightMM != b.heightMM ||
      a.borderless != b.borderless) {
    return false;
  }
  final am = a.margins;
  final bm = b.margins;
  if (am == null || bm == null) return am == bm;
  if (am.length != bm.length) return false;
  for (var i = 0; i < am.length; i++) {
    if (am[i] != bm[i]) return false;
  }
  return true;
}

bool _sameDriverOptions(DriverOptions a, DriverOptions b) =>
    _sameChoice(a.pageSize, b.pageSize) &&
    _sameChoice(a.mediaType, b.mediaType) &&
    _sameChoice(a.quality, b.quality);

PrinterChoice? _matchPaperSizeChoice(PrinterOptions opts, String paperSize) {
  final dim = _paperDimensions(paperSize);
  if (dim == null) return null;
  for (final choice in opts.paperSizes) {
    final width = choice.widthMM;
    final height = choice.heightMM;
    if (choice.borderless || width == null || height == null) continue;
    if ((width - dim.width).abs() < 0.5 && (height - dim.height).abs() < 0.5) {
      return choice;
    }
  }
  return null;
}

PrinterChoice? _matchMediaTypeChoice(PrinterOptions opts, String paperType) {
  if (paperType == 'auto') return null;
  final alias = _mediaTypeAliases[paperType];
  final lower = paperType.toLowerCase();
  for (final choice in opts.mediaTypes) {
    final value = choice.value.toLowerCase();
    if ((alias != null && value == alias) || value == lower) return choice;
  }
  return null;
}

/// Mirrors upstream `PrinterMediaOptions.vue`: re-resolve saved driver choices
/// against the loaded printer options, fill missing defaults, and rematch a
/// saved page size whose dimensions no longer match the chosen paper size.
///
/// Returns `null` when nothing changes, so callers can schedule it from build
/// without causing an update loop.
PrintSettings? _reconcileDriverOptions(
  PrintSettings settings,
  PrinterOptions? opts,
) {
  if (opts == null) return null;
  var driver = settings.driverOptions;
  var paperSize = settings.paperSize;

  PrinterChoice? resolve(PrinterChoice? saved, List<PrinterChoice> choices) {
    if (saved == null) return null;
    for (final choice in choices) {
      if (choice.attribute == saved.attribute && choice.value == saved.value) {
        return choice;
      }
    }
    // Keep a saved choice the current driver no longer reports.
    return saved;
  }

  final page = resolve(driver.pageSize, opts.paperSizes);
  final media = resolve(driver.mediaType, opts.mediaTypes);
  final quality = resolve(driver.quality, opts.qualities);
  if (!_sameChoice(page, driver.pageSize) ||
      !_sameChoice(media, driver.mediaType) ||
      !_sameChoice(quality, driver.quality)) {
    driver = DriverOptions(pageSize: page, mediaType: media, quality: quality);
  }

  // Missing page size: match the current paper dimensions, then the driver
  // default, then the first reported choice.
  if (driver.pageSize == null && opts.paperSizes.isNotEmpty) {
    final filled =
        _matchPaperSizeChoice(opts, paperSize) ??
        opts.defaults.pageSize ??
        opts.paperSizes.first;
    driver = driver.copyWith(pageSize: filled);
    final custom = _customPaperSize(filled);
    if (custom != null && paperSize != custom) paperSize = custom;
  }

  // Missing media type: map the legacy paper type through the driver aliases.
  if (driver.mediaType == null && opts.mediaTypes.isNotEmpty) {
    final match = _matchMediaTypeChoice(opts, settings.paperType);
    if (match != null) driver = driver.copyWith(mediaType: match);
  }

  // The paper size changed under a saved driver page size: rematch it by
  // dimensions; if the driver has nothing matching, fall back to its default.
  final savedPage = driver.pageSize;
  if (savedPage != null) {
    final dim = _paperDimensions(paperSize);
    final savedWidth = savedPage.widthMM;
    final savedHeight = savedPage.heightMM;
    if (dim != null &&
        savedWidth != null &&
        savedHeight != null &&
        !((savedWidth - dim.width).abs() < 0.01 &&
            (savedHeight - dim.height).abs() < 0.01)) {
      final match = _matchPaperSizeChoice(opts, paperSize);
      if (match != null) {
        driver = driver.copyWith(pageSize: match);
      } else {
        final fallback =
            opts.defaults.pageSize ??
            (opts.paperSizes.isNotEmpty ? opts.paperSizes.first : null);
        driver = fallback == null
            ? driver.copyWith(clearPageSize: true)
            : driver.copyWith(pageSize: fallback);
        final custom = fallback == null ? null : _customPaperSize(fallback);
        if (custom != null && paperSize != custom) paperSize = custom;
      }
    }
  }

  if (paperSize == settings.paperSize &&
      _sameDriverOptions(driver, settings.driverOptions)) {
    return null;
  }
  return settings.copyWith(paperSize: paperSize, driverOptions: driver);
}

/// Normalizes page range input like upstream `PrintOptions.vue`, but keeps one
/// trailing separator so typing "1-5, 8" never collapses into "1-58".
String _normalizePageRangeInput(String raw) {
  var value = raw
      .replaceAll(RegExp(r'[－—–―~～]'), '-')
      .replaceAll(RegExp(r'\s*-\s*'), '-')
      .replaceAll(RegExp(r'[，,、]'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ');
  final trailingSpace = value.endsWith(' ');
  value = value.trim();
  return trailingSpace && value.isNotEmpty ? '$value ' : value;
}

String _normalizePageRange(String raw) => _normalizePageRangeInput(raw).trim();

bool _isValidPageRange(String raw) {
  final value = _normalizePageRange(raw);
  return value.isEmpty || _pageRangePattern.hasMatch(value);
}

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
  bool _reconcileScheduled = false;

  AppController get c => widget.controller;

  /// Fills/rematches driver options once the printer options and settings
  /// settle, without calling back into the controller during build.
  void _maybeReconcileDriverOptions() {
    if (_reconcileScheduled) return;
    if (_reconcileDriverOptions(c.printSettings, c.selectedPrinterOptions) ==
        null) {
      return;
    }
    _reconcileScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _reconcileScheduled = false;
      if (!mounted) return;
      final next = _reconcileDriverOptions(
        c.printSettings,
        c.selectedPrinterOptions,
      );
      if (next != null) c.updatePrintSettings(next);
    });
  }

  Future<void> _handlePrintAll() async {
    AppHaptics.medium();
    final res = await c.printAllPending();
    if (!mounted) return;
    if (res.preprocessStatus.isNotEmpty) {
      showPreprocessStatusToast(context, res.preprocessStatus);
    }
    if (res.missingFonts != null && res.missingItem != null) {
      final force = await showMissingFontsDialog(
        context: context,
        missingFonts: res.missingFonts!.missingFonts,
      );
      if (force && mounted) {
        final retry = await c.printAllPending(allowFontFallbackOverride: true);
        if (!mounted) return;
        if (retry.preprocessStatus.isNotEmpty) {
          showPreprocessStatusToast(context, retry.preprocessStatus);
        }
        if (retry.reportedMissingFonts.isNotEmpty) {
          await showReportedMissingFontsSheet(
            context: context,
            missingFonts: retry.reportedMissingFonts,
            createApiClient: () => c.api,
            canInstall: !c.isGuest,
          );
        }
      }
    } else if (res.reportedMissingFonts.isNotEmpty) {
      await showReportedMissingFontsSheet(
        context: context,
        missingFonts: res.reportedMissingFonts,
        createApiClient: () => c.api,
        canInstall: !c.isGuest,
      );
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
      if (res.preprocessStatus.isNotEmpty) {
        showPreprocessStatusToast(context, res.preprocessStatus);
      }
      if (res.missingFonts.isNotEmpty) {
        await showReportedMissingFontsSheet(
          context: context,
          missingFonts: res.missingFonts,
          createApiClient: () => c.api,
          canInstall: !c.isGuest,
        );
      }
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
            '已提交 ${item.filename}（${res.pages} 页 × ${res.copies} 份）',
            level: BannerLevel.success,
          );
          if (res.preprocessStatus.isNotEmpty) {
            showPreprocessStatusToast(context, res.preprocessStatus);
          }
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
        initialRotation: item.rotation,
        onRotationChanged: (rotation) =>
            c.setQueuedItemRotation(item.id, rotation),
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
        try {
          final converted = await client.convertFile(
            file: file,
            filename: item.filename,
            orientation: c.printSettings.orientation,
            paperSize: c.printSettings.paperSize,
            allowFontFallback: c.printSettings.allowFontFallback,
            preprocess: c.printSettings.preprocess,
            preprocessTimeoutSec: c.printSettings.preprocessTimeoutSec,
          );
          pdfBytes = converted.bytes;
          previewName = converted.filename;
          if (mounted && converted.preprocessStatus.isNotEmpty) {
            showPreprocessStatusToast(context, converted.preprocessStatus);
          }
          if (mounted && converted.missingFonts.isNotEmpty) {
            await showReportedMissingFontsSheet(
              context: context,
              missingFonts: converted.missingFonts,
              createApiClient: () => c.api,
              canInstall: !c.isGuest,
            );
          }
        } on MissingFontsException catch (mf) {
          if (!mounted) return;
          final force = await showMissingFontsDialog(
            context: context,
            missingFonts: mf.missingFonts,
          );
          if (!force || !mounted) return;
          final converted = await client.convertFile(
            file: file,
            filename: item.filename,
            orientation: c.printSettings.orientation,
            paperSize: c.printSettings.paperSize,
            allowFontFallback: true,
            preprocess: c.printSettings.preprocess,
            preprocessTimeoutSec: c.printSettings.preprocessTimeoutSec,
          );
          pdfBytes = converted.bytes;
          previewName = converted.filename;
          if (mounted && converted.preprocessStatus.isNotEmpty) {
            showPreprocessStatusToast(context, converted.preprocessStatus);
          }
        }
      }
      if (!mounted) return;
      await showFilePreviewSheet(
        context: context,
        filename: previewName,
        bytes: pdfBytes,
        mimeType: 'application/pdf',
        apiClient: client,
        preprocess: c.printSettings.preprocess,
        preprocessTimeoutSec: c.printSettings.preprocessTimeoutSec,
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
    bool allowFontFallbackOverride = false,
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
        allowFontFallback:
            allowFontFallbackOverride || c.printSettings.allowFontFallback,
        preprocess: c.printSettings.preprocess,
        preprocessTimeoutSec: c.printSettings.preprocessTimeoutSec,
        rotation: item.rotation,
      );
      if (!mounted) return;
      AppHaptics.success();
      if (res.preprocessStatus.isNotEmpty) {
        showPreprocessStatusToast(context, res.preprocessStatus);
      }
      if (res.missingFonts.isNotEmpty) {
        await showReportedMissingFontsSheet(
          context: context,
          missingFonts: res.missingFonts,
          createApiClient: () => c.api,
          canInstall: !c.isGuest,
        );
      }
      if (!mounted) return;
      await showFilePreviewSheet(
        context: context,
        filename: res.filename,
        bytes: res.bytes,
        mimeType: 'application/pdf',
        apiClient: client,
        preprocess: c.printSettings.preprocess,
        preprocessTimeoutSec: c.printSettings.preprocessTimeoutSec,
        onAddToQueue: () async {
          await c.addBytesToQueue(
            res.bytes,
            res.filename,
            mimeType: 'application/pdf',
            source: normalize ? '优化' : '转换',
          );
        },
      );
    } on MissingFontsException catch (mf) {
      if (!mounted) return;
      final force = await showMissingFontsDialog(
        context: context,
        missingFonts: mf.missingFonts,
      );
      if (force && mounted) {
        client.close();
        setState(() => _busyAction = false);
        await _convertQueuedItem(
          item,
          normalize: normalize,
          allowFontFallbackOverride: true,
        );
        return;
      }
    } catch (e) {
      AppHaptics.error();
      if (mounted) showAppToast(context, '转换失败：$e', level: BannerLevel.error);
    } finally {
      client.close();
      if (mounted) setState(() => _busyAction = false);
    }
  }

  Future<void> _convertMergedPhotos() async {
    final client = c.api;
    if (client == null) {
      showAppToast(context, '请先连接服务器', level: BannerLevel.warning);
      return;
    }
    final images = c.queue.where((e) => e.isImage).toList();
    if (images.length < 2) {
      showAppToast(context, '需要至少 2 张图片', level: BannerLevel.warning);
      return;
    }
    setState(() => _busyAction = true);
    try {
      var allowFontFallback = c.printSettings.allowFontFallback;
      while (true) {
        try {
          final res = await client.convertMultipleImages(
            images: [
              for (final item in images)
                (
                  file: File(item.path),
                  filename: item.filename,
                  rotation: item.rotation,
                ),
            ],
            orientation: c.printSettings.orientation,
            paperSize: c.printSettings.paperSize,
            perPage: c.printSettings.imagesPerPage,
            invert: c.printSettings.invert,
            compressImages: c.printSettings.compressImages,
            photoDateWatermark: c.printSettings.photoDateWatermark,
            borderless:
                c.printSettings.driverOptions.pageSize?.borderless ?? false,
            printScaling: c.printSettings.effectivePrintScaling,
            name: '合并照片_${images.length}张.pdf',
            allowFontFallback: allowFontFallback,
            preprocess: c.printSettings.preprocess,
            preprocessTimeoutSec: c.printSettings.preprocessTimeoutSec,
          );
          if (!mounted) return;
          AppHaptics.success();
          if (res.preprocessStatus.isNotEmpty) {
            showPreprocessStatusToast(context, res.preprocessStatus);
          }
          await showFilePreviewSheet(
            context: context,
            filename: res.filename,
            bytes: res.bytes,
            mimeType: 'application/pdf',
            apiClient: client,
            preprocess: c.printSettings.preprocess,
            preprocessTimeoutSec: c.printSettings.preprocessTimeoutSec,
            onAddToQueue: () async {
              await c.addBytesToQueue(
                res.bytes,
                res.filename,
                mimeType: 'application/pdf',
                source: '合并',
              );
            },
          );
          return;
        } on MissingFontsException catch (mf) {
          if (!mounted) return;
          if (allowFontFallback) rethrow;
          final force = await showMissingFontsDialog(
            context: context,
            missingFonts: mf.missingFonts,
          );
          if (!force || !mounted) return;
          allowFontFallback = true;
        }
      }
    } catch (e) {
      AppHaptics.error();
      if (mounted) showAppToast(context, '合并失败：$e', level: BannerLevel.error);
    } finally {
      client.close();
      if (mounted) setState(() => _busyAction = false);
    }
  }

  Future<void> _openTextPrintSheet() async {
    AppHaptics.light();
    await showFormSheet<void>(
      context: context,
      props: const SheetProps(detents: [0.8, 0.95]),
      builder: (_) => _TextPrintSheet(controller: c),
    );
  }

  Future<void> _openIdCardComposeSheet() async {
    AppHaptics.light();
    await showSheet<void>(
      context: context,
      props: const SheetProps(detents: [0.8, 0.95]),
      builder: (_) => _IdCardComposeSheet(controller: c),
    );
  }

  Future<void> _openInvoiceComposeSheet() async {
    AppHaptics.light();
    await showSheet<void>(
      context: context,
      props: const SheetProps(detents: [0.8, 0.95]),
      builder: (_) => _InvoiceComposeSheet(controller: c),
    );
  }

  PopupMenu _buildQueueItemMenu(QueuedFileItem item, int index) {
    final hasImageActions = item.isImage;
    final hasOrderActions = index > 0 || index < c.queue.length - 1;
    return PopupMenu(
      items: [
        PopupMenuItem(
          label: '立即打印',
          glyph: AppGlyphs.printer,
          onPressed: () => _handleQueueItemAction(item, 'print'),
        ),
        PopupMenuItem(
          label: '预览与导出',
          glyph: AppGlyphs.share,
          onPressed: () => _handleQueueItemAction(item, 'preview'),
        ),
        PopupMenuItem(
          label: '估算页数',
          glyph: AppGlyphs.document,
          onPressed: () => _handleQueueItemAction(item, 'estimate'),
        ),
        if (hasImageActions) ...[
          PopupMenuItem(
            label: '向右旋转 90°',
            subtitle: item.rotation > 0 ? '当前 ${item.rotation}°' : null,
            glyph: AppGlyphs.rotateRight,
            section: const PopupMenuSection(),
            onPressed: () => _handleQueueItemAction(item, 'rotate_right'),
          ),
          PopupMenuItem(
            label: '向左旋转 90°',
            glyph: AppGlyphs.rotateLeft,
            onPressed: () => _handleQueueItemAction(item, 'rotate_left'),
          ),
        ],
        if (hasOrderActions) ...[
          if (index > 0)
            PopupMenuItem(
              label: '上移一位',
              section: const PopupMenuSection(),
              onPressed: () => _handleQueueItemAction(item, 'move_up'),
            ),
          if (index < c.queue.length - 1)
            PopupMenuItem(
              label: '下移一位',
              section: index > 0 ? null : const PopupMenuSection(),
              onPressed: () => _handleQueueItemAction(item, 'move_down'),
            ),
        ],
        PopupMenuItem(
          label: '转为 PDF',
          glyph: AppGlyphs.document,
          section: const PopupMenuSection(),
          onPressed: () => _handleQueueItemAction(item, 'convert'),
        ),
        if (item.isPdf)
          PopupMenuItem(
            label: '优化兼容 PDF',
            glyph: AppGlyphs.sparkles,
            onPressed: () => _handleQueueItemAction(item, 'normalize'),
          ),
        if (item.status != QueuedItemStatus.pending)
          PopupMenuItem(
            label: '重置为待打印',
            glyph: AppGlyphs.refresh,
            onPressed: () => _handleQueueItemAction(item, 'reset'),
          ),
        PopupMenuItem(
          label: '移出队列',
          glyph: AppGlyphs.trash,
          danger: true,
          section: const PopupMenuSection(),
          onPressed: () => _handleQueueItemAction(item, 'remove'),
        ),
      ],
    );
  }

  Future<void> _handleQueueItemAction(
    QueuedFileItem item,
    String choice,
  ) async {
    if (!mounted) return;
    AppHaptics.selection();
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
      case 'rotate_right':
        c.rotateQueuedItem(item.id, delta: 90);
      case 'rotate_left':
        c.rotateQueuedItem(item.id, delta: -90);
      case 'move_up':
        c.moveQueuedItem(item.id, -1);
      case 'move_down':
        c.moveQueuedItem(item.id, 1);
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
      if (!mounted) return;
      if (c.printers.isEmpty) {
        showAppToast(context, '暂无可用打印机', level: BannerLevel.warning);
        return;
      }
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
    if (picked == null || picked == c.printSettings.printerUri) return;
    final current = c.printSettings;
    c.updatePrintSettings(
      current.copyWith(
        printerUri: picked,
        // A previous printer's custom dimensions must not leak to this one.
        paperSize: current.paperSize.startsWith('custom:')
            ? 'A4'
            : current.paperSize,
        driverOptions: const DriverOptions(),
      ),
      reloadPrinter: true,
    );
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
            icon: const AppGlyphIcon(Glyphs.close),
            onPressed: () => Navigator.of(ctx).pop(),
          ),
        ],
        body: AppContentView(
          children: [
            generateSection(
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
                if (info.uptimeSeconds > 0)
                  DecorationListItem(
                    title: const Text('运行时长'),
                    trailing: Text(
                      formatDurationShort(info.uptimeSeconds),
                      style: ctx.listValueStyle,
                    ),
                  ),
                if (info.stateDurationSeconds > 0)
                  DecorationListItem(
                    title: const Text('当前状态持续'),
                    trailing: Text(
                      formatDurationShort(info.stateDurationSeconds),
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
                      leading: _markerColorDot(
                        i < info.markerColors.length
                            ? info.markerColors[i]
                            : '',
                        ctx.colorScheme.primary,
                      ),
                      title: Text(info.markerNames[i]),
                      subtitle: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        spacing: 4,
                        children: [
                          if (i < info.markerTypes.length &&
                              info.markerTypes[i].isNotEmpty)
                            Text(info.markerTypes[i]),
                          if (i < info.markerLevels.length &&
                              info.markerLevels[i] >= 0)
                            Padding(
                              padding: const EdgeInsets.only(top: 4),
                              child: LinearProgressIndicator(
                                value:
                                    (info.markerLevels[i].clamp(0, 100)) / 100,
                              ),
                            ),
                        ],
                      ),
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
                      subtitle: Text(
                        info.mediaSourceSupported.map(_trayLabel).join(' · '),
                      ),
                    ),
                  if (info.mediaReady.isNotEmpty)
                    DecorationListItem(
                      title: const Text('就绪纸张'),
                      subtitle: Text(info.mediaReady.join(', ')),
                    ),
                ],
              ),
            if (info.attributes.isNotEmpty)
              generateSection(
                title: '设备属性',
                last: true,
                items: [
                  for (final entry in info.attributes.entries.take(12))
                    DecorationListItem(
                      title: Text(entry.key),
                      trailing: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 160),
                        child: Text(
                          entry.value,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: ctx.listValueStyle,
                        ),
                      ),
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
        _maybeReconcileDriverOptions();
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
          iconActions: [
            IconButtonData(
              glyph: AppGlyphs.add,
              tooltip: '添加文件',
              onPressed: c.pickFilesToQueue,
            ),
            IconButtonData(
              glyph: AppGlyphs.refresh,
              tooltip: '刷新',
              onPressed: () {
                AppHaptics.light();
                c.refreshServerOverview();
              },
            ),
          ],
          body: AppContentView(
            onRefresh: () async {
              AppHaptics.light();
              await c.refreshServerOverview();
            },
            children: [
              if (c.activeServer == null)
                generateSection(
                  title: '服务器',
                  items: [
                    DecorationListItem(
                      leading: const AppGlyphBadge(
                        glyph: AppGlyphs.server,
                        tone: GlyphTone.connection,
                      ),
                      title: const Text('连接服务器'),
                      trailing: const AppGlyphIcon(Glyphs.chevronForward),
                      onPressed: widget.onOpenSettings,
                    ),
                  ],
                )
              else
                generateSection(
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
                      leading: const AppGlyphBadge(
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
                      trailing: const AppGlyphIcon(Glyphs.chevronForward),
                      onPressed: _showPrinterPicker,
                    ),
                    DecorationListItem(
                      leading: const AppGlyphBadge(
                        glyph: AppGlyphs.sliders,
                        tone: GlyphTone.settings,
                      ),
                      title: const Text('打印选项'),
                      subtitle: Text(_settingsSummary(c.printSettings)),
                      trailing: const AppGlyphIcon(Glyphs.chevronForward),
                      onPressed: _showPrintOptionsSheet,
                    ),
                    if (!c.isGuest)
                      DecorationListItem(
                        leading: const AppGlyphBadge(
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
                            const AppGlyphIcon(Glyphs.chevronForward),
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
                    AppTonalButton(
                      glyph: AppGlyphs.folder,
                      label: '文件',
                      onPressed: c.pickFilesToQueue,
                    ),
                    if (!Platform.isWindows)
                      AppTonalButton(
                        glyph: AppGlyphs.camera,
                        label: '拍照',
                        onPressed: c.capturePhotoToQueue,
                      ),
                    AppTonalButton(
                      glyph: AppGlyphs.document,
                      label: '文本打印',
                      onPressed: c.activeServer != null && !_busyAction
                          ? _openTextPrintSheet
                          : null,
                    ),
                    AppTonalButton(
                      glyph: AppGlyphs.compose,
                      label: '发票拼版',
                      onPressed: c.activeServer != null && !_busyAction
                          ? _openInvoiceComposeSheet
                          : null,
                    ),
                    AppTonalButton(
                      glyph: AppGlyphs.image,
                      label: '证件拼版',
                      onPressed: c.activeServer != null && !_busyAction
                          ? _openIdCardComposeSheet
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
                      leading: AppGlyphIcon(
                        AppGlyphs.queue,
                        color: cs.onSurfaceVariant,
                      ),
                      title: const Text('暂无文件'),
                      subtitle: Platform.isWindows
                          ? const Text('将文件拖拽到窗口即可加入打印队列')
                          : null,
                    )
                  else ...[
                    if (canMergePhotos) ...[
                      DecorationListItem(
                        leading: const AppGlyphIcon(AppGlyphs.image),
                        title: const Text('合并照片排版'),
                        trailing: Switch(
                          value: c.mergeQueuePhotos,
                          onChanged: c.setMergeQueuePhotos,
                        ),
                      ),
                      DecorationListItem(
                        leading: const AppGlyphIcon(AppGlyphs.document),
                        title: const Text('合并照片为 PDF 预览'),
                        trailing: const AppGlyphIcon(Glyphs.chevronForward),
                        onPressed: !_busyAction ? _convertMergedPhotos : null,
                      ),
                    ],
                    for (var i = 0; i < c.queue.length; i++)
                      _buildQueueItemRow(c.queue[i], i),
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
                        icon: const AppGlyphIcon(AppGlyphs.printer, size: 20),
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

  /// Renders a queued file row whose action menu opens through prism_ui's
  /// native [PopupAnchor] attached to the compact trailing status pill rather
  /// than the full-width row. That preserves the initial liquid-glass droplet
  /// morph while preventing the menu from stretching to the full row width and
  /// collapsing back.
  Widget _buildQueueItemRow(QueuedFileItem item, int index) {
    PopupOpen? openMenu;
    return DecorationListItem(
      leading: _buildQueueLeading(item),
      title: Text(
        item.filename,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      subtitle: Text(
        [
          _sourceLabel(item.source),
          if (item.sizeBytes > 0) formatBytes(item.sizeBytes),
          if (item.estimatedPages != null) '${item.estimatedPages} 页',
          if (item.isImage && item.rotation != 0) '${item.rotation}°',
          if (item.errorMessage.isNotEmpty) item.errorMessage,
        ].join(' · '),
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      ),
      invalid: item.status == QueuedItemStatus.failed,
      trailing: PopupAnchor(
        targetBuilder: (open) {
          openMenu = open;
          return _queueStatusPill(item.status, onPressed: () {
            AppHaptics.light();
            open();
          });
        },
        popupBuilder: (_) => _buildQueueItemMenu(item, index),
      ),
      onPressed: () {
        AppHaptics.light();
        openMenu?.call();
      },
    );
  }

  Widget _queueStatusPill(
    QueuedItemStatus status, {
    VoidCallback? onPressed,
  }) => switch (status) {
    QueuedItemStatus.pending => StatusPill(
      label: '待打印',
      tone: StatusTone.accent,
      onPressed: onPressed,
    ),
    QueuedItemStatus.printing => StatusPill(
      label: '打印中',
      tone: StatusTone.warning,
      onPressed: onPressed,
    ),
    QueuedItemStatus.printed => StatusPill(
      label: '已提交',
      tone: StatusTone.success,
      onPressed: onPressed,
    ),
    QueuedItemStatus.failed => StatusPill(
      label: '失败',
      tone: StatusTone.error,
      onPressed: onPressed,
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

  Widget _buildQueueLeading(QueuedFileItem item) {
    if (item.isImage && item.path.isNotEmpty) {
      final file = File(item.path);
      if (file.existsSync()) {
        return ClipRSuperellipse(
          borderRadius: AppRadius.all(AppCorner.sm),
          child: SizedBox.square(
            dimension: 40,
            child: Transform.rotate(
              angle: item.rotation * math.pi / 180.0,
              child: Image.file(
                file,
                fit: BoxFit.cover,
                cacheWidth: 120,
                errorBuilder: (_, _, _) => const AppGlyphBadge(
                  glyph: AppGlyphs.image,
                  tone: GlyphTone.data,
                ),
              ),
            ),
          ),
        );
      }
    }
    return AppGlyphBadge(
      glyph: item.isImage ? AppGlyphs.image : AppGlyphs.document,
      tone: item.isImage ? GlyphTone.data : GlyphTone.system,
    );
  }

  Widget _markerColorDot(String hex, Color fallback) {
    Color color = fallback;
    final clean = hex.trim().replaceFirst('#', '');
    if (clean.length == 6) {
      final parsed = int.tryParse('FF$clean', radix: 16);
      if (parsed != null) color = Color(parsed);
    }
    return Container(
      width: 14,
      height: 14,
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.circle,
        border: Border.all(color: context.colorScheme.outlineVariant, width: 1),
      ),
    );
  }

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
      s.driverOptions.pageSize?.label ?? _paperSizeLabel(s.paperSize),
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
  late final TextEditingController _preprocessTimeoutCtrl;
  bool _reloadingDriver = false;
  bool _pageRangeInvalid = false;
  bool _reconcileScheduled = false;

  AppController get c => widget.controller;

  @override
  void initState() {
    super.initState();
    _pageRangeCtrl = TextEditingController(text: c.printSettings.pageRange);
    _pageRangeCtrl.addListener(_onPageRangeChanged);
    _pageRangeInvalid = !_isValidPageRange(_pageRangeCtrl.text);
    _watermarkCtrl = TextEditingController(text: c.printSettings.watermarkText);
    _preprocessTimeoutCtrl = TextEditingController(
      text: c.printSettings.preprocessTimeoutSec > 0
          ? c.printSettings.preprocessTimeoutSec.toString()
          : '',
    );
  }

  @override
  void dispose() {
    _pageRangeCtrl.removeListener(_onPageRangeChanged);
    _pageRangeCtrl.dispose();
    _watermarkCtrl.dispose();
    _preprocessTimeoutCtrl.dispose();
    super.dispose();
  }

  /// Normalizes dashes/separators while typing and keeps the inline error in
  /// sync, so an invalid range is visible before "完成" is pressed.
  void _onPageRangeChanged() {
    final raw = _pageRangeCtrl.text;
    final normalized = _normalizePageRangeInput(raw);
    if (normalized != raw) {
      _pageRangeCtrl.value = TextEditingValue(
        text: normalized,
        selection: TextSelection.collapsed(offset: normalized.length),
      );
    }
    final invalid = !_isValidPageRange(normalized);
    if (invalid != _pageRangeInvalid && mounted) {
      setState(() => _pageRangeInvalid = invalid);
    }
  }

  /// Applies the text fields when the sheet closes (Done or swipe-down).
  /// Invalid page ranges are never committed; the previous value is kept.
  void _commitTextFields() {
    final current = c.printSettings;
    final pageRange = _normalizePageRange(_pageRangeCtrl.text);
    final timeout = int.tryParse(_preprocessTimeoutCtrl.text.trim()) ?? 0;
    final next = current.copyWith(
      pageRange: _isValidPageRange(pageRange) ? pageRange : current.pageRange,
      watermarkText: _watermarkCtrl.text.trim(),
      preprocessTimeoutSec: timeout < 0 ? 0 : timeout,
    );
    if (next.pageRange != current.pageRange ||
        next.watermarkText != current.watermarkText ||
        next.preprocessTimeoutSec != current.preprocessTimeoutSec) {
      _update(next);
    }
  }

  /// Fills/rematches driver options after options or settings change.
  void _maybeReconcileDriverOptions() {
    if (_reconcileScheduled) return;
    if (_reconcileDriverOptions(c.printSettings, c.selectedPrinterOptions) ==
        null) {
      return;
    }
    _reconcileScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _reconcileScheduled = false;
      if (!mounted) return;
      final next = _reconcileDriverOptions(
        c.printSettings,
        c.selectedPrinterOptions,
      );
      if (next != null) _update(next);
    });
  }

  Future<void> _reloadDriverOptions() async {
    final uri = c.printSettings.printerUri;
    if (uri.isEmpty || _reloadingDriver) return;
    setState(() => _reloadingDriver = true);
    try {
      await c.loadPrinterDetails(uri, forceOptions: true);
      AppHaptics.success();
      if (mounted) {
        showAppToast(context, '已刷新驱动选项', level: BannerLevel.success);
      }
    } finally {
      if (mounted) setState(() => _reloadingDriver = false);
    }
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
        _maybeReconcileDriverOptions();
        final s = c.printSettings;
        final opts = c.selectedPrinterOptions;
        final trays =
            c.selectedPrinterInfo?.mediaSourceSupported
                .where((t) => t != 'auto' && t != 'auto-select')
                .toList() ??
            const <String>[];

        return PopScope(
          canPop: true,
          onPopInvokedWithResult: (didPop, _) {
            if (didPop) _commitTextFields();
          },
          child: AppPageScaffold(
            title: '打印选项',
            loading: _reloadingDriver,
            actions: [
              IconButton(
                tooltip: '恢复默认',
                icon: const AppGlyphIcon(AppGlyphs.rotateLeft),
                onPressed: () {
                  AppHaptics.medium();
                  c.resetPrintSettingsToDefault();
                  _pageRangeCtrl.text = c.printSettings.pageRange;
                  _watermarkCtrl.text = c.printSettings.watermarkText;
                  _preprocessTimeoutCtrl.text =
                      c.printSettings.preprocessTimeoutSec > 0
                      ? c.printSettings.preprocessTimeoutSec.toString()
                      : '';
                },
              ),
              IconButton(
                tooltip: '完成',
                icon: const AppGlyphIcon(Glyphs.check),
                onPressed: () {
                  final normalized = _normalizePageRange(_pageRangeCtrl.text);
                  if (!_isValidPageRange(normalized)) {
                    AppHaptics.warning();
                    showAppToast(
                      context,
                      '页码范围格式无效，示例：1-5 8',
                      level: BannerLevel.warning,
                    );
                    return;
                  }
                  AppHaptics.selection();
                  if (_pageRangeCtrl.text != normalized) {
                    _pageRangeCtrl.text = normalized;
                  }
                  _commitTextFields();
                  Navigator.of(context).pop();
                },
              ),
            ],
            body: AppContentView(
              children: [
                generateSection(
                  title: '基础',
                  items: [
                    DecorationListItem(
                      title: const Text('彩色打印'),
                      trailing: Switch(
                        value: s.isColor,
                        onChanged: (v) {
                          AppHaptics.selection();
                          _update(
                            s.copyWith(
                              isColor: v,
                              invert: v ? false : s.invert,
                            ),
                          );
                        },
                      ),
                    ),
                    Builder(
                      builder: (rowContext) => DecorationListItem(
                        title: const Text('双面打印'),
                        trailing: Text(switch (s.sides) {
                          'two-sided-long-edge' => '长边翻转',
                          'two-sided-short-edge' => '短边翻转',
                          _ => '单面',
                        }, style: context.listValueStyle),
                        onPressed: () async {
                          final v = await showDropdownPicker<String>(
                            context: rowContext,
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
                          if (v != null) {
                            _update(c.printSettings.copyWith(sides: v));
                          }
                        },
                      ),
                    ),
                    DecorationListItem(
                      title: const Text('份数'),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        spacing: 8,
                        children: [
                          AppTonalButton(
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
                          AppTonalButton(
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
                    Builder(
                      builder: (rowContext) => DecorationListItem(
                        title: const Text('方向'),
                        trailing: Text(switch (s.orientation) {
                          'portrait' => '纵向',
                          'landscape' => '横向',
                          _ => '自动',
                        }, style: context.listValueStyle),
                        onPressed: () async {
                          final v = await showDropdownPicker<String>(
                            context: rowContext,
                            selected: s.orientation,
                            options: const [
                              (value: 'auto', label: '自动', subtitle: null),
                              (value: 'portrait', label: '纵向', subtitle: null),
                              (value: 'landscape', label: '横向', subtitle: null),
                            ],
                          );
                          if (v != null) {
                            _update(c.printSettings.copyWith(orientation: v));
                          }
                        },
                      ),
                    ),
                  ],
                ),
                generateSection(
                  title: '纸张',
                  actions: [
                    if (s.printerUri.isNotEmpty)
                      IconButtonData(
                        glyph: AppGlyphs.refresh,
                        tooltip: '刷新驱动选项',
                        onPressed: _reloadDriverOptions,
                      ),
                  ],
                  items: [
                    Builder(
                      builder: (rowContext) => DecorationListItem(
                        title: const Text('尺寸'),
                        trailing: Text(
                          s.driverOptions.pageSize?.label ??
                              _paperSizeLabel(s.paperSize),
                          style: context.listValueStyle,
                        ),
                        onPressed: () async {
                          if (opts != null && opts.paperSizes.isNotEmpty) {
                            final byKey = {
                              for (final ps in opts.paperSizes)
                                _choiceKey(ps): ps,
                            };
                            final saved = s.driverOptions.pageSize;
                            final savedKey = saved == null
                                ? null
                                : _choiceKey(saved);
                            final pickedKey = await showDropdownPicker<String>(
                              context: rowContext,
                              selected: savedKey,
                              options: [
                                for (final ps in opts.paperSizes)
                                  (
                                    value: _choiceKey(ps),
                                    label: ps.label,
                                    subtitle: ps.borderless ? '无边距' : null,
                                  ),
                                if (savedKey != null &&
                                    !byKey.containsKey(savedKey))
                                  (
                                    value: savedKey,
                                    label: saved!.label,
                                    subtitle: '已保存（尚未验证）',
                                  ),
                              ],
                            );
                            if (pickedKey == null) return;
                            final picked = byKey[pickedKey];
                            if (picked == null) return;
                            final current = c.printSettings;
                            _update(
                              current.copyWith(
                                paperSize:
                                    _customPaperSize(picked) ??
                                    current.paperSize,
                                driverOptions: current.driverOptions.copyWith(
                                  pageSize: picked,
                                ),
                              ),
                            );
                          } else {
                            final legacy =
                                _legacyPaperSizeLabels.containsKey(s.paperSize)
                                ? s.paperSize
                                : null;
                            final v = await showDropdownPicker<String>(
                              context: rowContext,
                              selected: legacy ?? s.paperSize,
                              options: [
                                for (final entry
                                    in _legacyPaperSizeLabels.entries)
                                  (
                                    value: entry.key,
                                    label: entry.value,
                                    subtitle: null,
                                  ),
                                if (legacy == null)
                                  (
                                    value: s.paperSize,
                                    label: _paperSizeLabel(s.paperSize),
                                    subtitle: '当前',
                                  ),
                              ],
                            );
                            final current = c.printSettings;
                            if (v != null && v != current.paperSize) {
                              _update(
                                current.copyWith(
                                  paperSize: v,
                                  driverOptions: current.driverOptions.copyWith(
                                    clearPageSize: true,
                                  ),
                                ),
                              );
                            }
                          }
                        },
                      ),
                    ),
                    Builder(
                      builder: (rowContext) => DecorationListItem(
                        title: const Text('介质'),
                        trailing: Text(
                          s.driverOptions.mediaType?.label ??
                              _paperTypeLabel(s.paperType),
                          style: context.listValueStyle,
                        ),
                        onPressed: () async {
                          if (opts != null && opts.mediaTypes.isNotEmpty) {
                            const defaultKey = '__default__';
                            final byKey = {
                              for (final m in opts.mediaTypes) _choiceKey(m): m,
                            };
                            final saved = s.driverOptions.mediaType;
                            final savedKey = saved == null
                                ? null
                                : _choiceKey(saved);
                            final pickedKey = await showDropdownPicker<String>(
                              context: rowContext,
                              selected: savedKey ?? defaultKey,
                              options: [
                                const (
                                  value: defaultKey,
                                  label: '打印机默认',
                                  subtitle: null,
                                ),
                                for (final m in opts.mediaTypes)
                                  (
                                    value: _choiceKey(m),
                                    label: m.label,
                                    subtitle: null,
                                  ),
                                if (savedKey != null &&
                                    !byKey.containsKey(savedKey))
                                  (
                                    value: savedKey,
                                    label: saved!.label,
                                    subtitle: '已保存（尚未验证）',
                                  ),
                              ],
                            );
                            if (pickedKey == null) return;
                            final current = c.printSettings;
                            if (pickedKey == defaultKey) {
                              _update(
                                current.copyWith(
                                  paperType: 'auto',
                                  driverOptions: current.driverOptions.copyWith(
                                    clearMediaType: true,
                                  ),
                                ),
                              );
                            } else {
                              final picked = byKey[pickedKey];
                              if (picked != null) {
                                _update(
                                  current.copyWith(
                                    driverOptions: current.driverOptions
                                        .copyWith(mediaType: picked),
                                  ),
                                );
                              }
                            }
                          } else {
                            final v = await showDropdownPicker<String>(
                              context: rowContext,
                              selected: s.paperType,
                              options: const [
                                (value: 'plain', label: '普通纸', subtitle: null),
                                (value: 'photo', label: '相纸', subtitle: null),
                                (
                                  value: 'glossy',
                                  label: '高光相纸',
                                  subtitle: null,
                                ),
                                (value: 'matte', label: '哑光相纸', subtitle: null),
                                (
                                  value: 'cardstock',
                                  label: '卡纸',
                                  subtitle: null,
                                ),
                                (
                                  value: 'envelope',
                                  label: '信封',
                                  subtitle: null,
                                ),
                                (value: 'labels', label: '标签纸', subtitle: null),
                                (value: 'auto', label: '自动', subtitle: null),
                              ],
                            );
                            if (v != null) {
                              final current = c.printSettings;
                              _update(
                                current.copyWith(
                                  paperType: v,
                                  driverOptions: current.driverOptions.copyWith(
                                    clearMediaType: true,
                                  ),
                                ),
                              );
                            }
                          }
                        },
                      ),
                    ),
                    if (opts != null &&
                        (opts.qualities.isNotEmpty ||
                            s.driverOptions.quality != null))
                      Builder(
                        builder: (rowContext) => DecorationListItem(
                          title: const Text('打印质量'),
                          trailing: Text(
                            s.driverOptions.quality?.label ?? '默认',
                            style: context.listValueStyle,
                          ),
                          onPressed: () async {
                            const defaultKey = '__default__';
                            final byKey = {
                              for (final q in opts.qualities) _choiceKey(q): q,
                            };
                            final saved = s.driverOptions.quality;
                            final savedKey = saved == null
                                ? null
                                : _choiceKey(saved);
                            final pickedKey = await showDropdownPicker<String>(
                              context: rowContext,
                              selected: savedKey ?? defaultKey,
                              options: [
                                const (
                                  value: defaultKey,
                                  label: '默认',
                                  subtitle: null,
                                ),
                                for (final q in opts.qualities)
                                  (
                                    value: _choiceKey(q),
                                    label: q.label,
                                    subtitle: null,
                                  ),
                                if (savedKey != null &&
                                    !byKey.containsKey(savedKey))
                                  (
                                    value: savedKey,
                                    label: saved!.label,
                                    subtitle: '已保存（尚未验证）',
                                  ),
                              ],
                            );
                            if (pickedKey == null) return;
                            final current = c.printSettings;
                            if (pickedKey == defaultKey) {
                              _update(
                                current.copyWith(
                                  driverOptions: current.driverOptions.copyWith(
                                    clearQuality: true,
                                  ),
                                ),
                              );
                            } else {
                              final picked = byKey[pickedKey];
                              if (picked != null) {
                                _update(
                                  current.copyWith(
                                    driverOptions: current.driverOptions
                                        .copyWith(quality: picked),
                                  ),
                                );
                              }
                            }
                          },
                        ),
                      ),
                    if (trays.isNotEmpty)
                      Builder(
                        builder: (rowContext) => DecorationListItem(
                          title: const Text('进纸盒'),
                          trailing: Text(
                            _trayLabel(s.mediaSource),
                            style: context.listValueStyle,
                          ),
                          onPressed: () async {
                            final v = await showDropdownPicker<String>(
                              context: rowContext,
                              selected: s.mediaSource,
                              options: [
                                const (
                                  value: 'auto',
                                  label: '自动',
                                  subtitle: null,
                                ),
                                for (final t in trays)
                                  (
                                    value: t,
                                    label: _trayLabel(t),
                                    subtitle: null,
                                  ),
                              ],
                            );
                            if (v != null) {
                              _update(c.printSettings.copyWith(mediaSource: v));
                            }
                          },
                        ),
                      ),
                    Builder(
                      builder: (rowContext) => DecorationListItem(
                        title: const Text('缩放'),
                        trailing: Text(
                          _scalingLabel(s),
                          style: context.listValueStyle,
                        ),
                        onPressed: () async {
                          final v = await showDropdownPicker<String>(
                            context: rowContext,
                            selected: s.printScaling,
                            options: const [
                              (value: 'auto', label: '自动', subtitle: null),
                              (
                                value: 'auto-fit',
                                label: '自动适应',
                                subtitle: null,
                              ),
                              (value: 'fit', label: '适应页面', subtitle: null),
                              (value: 'fill', label: '铺满裁剪', subtitle: null),
                              (value: 'none', label: '原始尺寸', subtitle: null),
                              (value: 'custom', label: '自定义比例', subtitle: null),
                            ],
                          );
                          if (v != null) {
                            _update(c.printSettings.copyWith(printScaling: v));
                          }
                        },
                      ),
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
                  footer: s.pageSet != 'all' ? '已切换为单面输出，可配合页码范围手动双面打印' : null,
                  items: [
                    AppInputListItem(
                      label: '页码范围',
                      controller: _pageRangeCtrl,
                      hintText: '全部，如 1-5, 8',
                      textAlign: TextAlign.end,
                    ),
                    if (_pageRangeInvalid)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          spacing: 6,
                          children: [
                            AppGlyphIcon(
                              AppGlyphs.info,
                              color: context.colorScheme.error,
                            ),
                            Expanded(
                              child: Text(
                                '页码范围格式无效，示例：1-5 8',
                                style: context.listSubtitleStyle.copyWith(
                                  color: context.colorScheme.error,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    Builder(
                      builder: (rowContext) => DecorationListItem(
                        title: const Text('奇偶页'),
                        trailing: Text(switch (s.pageSet) {
                          'odd' => '仅奇数页',
                          'even' => '仅偶数页',
                          'even-reverse' => '偶数页倒序',
                          _ => '全部',
                        }, style: context.listValueStyle),
                        onPressed: () async {
                          final v = await showDropdownPicker<String>(
                            context: rowContext,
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
                          if (v != null) {
                            final current = c.printSettings;
                            _update(
                              current.copyWith(
                                pageSet: v,
                                sides: v != 'all' ? 'one-sided' : current.sides,
                              ),
                            );
                          }
                        },
                      ),
                    ),
                    Builder(
                      builder: (rowContext) => DecorationListItem(
                        title: const Text('每张页数'),
                        trailing: Text(
                          s.numberUp == 1 ? '1 页' : '${s.numberUp} 合 1',
                          style: context.listValueStyle,
                        ),
                        onPressed: () async {
                          final v = await showDropdownPicker<int>(
                            context: rowContext,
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
                          if (v != null) {
                            _update(c.printSettings.copyWith(numberUp: v));
                          }
                        },
                      ),
                    ),
                    if (s.numberUp > 1) ...[
                      Builder(
                        builder: (rowContext) => DecorationListItem(
                          title: const Text('排列顺序'),
                          trailing: Text(
                            _layoutLabel(s.numberUpLayout),
                            style: context.listValueStyle,
                          ),
                          onPressed: () async {
                            final v = await showDropdownPicker<String>(
                              context: rowContext,
                              selected: s.numberUpLayout,
                              options: const [
                                (value: 'lrtb', label: '从左到右', subtitle: null),
                                (value: 'rltb', label: '从右到左', subtitle: null),
                                (value: 'tblr', label: '从上到下', subtitle: null),
                                (
                                  value: 'tbrl',
                                  label: '从上到下（右起）',
                                  subtitle: null,
                                ),
                              ],
                            );
                            if (v != null) {
                              _update(
                                c.printSettings.copyWith(numberUpLayout: v),
                              );
                            }
                          },
                        ),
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
                    Builder(
                      builder: (rowContext) => DecorationListItem(
                        title: const Text('照片拼图'),
                        trailing: Text(
                          '${s.imagesPerPage} 张/页',
                          style: context.listValueStyle,
                        ),
                        onPressed: () async {
                          final v = await showDropdownPicker<int>(
                            context: rowContext,
                            selected: s.imagesPerPage,
                            options: const [
                              (value: 1, label: '1 张/页', subtitle: null),
                              (value: 2, label: '2 张/页', subtitle: null),
                              (value: 4, label: '4 张/页', subtitle: null),
                              (value: 6, label: '6 张/页', subtitle: null),
                              (value: 9, label: '9 张/页', subtitle: null),
                            ],
                          );
                          if (v != null) {
                            _update(c.printSettings.copyWith(imagesPerPage: v));
                          }
                        },
                      ),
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
                    if (c.publicSettings.preprocessAvailable) ...[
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
                      if (s.preprocess)
                        AppInputListItem(
                          label: '预处理超时 (秒)',
                          controller: _preprocessTimeoutCtrl,
                          hintText: '默认',
                          keyboardType: TextInputType.number,
                          textAlign: TextAlign.end,
                        ),
                    ],
                  ],
                ),
              ],
            ),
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

  Future<void> _renamePreset(PrintPreset preset) async {
    final name = await showTextInputDialog(
      context: context,
      title: '重命名预置',
      initialValue: preset.name,
      hintText: '预置名称',
      confirmLabel: '保存',
    );
    if (name == null || name.isEmpty || name == preset.name || !mounted) return;
    final client = c.api;
    if (client == null) return;
    setState(() => _busy = true);
    try {
      await client.updatePrintPreset(
        preset.id,
        name: name,
        settings: preset.settings,
      );
      await c.refreshPresets();
      AppHaptics.success();
    } catch (e) {
      AppHaptics.error();
      if (mounted) showAppToast(context, '重命名失败：$e', level: BannerLevel.error);
    } finally {
      client.close();
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _overwritePreset(PrintPreset preset) async {
    final ok = await showConfirmDialog(
      context: context,
      title: '更新预置',
      message: '使用当前打印选项覆盖「${preset.name}」吗？',
      confirmLabel: '覆盖',
    );
    if (!ok || !mounted) return;
    final client = c.api;
    if (client == null) return;
    setState(() => _busy = true);
    try {
      await client.updatePrintPreset(
        preset.id,
        name: preset.name,
        settings: c.printSettings.toPresetJson(),
      );
      await c.refreshPresets();
      AppHaptics.success();
      if (mounted) {
        showAppToast(
          context,
          '已更新「${preset.name}」',
          level: BannerLevel.success,
        );
      }
    } catch (e) {
      AppHaptics.error();
      if (mounted) showAppToast(context, '更新失败：$e', level: BannerLevel.error);
    } finally {
      client.close();
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Applies a preset like upstream `applySettingsWithPrinter`: switch to the
  /// preset's printer when it exists, drop driver choices that belong to a
  /// different printer, and keep a tray only if the current printer reports it.
  void _applyPreset(PrintPreset preset) {
    final current = c.printSettings;
    final raw = preset.settings;
    final presetUri = (raw['printerUri'] as String?)?.trim() ?? '';
    final knownUris = c.printers.map((p) => p.uri).toSet();
    final targetUri = presetUri.isNotEmpty && knownUris.contains(presetUri)
        ? presetUri
        : current.printerUri;
    final samePrinter = targetUri == current.printerUri;
    var next = PrintSettings.fromPresetJson(
      raw,
      base: current,
    ).copyWith(printerUri: targetUri);
    // 黑白反转仅对黑白模式生效（upstream 的 isInvertible watcher）。
    if (next.isColor && next.invert) {
      next = next.copyWith(invert: false);
    }
    if (!samePrinter) {
      next = next.copyWith(
        driverOptions: const DriverOptions(),
        mediaSource: 'auto',
      );
    } else {
      if (presetUri.isNotEmpty && presetUri != targetUri) {
        // Preset driver choices belong to a printer this server does not list.
        next = next.copyWith(driverOptions: const DriverOptions());
      }
      final trays =
          c.selectedPrinterInfo?.mediaSourceSupported ?? const <String>[];
      if (next.mediaSource != 'auto' &&
          trays.isNotEmpty &&
          !trays.contains(next.mediaSource)) {
        next = next.copyWith(mediaSource: 'auto');
      }
    }
    c.updatePrintSettings(next, reloadPrinter: !samePrinter);
  }

  Future<void> _showPresetActions(
    PrintPreset preset,
    BuildContext anchorContext,
  ) async {
    final isDefault = c.defaultPreset?.id == preset.id;
    final action = await showDropdownPicker<String>(
      context: anchorContext,
      selected: null,
      options: [
        const (value: 'overwrite', label: '用当前选项覆盖', subtitle: null),
        const (value: 'rename', label: '重命名', subtitle: null),
        if (c.isAdmin)
          (
            value: 'default',
            label: isDefault ? '取消默认预置' : '设为全局默认',
            subtitle: null,
          ),
        const (value: 'delete', label: '删除', subtitle: null),
      ],
    );
    if (action == null || !mounted) return;
    switch (action) {
      case 'overwrite':
        await _overwritePreset(preset);
      case 'rename':
        await _renamePreset(preset);
      case 'default':
        await _setServerDefault(isDefault ? 0 : preset.id);
      case 'delete':
        await _deletePreset(preset);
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
          if (!c.isGuest)
            IconButton(
              tooltip: '保存当前',
              icon: const AppGlyphIcon(AppGlyphs.add),
              onPressed: _saveCurrentAsPreset,
            ),
          IconButton(
            tooltip: '关闭',
            icon: const AppGlyphIcon(Glyphs.close),
            onPressed: () => Navigator.of(context).pop(),
          ),
        ],
        body: AppContentView(
          children: [
            generateSection(
              items: [
                if (c.isGuest) ...[
                  const DecorationListItem(
                    title: Text('访客模式'),
                    subtitle: Text('访客为共享账号，暂不支持保存与套用预置'),
                  ),
                  DecorationListItem(
                    title: const Text('恢复默认设置'),
                    trailing: const AppGlyphIcon(Glyphs.chevronForward),
                    onPressed: () {
                      AppHaptics.medium();
                      c.resetPrintSettingsToDefault();
                      Navigator.of(context).pop();
                      showAppToast(
                        context,
                        '已恢复默认设置',
                        level: BannerLevel.success,
                      );
                    },
                  ),
                ] else if (c.presets.isEmpty)
                  const DecorationListItem(title: Text('暂无预置'))
                else
                  for (final preset in c.presets)
                    Builder(
                      builder: (rowContext) => DecorationListItem(
                        title: Text(preset.name),
                        subtitle: c.defaultPreset?.id == preset.id
                            ? const Text('默认')
                            : null,
                        trailing: IconButton(
                          tooltip: '管理',
                          icon: const AppGlyphIcon(AppGlyphs.sliders),
                          onPressed: () =>
                              _showPresetActions(preset, rowContext),
                        ),
                        onPressed: () {
                          AppHaptics.success();
                          _applyPreset(preset);
                          Navigator.of(context).pop();
                          showAppToast(
                            context,
                            '已应用「${preset.name}」',
                            level: BannerLevel.success,
                          );
                        },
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

class _TextPrintSheet extends StatefulWidget {
  const _TextPrintSheet({required this.controller});
  final AppController controller;

  @override
  State<_TextPrintSheet> createState() => _TextPrintSheetState();
}

class _TextPrintSheetState extends State<_TextPrintSheet> {
  final _titleCtrl = TextEditingController();
  final _contentCtrl = TextEditingController();
  bool _busy = false;

  AppController get c => widget.controller;

  @override
  void dispose() {
    _titleCtrl.dispose();
    _contentCtrl.dispose();
    super.dispose();
  }

  String _resolvedFilename() {
    final raw = _titleCtrl.text.trim();
    if (raw.isEmpty) return '快速文本.txt';
    return raw.toLowerCase().endsWith('.txt') ? raw : '$raw.txt';
  }

  Future<void> _preview() async {
    final text = _contentCtrl.text;
    if (text.trim().isEmpty) {
      showAppToast(context, '请输入打印内容', level: BannerLevel.warning);
      return;
    }
    final client = c.api;
    if (client == null) return;
    setState(() => _busy = true);
    try {
      final bytes = Uint8List.fromList(utf8.encode(text));
      final converted = await client.convertBytes(
        bytes: bytes,
        filename: _resolvedFilename(),
        orientation: c.printSettings.orientation,
        paperSize: c.printSettings.paperSize,
        allowFontFallback: c.printSettings.allowFontFallback,
        preprocess: c.printSettings.preprocess,
        preprocessTimeoutSec: c.printSettings.preprocessTimeoutSec,
      );
      if (!mounted) return;
      if (converted.preprocessStatus.isNotEmpty) {
        showPreprocessStatusToast(context, converted.preprocessStatus);
      }
      await showFilePreviewSheet(
        context: context,
        filename: converted.filename,
        bytes: converted.bytes,
        mimeType: 'application/pdf',
        apiClient: client,
        preprocess: c.printSettings.preprocess,
        preprocessTimeoutSec: c.printSettings.preprocessTimeoutSec,
        onAddToQueue: () async {
          await c.addBytesToQueue(
            converted.bytes,
            converted.filename,
            mimeType: 'application/pdf',
            source: '文本',
          );
        },
      );
    } catch (e) {
      if (mounted) showAppToast(context, '预览失败：$e', level: BannerLevel.error);
    } finally {
      client.close();
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _addToQueue() async {
    final text = _contentCtrl.text;
    if (text.trim().isEmpty) {
      showAppToast(context, '请输入打印内容', level: BannerLevel.warning);
      return;
    }
    await c.addBytesToQueue(
      Uint8List.fromList(utf8.encode(text)),
      _resolvedFilename(),
      mimeType: 'text/plain',
      source: '文本',
    );
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _printNow({bool allowFontFallback = false}) async {
    final text = _contentCtrl.text;
    if (text.trim().isEmpty) {
      showAppToast(context, '请输入打印内容', level: BannerLevel.warning);
      return;
    }
    if (c.printSettings.printerUri.isEmpty) {
      showAppToast(context, '请先选择打印机', level: BannerLevel.warning);
      return;
    }
    final client = c.api;
    if (client == null) return;
    setState(() => _busy = true);
    try {
      final filename = _resolvedFilename();
      final res = await client.printBytes(
        bytes: Uint8List.fromList(utf8.encode(text)),
        filename: filename,
        settings: allowFontFallback
            ? c.printSettings.copyWith(allowFontFallback: true)
            : c.printSettings,
      );
      AppHaptics.success();
      c.trackSubmittedJob(jobId: res.jobId, filename: filename);
      if (mounted) {
        showAppToast(
          context,
          '已提交 $filename（${res.pages} 页）',
          level: BannerLevel.success,
        );
        if (res.preprocessStatus.isNotEmpty) {
          showPreprocessStatusToast(context, res.preprocessStatus);
        }
        Navigator.of(context).pop();
      }
    } on MissingFontsException catch (mf) {
      if (!mounted) return;
      final force = await showMissingFontsDialog(
        context: context,
        missingFonts: mf.missingFonts,
      );
      if (force && mounted) {
        client.close();
        setState(() => _busy = false);
        await _printNow(allowFontFallback: true);
        return;
      }
    } catch (e) {
      AppHaptics.error();
      if (mounted) showAppToast(context, '打印失败：$e', level: BannerLevel.error);
    } finally {
      client.close();
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AppPageScaffold(
      title: '文本打印',
      loading: _busy,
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
            items: [
              AppInputListItem(
                label: '标题',
                controller: _titleCtrl,
                hintText: '可选',
                textInputAction: TextInputAction.next,
              ),
              AppInputListItem(
                label: '内容',
                controller: _contentCtrl,
                hintText: '输入或粘贴要打印的文本',
                maxLines: 8,
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.only(top: 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 10,
              children: [
                Row(
                  spacing: 10,
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: _busy ? null : _preview,
                        child: const Text('预览'),
                      ),
                    ),
                    Expanded(
                      child: OutlinedButton(
                        onPressed: _busy ? null : _addToQueue,
                        child: const Text('加入队列'),
                      ),
                    ),
                  ],
                ),
                FilledButton(
                  onPressed: _busy ? null : _printNow,
                  child: const Text('立即打印'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _IdCardComposeSheet extends StatefulWidget {
  const _IdCardComposeSheet({required this.controller});
  final AppController controller;

  @override
  State<_IdCardComposeSheet> createState() => _IdCardComposeSheetState();
}

class _IdCardComposeSheetState extends State<_IdCardComposeSheet> {
  NativeFileInfo? _front;
  NativeFileInfo? _back;
  String _paper = 'A4';
  bool _busy = false;

  AppController get c => widget.controller;

  Future<void> _pickSide(bool isFront, BuildContext anchorContext) async {
    final source = await showDropdownPicker<String>(
      context: anchorContext,
      selected: null,
      options: [
        const (value: 'file', label: '从文件选择', subtitle: null),
        if (!Platform.isWindows)
          const (value: 'camera', label: '拍照', subtitle: null),
        if (c.queue.any((e) => e.isImage))
          const (value: 'queue', label: '从打印队列选择', subtitle: null),
      ],
    );
    if (source == null || !mounted) return;
    NativeFileInfo? picked;
    if (source == 'file') {
      final list = await NativeBridge.instance.pickFiles(
        allowMultiple: false,
        mimeTypes: const ['image/*'],
      );
      if (list.isNotEmpty) picked = list.first;
    } else if (source == 'camera') {
      picked = await NativeBridge.instance.capturePhoto();
    } else if (source == 'queue') {
      if (!anchorContext.mounted) return;
      final imgs = c.queue.where((e) => e.isImage).toList();
      final qItem = await showDropdownPicker<QueuedFileItem>(
        context: anchorContext,
        selected: null,
        options: [
          for (final q in imgs) (value: q, label: q.filename, subtitle: null),
        ],
      );
      if (qItem != null) {
        picked = NativeFileInfo(
          path: qItem.path,
          filename: qItem.filename,
          mimeType: qItem.mimeType,
          sizeBytes: qItem.sizeBytes,
        );
      }
    }
    if (picked != null && mounted) {
      setState(() {
        if (isFront) {
          _front = picked;
        } else {
          _back = picked;
        }
      });
    }
  }

  Future<void> _compose() async {
    final files = [
      if (_front != null)
        (file: File(_front!.path), filename: _front!.filename),
      if (_back != null) (file: File(_back!.path), filename: _back!.filename),
    ];
    if (files.isEmpty) {
      showAppToast(context, '请至少选择一面证件照', level: BannerLevel.warning);
      return;
    }
    final client = c.api;
    if (client == null) return;
    setState(() => _busy = true);
    try {
      final res = await client.compose(
        mode: 'id_card',
        files: files,
        paper: _paper,
      );
      if (!mounted) return;
      AppHaptics.success();
      await showFilePreviewSheet(
        context: context,
        filename: res.filename,
        bytes: res.bytes,
        mimeType: 'application/pdf',
        apiClient: client,
        preprocess: c.printSettings.preprocess,
        preprocessTimeoutSec: c.printSettings.preprocessTimeoutSec,
        onAddToQueue: () async {
          await c.addBytesToQueue(
            res.bytes,
            res.filename,
            mimeType: 'application/pdf',
            source: '证件拼版',
          );
        },
      );
    } catch (e) {
      AppHaptics.error();
      if (mounted) showAppToast(context, '拼版失败：$e', level: BannerLevel.error);
    } finally {
      client.close();
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _sideLeading(NativeFileInfo? file) {
    if (file != null && File(file.path).existsSync()) {
      return ClipRSuperellipse(
        borderRadius: AppRadius.all(AppCorner.sm),
        child: SizedBox.square(
          dimension: 40,
          child: Image.file(
            File(file.path),
            fit: BoxFit.cover,
            cacheWidth: 120,
          ),
        ),
      );
    }
    return const AppGlyphBadge(glyph: AppGlyphs.image, tone: GlyphTone.data);
  }

  @override
  Widget build(BuildContext context) {
    return AppPageScaffold(
      title: '证件拼版',
      loading: _busy,
      actions: [
        IconButton(
          tooltip: '关闭',
          icon: const AppGlyphIcon(Glyphs.close),
          onPressed: () => Navigator.of(context).pop(),
        ),
      ],
      body: AppContentView(
        children: [
          Padding(
            padding: const EdgeInsets.only(
              bottom: segmentedControlOverhangY + 8,
            ),
            child: SegmentedControl<String>(
              value: _paper,
              segments: const [('A4', 'A4 纸'), ('A5', 'A5 纸')],
              onChanged: (v) {
                AppHaptics.selection();
                setState(() => _paper = v);
              },
            ),
          ),
          generateSection(
            title: '证件图片',
            items: [
              Builder(
                builder: (rowContext) => DecorationListItem(
                  leading: _sideLeading(_front),
                  title: const Text('正面'),
                  subtitle: Text(_front?.filename ?? '未选择'),
                  trailing: _front != null
                      ? IconButton(
                          tooltip: '清除',
                          icon: const AppGlyphIcon(Glyphs.close),
                          onPressed: () => setState(() => _front = null),
                        )
                      : const AppGlyphIcon(Glyphs.chevronForward),
                  onPressed: () => _pickSide(true, rowContext),
                ),
              ),
              Builder(
                builder: (rowContext) => DecorationListItem(
                  leading: _sideLeading(_back),
                  title: const Text('反面'),
                  subtitle: Text(_back?.filename ?? '未选择'),
                  trailing: _back != null
                      ? IconButton(
                          tooltip: '清除',
                          icon: const AppGlyphIcon(Glyphs.close),
                          onPressed: () => setState(() => _back = null),
                        )
                      : const AppGlyphIcon(Glyphs.chevronForward),
                  onPressed: () => _pickSide(false, rowContext),
                ),
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.only(top: 16),
            child: FilledButton(
              onPressed: _busy || (_front == null && _back == null)
                  ? null
                  : _compose,
              child: const Text('生成排版 PDF'),
            ),
          ),
        ],
      ),
    );
  }
}

class _InvoiceComposeSheet extends StatefulWidget {
  const _InvoiceComposeSheet({required this.controller});
  final AppController controller;

  @override
  State<_InvoiceComposeSheet> createState() => _InvoiceComposeSheetState();
}

class _InvoiceComposeSheetState extends State<_InvoiceComposeSheet> {
  final List<({File file, String filename})> _files = [];
  bool _busy = false;

  AppController get c => widget.controller;

  @override
  void initState() {
    super.initState();
    for (final q in c.queue) {
      if (q.isPdf || q.isImage) {
        _files.add((file: File(q.path), filename: q.filename));
      }
    }
  }

  Future<void> _addFiles() async {
    final picked = await NativeBridge.instance.pickFiles(allowMultiple: true);
    if (picked.isNotEmpty && mounted) {
      setState(() {
        for (final f in picked) {
          _files.add((file: File(f.path), filename: f.filename));
        }
      });
    }
  }

  Future<void> _compose() async {
    if (_files.isEmpty) {
      showAppToast(context, '请先添加发票文件', level: BannerLevel.warning);
      return;
    }
    final client = c.api;
    if (client == null) return;
    setState(() => _busy = true);
    try {
      final res = await client.compose(mode: 'invoice', files: _files);
      if (!mounted) return;
      AppHaptics.success();
      await showFilePreviewSheet(
        context: context,
        filename: res.filename,
        bytes: res.bytes,
        mimeType: 'application/pdf',
        apiClient: client,
        preprocess: c.printSettings.preprocess,
        preprocessTimeoutSec: c.printSettings.preprocessTimeoutSec,
        onAddToQueue: () async {
          await c.addBytesToQueue(
            res.bytes,
            res.filename,
            mimeType: 'application/pdf',
            source: '发票拼版',
          );
        },
      );
    } catch (e) {
      AppHaptics.error();
      if (mounted) showAppToast(context, '拼版失败：$e', level: BannerLevel.error);
    } finally {
      client.close();
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AppPageScaffold(
      title: '发票拼版',
      loading: _busy,
      actions: [
        IconButton(
          tooltip: '添加文件',
          icon: const AppGlyphIcon(AppGlyphs.add),
          onPressed: _addFiles,
        ),
        IconButton(
          tooltip: '关闭',
          icon: const AppGlyphIcon(Glyphs.close),
          onPressed: () => Navigator.of(context).pop(),
        ),
      ],
      body: AppContentView(
        children: [
          generateSection(
            title: '已选发票 (${_files.length})',
            items: [
              if (_files.isEmpty)
                DecorationListItem(
                  title: const Text('添加发票 PDF 或图片'),
                  trailing: const AppGlyphIcon(Glyphs.chevronForward),
                  onPressed: _addFiles,
                )
              else
                for (var i = 0; i < _files.length; i++)
                  DecorationListItem(
                    leading: const AppGlyphBadge(
                      glyph: AppGlyphs.document,
                      tone: GlyphTone.system,
                    ),
                    title: Text(
                      _files[i].filename,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    trailing: IconButton(
                      tooltip: '移除',
                      icon: const AppGlyphIcon(Glyphs.close),
                      onPressed: () => setState(() => _files.removeAt(i)),
                    ),
                  ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.only(top: 16),
            child: FilledButton(
              onPressed: _busy || _files.isEmpty ? null : _compose,
              child: const Text('生成二合一 PDF'),
            ),
          ),
        ],
      ),
    );
  }
}
