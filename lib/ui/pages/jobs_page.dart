import 'dart:async';
import 'dart:io';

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

enum _JobsTab { active, records, scheduled }

typedef _PickerOption = ({String value, String label, String? subtitle});

const _staticPaperSizes = <(String, String)>[
  ('A4', 'A4'),
  ('A5', 'A5'),
  ('A3', 'A3'),
  ('A2', 'A2'),
  ('Letter', 'Letter'),
  ('Legal', 'Legal'),
  ('5inch', '5 寸照片'),
  ('6inch', '6 寸照片'),
  ('7inch', '7 寸照片'),
  ('8inch', '8 寸照片'),
  ('10inch', '10 寸照片'),
];

const _staticPaperTypes = <(String, String)>[
  ('plain', '普通纸'),
  ('photo', '相纸'),
  ('glossy', '高光相纸'),
  ('matte', '哑光相纸'),
  ('auto', '自动'),
];

const _scalingOptions = <_PickerOption>[
  (value: 'auto', label: '自动', subtitle: null),
  (value: 'auto-fit', label: '自动适应', subtitle: null),
  (value: 'fit', label: '适应页面', subtitle: null),
  (value: 'fill', label: '铺满裁剪', subtitle: null),
  (value: 'none', label: '原始尺寸', subtitle: null),
  (value: 'custom', label: '自定义比例', subtitle: null),
];

// ── Small formatting / parsing helpers ──────────────────────────────────────

bool _isPhotoFilename(String name) =>
    RegExp(r'\.(jpe?g|png|gif)$', caseSensitive: false).hasMatch(name.trim());

String _orDash(String value) => value.trim().isEmpty ? '—' : value;

String _two(int n) => n.toString().padLeft(2, '0');

String _formatLocalDateTime(DateTime dt) =>
    '${dt.year.toString().padLeft(4, '0')}-${_two(dt.month)}-${_two(dt.day)} '
    '${_two(dt.hour)}:${_two(dt.minute)}';

String _defaultRunAtLocal() {
  final tomorrow = DateTime.now().add(const Duration(days: 1));
  return _formatLocalDateTime(
    DateTime(tomorrow.year, tomorrow.month, tomorrow.day, 9),
  );
}

String _defaultStartDate() {
  final tomorrow = DateTime.now().add(const Duration(days: 1));
  return '${tomorrow.year.toString().padLeft(4, '0')}-'
      '${_two(tomorrow.month)}-${_two(tomorrow.day)}';
}

/// Accepts `YYYY-MM-DD`, `YYYY/M/D`, `YYYY.M.D` and returns a normalized
/// `YYYY-MM-DD` string, or null when the input is empty or invalid.
String? _normalizeDateInput(String raw) {
  final text = raw
      .trim()
      .replaceAll('/', '-')
      .replaceAll('.', '-')
      .replaceAll('年', '-')
      .replaceAll('月', '-')
      .replaceAll('日', '');
  if (text.isEmpty) return null;
  final match = RegExp(r'^(\d{4})-(\d{1,2})-(\d{1,2})$').firstMatch(text);
  if (match == null) return null;
  final y = int.parse(match.group(1)!);
  final m = int.parse(match.group(2)!);
  final d = int.parse(match.group(3)!);
  if (m < 1 || m > 12 || d < 1 || d > 31) return null;
  final dt = DateTime(y, m, d);
  if (dt.year != y || dt.month != m || dt.day != d) return null;
  return '${y.toString().padLeft(4, '0')}-${_two(m)}-${_two(d)}';
}

String? _normalizeScheduleTime(String raw) {
  final match = RegExp(r'^(\d{1,2}):(\d{2})$').firstMatch(raw.trim());
  if (match == null) return null;
  final h = int.parse(match.group(1)!);
  final mi = int.parse(match.group(2)!);
  if (h < 0 || h > 23 || mi < 0 || mi > 59) return null;
  return '${_two(h)}:${_two(mi)}';
}

/// Accepts `YYYY-MM-DD HH:MM` (also tolerates `/`, `.`, `T` and single-digit
/// fields) and returns a normalized local datetime string, or null.
String? _normalizeRunAtLocal(String raw) {
  final text = raw
      .trim()
      .replaceAll('/', '-')
      .replaceAll('.', '-')
      .replaceAll('T', ' ')
      .replaceAll(RegExp(r'\s+'), ' ');
  final match = RegExp(
    r'^(\d{4})-(\d{1,2})-(\d{1,2}) (\d{1,2}):(\d{2})$',
  ).firstMatch(text);
  if (match == null) return null;
  final y = int.parse(match.group(1)!);
  final mo = int.parse(match.group(2)!);
  final d = int.parse(match.group(3)!);
  final h = int.parse(match.group(4)!);
  final mi = int.parse(match.group(5)!);
  if (h < 0 || h > 23 || mi < 0 || mi > 59) return null;
  final dt = DateTime(y, mo, d, h, mi);
  if (dt.year != y || dt.month != mo || dt.day != d) return null;
  return _formatLocalDateTime(dt);
}

DateTime? _parseLocalRunAt(String normalized) {
  final match = RegExp(
    r'^(\d{4})-(\d{2})-(\d{2}) (\d{2}):(\d{2})$',
  ).firstMatch(normalized);
  if (match == null) return null;
  return DateTime(
    int.parse(match.group(1)!),
    int.parse(match.group(2)!),
    int.parse(match.group(3)!),
    int.parse(match.group(4)!),
    int.parse(match.group(5)!),
  );
}

/// Converts a local [DateTime] into a UTC RFC3339 string (no milliseconds) for
/// the server's `run_at` field.
String _utcIsoFromLocal(DateTime local) {
  final utc = local.toUtc();
  return '${utc.year.toString().padLeft(4, '0')}-${_two(utc.month)}-'
      '${_two(utc.day)}T${_two(utc.hour)}:${_two(utc.minute)}:'
      '${_two(utc.second)}Z';
}

String _runAtToLocalInput(String iso) {
  if (iso.trim().isEmpty) return _defaultRunAtLocal();
  final dt = DateTime.tryParse(iso)?.toLocal();
  if (dt == null) return _defaultRunAtLocal();
  return _formatLocalDateTime(dt);
}

String _shortPrinter(String uri) {
  if (uri.trim().isEmpty) return '—';
  final index = uri.lastIndexOf('/');
  return index >= 0 && index < uri.length - 1 ? uri.substring(index + 1) : uri;
}

String _resolvePrinterName(List<Printer> printers, String uri) {
  if (uri.trim().isEmpty) return '—';
  for (final p in printers) {
    if (p.uri == uri) return p.displayName;
  }
  return _shortPrinter(uri);
}

String _printerLabel(List<Printer> printers, String uri) {
  if (uri.trim().isEmpty) return '未选择';
  for (final p in printers) {
    if (p.uri == uri) return p.displayName;
  }
  return _shortPrinter(uri);
}

String _paperSizeLabel(String size) {
  if (size.startsWith('custom:')) {
    final dims = size.substring('custom:'.length).replaceAll('x', ' × ');
    return '自定义 $dims mm';
  }
  for (final entry in _staticPaperSizes) {
    if (entry.$1 == size) return entry.$2;
  }
  return size.isEmpty ? '—' : size;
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
  _ => type.isEmpty ? '—' : type,
};

String _scalingLabel(String scaling) => switch (scaling) {
  'auto' => '自动',
  'auto-fit' => '自动适应',
  'fit' => '适应页面',
  'fill' => '铺满裁剪',
  'none' => '原始尺寸',
  'custom' => '自定义比例',
  _ => scaling.isEmpty ? '—' : scaling,
};

String _orientationLabel(String orientation) => switch (orientation) {
  'portrait' => '纵向',
  'landscape' => '横向',
  'auto' => '自动',
  _ => orientation.isEmpty ? '—' : orientation,
};

String _sidesLabel(String sides) => switch (sides) {
  'two-sided-long-edge' => '长边翻转',
  'two-sided-short-edge' => '短边翻转',
  'one-sided' => '单面',
  _ => sides.isEmpty ? '单面' : sides,
};

String _pageSetLabel(String pageSet) => switch (pageSet) {
  'odd' => '仅奇数页',
  'even' => '仅偶数页',
  'even-reverse' => '偶数页倒序',
  'all' => '全部',
  _ => pageSet.isEmpty ? '全部' : pageSet,
};

String _numberUpLayoutLabel(String layout) => switch (layout) {
  'lrtb' => '从左到右',
  'rltb' => '从右到左',
  'tblr' => '从上到下',
  'tbrl' => '从上到下（右起）',
  _ => layout.isEmpty ? '从左到右' : layout,
};

String _weekdayName(int weekday) => switch (((weekday % 7) + 7) % 7) {
  0 => '周日',
  1 => '周一',
  2 => '周二',
  3 => '周三',
  4 => '周四',
  5 => '周五',
  _ => '周六',
};

String _scheduleTypeLabel(String type) => switch (type) {
  'daily' => '每天',
  'weekly' => '每周',
  'monthly' => '每月',
  'once' => '单次',
  _ => type,
};

String _scheduleLabel(ScheduledPrint task) {
  final time = task.scheduleTime.isEmpty ? '--:--' : task.scheduleTime;
  return switch (task.scheduleType) {
    'once' => '单次',
    'daily' => '每天 $time',
    'weekly' => '每${_weekdayName(task.scheduleWeekday)} $time',
    'monthly' => '每月 ${task.scheduleDay} 日 $time',
    _ => task.scheduleType.isEmpty ? '计划' : task.scheduleType,
  };
}

String _recordStatusLabel(String status) => switch (status) {
  'printed' => '已完成',
  'failed' => '失败',
  'queued' => '排队中',
  'running' => '打印中',
  'canceled' || 'cancelled' => '已取消',
  _ => status.isEmpty ? '未知' : status,
};

StatusTone _recordStatusTone(String status) => switch (status) {
  'printed' => StatusTone.success,
  'failed' => StatusTone.error,
  'queued' || 'running' => StatusTone.accent,
  'canceled' || 'cancelled' => StatusTone.warning,
  _ => StatusTone.neutral,
};

String _lastStatusLabel(String status) => switch (status) {
  'running' => '等待确认',
  'printed' => '上次已提交',
  'failed' => '上次失败',
  'skipped' => '已跳过',
  _ => status,
};

StatusTone _lastStatusTone(String status) => switch (status) {
  'printed' => StatusTone.success,
  'running' => StatusTone.warning,
  'failed' => StatusTone.error,
  'skipped' => StatusTone.warning,
  _ => StatusTone.neutral,
};

String _runStatusLabel(String status) => switch (status) {
  'printed' => '已提交',
  'running' => '等待确认',
  'skipped' => '已跳过',
  'failed' => '失败',
  _ => status.isEmpty ? '未知' : status,
};

StatusTone _runStatusTone(String status) => switch (status) {
  'printed' => StatusTone.success,
  'running' => StatusTone.warning,
  'failed' => StatusTone.error,
  'skipped' => StatusTone.warning,
  _ => StatusTone.neutral,
};

String _choiceKey(PrinterChoice choice) =>
    '${choice.attribute}:${choice.value}';

String _driverOptionsLabel(DriverOptions options) {
  final parts = <String>[];
  if (options.pageSize != null) parts.add('纸张 ${options.pageSize!.label}');
  if (options.mediaType != null) parts.add('介质 ${options.mediaType!.label}');
  if (options.quality != null) parts.add('质量 ${options.quality!.label}');
  return parts.isEmpty ? '—' : parts.join(' · ');
}

/// Builds editable [PrintSettings] pre-filled from a print record.
PrintSettings _settingsFromRecord(
  PrintRecord rec, {
  String fallbackPrinterUri = '',
}) {
  final isPhoto = rec.photoSources.isNotEmpty || _isPhotoFilename(rec.filename);
  final rawScaling = rec.printScaling.trim();
  final numericScaling = int.tryParse(rawScaling);
  final isCustomScaling = numericScaling != null;
  final printer = rec.printerUri.isNotEmpty
      ? rec.printerUri
      : fallbackPrinterUri;
  return PrintSettings(
    printerUri: printer,
    isColor: rec.isColor,
    sides: rec.sides.isNotEmpty
        ? rec.sides
        : (rec.isDuplex ? 'two-sided-long-edge' : 'one-sided'),
    copies: rec.copies < 1 ? 1 : rec.copies,
    orientation: rec.orientation.isNotEmpty
        ? rec.orientation
        : (isPhoto ? 'portrait' : 'auto'),
    paperSize: rec.paperSize.isNotEmpty ? rec.paperSize : 'A4',
    paperType: rec.paperType.isNotEmpty ? rec.paperType : 'plain',
    mediaSource: rec.mediaSource.isNotEmpty ? rec.mediaSource : 'auto',
    printScaling: isCustomScaling
        ? 'custom'
        : (rawScaling.isNotEmpty ? rawScaling : 'auto'),
    scalePercent: isCustomScaling ? numericScaling.clamp(10, 400).toInt() : 100,
    pageRange: rec.pageRange,
    pageSet: rec.pageSet.isNotEmpty ? rec.pageSet : 'all',
    mirror: rec.mirror,
    photoDateWatermark: rec.photoDateWatermark,
    watermarkText: rec.watermarkText,
    numberUp: rec.numberUp < 1 ? 1 : rec.numberUp,
    numberUpLayout: rec.numberUpLayout.isNotEmpty ? rec.numberUpLayout : 'lrtb',
    pageBorder: rec.pageBorder.isNotEmpty ? rec.pageBorder : 'none',
    invert: rec.invert,
    compressImages: rec.compressImages,
    imagesPerPage: rec.imagesPerPage < 1 ? 1 : rec.imagesPerPage,
    driverOptions: rec.driverOptions,
  );
}

// ── Jobs page ───────────────────────────────────────────────────────────────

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

  final TextEditingController _startDateCtrl = TextEditingController();
  final TextEditingController _endDateCtrl = TextEditingController();
  final TextEditingController _usernameCtrl = TextEditingController();
  String? _filterStartDate;
  String? _filterEndDate;
  String? _filterUsername;

  final Set<int> _runningTaskIds = {};
  final Map<int, DateTime> _runPollStartedAt = {};
  Timer? _scheduledPollTimer;
  bool _scheduledPollInFlight = false;

  AppController get c => widget.controller;

  @override
  void initState() {
    super.initState();
    Future.microtask(_refreshCurrentTab);
  }

  @override
  void dispose() {
    _scheduledPollTimer?.cancel();
    _startDateCtrl.dispose();
    _endDateCtrl.dispose();
    _usernameCtrl.dispose();
    super.dispose();
  }

  bool get _hasRecordFilters =>
      _filterStartDate != null ||
      _filterEndDate != null ||
      (_filterUsername?.isNotEmpty ?? false);

  Future<void> _refreshCurrentTab() async {
    if (c.activeServer == null || !mounted) return;
    setState(() => _busy = true);
    try {
      switch (_tab) {
        case _JobsTab.active:
          await c.refreshCupsJobs();
        case _JobsTab.records:
          await _refreshRecordsOnly();
        case _JobsTab.scheduled:
          await c.refreshScheduledPrints();
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _refreshRecordsOnly() {
    return c.refreshPrintRecords(
      startDate: _filterStartDate,
      endDate: _filterEndDate,
      adminAll: c.isAdmin && _adminAllRecords,
      username: c.isAdmin && _adminAllRecords ? _filterUsername : null,
    );
  }

  Future<void> _applyRecordFilters() async {
    final startRaw = _startDateCtrl.text.trim();
    final endRaw = _endDateCtrl.text.trim();
    final start = _normalizeDateInput(startRaw);
    final end = _normalizeDateInput(endRaw);
    if (startRaw.isNotEmpty && start == null) {
      showAppToast(
        context,
        '开始日期格式无效，应为 YYYY-MM-DD',
        level: BannerLevel.warning,
      );
      return;
    }
    if (endRaw.isNotEmpty && end == null) {
      showAppToast(
        context,
        '结束日期格式无效，应为 YYYY-MM-DD',
        level: BannerLevel.warning,
      );
      return;
    }
    if (start != null && end != null && start.compareTo(end) > 0) {
      showAppToast(context, '开始日期不能晚于结束日期', level: BannerLevel.warning);
      return;
    }
    AppHaptics.selection();
    setState(() {
      _startDateCtrl.text = start ?? '';
      _endDateCtrl.text = end ?? '';
      _filterStartDate = start;
      _filterEndDate = end;
      final username = _usernameCtrl.text.trim();
      _filterUsername = username.isEmpty ? null : username;
    });
    await _refreshCurrentTab();
  }

  Future<void> _clearRecordFilters() async {
    AppHaptics.selection();
    setState(() {
      _startDateCtrl.clear();
      _endDateCtrl.clear();
      _usernameCtrl.clear();
      _filterStartDate = null;
      _filterEndDate = null;
      _filterUsername = null;
    });
    await _refreshCurrentTab();
  }

  // ── Print record actions ──────────────────────────────────────────────────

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
        onAddToQueueData: (bytes, filename, mimeType) async {
          await c.addBytesToQueue(
            bytes,
            filename,
            mimeType: mimeType,
            source: '历史',
          );
        },
      );
    } catch (e) {
      if (mounted) {
        showAppToast(context, '下载失败：$e', level: BannerLevel.error);
      }
    } finally {
      client.close();
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _downloadRecordSource(PrintRecord rec, int index) async {
    final client = c.api;
    if (client == null) return;
    setState(() => _busy = true);
    try {
      final source = index >= 0 && index < rec.photoSources.length
          ? rec.photoSources[index]
          : null;
      final fallback = source != null && source.filename.isNotEmpty
          ? source.filename
          : rec.filename;
      final dl = await client.downloadPrintRecordFile(
        rec.id,
        fallbackFilename: fallback,
        sourceIndex: index,
      );
      final saved = await NativeBridge.instance.saveFileToDownloads(
        filename: dl.filename,
        bytes: dl.bytes,
        mimeType: dl.contentType,
      );
      if (!mounted) return;
      if (saved != null) {
        AppHaptics.success();
        showAppToast(context, '已保存：${dl.filename}', level: BannerLevel.success);
      } else {
        AppHaptics.error();
        showAppToast(context, '保存失败', level: BannerLevel.error);
      }
    } catch (e) {
      AppHaptics.error();
      if (mounted) {
        showAppToast(context, '下载失败：$e', level: BannerLevel.error);
      }
    } finally {
      client.close();
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openRecordDetails(PrintRecord rec) async {
    AppHaptics.light();
    await showSheet<void>(
      context: context,
      props: const SheetProps(detents: [0.85, 0.96]),
      builder: (ctx) => _RecordDetailSheet(controller: c, record: rec),
    );
  }

  /// Quick reprint: keeps the record's original settings and only asks for
  /// confirmation.
  Future<void> _reprintRecord(PrintRecord rec) async {
    final ok = await showConfirmDialog(
      context: context,
      title: '快速重打',
      message: '确定沿用记录中的原始设置重新打印「${rec.filename}」吗？',
      confirmLabel: '打印',
    );
    if (!ok || !mounted) return;
    final client = c.api;
    if (client == null) return;
    final settings = _settingsFromRecord(
      rec,
      fallbackPrinterUri: c.printSettings.printerUri,
    );
    if (settings.printerUri.isEmpty) {
      showAppToast(context, '请先选择打印机', level: BannerLevel.warning);
      return;
    }
    setState(() => _busy = true);
    try {
      final res = await client.reprintRecord(rec.id, settings: settings);
      AppHaptics.success();
      c.trackSubmittedJob(jobId: res.jobId, filename: rec.filename);
      if (mounted) {
        showAppToast(
          context,
          '已提交（${res.pages} 页）',
          level: BannerLevel.success,
        );
      }
      await _refreshRecordsOnly();
    } catch (e) {
      AppHaptics.error();
      if (mounted) {
        showAppToast(context, '打印失败：$e', level: BannerLevel.error);
      }
    } finally {
      client.close();
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openReprintSheet(PrintRecord rec) async {
    AppHaptics.light();
    final submitted = await showSheet<bool>(
      context: context,
      props: const SheetProps(detents: [0.9, 0.97]),
      builder: (ctx) => _ReprintSheet(controller: c, record: rec),
    );
    if (submitted == true && mounted) {
      await _refreshRecordsOnly();
    }
  }

  Future<void> _showRecordActions(
    PrintRecord rec,
    BuildContext anchorContext,
  ) async {
    final options = <_PickerOption>[
      (value: 'reprint', label: '重新打印…', subtitle: '可调整打印机、份数与纸张设置'),
      (value: 'quick_reprint', label: '快速重打', subtitle: '沿用记录中的原始设置'),
      (value: 'preview', label: '预览原文件', subtitle: null),
      if (rec.hasRenderedPdf)
        (value: 'rendered', label: '预览排版 PDF', subtitle: null),
      for (var i = 0; i < rec.photoSources.length; i++)
        (
          value: 'source:$i',
          label: '下载原图 ${i + 1}',
          subtitle: rec.photoSources[i].filename.isEmpty
              ? null
              : rec.photoSources[i].filename,
        ),
      (value: 'details', label: '查看详情', subtitle: null),
    ];
    final action = await showDropdownPicker<String>(
      context: anchorContext,
      selected: null,
      options: options,
    );
    if (action == null || !mounted) return;
    if (action == 'reprint') {
      await _openReprintSheet(rec);
    } else if (action == 'quick_reprint') {
      await _reprintRecord(rec);
    } else if (action == 'preview') {
      await _openRecordFile(rec);
    } else if (action == 'rendered') {
      await _openRecordFile(rec, rendered: true);
    } else if (action == 'details') {
      await _openRecordDetails(rec);
    } else if (action.startsWith('source:')) {
      final index = int.tryParse(action.substring('source:'.length));
      if (index != null) await _downloadRecordSource(rec, index);
    }
  }

  // ── Scheduled actions ─────────────────────────────────────────────────────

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
        onAddToQueueData: (bytes, filename, mimeType) async {
          await c.addBytesToQueue(
            bytes,
            filename,
            mimeType: mimeType,
            source: '壁纸',
          );
        },
      );
    } catch (e) {
      if (mounted) {
        showAppToast(context, '加载失败：$e', level: BannerLevel.error);
      }
    } finally {
      client.close();
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openScheduledTaskSheet({ScheduledPrint? editing}) async {
    AppHaptics.light();
    final saved = await showSheet<bool>(
      context: context,
      props: const SheetProps(detents: [0.9, 0.97]),
      builder: (ctx) => _ScheduledTaskSheet(controller: c, editing: editing),
    );
    if (saved == true && mounted) {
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
        showAppToast(context, '更新失败：$e', level: BannerLevel.error);
      }
    } finally {
      client.close();
      if (mounted) setState(() => _busy = false);
    }
  }

  ScheduledPrint? _findScheduled(int id) {
    for (final task in c.scheduledPrints) {
      if (task.id == id) return task;
    }
    return null;
  }

  void _ensureScheduledPollTimer() {
    if (_scheduledPollTimer != null) return;
    _scheduledPollTimer = Timer.periodic(const Duration(seconds: 2), (_) {
      _pollRunningScheduledTasks();
    });
  }

  void _stopScheduledPollTimer() {
    _scheduledPollTimer?.cancel();
    _scheduledPollTimer = null;
  }

  void _finishRunPoll(int id) {
    _runPollStartedAt.remove(id);
    if (!_runningTaskIds.contains(id)) return;
    if (mounted) {
      setState(() => _runningTaskIds.remove(id));
    } else {
      _runningTaskIds.remove(id);
    }
    if (_runningTaskIds.isEmpty) _stopScheduledPollTimer();
  }

  Future<void> _pollRunningScheduledTasks() async {
    if (_runningTaskIds.isEmpty) {
      _stopScheduledPollTimer();
      return;
    }
    if (_scheduledPollInFlight) return;
    _scheduledPollInFlight = true;
    try {
      await c.refreshScheduledPrints();
      if (!mounted) return;
      final now = DateTime.now();
      final finished = <int>[];
      for (final id in _runningTaskIds.toList()) {
        final latest = _findScheduled(id);
        final startedAt = _runPollStartedAt[id];
        final timedOut =
            startedAt != null &&
            now.difference(startedAt) > const Duration(minutes: 3);
        if (latest == null || !latest.running || timedOut) {
          finished.add(id);
        }
      }
      if (finished.isNotEmpty) {
        for (final id in finished) {
          _runPollStartedAt.remove(id);
        }
        if (mounted) {
          setState(() {
            for (final id in finished) {
              _runningTaskIds.remove(id);
            }
          });
        } else {
          _runningTaskIds.removeAll(finished);
        }
        if (_runningTaskIds.isEmpty) _stopScheduledPollTimer();
      }
    } finally {
      _scheduledPollInFlight = false;
    }
  }

  Future<void> _runScheduledNow(ScheduledPrint task) async {
    if (_runningTaskIds.contains(task.id)) return;
    final client = c.api;
    if (client == null) return;
    setState(() {
      _runningTaskIds.add(task.id);
      _runPollStartedAt[task.id] = DateTime.now();
    });
    try {
      await client.runScheduledPrintNow(task.id);
      AppHaptics.success();
      if (mounted) {
        showAppToast(
          context,
          task.files.isNotEmpty ? '已提交下一批照片' : '已执行「${task.name}」',
          level: BannerLevel.success,
        );
      }
      await c.refreshScheduledPrints();
      if (!mounted) return;
      final latest = _findScheduled(task.id);
      if (latest == null || !latest.running) {
        _finishRunPoll(task.id);
      } else {
        _ensureScheduledPollTimer();
      }
    } catch (e) {
      AppHaptics.error();
      if (mounted) {
        showAppToast(context, '执行失败：$e', level: BannerLevel.error);
      }
      _finishRunPoll(task.id);
    } finally {
      client.close();
    }
  }

  Future<void> _deleteScheduled(ScheduledPrint task) async {
    final ok = await showConfirmDialog(
      context: context,
      title: '删除定时任务',
      message: task.source == 'bing'
          ? '确定删除每日壁纸任务「${task.name}」吗？'
          : '确定删除「${task.name}」吗？源文件也会被永久删除。',
      confirmLabel: '删除',
      destructive: true,
    );
    if (!ok || !mounted) return;
    final client = c.api;
    if (client == null) return;
    setState(() => _busy = true);
    try {
      await client.deleteScheduledPrint(task.id);
      _ScheduledThumbnailCache.invalidate(task.id);
      _finishRunPoll(task.id);
      AppHaptics.success();
      await c.refreshScheduledPrints();
    } catch (e) {
      if (mounted) {
        showAppToast(context, '删除失败：$e', level: BannerLevel.error);
      }
    } finally {
      client.close();
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _showTaskActions(
    ScheduledPrint task,
    BuildContext anchorContext,
  ) async {
    final busy = task.running || _runningTaskIds.contains(task.id);
    final canRun = !busy && !(task.completed && task.source != 'bing');
    final options = <_PickerOption>[
      if (canRun)
        (
          value: 'run',
          label: task.files.isNotEmpty ? '打印下一批' : '立即执行',
          subtitle: null,
        ),
      if (!busy) (value: 'edit', label: '编辑', subtitle: null),
      if (!busy && !task.completed)
        (value: 'toggle', label: task.enabled ? '暂停' : '恢复', subtitle: null),
      if (!busy) (value: 'delete', label: '删除', subtitle: null),
    ];
    if (options.isEmpty) {
      showAppToast(context, '任务正在执行，请稍候', level: BannerLevel.info);
      return;
    }
    final action = await showDropdownPicker<String>(
      context: anchorContext,
      selected: null,
      options: options,
    );
    if (action == null || !mounted) return;
    switch (action) {
      case 'run':
        await _runScheduledNow(task);
      case 'edit':
        await _openScheduledTaskSheet(editing: task);
      case 'toggle':
        await _toggleScheduled(task, !task.enabled);
      case 'delete':
        await _deleteScheduled(task);
    }
  }

  // ── Build ─────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: c,
      builder: (context, _) {
        final scheduledEnabled = c.authConfig.scheduledPrintingEnabled;
        final effectiveTab =
            (!scheduledEnabled && _tab == _JobsTab.scheduled)
            ? _JobsTab.active
            : _tab;
        return AppPageScaffold(
          title: '任务',
          loading: _busy,
          actions: [
            if (effectiveTab == _JobsTab.scheduled &&
                scheduledEnabled &&
                c.activeServer != null)
              IconButton(
                tooltip: '新建定时任务',
                icon: const AppGlyphIcon(AppGlyphs.add),
                onPressed: () => _openScheduledTaskSheet(),
              ),
            IconButton(
              tooltip: '刷新',
              icon: const AppGlyphIcon(AppGlyphs.refresh),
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
                  value: effectiveTab,
                  segments: [
                    const (_JobsTab.active, '进行中'),
                    const (_JobsTab.records, '历史'),
                    if (scheduledEnabled) const (_JobsTab.scheduled, '定时'),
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
                  key: ValueKey(effectiveTab),
                  child: switch (effectiveTab) {
                    _JobsTab.active => _buildActiveJobs(),
                    _JobsTab.records => _buildPrintRecords(),
                    _JobsTab.scheduled => _buildScheduledPrints(),
                  },
                ),
              ),
            ],
          ),
        );
      },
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
              leading: const AppGlyphBadge(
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
                    tone: job.state == 6 ? StatusTone.error : StatusTone.accent,
                  ),
                  IconButton(
                    tooltip: '取消',
                    icon: const AppGlyphIcon(Glyphs.close),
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
    final showUsernameFilter = c.isAdmin && _adminAllRecords;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (c.isAdmin) ...[
          generateSection(
            atTop: true,
            items: [
              DecorationListItem(
                title: const Text('全部用户记录'),
                subtitle: const Text('管理员可查看并筛选其他用户的打印历史'),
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
          last: true,
          title: '筛选',
          footer: c.isAdmin && !_adminAllRecords
              ? '开启「全部用户记录」后可按用户名筛选；日期格式 YYYY-MM-DD，留空表示不限'
              : '日期格式 YYYY-MM-DD，按服务器本地时区筛选；留空表示不限',
          items: [
            AppInputListItem(
              label: '开始日期',
              controller: _startDateCtrl,
              hintText: 'YYYY-MM-DD',
              keyboardType: TextInputType.datetime,
              textAlign: TextAlign.end,
            ),
            AppInputListItem(
              label: '结束日期',
              controller: _endDateCtrl,
              hintText: 'YYYY-MM-DD',
              keyboardType: TextInputType.datetime,
              textAlign: TextAlign.end,
            ),
            if (showUsernameFilter)
              AppInputListItem(
                label: '用户名',
                controller: _usernameCtrl,
                hintText: '全部用户',
                textAlign: TextAlign.end,
              ),
          ],
        ),
        Padding(
          padding: const EdgeInsets.only(top: 10),
          child: Row(
            children: [
              Expanded(
                child: AppTonalButton(
                  glyph: AppGlyphs.sliders,
                  label: '应用筛选',
                  onPressed: _applyRecordFilters,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: AppTonalButton(
                  glyph: Glyphs.close,
                  label: '清除',
                  onPressed: _hasRecordFilters ? _clearRecordFilters : null,
                ),
              ),
            ],
          ),
        ),
        generateSection(
          title: c.printRecords.isEmpty
              ? '打印记录'
              : '打印记录 (${c.printRecords.length})',
          items: [
            if (c.printRecords.isEmpty)
              const DecorationListItem(title: Text('暂无打印记录'))
            else
              for (final rec in c.printRecords)
                Builder(
                  builder: (rowCtx) => DecorationListItem(
                    leading: const AppGlyphBadge(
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
                        if (rec.printerUri.isNotEmpty)
                          _resolvePrinterName(c.printers, rec.printerUri),
                        '${rec.pages} 页 × ${rec.copies} 份',
                        rec.isColor ? '彩色' : '黑白',
                        formatIsoShort(rec.createdAt),
                      ].join(' · '),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    trailing: StatusPill(
                      label: _recordStatusLabel(rec.status),
                      tone: _recordStatusTone(rec.status),
                    ),
                    onPressed: () => _showRecordActions(rec, rowCtx),
                  ),
                ),
          ],
        ),
      ],
    );
  }

  Widget _buildScheduledPrints() {
    final tasks = c.scheduledPrints;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        generateSection(
          atTop: true,
          items: [
            DecorationListItem(
              leading: const AppGlyphBadge(
                glyph: AppGlyphs.image,
                tone: GlyphTone.data,
              ),
              title: const Text('预览每日壁纸'),
              trailing: const AppGlyphIcon(Glyphs.chevronForward),
              onPressed: _previewBingWallpaper,
            ),
            DecorationListItem(
              leading: const AppGlyphBadge(
                glyph: AppGlyphs.calendar,
                tone: GlyphTone.connection,
              ),
              title: const Text('新建定时任务'),
              trailing: const AppGlyphIcon(Glyphs.chevronForward),
              onPressed: () => _openScheduledTaskSheet(),
            ),
          ],
        ),
        generateSection(
          title: tasks.isEmpty ? '定时任务' : '定时任务 (${tasks.length})',
          items: [
            if (tasks.isEmpty)
              const DecorationListItem(title: Text('暂无定时任务'))
            else
              for (final task in tasks)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: _buildScheduledTaskCard(task),
                ),
          ],
        ),
      ],
    );
  }

  Widget _buildScheduledTaskCard(ScheduledPrint task) {
    final busy = task.running || _runningTaskIds.contains(task.id);
    final name = task.name.isNotEmpty
        ? task.name
        : (task.source == 'bing' ? '每日壁纸' : task.filename);
    final meta = <String>[
      if (task.source == 'bing')
        '每日壁纸'
      else if (task.files.isNotEmpty)
        '照片队列 ${task.files.length} 张'
      else if (task.filename.isNotEmpty)
        task.filename,
      '打印机 ${_resolvePrinterName(c.printers, task.printerUri)}',
      if (task.startDate.isNotEmpty && task.scheduleType != 'once')
        '开始 ${task.startDate}',
    ];
    final runLine = <String>[
      task.completed ? '下次 —' : '下次 ${_orDash(formatIsoShort(task.nextRunAt))}',
      if (task.lastRunAt.isNotEmpty) '上次 ${formatIsoShort(task.lastRunAt)}',
    ];
    final stateLabel = busy
        ? '提交中'
        : (task.completed ? '已完成' : (task.enabled ? '已启用' : '已暂停'));
    final stateTone = busy
        ? StatusTone.accent
        : (task.completed
              ? StatusTone.success
              : (task.enabled ? StatusTone.success : StatusTone.neutral));

    return Card(
      inert: true,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 6,
                  children: [
                    Text(
                      name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyle.headline.of(context),
                    ),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        StatusPill(label: stateLabel, tone: stateTone),
                        StatusPill(
                          label: _scheduleLabel(task),
                          tone: StatusTone.accent,
                        ),
                        if (task.lastStatus.isNotEmpty && !busy)
                          StatusPill(
                            label: _lastStatusLabel(task.lastStatus),
                            tone: _lastStatusTone(task.lastStatus),
                          ),
                      ],
                    ),
                    if (meta.isNotEmpty)
                      Text(meta.join(' · '), style: context.listSubtitleStyle),
                    Text(runLine.join(' · '), style: context.listSubtitleStyle),
                    if (task.lastError.isNotEmpty && !busy)
                      Text(
                        '上次错误：${task.lastError}',
                        style: context.listCaptionStyle.copyWith(
                          color: context.colorScheme.error,
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Switch(
                        value: task.enabled,
                        onChanged: (busy || task.completed)
                            ? null
                            : (v) {
                                AppHaptics.selection();
                                _toggleScheduled(task, v);
                              },
                      ),
                      Builder(
                        builder: (rowCtx) => IconButton(
                          tooltip: '更多操作',
                          icon: const AppGlyphIcon(Glyphs.more),
                          onPressed: busy
                              ? null
                              : () => _showTaskActions(task, rowCtx),
                        ),
                      ),
                    ],
                  ),
                  if (busy)
                    Padding(
                      padding: const EdgeInsets.only(right: 8, top: 2),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        spacing: 6,
                        children: [
                          const ActivityIndicator(size: 14),
                          Text('执行中…', style: context.listCaptionStyle),
                        ],
                      ),
                    ),
                ],
              ),
            ],
          ),
          if (task.files.isNotEmpty) ..._buildTaskQueueSection(task),
          if (task.history.isNotEmpty) ..._buildTaskHistorySection(task),
        ],
      ),
    );
  }

  List<Widget> _buildTaskQueueSection(ScheduledPrint task) {
    final total = task.files.length;
    final index = task.nextFileIndex.clamp(0, total).toInt();
    final ratio = total == 0 ? 0.0 : index / total;
    final percent = (ratio * 100).round();
    final progressLabel = task.loop
        ? '队列进度 $index/$total · 累计提交 ${task.submittedCount}'
        : '队列进度 $index/$total';
    final nextFile = !task.completed && index < total
        ? task.files[index].filename
        : null;
    final summary =
        '每次 ${task.photosPerRun < 1 ? 1 : task.photosPerRun} 张 · '
        '每张 ${task.copies < 1 ? 1 : task.copies} 份 · '
        '${task.loop ? '全部提交后循环' : '全部提交后结束'}';

    return [
      const SizedBox(height: 12),
      Row(
        children: [
          Expanded(
            child: Text(progressLabel, style: context.listSubtitleStyle),
          ),
          Text('$percent%', style: context.listSubtitleStyle),
        ],
      ),
      const SizedBox(height: 6),
      LinearProgressIndicator(value: ratio),
      const SizedBox(height: 10),
      SizedBox(
        height: 100,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          itemCount: total,
          separatorBuilder: (_, _) => const SizedBox(width: 8),
          itemBuilder: (context, i) {
            final file = task.files[i];
            final isDone = i < index;
            final isNext = i == index && !task.completed;
            return SizedBox(
              width: 96,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 4,
                children: [
                  Expanded(
                    child: _ScheduledThumbnail(
                      controller: c,
                      taskId: task.id,
                      index: i,
                      filename: file.filename,
                      width: 96,
                      height: 72,
                      dimmed: isDone,
                      highlight: isNext,
                      badge: isDone
                          ? const _ThumbBadge(glyph: Glyphs.check, round: true)
                          : (isNext ? const _ThumbBadge(label: '下一张') : null),
                    ),
                  ),
                  Text(
                    file.filename,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: context.listCaptionStyle,
                  ),
                ],
              ),
            );
          },
        ),
      ),
      const SizedBox(height: 8),
      Text(
        [if (nextFile != null) '下一张：$nextFile', summary].join('\n'),
        style: context.listCaptionStyle,
      ),
    ];
  }

  List<Widget> _buildTaskHistorySection(ScheduledPrint task) {
    final runs = task.history.take(5).toList();
    return [
      const SizedBox(height: 12),
      Text(
        '最近运行 (${task.history.length})',
        style: context.listSubtitleStyle.copyWith(fontWeight: FontWeight.w600),
      ),
      for (final run in runs)
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 8,
            children: [
              SizedBox(
                width: 100,
                child: Text(
                  _orDash(formatIsoShort(run.runAt)),
                  style: context.listCaptionStyle,
                ),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 2,
                  children: [
                    Text(
                      run.filename.isEmpty ? '—' : run.filename,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.listSubtitleStyle,
                    ),
                    if (run.error.isNotEmpty)
                      Text(
                        run.error,
                        style: context.listCaptionStyle.copyWith(
                          color: context.colorScheme.error,
                        ),
                      ),
                  ],
                ),
              ),
              StatusPill(
                label: _runStatusLabel(run.status),
                tone: _runStatusTone(run.status),
              ),
            ],
          ),
        ),
      if (task.history.length > 5)
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text(
            '仅显示最近 5 条，共 ${task.history.length} 条',
            style: context.listCaptionStyle,
          ),
        ),
    ];
  }
}

// ── Record details sheet ────────────────────────────────────────────────────

class _DetailRow extends StatelessWidget {
  const _DetailRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return DecorationListItem(
      title: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 92,
            child: Text(label, style: context.listSubtitleStyle),
          ),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: context.listValueStyle,
            ),
          ),
        ],
      ),
    );
  }
}

class _IndexBadge extends StatelessWidget {
  const _IndexBadge({required this.index});

  final int index;

  @override
  Widget build(BuildContext context) {
    final cs = context.colorScheme;
    return Surface(
      color: cs.primaryContainer,
      shape: AppShape.circle,
      child: SizedBox(
        width: 28,
        height: 28,
        child: Center(
          child: Text(
            '$index',
            style: AppTextStyle.caption1
                .of(context, emphasized: true)
                .copyWith(color: cs.onPrimaryContainer),
          ),
        ),
      ),
    );
  }
}

class _RecordDetailSheet extends StatelessWidget {
  const _RecordDetailSheet({required this.controller, required this.record});

  final AppController controller;
  final PrintRecord record;

  @override
  Widget build(BuildContext context) {
    final rec = record;
    final printer = _resolvePrinterName(controller.printers, rec.printerUri);
    final rows = <(String, String)>[
      ('文件名', _orDash(rec.filename)),
      ('状态', _recordStatusLabel(rec.status)),
      if (rec.username.isNotEmpty) ('用户', rec.username),
      ('打印机', printer),
      if (rec.jobId.isNotEmpty) ('任务 ID', rec.jobId),
      ('页数 / 份数', '${rec.pages} 页 × ${rec.copies} 份'),
      ('颜色', rec.isColor ? '彩色' : '黑白'),
      ('双面', rec.isDuplex ? '双面 · ${_sidesLabel(rec.sides)}' : '单面'),
      ('方向', _orientationLabel(rec.orientation)),
      ('纸张尺寸', _paperSizeLabel(rec.paperSize)),
      ('纸张类型', _paperTypeLabel(rec.paperType)),
      (
        '介质来源',
        rec.mediaSource.isEmpty ? '—' : localizeTrayName(rec.mediaSource),
      ),
      ('缩放', _scalingLabel(rec.printScaling)),
      ('页码范围', rec.pageRange.isEmpty ? '全部' : rec.pageRange),
      ('奇偶页', _pageSetLabel(rec.pageSet)),
      ('镜像', rec.mirror ? '是' : '否'),
      ('文字水印', rec.watermarkText.isEmpty ? '无' : rec.watermarkText),
      ('照片日期水印', rec.photoDateWatermark ? '开' : '关'),
      ('每张页数', rec.numberUp <= 1 ? '1 页' : '${rec.numberUp} 合 1'),
      (
        '排列顺序',
        rec.numberUp <= 1 ? '—' : _numberUpLayoutLabel(rec.numberUpLayout),
      ),
      (
        '子页边框',
        rec.numberUp <= 1 ? '—' : (rec.pageBorder == 'single' ? '开' : '关'),
      ),
      ('反色打印', rec.invert ? '是' : '否'),
      ('压缩图片', rec.compressImages ? '是' : '否'),
      ('照片拼图', '${rec.imagesPerPage} 张/页'),
      ('排版 PDF', rec.hasRenderedPdf ? '有' : '无'),
      ('创建时间', _orDash(formatIsoShort(rec.createdAt))),
      ('原图数量', '${rec.photoSources.length} 张'),
      if (!rec.driverOptions.isEmpty)
        ('驱动选项', _driverOptionsLabel(rec.driverOptions)),
    ];

    return AppPageScaffold(
      title: '记录详情',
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
            title: '打印参数',
            items: [
              for (final row in rows) _DetailRow(label: row.$1, value: row.$2),
            ],
          ),
          if (rec.photoSources.isNotEmpty)
            generateSection(
              title: '照片原图 (${rec.photoSources.length})',
              last: true,
              items: [
                for (var i = 0; i < rec.photoSources.length; i++)
                  DecorationListItem(
                    leading: _IndexBadge(index: i + 1),
                    title: Text(
                      rec.photoSources[i].filename.isEmpty
                          ? '原图 ${i + 1}'
                          : rec.photoSources[i].filename,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: rec.photoSources[i].rotation != 0
                        ? Text('旋转 ${rec.photoSources[i].rotation}°')
                        : null,
                  ),
              ],
            ),
        ],
      ),
    );
  }
}

// ── Reprint sheet ───────────────────────────────────────────────────────────

class _ReprintSheet extends StatefulWidget {
  const _ReprintSheet({required this.controller, required this.record});

  final AppController controller;
  final PrintRecord record;

  @override
  State<_ReprintSheet> createState() => _ReprintSheetState();
}

class _ReprintSheetState extends State<_ReprintSheet> {
  late PrintSettings _settings;
  bool _submitting = false;

  AppController get c => widget.controller;

  @override
  void initState() {
    super.initState();
    _settings = _settingsFromRecord(
      widget.record,
      fallbackPrinterUri: c.printSettings.printerUri,
    );
  }

  Future<void> _submit() async {
    final client = c.api;
    if (client == null) return;
    final settings = _settings.copyWith(
      pageRange: normalizePageRange(_settings.pageRange),
      watermarkText: _settings.watermarkText.trim(),
      copies: _settings.copies < 1 ? 1 : _settings.copies,
      scalePercent: _settings.scalePercent.clamp(10, 400).toInt(),
      orientation: _settings.orientation.isEmpty
          ? 'auto'
          : _settings.orientation,
    );
    if (settings.printerUri.isEmpty) {
      showAppToast(context, '请先选择打印机', level: BannerLevel.warning);
      return;
    }
    setState(() => _submitting = true);
    try {
      final res = await client.reprintRecord(
        widget.record.id,
        settings: settings,
      );
      AppHaptics.success();
      c.trackSubmittedJob(jobId: res.jobId, filename: widget.record.filename);
      if (mounted) {
        showAppToast(
          context,
          '已提交（${res.pages} 页）',
          level: BannerLevel.success,
        );
        Navigator.of(context).pop(true);
      }
    } catch (e) {
      AppHaptics.error();
      if (mounted) {
        showAppToast(context, '打印失败：$e', level: BannerLevel.error);
      }
    } finally {
      client.close();
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final rec = widget.record;
    final printer = _resolvePrinterName(c.printers, _settings.printerUri);
    return AppPageScaffold(
      title: '重新打印',
      loading: _submitting,
      actions: [
        IconButton(
          tooltip: '关闭',
          icon: const AppGlyphIcon(Glyphs.close),
          onPressed: () => Navigator.of(context).pop(false),
        ),
      ],
      body: AppContentView(
        children: [
          generateSection(
            atTop: true,
            items: [
              DecorationListItem(
                leading: const AppGlyphBadge(
                  glyph: AppGlyphs.document,
                  tone: GlyphTone.data,
                ),
                title: Text(
                  rec.filename,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                subtitle: Text(
                  '${rec.pages} 页 × ${rec.copies} 份 · '
                  '${rec.isColor ? '彩色' : '黑白'} · $printer',
                ),
              ),
            ],
          ),
          _PrintSettingsEditor(
            controller: c,
            settings: _settings,
            onChanged: (next) {
              if (mounted) setState(() => _settings = next);
            },
            printers: c.printers,
            showPrinter: true,
            allowOrientationAuto: true,
            showCopies: true,
            showPhotoDateWatermark: true,
            showPageRange: true,
            showAdvanced: true,
            sectionTitle: '打印设置',
            last: true,
          ),
          Padding(
            padding: const EdgeInsets.only(top: 20),
            child: FilledButton(
              onPressed: _submitting ? null : _submit,
              child: const Text('确认打印'),
            ),
          ),
        ],
      ),
    );
  }
}

// ── Print settings editor (shared by reprint & scheduled sheets) ────────────

class _PrintSettingsEditor extends StatefulWidget {
  const _PrintSettingsEditor({
    required this.controller,
    required this.settings,
    required this.onChanged,
    required this.printers,
    this.showPrinter = true,
    this.allowOrientationAuto = true,
    this.showCopies = true,
    this.showPhotoDateWatermark = true,
    this.showPageRange = true,
    this.showAdvanced = true,
    this.sectionTitle = '打印设置',
    this.last = false,
  });

  final AppController controller;
  final PrintSettings settings;
  final ValueChanged<PrintSettings> onChanged;
  final List<Printer> printers;
  final bool showPrinter;
  final bool allowOrientationAuto;
  final bool showCopies;
  final bool showPhotoDateWatermark;
  final bool showPageRange;
  final bool showAdvanced;
  final String sectionTitle;
  final bool last;

  @override
  State<_PrintSettingsEditor> createState() => _PrintSettingsEditorState();
}

class _PrintSettingsEditorState extends State<_PrintSettingsEditor> {
  final TextEditingController _pageRangeCtrl = TextEditingController();
  final TextEditingController _watermarkCtrl = TextEditingController();
  PrinterOptions? _options;
  bool _loadingOptions = false;
  String _optionsError = '';
  int _optionsRequest = 0;
  bool _syncingText = false;

  PrintSettings get s => widget.settings;

  @override
  void initState() {
    super.initState();
    _pageRangeCtrl.text = widget.settings.pageRange;
    _watermarkCtrl.text = widget.settings.watermarkText;
    _pageRangeCtrl.addListener(_syncTextFields);
    _watermarkCtrl.addListener(_syncTextFields);
    if (widget.showPrinter && widget.settings.printerUri.isNotEmpty) {
      _loadingOptions = true;
      _scheduleLoad(widget.settings.printerUri);
    }
  }

  @override
  void didUpdateWidget(covariant _PrintSettingsEditor oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.settings.pageRange != widget.settings.pageRange &&
        _pageRangeCtrl.text != widget.settings.pageRange) {
      _syncingText = true;
      _pageRangeCtrl.text = widget.settings.pageRange;
      _syncingText = false;
    }
    if (oldWidget.settings.watermarkText != widget.settings.watermarkText &&
        _watermarkCtrl.text != widget.settings.watermarkText) {
      _syncingText = true;
      _watermarkCtrl.text = widget.settings.watermarkText;
      _syncingText = false;
    }
    if (oldWidget.settings.printerUri != widget.settings.printerUri) {
      _optionsRequest++;
      _options = null;
      _optionsError = '';
      final shouldLoad =
          widget.showPrinter && widget.settings.printerUri.isNotEmpty;
      _loadingOptions = shouldLoad;
      if (shouldLoad) _scheduleLoad(widget.settings.printerUri);
    }
  }

  @override
  void dispose() {
    _pageRangeCtrl.removeListener(_syncTextFields);
    _watermarkCtrl.removeListener(_syncTextFields);
    _pageRangeCtrl.dispose();
    _watermarkCtrl.dispose();
    super.dispose();
  }

  void _syncTextFields() {
    if (_syncingText || !mounted) return;
    widget.onChanged(
      widget.settings.copyWith(
        pageRange: _pageRangeCtrl.text,
        watermarkText: _watermarkCtrl.text,
      ),
    );
  }

  void _update(PrintSettings next) => widget.onChanged(next);

  void _scheduleLoad(String uri, {bool force = false}) {
    Future.microtask(() {
      if (mounted) _loadOptions(uri, force: force);
    });
  }

  Future<void> _loadOptions(String uri, {bool force = false}) async {
    final token = ++_optionsRequest;
    if (mounted) {
      setState(() {
        _loadingOptions = true;
        _optionsError = '';
      });
    }
    final client = widget.controller.api;
    if (client == null) {
      if (mounted) setState(() => _loadingOptions = false);
      return;
    }
    try {
      final opts = await client.getPrinterOptions(uri, force: force);
      if (!mounted || token != _optionsRequest) return;
      setState(() {
        _options = opts;
        _loadingOptions = false;
        _optionsError = '';
      });
    } catch (e) {
      if (!mounted || token != _optionsRequest) return;
      setState(() {
        _loadingOptions = false;
        _optionsError = e.toString();
      });
    } finally {
      client.close();
    }
  }

  @override
  Widget build(BuildContext context) {
    final opts = _options;
    final showQuality =
        (opts != null && opts.qualities.isNotEmpty) ||
        s.driverOptions.quality != null;
    return generateSection(
      atTop: false,
      last: widget.last,
      title: widget.sectionTitle,
      actions: [
        if (widget.showPrinter && s.printerUri.isNotEmpty)
          IconButtonData(
            glyph: AppGlyphs.refresh,
            tooltip: '刷新驱动选项',
            onPressed: () => _loadOptions(s.printerUri, force: true),
          ),
      ],
      footer: _loadingOptions
          ? '正在读取打印机驱动选项…'
          : (_optionsError.isNotEmpty ? '驱动选项读取失败，已回退为通用纸张选项' : null),
      items: [
        if (widget.showPrinter) _buildPrinterRow(),
        if (widget.showCopies) _buildCopiesRow(),
        _buildColorRow(),
        _buildDuplexRow(),
        _buildOrientationRow(),
        _buildPaperSizeRow(opts),
        _buildMediaRow(opts),
        if (showQuality) _buildQualityRow(opts),
        _buildScalingRow(),
        if (s.printScaling == 'custom') _buildScalePercentRow(),
        if (widget.showPageRange) _buildPageRangeRow(),
        _buildWatermarkRow(),
        if (widget.showPhotoDateWatermark) _buildPhotoDateRow(),
        if (widget.showAdvanced) ..._buildAdvancedRows(),
      ],
    );
  }

  // ── Rows ──────────────────────────────────────────────────────────────────

  List<_PickerOption> _printerOptions() {
    final result = <_PickerOption>[];
    for (final p in widget.printers) {
      result.add((
        value: p.uri,
        label: p.displayName,
        subtitle: p.location.isNotEmpty ? p.location : null,
      ));
    }
    final current = s.printerUri;
    if (current.isNotEmpty && !result.any((o) => o.value == current)) {
      result.insert(0, (
        value: current,
        label: _shortPrinter(current),
        subtitle: '当前打印机',
      ));
    }
    return result;
  }

  Widget _buildPrinterRow() {
    return Builder(
      builder: (rowCtx) => DecorationListItem(
        title: const Text('打印机'),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 4,
          children: [
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 180),
              child: Text(
                _printerLabel(widget.printers, s.printerUri),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: rowCtx.listValueStyle,
              ),
            ),
            const AppGlyphIcon(Glyphs.chevronForward),
          ],
        ),
        onPressed: () async {
          final options = _printerOptions();
          if (options.isEmpty) {
            showAppToast(
              rowCtx,
              '暂无可用打印机，请先在服务器添加打印机',
              level: BannerLevel.warning,
            );
            return;
          }
          final picked = await showOptionPickerSheet<String>(
            context: rowCtx,
            title: '选择打印机',
            selected: s.printerUri.isEmpty ? null : s.printerUri,
            options: options,
          );
          if (picked == null || !mounted || picked == s.printerUri) return;
          final resetPaper = s.paperSize.startsWith('custom:');
          _update(
            s.copyWith(
              printerUri: picked,
              driverOptions: const DriverOptions(),
              paperSize: resetPaper ? 'A4' : s.paperSize,
            ),
          );
        },
      ),
    );
  }

  Widget _buildCopiesRow() {
    return DecorationListItem(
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
          Text('${s.copies}', style: AppTextStyle.headline.of(context)),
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
    );
  }

  Widget _buildColorRow() {
    return DecorationListItem(
      title: const Text('彩色打印'),
      trailing: Switch(
        value: s.isColor,
        onChanged: (v) {
          AppHaptics.selection();
          _update(s.copyWith(isColor: v, invert: v ? false : s.invert));
        },
      ),
    );
  }

  Widget _buildDuplexRow() {
    return Builder(
      builder: (rowCtx) => DecorationListItem(
        title: const Text('双面打印'),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 4,
          children: [
            Text(_sidesLabel(s.sides), style: rowCtx.listValueStyle),
            const AppGlyphIcon(Glyphs.chevronForward),
          ],
        ),
        onPressed: () async {
          const options = <_PickerOption>[
            (value: 'one-sided', label: '单面', subtitle: null),
            (value: 'two-sided-long-edge', label: '长边翻转', subtitle: null),
            (value: 'two-sided-short-edge', label: '短边翻转', subtitle: null),
          ];
          final picked = await showDropdownPicker<String>(
            context: rowCtx,
            selected: s.sides,
            options: options,
          );
          if (picked == null || !mounted) return;
          _update(s.copyWith(sides: picked));
        },
      ),
    );
  }

  Widget _buildOrientationRow() {
    return Builder(
      builder: (rowCtx) => DecorationListItem(
        title: const Text('方向'),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 4,
          children: [
            Text(
              _orientationLabel(s.orientation),
              style: rowCtx.listValueStyle,
            ),
            const AppGlyphIcon(Glyphs.chevronForward),
          ],
        ),
        onPressed: () async {
          final options = <_PickerOption>[
            if (widget.allowOrientationAuto)
              (value: 'auto', label: '自动', subtitle: '跟随每张照片的尺寸'),
            (value: 'portrait', label: '纵向', subtitle: null),
            (value: 'landscape', label: '横向', subtitle: null),
          ];
          if (!options.any((o) => o.value == s.orientation)) {
            options.insert(0, (
              value: s.orientation,
              label: _orientationLabel(s.orientation),
              subtitle: '当前设置',
            ));
          }
          final picked = await showDropdownPicker<String>(
            context: rowCtx,
            selected: s.orientation,
            options: options,
          );
          if (picked == null || !mounted) return;
          _update(s.copyWith(orientation: picked));
        },
      ),
    );
  }

  Widget _buildPaperSizeRow(PrinterOptions? opts) {
    final current = s.driverOptions.pageSize;
    final choices = opts?.paperSizes ?? const <PrinterChoice>[];
    final selectedKey = current != null
        ? 'd:${_choiceKey(current)}'
        : 'l:${s.paperSize}';
    return Builder(
      builder: (rowCtx) => DecorationListItem(
        title: const Text('纸张尺寸'),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 4,
          children: [
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 160),
              child: Text(
                current?.label ?? _paperSizeLabel(s.paperSize),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: rowCtx.listValueStyle,
              ),
            ),
            const AppGlyphIcon(Glyphs.chevronForward),
          ],
        ),
        onPressed: () async {
          final options = <_PickerOption>[];
          if (choices.isNotEmpty) {
            for (final c in choices) {
              options.add((
                value: 'd:${_choiceKey(c)}',
                label: c.label,
                subtitle: c.borderless ? '无边距' : null,
              ));
            }
          } else {
            for (final entry in _staticPaperSizes) {
              options.add((
                value: 'l:${entry.$1}',
                label: entry.$2,
                subtitle: null,
              ));
            }
          }
          if (!options.any((o) => o.value == selectedKey)) {
            options.insert(0, (
              value: selectedKey,
              label: current?.label ?? _paperSizeLabel(s.paperSize),
              subtitle: '当前设置',
            ));
          }
          final picked = await showDropdownPicker<String>(
            context: rowCtx,
            selected: selectedKey,
            options: options,
          );
          if (picked == null || !mounted) return;
          if (picked.startsWith('l:')) {
            _update(
              s.copyWith(
                paperSize: picked.substring(2),
                driverOptions: s.driverOptions.copyWith(clearPageSize: true),
              ),
            );
            return;
          }
          final key = picked.substring(2);
          PrinterChoice? choice;
          for (final c in choices) {
            if (_choiceKey(c) == key) {
              choice = c;
              break;
            }
          }
          if (choice == null) return;
          final dims = choice.widthMM != null && choice.heightMM != null
              ? 'custom:${choice.widthMM}x${choice.heightMM}'
              : s.paperSize;
          _update(
            s.copyWith(
              paperSize: dims,
              driverOptions: s.driverOptions.copyWith(pageSize: choice),
            ),
          );
        },
      ),
    );
  }

  Widget _buildMediaRow(PrinterOptions? opts) {
    final current = s.driverOptions.mediaType;
    final choices = opts?.mediaTypes ?? const <PrinterChoice>[];
    final legacyType = s.paperType.isEmpty ? 'plain' : s.paperType;
    final selectedKey = current != null
        ? 'd:${_choiceKey(current)}'
        : (legacyType == 'auto' ? 'default' : 'l:$legacyType');
    return Builder(
      builder: (rowCtx) => DecorationListItem(
        title: const Text('纸张介质'),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 4,
          children: [
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 160),
              child: Text(
                current?.label ?? _paperTypeLabel(s.paperType),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: rowCtx.listValueStyle,
              ),
            ),
            const AppGlyphIcon(Glyphs.chevronForward),
          ],
        ),
        onPressed: () async {
          final options = <_PickerOption>[];
          if (choices.isNotEmpty) {
            options.add((value: 'default', label: '打印机默认', subtitle: null));
            for (final c in choices) {
              options.add((
                value: 'd:${_choiceKey(c)}',
                label: c.label,
                subtitle: null,
              ));
            }
            if (current == null && legacyType != 'auto') {
              options.add((
                value: 'l:$legacyType',
                label: _paperTypeLabel(legacyType),
                subtitle: '当前设置',
              ));
            }
          } else {
            for (final entry in _staticPaperTypes) {
              options.add((
                value: 'l:${entry.$1}',
                label: entry.$2,
                subtitle: null,
              ));
            }
          }
          if (!options.any((o) => o.value == selectedKey)) {
            options.insert(0, (
              value: selectedKey,
              label: current?.label ?? _paperTypeLabel(s.paperType),
              subtitle: '当前设置',
            ));
          }
          final picked = await showDropdownPicker<String>(
            context: rowCtx,
            selected: selectedKey,
            options: options,
          );
          if (picked == null || !mounted) return;
          if (picked == 'default') {
            _update(
              s.copyWith(
                paperType: 'auto',
                driverOptions: s.driverOptions.copyWith(clearMediaType: true),
              ),
            );
            return;
          }
          if (picked.startsWith('l:')) {
            _update(
              s.copyWith(
                paperType: picked.substring(2),
                driverOptions: s.driverOptions.copyWith(clearMediaType: true),
              ),
            );
            return;
          }
          final key = picked.substring(2);
          PrinterChoice? choice;
          for (final c in choices) {
            if (_choiceKey(c) == key) {
              choice = c;
              break;
            }
          }
          if (choice == null) return;
          _update(
            s.copyWith(
              driverOptions: s.driverOptions.copyWith(mediaType: choice),
            ),
          );
        },
      ),
    );
  }

  Widget _buildQualityRow(PrinterOptions? opts) {
    final current = s.driverOptions.quality;
    final choices = opts?.qualities ?? const <PrinterChoice>[];
    final selectedKey = current != null
        ? 'd:${_choiceKey(current)}'
        : 'default';
    return Builder(
      builder: (rowCtx) => DecorationListItem(
        title: const Text('打印质量'),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 4,
          children: [
            Text(current?.label ?? '默认', style: rowCtx.listValueStyle),
            const AppGlyphIcon(Glyphs.chevronForward),
          ],
        ),
        onPressed: () async {
          final options = <_PickerOption>[
            const (value: 'default', label: '默认', subtitle: null),
            for (final c in choices)
              (value: 'd:${_choiceKey(c)}', label: c.label, subtitle: null),
          ];
          if (!options.any((o) => o.value == selectedKey)) {
            options.insert(0, (
              value: selectedKey,
              label: current?.label ?? '当前设置',
              subtitle: '当前设置',
            ));
          }
          final picked = await showDropdownPicker<String>(
            context: rowCtx,
            selected: selectedKey,
            options: options,
          );
          if (picked == null || !mounted) return;
          if (picked == 'default') {
            _update(
              s.copyWith(
                driverOptions: s.driverOptions.copyWith(clearQuality: true),
              ),
            );
            return;
          }
          final key = picked.substring(2);
          PrinterChoice? choice;
          for (final c in choices) {
            if (_choiceKey(c) == key) {
              choice = c;
              break;
            }
          }
          if (choice == null) return;
          _update(
            s.copyWith(
              driverOptions: s.driverOptions.copyWith(quality: choice),
            ),
          );
        },
      ),
    );
  }

  Widget _buildScalingRow() {
    final options = <_PickerOption>[..._scalingOptions];
    if (!options.any((o) => o.value == s.printScaling)) {
      options.insert(0, (
        value: s.printScaling,
        label: _scalingLabel(s.printScaling),
        subtitle: '当前设置',
      ));
    }
    return Builder(
      builder: (rowCtx) => DecorationListItem(
        title: const Text('缩放'),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 4,
          children: [
            Text(
              s.printScaling == 'custom'
                  ? '${s.scalePercent}%'
                  : _scalingLabel(s.printScaling),
              style: rowCtx.listValueStyle,
            ),
            const AppGlyphIcon(Glyphs.chevronForward),
          ],
        ),
        onPressed: () async {
          final picked = await showDropdownPicker<String>(
            context: rowCtx,
            selected: s.printScaling,
            options: options,
          );
          if (picked == null || !mounted) return;
          _update(s.copyWith(printScaling: picked));
        },
      ),
    );
  }

  Widget _buildScalePercentRow() {
    return DecorationListItem(
      title: Text('缩放比例 · ${s.scalePercent}%'),
      subtitle: Slider(
        value: s.scalePercent.toDouble().clamp(10, 400).toDouble(),
        min: 10,
        max: 400,
        divisions: 39,
        onChanged: (v) => _update(s.copyWith(scalePercent: v.round())),
      ),
    );
  }

  Widget _buildPageRangeRow() {
    return AppInputListItem(
      label: '页码范围',
      controller: _pageRangeCtrl,
      hintText: '全部，如 1-5, 8',
      textAlign: TextAlign.end,
    );
  }

  Widget _buildWatermarkRow() {
    return AppInputListItem(
      label: '文字水印',
      controller: _watermarkCtrl,
      hintText: '无',
      textAlign: TextAlign.end,
    );
  }

  Widget _buildPhotoDateRow() {
    return DecorationListItem(
      title: const Text('照片日期水印'),
      subtitle: const Text('将 EXIF 拍摄日期打印在照片右下角'),
      trailing: Switch(
        value: s.photoDateWatermark,
        onChanged: (v) {
          AppHaptics.selection();
          _update(s.copyWith(photoDateWatermark: v));
        },
      ),
    );
  }

  List<Widget> _buildAdvancedRows() {
    return [
      Builder(
        builder: (rowCtx) => DecorationListItem(
          title: const Text('奇偶页'),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 4,
            children: [
              Text(_pageSetLabel(s.pageSet), style: rowCtx.listValueStyle),
              const AppGlyphIcon(Glyphs.chevronForward),
            ],
          ),
          onPressed: () async {
            const options = <_PickerOption>[
              (value: 'all', label: '全部', subtitle: null),
              (value: 'odd', label: '仅奇数页', subtitle: null),
              (value: 'even', label: '仅偶数页', subtitle: null),
              (value: 'even-reverse', label: '偶数页倒序', subtitle: null),
            ];
            final picked = await showDropdownPicker<String>(
              context: rowCtx,
              selected: s.pageSet,
              options: options,
            );
            if (picked == null || !mounted) return;
            _update(
              s.copyWith(
                pageSet: picked,
                sides: picked != 'all' ? 'one-sided' : s.sides,
              ),
            );
          },
        ),
      ),
      Builder(
        builder: (rowCtx) => DecorationListItem(
          title: const Text('每张页数'),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 4,
            children: [
              Text(
                s.numberUp == 1 ? '1 页' : '${s.numberUp} 合 1',
                style: rowCtx.listValueStyle,
              ),
              const AppGlyphIcon(Glyphs.chevronForward),
            ],
          ),
          onPressed: () async {
            final picked = await showDropdownPicker<int>(
              context: rowCtx,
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
            if (picked == null || !mounted) return;
            _update(s.copyWith(numberUp: picked));
          },
        ),
      ),
      if (s.numberUp > 1) ...[
        Builder(
          builder: (rowCtx) => DecorationListItem(
            title: const Text('排列顺序'),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              spacing: 4,
              children: [
                Text(
                  _numberUpLayoutLabel(s.numberUpLayout),
                  style: rowCtx.listValueStyle,
                ),
                const AppGlyphIcon(Glyphs.chevronForward),
              ],
            ),
            onPressed: () async {
              const options = <_PickerOption>[
                (value: 'lrtb', label: '从左到右', subtitle: null),
                (value: 'rltb', label: '从右到左', subtitle: null),
                (value: 'tblr', label: '从上到下', subtitle: null),
                (value: 'tbrl', label: '从上到下（右起）', subtitle: null),
              ];
              final picked = await showDropdownPicker<String>(
                context: rowCtx,
                selected: s.numberUpLayout,
                options: options,
              );
              if (picked == null || !mounted) return;
              _update(s.copyWith(numberUpLayout: picked));
            },
          ),
        ),
        DecorationListItem(
          title: const Text('子页边框'),
          trailing: Switch(
            value: s.pageBorder == 'single',
            onChanged: (v) {
              AppHaptics.selection();
              _update(s.copyWith(pageBorder: v ? 'single' : 'none'));
            },
          ),
        ),
      ],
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
      Builder(
        builder: (rowCtx) => DecorationListItem(
          title: const Text('照片拼图'),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 4,
            children: [
              Text('${s.imagesPerPage} 张/页', style: rowCtx.listValueStyle),
              const AppGlyphIcon(Glyphs.chevronForward),
            ],
          ),
          onPressed: () async {
            final picked = await showDropdownPicker<int>(
              context: rowCtx,
              selected: s.imagesPerPage,
              options: const [
                (value: 1, label: '1 张/页', subtitle: null),
                (value: 2, label: '2 张/页', subtitle: null),
                (value: 4, label: '4 张/页', subtitle: null),
                (value: 6, label: '6 张/页', subtitle: null),
                (value: 9, label: '9 张/页', subtitle: null),
              ],
            );
            if (picked == null || !mounted) return;
            _update(s.copyWith(imagesPerPage: picked));
          },
        ),
      ),
    ];
  }
}

// ── Scheduled task create/edit sheet ────────────────────────────────────────

class _ScheduledTaskSheet extends StatefulWidget {
  const _ScheduledTaskSheet({required this.controller, this.editing});

  final AppController controller;
  final ScheduledPrint? editing;

  @override
  State<_ScheduledTaskSheet> createState() => _ScheduledTaskSheetState();
}

class _ScheduledTaskSheetState extends State<_ScheduledTaskSheet> {
  final TextEditingController _nameCtrl = TextEditingController();
  final TextEditingController _timeCtrl = TextEditingController();
  final TextEditingController _runAtCtrl = TextEditingController();
  final TextEditingController _startDateCtrl = TextEditingController();
  final TextEditingController _photosPerRunCtrl = TextEditingController();

  late String _mode; // queue | single | bing
  late String _scheduleType;
  late int _weekday;
  late int _day;
  late bool _loop;
  late PrintSettings _settings;
  final List<NativeFileInfo> _pickedFiles = [];

  bool _submitting = false;

  Uint8List? _bingBytes;
  BingWallpaper? _bingInfo;
  bool _bingLoading = false;
  bool _bingError = false;
  int _bingRequest = 0;

  AppController get c => widget.controller;

  @override
  void initState() {
    super.initState();
    final task = widget.editing;
    final preferredPrinter = _preferredPrinter();
    if (task == null) {
      _mode = 'queue';
      _nameCtrl.text = '';
      _timeCtrl.text = '09:00';
      _runAtCtrl.text = _defaultRunAtLocal();
      _startDateCtrl.text = _defaultStartDate();
      _photosPerRunCtrl.text = '1';
      _scheduleType = 'daily';
      _weekday = 1;
      _day = 1;
      _loop = false;
      _settings = PrintSettings(
        printerUri: preferredPrinter,
        isColor: true,
        sides: 'one-sided',
        copies: 1,
        orientation: 'auto',
        paperSize: '6inch',
        paperType: 'photo',
        mediaSource: 'auto',
        printScaling: 'fit',
        scalePercent: 100,
        pageRange: '',
        pageSet: 'all',
        mirror: false,
        photoDateWatermark: false,
        watermarkText: '',
        numberUp: 1,
        numberUpLayout: 'lrtb',
        pageBorder: 'none',
        invert: false,
        compressImages: false,
        imagesPerPage: 1,
        driverOptions: const DriverOptions(),
      );
    } else {
      _mode = task.source == 'bing'
          ? 'bing'
          : (task.files.isNotEmpty ? 'queue' : 'single');
      _nameCtrl.text = task.name;
      _timeCtrl.text = task.scheduleTime.isNotEmpty
          ? task.scheduleTime
          : '09:00';
      _runAtCtrl.text = task.runAt.isNotEmpty
          ? _runAtToLocalInput(task.runAt)
          : _defaultRunAtLocal();
      _startDateCtrl.text = task.startDate;
      _photosPerRunCtrl.text =
          '${task.photosPerRun < 1 ? 1 : task.photosPerRun}';
      _scheduleType = task.scheduleType.isNotEmpty
          ? task.scheduleType
          : 'daily';
      if (_mode == 'queue' && _scheduleType == 'once') _scheduleType = 'daily';
      _weekday = task.scheduleWeekday.clamp(0, 6).toInt();
      _day = task.scheduleDay.clamp(1, 31).toInt();
      _loop = task.loop;
      final rawScaling = task.printScaling.trim();
      final numericScaling = int.tryParse(rawScaling);
      _settings = PrintSettings(
        printerUri: task.printerUri.isNotEmpty
            ? task.printerUri
            : preferredPrinter,
        isColor: task.isColor,
        sides: task.sides.isNotEmpty
            ? task.sides
            : (task.isDuplex ? 'two-sided-long-edge' : 'one-sided'),
        copies: task.copies < 1 ? 1 : task.copies,
        orientation: task.orientation.isNotEmpty
            ? task.orientation
            : (_mode == 'single' ? 'portrait' : 'auto'),
        paperSize: task.paperSize.isNotEmpty ? task.paperSize : 'A4',
        paperType: task.paperType.isNotEmpty ? task.paperType : 'plain',
        mediaSource: task.mediaSource.isNotEmpty ? task.mediaSource : 'auto',
        printScaling: numericScaling != null
            ? 'custom'
            : (rawScaling.isNotEmpty ? rawScaling : 'fit'),
        scalePercent: numericScaling != null
            ? numericScaling.clamp(10, 400).toInt()
            : 100,
        pageRange: task.pageRange,
        pageSet: task.pageSet.isNotEmpty ? task.pageSet : 'all',
        mirror: task.mirror,
        photoDateWatermark: task.photoDateWatermark,
        watermarkText: task.watermarkText,
        numberUp: task.numberUp < 1 ? 1 : task.numberUp,
        numberUpLayout: task.numberUpLayout.isNotEmpty
            ? task.numberUpLayout
            : 'lrtb',
        pageBorder: task.pageBorder.isNotEmpty ? task.pageBorder : 'none',
        driverOptions: task.driverOptions,
      );
    }
    if (_mode == 'bing') {
      _bingLoading = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _loadBingPreview();
      });
    }
  }

  @override
  void dispose() {
    _bingRequest++;
    _nameCtrl.dispose();
    _timeCtrl.dispose();
    _runAtCtrl.dispose();
    _startDateCtrl.dispose();
    _photosPerRunCtrl.dispose();
    super.dispose();
  }

  String _preferredPrinter() {
    if (c.printers.isEmpty) return c.printSettings.printerUri;
    final current = c.printSettings.printerUri;
    if (current.isNotEmpty && c.printers.any((p) => p.uri == current)) {
      return current;
    }
    return c.printers.first.uri;
  }

  Future<void> _loadBingPreview() async {
    final token = ++_bingRequest;
    setState(() {
      _bingLoading = true;
      _bingError = false;
      _bingInfo = null;
      _bingBytes = null;
    });
    final client = c.api;
    if (client == null) {
      if (mounted) {
        setState(() {
          _bingLoading = false;
          _bingError = true;
        });
      }
      return;
    }
    try {
      final info = await client.getBingPreview();
      final bytes = await client.getBingImage(info.imageUrl);
      if (!mounted || token != _bingRequest) return;
      setState(() {
        _bingInfo = info;
        _bingBytes = bytes;
        _bingLoading = false;
        _bingError = false;
      });
    } catch (_) {
      if (!mounted || token != _bingRequest) return;
      setState(() {
        _bingLoading = false;
        _bingError = true;
        _bingInfo = null;
        _bingBytes = null;
      });
    } finally {
      client.close();
    }
  }

  void _onModeChanged(String mode) {
    if (widget.editing != null || mode == _mode) return;
    AppHaptics.selection();
    _bingRequest++;
    setState(() {
      _mode = mode;
      _pickedFiles.clear();
      _bingInfo = null;
      _bingBytes = null;
      _bingLoading = false;
      _bingError = false;
      _loop = false;
      if (mode == 'single') {
        _scheduleType = 'once';
        _settings = _settings.copyWith(
          paperType: 'plain',
          paperSize: 'A4',
          orientation: _settings.orientation == 'auto'
              ? 'portrait'
              : _settings.orientation,
          driverOptions: const DriverOptions(),
        );
      } else {
        _scheduleType = 'daily';
        _settings = _settings.copyWith(
          paperType: 'photo',
          paperSize: '6inch',
          driverOptions: const DriverOptions(),
          orientation: mode == 'bing' ? 'auto' : _settings.orientation,
          copies: mode == 'bing' ? 1 : _settings.copies,
          photoDateWatermark: mode == 'bing'
              ? false
              : _settings.photoDateWatermark,
        );
      }
    });
    if (mode == 'bing') _loadBingPreview();
  }

  Future<void> _pickPhotos() async {
    final files = await NativeBridge.instance.pickFiles(
      allowMultiple: true,
      mimeTypes: const ['image/jpeg', 'image/png', 'image/gif'],
    );
    if (!mounted || files.isEmpty) return;
    if (_pickedFiles.length + files.length > 100) {
      showAppToast(context, '照片队列最多 100 张', level: BannerLevel.warning);
      return;
    }
    final invalid = files.where((f) => !_isPhotoFilename(f.filename)).toList();
    if (invalid.isNotEmpty) {
      showAppToast(context, '仅支持 JPG、PNG、GIF 图片', level: BannerLevel.warning);
      return;
    }
    setState(() => _pickedFiles.addAll(files));
  }

  Future<void> _pickSingleFile() async {
    final files = await NativeBridge.instance.pickFiles(allowMultiple: false);
    if (!mounted || files.isEmpty) return;
    setState(() {
      _pickedFiles
        ..clear()
        ..add(files.first);
    });
  }

  void _movePhoto(int from, int to) {
    if (from == to ||
        from < 0 ||
        to < 0 ||
        from >= _pickedFiles.length ||
        to >= _pickedFiles.length) {
      return;
    }
    AppHaptics.selection();
    setState(() {
      final item = _pickedFiles.removeAt(from);
      _pickedFiles.insert(to, item);
    });
  }

  Future<void> _submit() async {
    final client = c.api;
    if (client == null) return;
    final editing = widget.editing;
    final name = _nameCtrl.text.trim();
    final isQueue = _mode == 'queue';
    final isSingle = _mode == 'single';
    final isBing = _mode == 'bing';

    if (_settings.printerUri.isEmpty) {
      showAppToast(context, '请先选择打印机', level: BannerLevel.warning);
      return;
    }
    if (editing == null) {
      if (isQueue && _pickedFiles.isEmpty) {
        showAppToast(context, '请选择照片', level: BannerLevel.warning);
        return;
      }
      if (isSingle && _pickedFiles.isEmpty) {
        showAppToast(context, '请选择文件', level: BannerLevel.warning);
        return;
      }
    }
    if (isQueue && _scheduleType == 'once') {
      showAppToast(context, '照片队列请选择每天、每周或每月', level: BannerLevel.warning);
      return;
    }

    var scheduleTime = _timeCtrl.text.trim();
    var runAtIso = '';
    var startDate = '';
    if (_scheduleType == 'once') {
      final normalizedRunAt = _normalizeRunAtLocal(_runAtCtrl.text);
      if (normalizedRunAt == null) {
        showAppToast(
          context,
          '执行时间格式无效，应为 YYYY-MM-DD HH:MM',
          level: BannerLevel.warning,
        );
        return;
      }
      final parsed = _parseLocalRunAt(normalizedRunAt);
      if (parsed == null) {
        showAppToast(
          context,
          '执行时间格式无效，应为 YYYY-MM-DD HH:MM',
          level: BannerLevel.warning,
        );
        return;
      }
      _runAtCtrl.text = normalizedRunAt;
      runAtIso = _utcIsoFromLocal(parsed);
    } else {
      final normalizedTime = _normalizeScheduleTime(scheduleTime);
      if (normalizedTime == null) {
        showAppToast(context, '执行时间格式无效，应为 HH:MM', level: BannerLevel.warning);
        return;
      }
      scheduleTime = normalizedTime;
      _timeCtrl.text = normalizedTime;
      final rawStart = _startDateCtrl.text.trim();
      if (rawStart.isNotEmpty) {
        final normalizedStart = _normalizeDateInput(rawStart);
        if (normalizedStart == null) {
          showAppToast(
            context,
            '开始日期格式无效，应为 YYYY-MM-DD',
            level: BannerLevel.warning,
          );
          return;
        }
        startDate = normalizedStart;
        _startDateCtrl.text = normalizedStart;
      }
    }
    if (_scheduleType == 'monthly' && (_day < 1 || _day > 31)) {
      showAppToast(context, '每月日期应为 1–31', level: BannerLevel.warning);
      return;
    }
    if (_scheduleType == 'weekly' && (_weekday < 0 || _weekday > 6)) {
      showAppToast(context, '星期无效', level: BannerLevel.warning);
      return;
    }

    var photosPerRun = 1;
    if (isQueue) {
      final parsed = int.tryParse(_photosPerRunCtrl.text.trim());
      if (parsed == null || parsed < 1 || parsed > 100) {
        showAppToast(context, '每次打印张数应为 1–100', level: BannerLevel.warning);
        return;
      }
      photosPerRun = parsed;
    }

    final settings = _settings.copyWith(
      pageRange: isBing ? '' : normalizePageRange(_settings.pageRange),
      watermarkText: _settings.watermarkText.trim(),
      copies: isBing ? 1 : (_settings.copies < 1 ? 1 : _settings.copies),
      photoDateWatermark: isBing ? false : _settings.photoDateWatermark,
      orientation: isSingle && _settings.orientation == 'auto'
          ? 'portrait'
          : _settings.orientation,
      scalePercent: _settings.scalePercent.clamp(10, 400).toInt(),
    );

    setState(() => _submitting = true);
    try {
      if (editing == null) {
        await client.createScheduledPrint(
          name: name.isEmpty
              ? (isBing ? '每日壁纸' : _pickedFiles.first.filename)
              : name,
          printSettings: settings,
          scheduleType: _scheduleType,
          scheduleTime: _scheduleType == 'once' ? '' : scheduleTime,
          scheduleWeekday: _weekday,
          scheduleDay: _day,
          runAt: runAtIso,
          source: isBing ? 'bing' : 'upload',
          files: [
            for (final f in _pickedFiles)
              (file: File(f.path), filename: f.filename),
          ],
          isPhotoQueue: isQueue,
          photosPerRun: isQueue ? photosPerRun : 1,
          loop: isQueue ? _loop : false,
          startDate: _scheduleType == 'once' ? '' : startDate,
        );
        AppHaptics.success();
        if (mounted) {
          showAppToast(context, '已创建定时任务', level: BannerLevel.success);
          Navigator.of(context).pop(true);
        }
      } else {
        await client.updateScheduledPrint(
          editing.id,
          editing.toUpdatePayload(
            nameOverride: name,
            printerUriOverride: settings.printerUri,
            scheduleTypeOverride: _scheduleType,
            scheduleTimeOverride: _scheduleType == 'once'
                ? editing.scheduleTime
                : scheduleTime,
            scheduleWeekdayOverride: _weekday,
            scheduleDayOverride: _day,
            runAtOverride: _scheduleType == 'once' ? runAtIso : '',
            photosPerRunOverride: isQueue ? photosPerRun : null,
            loopOverride: isQueue ? _loop : false,
            startDateOverride: _scheduleType == 'once' ? '' : startDate,
            printSettingsOverride: settings,
          ),
        );
        AppHaptics.success();
        if (mounted) {
          showAppToast(context, '已保存', level: BannerLevel.success);
          Navigator.of(context).pop(true);
        }
      }
    } catch (e) {
      AppHaptics.error();
      if (mounted) {
        showAppToast(
          context,
          editing == null ? '创建失败：$e' : '保存失败：$e',
          level: BannerLevel.error,
        );
      }
    } finally {
      client.close();
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.editing;
    final isQueue = _mode == 'queue';
    final isSingle = _mode == 'single';
    final isBing = _mode == 'bing';
    final existingFiles = editing?.files ?? const <ScheduledFile>[];
    final currentFilename = editing != null
        ? editing.filename
        : (_pickedFiles.isNotEmpty ? _pickedFiles.first.filename : '');
    final showPhotoDate =
        isQueue || (isSingle && _isPhotoFilename(currentFilename));
    final hasQueuePhotos =
        isQueue &&
        ((editing == null && _pickedFiles.isNotEmpty) ||
            (editing != null && existingFiles.isNotEmpty));

    return AppPageScaffold(
      title: editing == null ? '新建定时任务' : '编辑定时任务',
      loading: _submitting,
      actions: [
        IconButton(
          tooltip: '关闭',
          icon: const AppGlyphIcon(Glyphs.close),
          onPressed: () => Navigator.of(context).pop(false),
        ),
      ],
      body: AppContentView(
        children: [
          if (editing == null)
            Padding(
              padding: const EdgeInsets.only(
                bottom: segmentedControlOverhangY + 4,
              ),
              child: SegmentedControl<String>(
                value: _mode,
                segments: const [
                  ('queue', '照片队列'),
                  ('single', '单文件'),
                  ('bing', '每日壁纸'),
                ],
                onChanged: _onModeChanged,
              ),
            ),
          generateSection(
            atTop: editing != null,
            title: editing == null ? null : '任务',
            items: [
              if (editing != null)
                DecorationListItem(
                  title: const Text('来源'),
                  trailing: Text(switch (_mode) {
                    'bing' => '每日壁纸',
                    'queue' => '照片队列 (${existingFiles.length} 张)',
                    _ => '单文件',
                  }, style: context.listValueStyle),
                ),
              AppInputListItem(
                label: '名称',
                controller: _nameCtrl,
                hintText: '可选，如 每周例会纪要',
                textAlign: TextAlign.end,
              ),
              if (editing == null && isQueue)
                DecorationListItem(
                  title: const Text('添加照片'),
                  subtitle: Text(
                    _pickedFiles.isEmpty
                        ? '支持 JPG / PNG / GIF，最多 100 张，可调整顺序'
                        : '已选 ${_pickedFiles.length} 张',
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    spacing: 6,
                    children: [
                      Text(
                        _pickedFiles.isEmpty ? '选择' : '继续添加',
                        style: context.listValueStyle,
                      ),
                      const AppGlyphIcon(Glyphs.chevronForward),
                    ],
                  ),
                  onPressed: _pickPhotos,
                ),
              if (editing == null && isSingle)
                DecorationListItem(
                  title: const Text('文件'),
                  subtitle: _pickedFiles.isEmpty
                      ? null
                      : Text(
                          _pickedFiles.first.filename,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    spacing: 6,
                    children: [
                      Text(
                        _pickedFiles.isEmpty ? '选择' : '更换',
                        style: context.listValueStyle,
                      ),
                      const AppGlyphIcon(Glyphs.chevronForward),
                    ],
                  ),
                  onPressed: _pickSingleFile,
                ),
              if (editing != null)
                DecorationListItem(
                  title: const Text('文件'),
                  subtitle: Text(
                    _mode == 'bing'
                        ? '使用每日 Bing 壁纸'
                        : (isQueue
                              ? _existingFilesSummary(existingFiles)
                              : (editing.filename.isNotEmpty
                                    ? editing.filename
                                    : '—')),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
            ],
          ),
          if (hasQueuePhotos) ...[
            const SizedBox(height: 10),
            if (editing == null)
              _buildPickedPhotos()
            else
              _buildExistingPhotos(editing),
          ],
          if (isBing)
            generateSection(
              title: 'Bing 壁纸预览',
              items: [
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: _buildBingPreview(),
                ),
              ],
            ),
          generateSection(
            title: '计划',
            footer: _scheduleType == 'once'
                ? '按服务器本地时区执行；时间格式 YYYY-MM-DD HH:MM'
                : '按服务器本地时区执行；开始日期可留空',
            items: [
              Builder(
                builder: (rowCtx) => DecorationListItem(
                  title: const Text('频率'),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    spacing: 4,
                    children: [
                      Text(
                        _scheduleTypeLabel(_scheduleType),
                        style: rowCtx.listValueStyle,
                      ),
                      const AppGlyphIcon(Glyphs.chevronForward),
                    ],
                  ),
                  onPressed: () async {
                    final options = <_PickerOption>[
                      if (!isQueue)
                        (value: 'once', label: '单次', subtitle: null),
                      const (value: 'daily', label: '每天', subtitle: null),
                      const (value: 'weekly', label: '每周', subtitle: null),
                      const (value: 'monthly', label: '每月', subtitle: null),
                    ];
                    final picked = await showDropdownPicker<String>(
                      context: rowCtx,
                      selected: _scheduleType,
                      options: options,
                    );
                    if (picked == null || !mounted) return;
                    setState(() {
                      _scheduleType = picked;
                      if (isQueue && picked == 'once') _scheduleType = 'daily';
                    });
                  },
                ),
              ),
              if (_scheduleType == 'once')
                AppInputListItem(
                  label: '执行时间',
                  controller: _runAtCtrl,
                  hintText: 'YYYY-MM-DD HH:MM',
                  keyboardType: TextInputType.datetime,
                  textAlign: TextAlign.end,
                )
              else ...[
                AppInputListItem(
                  label: '开始日期',
                  controller: _startDateCtrl,
                  hintText: 'YYYY-MM-DD（可选）',
                  keyboardType: TextInputType.datetime,
                  textAlign: TextAlign.end,
                ),
                AppInputListItem(
                  label: '执行时间',
                  controller: _timeCtrl,
                  hintText: 'HH:MM',
                  keyboardType: TextInputType.datetime,
                  textAlign: TextAlign.end,
                ),
                if (_scheduleType == 'weekly')
                  Builder(
                    builder: (rowCtx) => DecorationListItem(
                      title: const Text('星期'),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        spacing: 4,
                        children: [
                          Text(
                            _weekdayName(_weekday),
                            style: rowCtx.listValueStyle,
                          ),
                          const AppGlyphIcon(Glyphs.chevronForward),
                        ],
                      ),
                      onPressed: () async {
                        final picked = await showDropdownPicker<int>(
                          context: rowCtx,
                          selected: _weekday,
                          options: [
                            for (var w = 0; w <= 6; w++)
                              (
                                value: w,
                                label: _weekdayName(w),
                                subtitle: null,
                              ),
                          ],
                        );
                        if (picked == null || !mounted) return;
                        setState(() => _weekday = picked);
                      },
                    ),
                  ),
                if (_scheduleType == 'monthly')
                  Builder(
                    builder: (rowCtx) => DecorationListItem(
                      title: const Text('日期'),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        spacing: 4,
                        children: [
                          Text('$_day 日', style: rowCtx.listValueStyle),
                          const AppGlyphIcon(Glyphs.chevronForward),
                        ],
                      ),
                      onPressed: () async {
                        final picked = await showDropdownPicker<int>(
                          context: rowCtx,
                          selected: _day,
                          options: [
                            for (var d = 1; d <= 31; d++)
                              (value: d, label: '$d 日', subtitle: null),
                          ],
                        );
                        if (picked == null || !mounted) return;
                        setState(() => _day = picked);
                      },
                    ),
                  ),
              ],
            ],
          ),
          _PrintSettingsEditor(
            controller: c,
            settings: _settings,
            onChanged: (next) {
              if (mounted) setState(() => _settings = next);
            },
            printers: c.printers,
            showPrinter: true,
            allowOrientationAuto: !isSingle,
            showCopies: !isBing,
            showPhotoDateWatermark: showPhotoDate,
            showPageRange: !isBing,
            showAdvanced: false,
            sectionTitle: '打印设置',
          ),
          if (isQueue)
            generateSection(
              title: '队列',
              footer: '按队列顺序每次提交设定张数，每张份数由打印设置决定；失败会停止并保留已提交的照片。',
              items: [
                AppInputListItem(
                  label: '每次张数',
                  controller: _photosPerRunCtrl,
                  hintText: '1–100',
                  keyboardType: TextInputType.number,
                  textAlign: TextAlign.end,
                ),
                DecorationListItem(
                  title: const Text('循环打印'),
                  subtitle: const Text('全部照片提交后从头继续；不循环则全部提交后结束'),
                  trailing: Switch(
                    value: _loop,
                    onChanged: (v) {
                      AppHaptics.selection();
                      setState(() => _loop = v);
                    },
                  ),
                ),
              ],
            ),
          Padding(
            padding: const EdgeInsets.only(top: 20),
            child: FilledButton(
              onPressed: _submitting ? null : _submit,
              child: Text(editing == null ? '创建' : '保存'),
            ),
          ),
        ],
      ),
    );
  }

  String _existingFilesSummary(List<ScheduledFile> files) {
    if (files.isEmpty) return '—';
    final names = files.take(3).map((f) => f.filename).join('、');
    return files.length > 3 ? '$names 等 ${files.length} 张' : names;
  }

  Widget _photoPlaceholder() {
    final cs = context.colorScheme;
    return ColoredBox(
      color: cs.surfaceContainerHigh,
      child: Center(
        child: AppGlyphIcon(AppGlyphs.image, size: 20, color: cs.onSurfaceVariant),
      ),
    );
  }

  Widget _miniIconButton({
    required Glyph glyph,
    required String tooltip,
    required VoidCallback? onPressed,
  }) {
    return IconButton(
      tooltip: tooltip,
      iconSize: appIconSize,
      style: const ButtonStyle(
        minimumSize: Size(32, 32),
        padding: EdgeInsets.zero,
        tapTargetSize: TapTargetSize.shrinkWrap,
      ),
      icon: AppGlyphIcon(glyph),
      onPressed: onPressed,
    );
  }

  Widget _buildPickedPhotos() {
    return SizedBox(
      height: 136,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: _pickedFiles.length,
        separatorBuilder: (_, _) => const SizedBox(width: 10),
        itemBuilder: (context, index) {
          final info = _pickedFiles[index];
          final file = File(info.path);
          return SizedBox(
            width: 116,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 4,
              children: [
                Expanded(
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      ClipRSuperellipse(
                        borderRadius: AppRadius.all(AppCorner.md),
                        child: file.existsSync()
                            ? Image.file(
                                file,
                                fit: BoxFit.cover,
                                cacheWidth: 240,
                                errorBuilder: (_, _, _) => _photoPlaceholder(),
                              )
                            : _photoPlaceholder(),
                      ),
                      Positioned(
                        left: 5,
                        top: 5,
                        child: _ThumbBadge(label: '${index + 1}'),
                      ),
                    ],
                  ),
                ),
                Text(
                  info.filename,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: context.listCaptionStyle,
                ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    _miniIconButton(
                      glyph: Glyphs.chevronBack,
                      tooltip: '前移',
                      onPressed: index == 0
                          ? null
                          : () => _movePhoto(index, index - 1),
                    ),
                    _miniIconButton(
                      glyph: Glyphs.chevronForward,
                      tooltip: '后移',
                      onPressed: index == _pickedFiles.length - 1
                          ? null
                          : () => _movePhoto(index, index + 1),
                    ),
                    _miniIconButton(
                      glyph: Glyphs.close,
                      tooltip: '移除',
                      onPressed: () {
                        AppHaptics.selection();
                        setState(() => _pickedFiles.removeAt(index));
                      },
                    ),
                  ],
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildExistingPhotos(ScheduledPrint task) {
    final total = task.files.length;
    final index = task.nextFileIndex.clamp(0, total).toInt();
    return SizedBox(
      height: 100,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: total,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, i) {
          final file = task.files[i];
          final isDone = i < index;
          final isNext = i == index && !task.completed;
          return SizedBox(
            width: 96,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 4,
              children: [
                Expanded(
                  child: _ScheduledThumbnail(
                    controller: c,
                    taskId: task.id,
                    index: i,
                    filename: file.filename,
                    width: 96,
                    height: 72,
                    dimmed: isDone,
                    highlight: isNext,
                    badge: isDone
                        ? const _ThumbBadge(glyph: Glyphs.check, round: true)
                        : (isNext ? const _ThumbBadge(label: '下一张') : null),
                  ),
                ),
                Text(
                  file.filename,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: context.listCaptionStyle,
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildBingPreview() {
    final cs = context.colorScheme;
    if (_bingLoading) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 24),
        child: Center(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 8,
            children: [
              const ActivityIndicator(size: 18),
              Text('正在加载 Bing 预览…', style: context.listSubtitleStyle),
            ],
          ),
        ),
      );
    }
    if (_bingError) {
      return Card(
        inert: true,
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Expanded(
              child: Text(
                'Bing 预览加载失败，请检查网络后重试',
                style: context.listSubtitleStyle,
              ),
            ),
            const SizedBox(width: 10),
            AppTonalButton(
              glyph: AppGlyphs.refresh,
              label: '重试',
              onPressed: _loadBingPreview,
            ),
          ],
        ),
      );
    }
    final info = _bingInfo;
    final bytes = _bingBytes;
    if (info == null || bytes == null) {
      return Card(
        inert: true,
        padding: const EdgeInsets.all(16),
        child: Text('暂无预览', style: context.listSubtitleStyle),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        ClipRSuperellipse(
          borderRadius: AppRadius.all(AppCorner.lg),
          child: Surface(
            color: cs.surfaceContainerHigh,
            child: Image.memory(
              bytes,
              fit: BoxFit.contain,
              height: 220,
              gaplessPlayback: true,
              errorBuilder: (_, _, _) => Padding(
                padding: const EdgeInsets.all(24),
                child: Center(
                  child: Text('图片无法显示', style: context.listSubtitleStyle),
                ),
              ),
            ),
          ),
        ),
        if (info.title.isNotEmpty)
          Text(
            info.title,
            style: AppTextStyle.subheadline.of(context, emphasized: true),
          ),
        Text(
          [
            info.date,
            if (info.copyright.isNotEmpty) info.copyright,
          ].join(' · '),
          style: context.listCaptionStyle,
        ),
        Align(
          alignment: Alignment.centerLeft,
          child: AppTonalButton(
            glyph: AppGlyphs.refresh,
            label: '刷新预览',
            onPressed: _loadBingPreview,
          ),
        ),
      ],
    );
  }
}

// ── Scheduled thumbnails (cached, authenticated) ────────────────────────────

class _ScheduledThumbnailCache {
  static final Map<(int, int), Uint8List> _cache = {};
  static final Map<(int, int), Future<Uint8List?>> _inflight = {};

  static Uint8List? get(int taskId, int index) => _cache[(taskId, index)];

  static Future<Uint8List?> load(
    (int, int) key,
    Future<Uint8List> Function() fetch,
  ) {
    final cached = _cache[key];
    if (cached != null) return Future.value(cached);
    final existing = _inflight[key];
    if (existing != null) return existing;
    final future = _fetchAndCache(key, fetch);
    _inflight[key] = future;
    return future;
  }

  static Future<Uint8List?> _fetchAndCache(
    (int, int) key,
    Future<Uint8List> Function() fetch,
  ) async {
    try {
      final bytes = await fetch();
      _cache[key] = bytes;
      return bytes;
    } catch (_) {
      return null;
    } finally {
      _inflight.remove(key);
    }
  }

  static void invalidate(int taskId) {
    _cache.removeWhere((key, _) => key.$1 == taskId);
    _inflight.removeWhere((key, _) => key.$1 == taskId);
  }
}

class _ScheduledThumbnail extends StatefulWidget {
  const _ScheduledThumbnail({
    required this.controller,
    required this.taskId,
    required this.index,
    required this.filename,
    this.width = 96,
    this.height = 72,
    this.dimmed = false,
    this.highlight = false,
    this.badge,
  });

  final AppController controller;
  final int taskId;
  final int index;
  final String filename;
  final double width;
  final double height;
  final bool dimmed;
  final bool highlight;
  final Widget? badge;

  @override
  State<_ScheduledThumbnail> createState() => _ScheduledThumbnailState();
}

class _ScheduledThumbnailState extends State<_ScheduledThumbnail> {
  Uint8List? _bytes;
  bool _loading = false;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _bytes = _ScheduledThumbnailCache.get(widget.taskId, widget.index);
    if (_bytes == null) {
      _loading = true;
      _fetch();
    }
  }

  @override
  void didUpdateWidget(covariant _ScheduledThumbnail oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.taskId != widget.taskId || oldWidget.index != widget.index) {
      _bytes = _ScheduledThumbnailCache.get(widget.taskId, widget.index);
      _failed = false;
      _loading = false;
      if (_bytes == null) {
        _loading = true;
        _fetch();
      }
    }
  }

  Future<void> _fetch() async {
    final key = (widget.taskId, widget.index);
    final bytes = await _ScheduledThumbnailCache.load(key, () async {
      final client = widget.controller.api;
      if (client == null) throw StateError('no api client');
      try {
        return await client.getScheduledThumbnail(widget.taskId, widget.index);
      } finally {
        client.close();
      }
    });
    if (!mounted) return;
    setState(() {
      _bytes = bytes;
      _loading = false;
      _failed = bytes == null;
    });
  }

  Widget _placeholder(ColorScheme cs, bool loading) {
    return Center(
      child: loading
          ? const ActivityIndicator(size: 16)
          : AppGlyphIcon(AppGlyphs.image, size: 20, color: cs.onSurfaceVariant),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = context.colorScheme;
    final Widget content;
    if (_bytes != null) {
      content = Image.memory(
        _bytes!,
        fit: BoxFit.cover,
        width: widget.width,
        height: widget.height,
        gaplessPlayback: true,
        errorBuilder: (_, _, _) => _placeholder(cs, false),
      );
    } else {
      content = _placeholder(cs, _loading && !_failed);
    }
    final shape = widget.highlight
        ? AppShape.all(
            AppCorner.md,
          ).copyWith(side: BorderSide(color: cs.primary, width: 2))
        : AppShape.all(AppCorner.md);
    return SizedBox(
      width: widget.width,
      height: widget.height,
      child: Surface.transparent(
        shape: shape,
        child: ClipRSuperellipse(
          borderRadius: AppRadius.all(AppCorner.md),
          child: Stack(
            fit: StackFit.expand,
            children: [
              ColoredBox(
                color: cs.surfaceContainerHigh,
                child: widget.dimmed && _bytes != null
                    ? Opacity(opacity: 0.5, child: content)
                    : content,
              ),
              if (widget.badge != null)
                Positioned(left: 4, bottom: 4, child: widget.badge!),
            ],
          ),
        ),
      ),
    );
  }
}

class _ThumbBadge extends StatelessWidget {
  const _ThumbBadge({this.label, this.glyph, this.round = false});

  final String? label;
  final Glyph? glyph;
  final bool round;

  @override
  Widget build(BuildContext context) {
    final cs = context.colorScheme;
    final label = this.label;
    final glyph = this.glyph;
    return Surface(
      color: cs.primary,
      shape: round ? AppShape.circle : AppShape.all(AppCorner.xs),
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: label != null ? 5 : 3,
          vertical: label != null ? 2 : 3,
        ),
        child: label != null
            ? Text(
                label,
                style: AppTextStyle.caption2
                    .of(context, emphasized: true)
                    .copyWith(color: cs.onPrimary),
              )
            : AppGlyphIcon(glyph!, size: 12, color: cs.onPrimary),
      ),
    );
  }
}
