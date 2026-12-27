import 'dart:async';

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

class ScanPage extends StatefulWidget {
  const ScanPage({super.key, required this.controller});

  final AppController controller;

  @override
  State<ScanPage> createState() => _ScanPageState();
}

class _ScanPageState extends State<ScanPage> {
  static const _defaultResolutions = ['75', '150', '300', '600'];
  static const _defaultModes = ['Color', 'Gray', 'Lineart'];
  static const _limitOptions = [20, 50, 100, 200];

  bool _busy = false;
  bool _loadingAll = false;
  bool _scanUnsupported = false;
  bool _resolutionInitialized = false;
  bool _needsReload = false;
  String? _observedServerId;
  bool? _observedLocalDevices;

  String _selectedDevice = '';
  String _mode = 'Color';
  String _resolution = '150';
  String _defaultResolution = '';
  List<String> _resolutionPicks = List.of(_defaultResolutions);
  List<String> _modeValues = List.of(_defaultModes);
  String _source = '';
  String _format = 'png';
  bool _manualPages = false;
  int _limit = 50;
  String _appliedStartDate = '';
  String _appliedEndDate = '';
  String _appliedUsername = '';
  int _appliedLimit = 50;

  final _filenameCtrl = TextEditingController();
  final _customResolutionCtrl = TextEditingController();
  final _pagesCtrl = TextEditingController(text: '1');
  final _startDateCtrl = TextEditingController();
  final _endDateCtrl = TextEditingController();
  final _usernameCtrl = TextEditingController();

  ScanProbeResult? _probe;
  Map<String, ScanOption> _options = {};
  ScanJobStatus? _activeJob;
  Uint8List? _awaitingPreviewBytes;
  int _awaitingPreviewPage = 0;
  bool _continueBusy = false;
  Timer? _pollTimer;

  AppController get c => widget.controller;

  bool get _localDevicesEnabled =>
      c.authConfig.scanningEnabled && !c.scanUnsupported && !_scanUnsupported;

  bool _isAdfSource(String source) {
    final s = source.trim().toLowerCase();
    return s.contains('adf') || s.contains('feeder');
  }

  @override
  void initState() {
    super.initState();
    _observedServerId = c.activeServerId;
    _observedLocalDevices = c.authConfig.scanningEnabled;
    c.addListener(_handleControllerChange);
    Future.microtask(() => _loadAll(forceDevices: false));
  }

  @override
  void dispose() {
    c.removeListener(_handleControllerChange);
    _pollTimer?.cancel();
    _filenameCtrl.dispose();
    _customResolutionCtrl.dispose();
    _pagesCtrl.dispose();
    _startDateCtrl.dispose();
    _endDateCtrl.dispose();
    _usernameCtrl.dispose();
    super.dispose();
  }

  void _handleControllerChange() {
    final serverId = c.activeServerId;
    final localDevices = c.authConfig.scanningEnabled;
    final serverChanged = serverId != _observedServerId;
    final localChanged = localDevices != _observedLocalDevices;
    _observedServerId = serverId;
    _observedLocalDevices = localDevices;

    if (serverChanged) {
      _scanUnsupported = false;
      _resolutionInitialized = false;
      _needsReload = true;
      _pollTimer?.cancel();
      unawaited(NativeBridge.instance.setKeepScreenOn(false));
      if (mounted) {
        setState(() {
          _selectedDevice = '';
          _probe = null;
          _options = {};
          _resolutionPicks = List.of(_defaultResolutions);
          _modeValues = List.of(_defaultModes);
          _defaultResolution = '';
          _source = '';
          _activeJob = null;
        });
      }
    } else if (localChanged && localDevices) {
      _needsReload = true;
    } else if (!c.scanUnsupported && _scanUnsupported) {
      _scanUnsupported = false;
      _needsReload = true;
    }

    if (_needsReload && !c.loading && c.currentUser != null && mounted) {
      _needsReload = false;
      Future.microtask(() => _loadAll(forceDevices: false));
    }
  }

  Future<void> _loadAll({required bool forceDevices}) async {
    if (!mounted || c.activeServer == null || _loadingAll) return;
    if (!_localDevicesEnabled) {
      setState(() => _busy = false);
      return;
    }
    _loadingAll = true;
    setState(() => _busy = true);
    try {
      _syncAppliedFilters(warn: true);
      await Future.wait([
        c.refreshScanDevices(force: forceDevices),
        _loadRecords(),
      ]);
      if (c.scanDevices.isNotEmpty &&
          !c.scanDevices.any((d) => d.name == _selectedDevice)) {
        await _selectDevice(c.scanDevices.first.name);
      }
    } finally {
      _loadingAll = false;
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _selectDevice(String device) async {
    if (!mounted) return;
    setState(() {
      _selectedDevice = device;
      _probe = null;
      _options = {};
      _resolutionPicks = List.of(_defaultResolutions);
      _modeValues = List.of(_defaultModes);
      _defaultResolution = '';
      _source = '';
    });
    await _loadDeviceCapabilities(device);
  }

  Future<void> _loadDeviceCapabilities(String device) async {
    final client = c.api;
    if (client == null || device.isEmpty) return;
    try {
      final results = await Future.wait<dynamic>([
        client
            .probeScanDevice(device)
            .then<ScanProbeResult?>(
              (v) => v,
              onError: (Object e) {
                if (_isScanUnsupportedError(e)) _markScanUnsupported();
                return null;
              },
            ),
        client
            .getScanOptions(device)
            .then<Map<String, ScanOption>>(
              (v) => v,
              onError: (Object e) {
                if (_isScanUnsupportedError(e)) _markScanUnsupported();
                return <String, ScanOption>{};
              },
            ),
      ]);
      if (!mounted) return;
      setState(() {
        _probe = results[0] as ScanProbeResult?;
        final options = results[1] as Map<String, ScanOption>;
        _options = options;

        final modeOpt = options['mode'];
        final rawModes = (modeOpt?.values ?? const <String>[])
            .map((v) => v.trim())
            .where((v) => v.isNotEmpty)
            .toList();
        _modeValues = rawModes.isNotEmpty ? rawModes : List.of(_defaultModes);
        final modeDefault = modeOpt?.defaultValue.trim() ?? '';
        if (modeDefault.isNotEmpty && _modeValues.contains(modeDefault)) {
          _mode = modeDefault;
        } else if (!_modeValues.contains(_mode)) {
          _mode = _modeValues.first;
        }

        final resOpt = options['resolution'];
        final picks = _resolutionPicksFor(resOpt);
        _resolutionPicks = picks.values;
        _defaultResolution = picks.defaultValue;
        if (_resolution != 'custom') {
          if (!_resolutionInitialized) {
            if (_defaultResolution.isNotEmpty) {
              _resolution = _defaultResolution;
            } else if (!_resolutionPicks.contains(_resolution)) {
              _resolution = _resolutionPicks.isNotEmpty
                  ? _resolutionPicks.first
                  : '150';
            }
          } else if (!_resolutionPicks.contains(_resolution)) {
            _resolution = _defaultResolution.isNotEmpty
                ? _defaultResolution
                : (_resolutionPicks.isNotEmpty
                      ? _resolutionPicks.first
                      : '150');
          }
        }
        if (options.isNotEmpty) _resolutionInitialized = true;

        final srcValues = (options['source']?.values ?? const <String>[])
            .map((v) => v.trim())
            .where((v) => v.isNotEmpty)
            .toList();
        if (_source.isNotEmpty && !srcValues.contains(_source)) {
          _source = '';
        }
      });
    } finally {
      client.close();
    }
  }

  ({List<String> values, String defaultValue}) _resolutionPicksFor(
    ScanOption? option,
  ) {
    final fallback = List<String>.of(_defaultResolutions);
    if (option == null) return (values: fallback, defaultValue: '');

    final type = option.type.toLowerCase();
    if (type == 'list') {
      final values = <String>[];
      for (final raw in option.values) {
        final value = _normalizeResolutionToken(raw);
        if (value.isNotEmpty && !values.contains(value)) values.add(value);
      }
      if (values.isNotEmpty) {
        final def = _normalizeResolutionToken(option.defaultValue);
        return (values: values, defaultValue: values.contains(def) ? def : '');
      }
      return (values: fallback, defaultValue: '');
    }

    if (type == 'range') {
      final min = num.tryParse(option.min.trim());
      final max = num.tryParse(option.max.trim());
      final def = num.tryParse(option.defaultValue.trim());
      if (min != null &&
          max != null &&
          min.isFinite &&
          max.isFinite &&
          max > min) {
        final candidates = <num>[
          min,
          if (def != null && def.isFinite) def,
          150,
          300,
          600,
          max,
        ].where((v) => v.isFinite && v >= min && v <= max).toList()..sort();
        final values = <String>[];
        for (final candidate in candidates) {
          final value = _formatResolution(candidate);
          if (!values.contains(value)) values.add(value);
        }
        if (values.isNotEmpty) {
          final defValue =
              (def != null && def.isFinite && def >= min && def <= max)
              ? _formatResolution(def)
              : '';
          return (
            values: values,
            defaultValue: values.contains(defValue) ? defValue : '',
          );
        }
      }
    }
    return (values: fallback, defaultValue: '');
  }

  String _formatResolution(num value) {
    if (value == value.roundToDouble()) return value.round().toString();
    return value.toString();
  }

  String _normalizeResolutionToken(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return '';
    final parsed = num.tryParse(trimmed);
    if (parsed == null) return trimmed;
    if (!parsed.isFinite) return '';
    return _formatResolution(parsed);
  }

  String? _effectiveResolution() {
    if (_resolution != 'custom') return _resolution;
    final value = int.tryParse(_customResolutionCtrl.text.trim());
    if (value == null || value < 50 || value > 4800) return null;
    return value.toString();
  }

  Future<void> _startScan() async {
    final client = c.api;
    if (client == null || _selectedDevice.isEmpty) {
      showAppToast(context, '请先选择扫描仪', level: BannerLevel.warning);
      return;
    }
    if (!_localDevicesEnabled) {
      showAppToast(context, '当前服务器未启用本地扫描设备', level: BannerLevel.warning);
      return;
    }
    final resolution = _effectiveResolution();
    if (resolution == null) {
      AppHaptics.warning();
      showAppToast(
        context,
        '自定义分辨率需为 50–4800 之间的整数',
        level: BannerLevel.warning,
      );
      return;
    }
    final isPdf = _format == 'pdf';
    final useManual = isPdf && _manualPages && !_isAdfSource(_source);
    var requestedPages = 1;
    if (isPdf && !useManual) {
      final rawPages = _pagesCtrl.text.trim();
      final parsedPages = rawPages.isEmpty ? 1 : int.tryParse(rawPages);
      if (parsedPages == null || parsedPages < 1 || parsedPages > 50) {
        AppHaptics.warning();
        showAppToast(context, '多页扫描页数需为 1–50', level: BannerLevel.warning);
        return;
      }
      requestedPages = parsedPages;
    }
    AppHaptics.medium();
    setState(() {
      _busy = true;
      _awaitingPreviewBytes = null;
      _awaitingPreviewPage = 0;
    });
    await NativeBridge.instance.setKeepScreenOn(true);
    try {
      final created = await client.createScanJob(
        device: _selectedDevice,
        mode: _mode,
        resolution: resolution,
        source: _source,
        format: _format,
        filename: _filenameCtrl.text.trim(),
        pages: requestedPages,
        manual: useManual,
      );
      if (!mounted) return;
      setState(() {
        _activeJob = ScanJobStatus(
          id: created.jobId,
          recordId: created.recordId,
          status: 'running',
          filename: created.filename,
          device: _selectedDevice,
          mode: _mode,
          resolution: int.tryParse(resolution) ?? 150,
          source: _source,
          format: _format,
          manualPages: created.manual,
          token: created.token,
          pagesTotal: (isPdf && !created.manual) ? requestedPages : 0,
        );
      });
      _startPollingJob(created.jobId);
    } on CupsApiException catch (e) {
      await NativeBridge.instance.setKeepScreenOn(false);
      if (e.statusCode == 501) {
        _markScanUnsupported();
      } else {
        AppHaptics.error();
        if (mounted) {
          showAppToast(context, '扫描失败：$e', level: BannerLevel.error);
        }
      }
    } catch (e) {
      AppHaptics.error();
      await NativeBridge.instance.setKeepScreenOn(false);
      if (mounted) showAppToast(context, '扫描失败：$e', level: BannerLevel.error);
    } finally {
      client.close();
      if (mounted) setState(() => _busy = false);
    }
  }

  void _startPollingJob(String jobId) {
    _pollTimer?.cancel();
    _pollTimer = Timer.periodic(const Duration(seconds: 1), (_) async {
      final client = c.api;
      if (client == null) {
        _pollTimer?.cancel();
        return;
      }
      try {
        final status = await client.getScanJob(jobId);
        if (!mounted) return;
        setState(() => _activeJob = status);
        if (status.isAwaitingPage &&
            status.pageCount > 0 &&
            status.pageCount != _awaitingPreviewPage) {
          _awaitingPreviewPage = status.pageCount;
          unawaited(_loadAwaitingPagePreview(status.id, status.pageCount));
        }
        if (!status.isActive) {
          _pollTimer?.cancel();
          await NativeBridge.instance.setKeepScreenOn(false);
          await _loadRecords();
          if (status.isSucceeded) {
            AppHaptics.success();
            if (mounted) {
              showAppToast(
                context,
                '扫描完成：${status.filename}',
                level: BannerLevel.success,
              );
            }
            await c.dispatchNotification(
              category: NotificationCategory.scanCompleted,
              title: '扫描完成',
              body: '${status.filename} (${formatBytes(status.sizeBytes)})',
            );
          } else {
            AppHaptics.error();
            if (mounted) {
              final message = status.error.isNotEmpty
                  ? status.error
                  : (status.status == 'cancelled' ? '扫描已取消' : '扫描已停止');
              showAppToast(context, message, level: BannerLevel.warning);
            }
          }
        }
      } catch (e) {
        _pollTimer?.cancel();
        await NativeBridge.instance.setKeepScreenOn(false);
        if (_isScanUnsupportedError(e)) _markScanUnsupported();
      } finally {
        client.close();
      }
    });
  }

  Future<void> _loadAwaitingPagePreview(String jobId, int page) async {
    final client = c.api;
    if (client == null) return;
    try {
      final bytes = await client.getScanPagePreview(jobId, page);
      if (mounted &&
          _activeJob?.id == jobId &&
          _awaitingPreviewPage == page) {
        setState(() => _awaitingPreviewBytes = bytes);
      }
    } catch (_) {
      // Ignore transient preview errors.
    } finally {
      client.close();
    }
  }

  Future<void> _continueManualScan(String action) async {
    final job = _activeJob;
    final client = c.api;
    if (job == null || client == null || _continueBusy) return;
    AppHaptics.medium();
    setState(() => _continueBusy = true);
    try {
      final updated = await client.continueScanJob(
        job.id,
        action: action,
        token: job.token,
      );
      if (!mounted) return;
      setState(() {
        _activeJob = updated;
        if (action == 'rescan' || action == 'next') {
          _awaitingPreviewBytes = null;
          _awaitingPreviewPage = 0;
        }
      });
    } catch (e) {
      AppHaptics.error();
      if (mounted) {
        showAppToast(context, '操作失败：$e', level: BannerLevel.error);
      }
    } finally {
      client.close();
      if (mounted) setState(() => _continueBusy = false);
    }
  }

  Future<void> _cancelActiveScan() async {
    final job = _activeJob;
    final client = c.api;
    if (job == null || client == null) return;
    try {
      await client.cancelScanJob(job.id);
      AppHaptics.medium();
      if (mounted) {
        showAppToast(context, '已请求取消扫描', level: BannerLevel.info);
      }
    } catch (e) {
      if (_isScanUnsupportedError(e)) {
        _markScanUnsupported();
      } else if (mounted) {
        showAppToast(context, '取消失败：$e', level: BannerLevel.error);
      }
    } finally {
      client.close();
    }
  }

  Future<void> _openScanRecord(ScanRecord rec) async {
    if (!_localDevicesEnabled) return;
    final client = c.api;
    if (client == null) return;
    setState(() => _busy = true);
    try {
      final dl = await client.downloadScanRecord(
        rec.id,
        fallbackFilename: rec.filename,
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
            source: 'scan',
          );
        },
      );
    } catch (e) {
      if (_isScanUnsupportedError(e)) {
        _markScanUnsupported();
      } else if (mounted) {
        showAppToast(context, '加载失败：$e', level: BannerLevel.error);
      }
    } finally {
      client.close();
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _deleteScanRecord(ScanRecord rec) async {
    if (!_localDevicesEnabled) return;
    final ok = await showConfirmDialog(
      context: context,
      title: '删除记录',
      message: '确定删除「${rec.filename}」吗？',
      confirmLabel: '删除',
      destructive: true,
    );
    if (!ok || !mounted) return;
    final client = c.api;
    if (client == null) return;
    try {
      await client.deleteScanRecord(rec.id);
      AppHaptics.success();
      await _loadRecords();
    } catch (e) {
      if (_isScanUnsupportedError(e)) {
        _markScanUnsupported();
      } else if (mounted) {
        showAppToast(context, '删除失败：$e', level: BannerLevel.error);
      }
    } finally {
      client.close();
    }
  }

  Future<bool> _loadRecords() async {
    if (!_localDevicesEnabled) return false;
    await c.refreshScanRecords(
      limit: _appliedLimit,
      startDate: _appliedStartDate.isEmpty ? null : _appliedStartDate,
      endDate: _appliedEndDate.isEmpty ? null : _appliedEndDate,
      username: _appliedUsername.isEmpty ? null : _appliedUsername,
    );
    return true;
  }

  bool _syncAppliedFilters({required bool warn}) {
    final error = _validateFilters();
    if (error != null) {
      if (warn && mounted) {
        showAppToast(context, error, level: BannerLevel.warning);
      }
      return false;
    }
    _appliedStartDate = _startDateCtrl.text.trim();
    _appliedEndDate = _endDateCtrl.text.trim();
    _appliedUsername = _usernameCtrl.text.trim();
    _appliedLimit = _limit;
    return true;
  }

  Future<void> _applyFilters() async {
    AppHaptics.light();
    if (!_syncAppliedFilters(warn: true)) return;
    setState(() => _busy = true);
    try {
      await _loadRecords();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _clearFilters() async {
    AppHaptics.selection();
    _startDateCtrl.clear();
    _endDateCtrl.clear();
    _usernameCtrl.clear();
    _appliedStartDate = '';
    _appliedEndDate = '';
    _appliedUsername = '';
    _appliedLimit = 50;
    setState(() {
      _limit = 50;
      _busy = true;
    });
    try {
      await _loadRecords();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _handleRefresh() async {
    AppHaptics.light();
    if (!c.authConfig.scanningEnabled) {
      await c.refreshServerOverview(silent: true);
      if (!mounted) return;
    }
    if (_scanUnsupported && mounted) {
      setState(() => _scanUnsupported = false);
    }
    await _loadAll(forceDevices: true);
  }

  bool _isScanUnsupportedError(Object error) =>
      error is CupsApiException && error.statusCode == 501;

  void _markScanUnsupported() {
    if (_scanUnsupported) return;
    _scanUnsupported = true;
    c.markScanUnsupported();
    _pollTimer?.cancel();
    unawaited(NativeBridge.instance.setKeepScreenOn(false));
    if (mounted) {
      setState(() {});
      showAppToast(context, '当前服务器未启用本地扫描设备', level: BannerLevel.warning);
    }
  }

  String? _validateFilters() {
    final start = _startDateCtrl.text.trim();
    final end = _endDateCtrl.text.trim();
    if (start.isNotEmpty && !_isValidDate(start)) {
      return '开始日期格式无效，请使用 YYYY-MM-DD';
    }
    if (end.isNotEmpty && !_isValidDate(end)) {
      return '结束日期格式无效，请使用 YYYY-MM-DD';
    }
    if (start.isNotEmpty && end.isNotEmpty && start.compareTo(end) > 0) {
      return '开始日期不能晚于结束日期';
    }
    return null;
  }

  bool _isValidDate(String value) {
    final match = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(value);
    if (match == null) return false;
    final year = int.parse(match.group(1)!);
    final month = int.parse(match.group(2)!);
    final day = int.parse(match.group(3)!);
    if (month < 1 || month > 12 || day < 1 || day > 31) return false;
    final date = DateTime.utc(year, month, day);
    return date.year == year && date.month == month && date.day == day;
  }

  String _modeLabel(String mode) => switch (mode.toLowerCase()) {
    'color' => '彩色',
    'gray' || 'grey' => '灰度',
    'lineart' => '黑白',
    _ => mode,
  };

  String _recordStatusLabel(String status) => switch (status) {
    'running' => '扫描中',
    'awaiting_page' => '等待换纸',
    'finalizing' => '合成 PDF 中',
    'succeeded' => '完成',
    'failed' => '失败',
    'cancelled' => '已取消',
    _ => status.isEmpty ? '未知' : status,
  };

  StatusTone _recordStatusTone(String status) => switch (status) {
    'running' || 'finalizing' => StatusTone.accent,
    'awaiting_page' => StatusTone.warning,
    'succeeded' => StatusTone.success,
    'failed' => StatusTone.error,
    'cancelled' => StatusTone.warning,
    _ => StatusTone.neutral,
  };

  String _scanSpec(String mode, int resolution, String format) {
    return [
      if (mode.isNotEmpty) _modeLabel(mode),
      '$resolution DPI',
      if (format.isNotEmpty) format.toUpperCase(),
    ].join(' / ');
  }

  Widget _buildUnsupportedNotice(BuildContext context) {
    final cs = context.colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Card(
        isError: true,
        inert: true,
        padding: const EdgeInsets.all(16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 12,
          children: [
            AppGlyphIcon(AppGlyphs.scan, color: cs.error),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 4,
                children: [
                  Text('本地扫描设备不可用', style: context.listTitleStyle),
                  Text(
                    '当前服务器以 fnOS Web 模式部署，未启用本地扫描设备，扫描功能不可用。',
                    style: context.listSubtitleStyle,
                  ),
                ],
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
      listenable: c,
      builder: (context, _) {
        final cs = context.colorScheme;
        final localDevicesEnabled = _localDevicesEnabled;
        final selectedDev = c.scanDevices
            .where((d) => d.name == _selectedDevice)
            .firstOrNull;
        final resPicks = _resolutionPicks.isNotEmpty
            ? _resolutionPicks
            : _defaultResolutions;
        final modeValues = _modeValues.isNotEmpty ? _modeValues : _defaultModes;
        final sourceValues = (_options['source']?.values ?? const <String>[])
            .map((v) => v.trim())
            .where((v) => v.isNotEmpty)
            .toList();

        return AppPageScaffold(
          title: '扫描',
          loading: _busy || (_activeJob?.isRunning ?? false) || (_activeJob?.isFinalizing ?? false),
          actions: [
            IconButton(
              tooltip: '刷新',
              icon: const AppGlyphIcon(AppGlyphs.refresh),
              onPressed: _handleRefresh,
            ),
          ],
          body: AppContentView(
            onRefresh: _handleRefresh,
            children: [
              if (!localDevicesEnabled) _buildUnsupportedNotice(context),
              if (localDevicesEnabled) ...[
                generateSection(
                  atTop: true,
                  title: '设备',
                  items: [
                    Builder(
                      builder: (rowContext) => DecorationListItem(
                        leading: const AppGlyphBadge(
                          glyph: AppGlyphs.scan,
                          tone: GlyphTone.connection,
                        ),
                        title: Text(
                          selectedDev?.displayName ??
                              (c.scanDevices.isEmpty ? '未发现扫描仪' : '选择扫描仪'),
                        ),
                        subtitle: _probe != null && !_probe!.healthy
                            ? Text(_probe!.detail)
                            : null,
                        trailing: _probe != null
                            ? StatusPill(
                                label: _probe!.healthy ? '就绪' : '异常',
                                tone: _probe!.healthy
                                    ? StatusTone.success
                                    : StatusTone.error,
                              )
                            : const AppGlyphIcon(Glyphs.chevronForward),
                        onPressed: c.scanDevices.isEmpty
                            ? () => _loadAll(forceDevices: true)
                            : () async {
                                final picked = await showDropdownPicker<String>(
                                  context: rowContext,
                                  selected: _selectedDevice,
                                  options: [
                                    for (final d in c.scanDevices)
                                      (
                                        value: d.name,
                                        label: d.displayName,
                                        subtitle: d.displayName == d.name
                                            ? null
                                            : d.name,
                                      ),
                                  ],
                                );
                                if (picked == null || !mounted) return;
                                await _selectDevice(picked);
                              },
                      ),
                    ),
                  ],
                ),
                generateSection(
                  title: '参数',
                  items: [
                    Builder(
                      builder: (rowContext) => DecorationListItem(
                        title: const Text('色彩'),
                        trailing: Text(
                          _modeLabel(_mode),
                          style: context.listValueStyle,
                        ),
                        onPressed: () async {
                          final picked = await showDropdownPicker<String>(
                            context: rowContext,
                            selected: _mode,
                            options: [
                              for (final m in modeValues)
                                (
                                  value: m,
                                  label: _modeLabel(m),
                                  subtitle: null,
                                ),
                            ],
                          );
                          if (picked != null && mounted) {
                            setState(() => _mode = picked);
                          }
                        },
                      ),
                    ),
                    Builder(
                      builder: (rowContext) => DecorationListItem(
                        title: const Text('分辨率'),
                        trailing: Text(
                          _resolution == 'custom' ? '自定义' : '$_resolution DPI',
                          style: context.listValueStyle,
                        ),
                        onPressed: () async {
                          final picked = await showDropdownPicker<String>(
                            context: rowContext,
                            selected: _resolution,
                            options: [
                              for (final r in resPicks)
                                (
                                  value: r,
                                  label: r == _defaultResolution
                                      ? '$r DPI（设备默认）'
                                      : '$r DPI',
                                  subtitle: null,
                                ),
                              (value: 'custom', label: '自定义', subtitle: null),
                            ],
                          );
                          if (picked != null && mounted) {
                            setState(() => _resolution = picked);
                          }
                        },
                      ),
                    ),
                    if (_resolution == 'custom')
                      AppInputListItem(
                        label: '自定义 DPI',
                        controller: _customResolutionCtrl,
                        hintText: '50 - 4800',
                        keyboardType: TextInputType.number,
                        textAlign: TextAlign.end,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                        ],
                      ),
                    if (sourceValues.isNotEmpty)
                      Builder(
                        builder: (rowContext) => DecorationListItem(
                          title: const Text('来源'),
                          trailing: Text(
                            _source.isEmpty ? '默认' : _source,
                            style: context.listValueStyle,
                          ),
                          onPressed: () async {
                            final picked = await showDropdownPicker<String>(
                              context: rowContext,
                              selected: _source,
                              options: [
                                (value: '', label: '默认', subtitle: null),
                                for (final src in sourceValues)
                                  (value: src, label: src, subtitle: null),
                              ],
                            );
                            if (picked != null && mounted) {
                              setState(() => _source = picked);
                            }
                          },
                        ),
                      ),
                    Builder(
                      builder: (rowContext) => DecorationListItem(
                        title: const Text('格式'),
                        trailing: Text(
                          _format.toUpperCase(),
                          style: context.listValueStyle,
                        ),
                        onPressed: () async {
                          final picked = await showDropdownPicker<String>(
                            context: rowContext,
                            selected: _format,
                            options: const [
                              (value: 'png', label: 'PNG', subtitle: null),
                              (value: 'jpeg', label: 'JPEG', subtitle: null),
                              (value: 'pdf', label: 'PDF', subtitle: null),
                            ],
                          );
                          if (picked != null && mounted) {
                            setState(() => _format = picked);
                          }
                        },
                      ),
                    ),
                    if (_format == 'pdf' && !_isAdfSource(_source))
                      DecorationListItem(
                        title: const Text('逐页确认'),
                        subtitle: const Text('平板逐页扫描并预览，换好纸后手动继续或完成合成 PDF'),
                        trailing: Switch(
                          value: _manualPages,
                          semanticLabel: '逐页确认',
                          onChanged: (v) {
                            AppHaptics.selection();
                            setState(() => _manualPages = v);
                          },
                        ),
                      ),
                    if (_format == 'pdf' && (!_manualPages || _isAdfSource(_source)))
                      AppInputListItem(
                        label: '扫描页数',
                        controller: _pagesCtrl,
                        hintText: '1 - 50',
                        keyboardType: TextInputType.number,
                        textAlign: TextAlign.end,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                        ],
                      ),
                    AppInputListItem(
                      label: '文件前缀',
                      controller: _filenameCtrl,
                      hintText: '默认 scan',
                      textAlign: TextAlign.end,
                    ),
                  ],
                ),
                Padding(
                  padding: const EdgeInsets.only(top: 16, bottom: 4),
                  child: Row(
                    spacing: 10,
                    children: [
                      Expanded(
                        child: FilledButton.icon(
                          onPressed:
                              _selectedDevice.isNotEmpty &&
                                  !(_activeJob?.isActive ?? false)
                              ? _startScan
                              : null,
                          icon: const AppGlyphIcon(AppGlyphs.scan),
                          label: Text(
                            (_activeJob?.isAwaitingPage ?? false)
                                ? '等待换纸确认…'
                                : (_activeJob?.isFinalizing ?? false)
                                ? '正在合成 PDF…'
                                : (_activeJob?.isRunning ?? false)
                                ? '扫描中…'
                                : '开始扫描',
                          ),
                        ),
                      ),
                      if (_activeJob?.isActive ?? false)
                        OutlinedButton(
                          onPressed: _cancelActiveScan,
                          child: const Text('取消'),
                        ),
                    ],
                  ),
                ),
                if (_activeJob != null)
                  generateSection(
                    title: '当前任务',
                    items: [
                      DecorationListItem(
                        leading: const AppGlyphBadge(
                          glyph: AppGlyphs.scan,
                          tone: GlyphTone.connection,
                        ),
                        title: Row(
                          spacing: 8,
                          children: [
                            Expanded(
                              child: Text(
                                _activeJob!.filename.isNotEmpty
                                    ? _activeJob!.filename
                                    : '扫描任务',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            StatusPill(
                              label: _recordStatusLabel(_activeJob!.status),
                              tone: _recordStatusTone(_activeJob!.status),
                            ),
                          ],
                        ),
                        subtitle: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          spacing: 3,
                          children: [
                            Text(
                              [
                                if (_activeJob!.device.isNotEmpty)
                                  _activeJob!.device,
                                _scanSpec(
                                  _activeJob!.mode,
                                  _activeJob!.resolution,
                                  _activeJob!.format,
                                ),
                                if (_activeJob!.manualPages &&
                                    _activeJob!.pageCount > 0)
                                  '已扫 ${_activeJob!.pageCount} 页'
                                else if (_activeJob!.pagesTotal > 1)
                                  '第 ${_activeJob!.pagesDone}/${_activeJob!.pagesTotal} 页',
                                if (_activeJob!.sizeBytes > 0)
                                  formatBytes(_activeJob!.sizeBytes),
                              ].join(' · '),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                            if (_activeJob!.error.isNotEmpty)
                              Text(
                                '错误：${_activeJob!.error}',
                                maxLines: 3,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(color: cs.error),
                              ),
                            if (_activeJob!.log.trim().isNotEmpty)
                              Text(
                                _activeJob!.log.trim(),
                                maxLines: 4,
                                overflow: TextOverflow.ellipsis,
                              ),
                          ],
                        ),
                      ),
                      if (_activeJob!.isAwaitingPage)
                        Padding(
                          padding: const EdgeInsets.all(14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            spacing: 12,
                            children: [
                              Text(
                                '第 ${_activeJob!.pageCount} 页已扫描完成，请检查预览并换好纸后继续',
                                style: AppTextStyle.subheadline.of(context),
                              ),
                              if (_awaitingPreviewBytes != null)
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(12),
                                  child: ConstrainedBox(
                                    constraints: const BoxConstraints(
                                      maxHeight: 280,
                                    ),
                                    child: Image.memory(
                                      _awaitingPreviewBytes!,
                                      fit: BoxFit.contain,
                                    ),
                                  ),
                                ),
                              Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                children: [
                                  FilledButton(
                                    onPressed:
                                        (_continueBusy ||
                                            _activeJob!.pageCount >= 50)
                                        ? null
                                        : () => _continueManualScan('next'),
                                    child: const Text('扫描下一页'),
                                  ),
                                  AppTonalButton(
                                    label: '重扫本页',
                                    onPressed: _continueBusy
                                        ? null
                                        : () => _continueManualScan('rescan'),
                                  ),
                                  AppTonalButton(
                                    label: '完成合成 PDF',
                                    onPressed: _continueBusy
                                        ? null
                                        : () => _continueManualScan('finish'),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                generateSection(
                  title: '历史筛选',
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
                    AppInputListItem(
                      label: '用户名',
                      controller: _usernameCtrl,
                      hintText: '全部用户',
                      textAlign: TextAlign.end,
                    ),
                    Builder(
                      builder: (rowContext) => DecorationListItem(
                        title: const Text('显示数量'),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          spacing: 6,
                          children: [
                            Text('$_limit 条', style: context.listValueStyle),
                            const AppGlyphIcon(Glyphs.chevronForward),
                          ],
                        ),
                        onPressed: () async {
                          final picked = await showDropdownPicker<int>(
                            context: rowContext,
                            selected: _limit,
                            options: [
                              for (final n in _limitOptions)
                                (value: n, label: '$n 条', subtitle: null),
                            ],
                          );
                          if (picked != null && mounted) {
                            setState(() => _limit = picked);
                          }
                        },
                      ),
                    ),
                  ],
                ),
                Padding(
                  padding: const EdgeInsets.only(top: 10, bottom: 4),
                  child: Row(
                    spacing: 10,
                    children: [
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: _applyFilters,
                          icon: const AppGlyphIcon(AppGlyphs.sliders),
                          label: const Text('查询'),
                        ),
                      ),
                      AppTonalButton(label: '清除', onPressed: _clearFilters),
                    ],
                  ),
                ),
                generateSection(
                  title: c.scanRecords.isEmpty
                      ? '历史'
                      : '历史 (${c.scanRecords.length})',
                  last: true,
                  items: [
                    if (c.scanRecords.isEmpty)
                      const DecorationListItem(title: Text('暂无记录'))
                    else
                      for (final rec in c.scanRecords)
                        DecorationListItem(
                          leading: AppGlyphBadge(
                            glyph: rec.format == 'pdf'
                                ? AppGlyphs.document
                                : AppGlyphs.image,
                            tone: GlyphTone.data,
                          ),
                          title: Row(
                            spacing: 8,
                            children: [
                              Expanded(
                                child: Text(
                                  rec.filename,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              StatusPill(
                                label: _recordStatusLabel(rec.status),
                                tone: _recordStatusTone(rec.status),
                              ),
                            ],
                          ),
                          subtitle: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            spacing: 3,
                            children: [
                              Text(
                                [
                                  if (rec.username.isNotEmpty) rec.username,
                                  _scanSpec(
                                    rec.mode,
                                    rec.resolution,
                                    rec.format,
                                  ),
                                  if (rec.pages > 1) '${rec.pages} 页',
                                  if (rec.device.isNotEmpty) rec.device,
                                  if (rec.sizeBytes > 0)
                                    formatBytes(rec.sizeBytes),
                                  if (rec.createdAt.isNotEmpty)
                                    formatIsoShort(rec.createdAt),
                                ].join(' · '),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                              if (rec.errMsg.isNotEmpty &&
                                  rec.status != 'succeeded')
                                Text(
                                  '错误：${rec.errMsg}',
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(color: cs.error),
                                ),
                            ],
                          ),
                          trailing: IconButton(
                            tooltip: '删除',
                            icon: const AppGlyphIcon(AppGlyphs.trash),
                            onPressed: () => _deleteScanRecord(rec),
                          ),
                          onPressed: rec.status == 'succeeded'
                              ? () => _openScanRecord(rec)
                              : null,
                        ),
                  ],
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}
