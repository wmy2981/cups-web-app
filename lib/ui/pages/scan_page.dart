import 'dart:async';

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
  bool _busy = false;
  String _selectedDevice = '';
  String _mode = 'Color';
  String _resolution = '150';
  String _source = '';
  String _format = 'png';
  final _filenameCtrl = TextEditingController();

  ScanProbeResult? _probe;
  Map<String, ScanOption> _options = {};
  ScanJobStatus? _activeJob;
  Timer? _pollTimer;

  AppController get c => widget.controller;

  @override
  void initState() {
    super.initState();
    Future.microtask(() => _loadAll(forceDevices: false));
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    _filenameCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadAll({required bool forceDevices}) async {
    if (c.activeServer == null) return;
    setState(() => _busy = true);
    try {
      await Future.wait([
        c.refreshScanDevices(force: forceDevices),
        c.refreshScanRecords(),
      ]);
      if (c.scanDevices.isNotEmpty &&
          !c.scanDevices.any((d) => d.name == _selectedDevice)) {
        _selectedDevice = c.scanDevices.first.name;
        await _loadDeviceCapabilities(_selectedDevice);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _loadDeviceCapabilities(String device) async {
    final client = c.api;
    if (client == null || device.isEmpty) return;
    try {
      final results = await Future.wait<dynamic>([
        client
            .probeScanDevice(device)
            .then<ScanProbeResult?>((v) => v, onError: (_) => null),
        client.getScanOptions(device).catchError((_) => <String, ScanOption>{}),
      ]);
      if (!mounted) return;
      setState(() {
        _probe = results[0] as ScanProbeResult?;
        _options = results[1] as Map<String, ScanOption>;
        final modeOpt = _options['mode'];
        if (modeOpt != null && modeOpt.defaultValue.isNotEmpty) {
          if (const {
            'Color',
            'Gray',
            'Lineart',
          }.contains(modeOpt.defaultValue)) {
            _mode = modeOpt.defaultValue;
          }
        }
        final resOpt = _options['resolution'];
        if (resOpt != null && resOpt.defaultValue.isNotEmpty) {
          _resolution = resOpt.defaultValue.replaceAll(RegExp(r'[^0-9]'), '');
          if (_resolution.isEmpty) _resolution = '150';
        }
      });
    } finally {
      client.close();
    }
  }

  Future<void> _startScan() async {
    final client = c.api;
    if (client == null || _selectedDevice.isEmpty) {
      showAppToast(context, '请先选择扫描仪', level: BannerLevel.warning);
      return;
    }
    AppHaptics.medium();
    setState(() => _busy = true);
    await NativeBridge.instance.setKeepScreenOn(true);
    try {
      final created = await client.createScanJob(
        device: _selectedDevice,
        mode: _mode,
        resolution: _resolution,
        source: _source,
        format: _format,
        filename: _filenameCtrl.text.trim(),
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
          format: _format,
        );
      });
      _startPollingJob(created.jobId);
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
        if (!status.isRunning) {
          _pollTimer?.cancel();
          await NativeBridge.instance.setKeepScreenOn(false);
          await c.refreshScanRecords();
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
              showAppToast(
                context,
                status.error.isNotEmpty ? status.error : '扫描已停止',
                level: BannerLevel.warning,
              );
            }
          }
        }
      } catch (_) {
        _pollTimer?.cancel();
        await NativeBridge.instance.setKeepScreenOn(false);
      } finally {
        client.close();
      }
    });
  }

  Future<void> _cancelActiveScan() async {
    final job = _activeJob;
    final client = c.api;
    if (job == null || client == null) return;
    try {
      await client.cancelScanJob(job.id);
      AppHaptics.medium();
    } catch (e) {
      if (mounted) showAppToast(context, '取消失败：$e', level: BannerLevel.error);
    } finally {
      client.close();
    }
  }

  Future<void> _openScanRecord(ScanRecord rec) async {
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
        onAddToQueue: () async {
          await c.addBytesToQueue(
            dl.bytes,
            dl.filename,
            mimeType: dl.contentType,
            source: 'scan',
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

  Future<void> _deleteScanRecord(ScanRecord rec) async {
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
      await c.refreshScanRecords();
    } catch (e) {
      if (mounted) showAppToast(context, '删除失败：$e', level: BannerLevel.error);
    } finally {
      client.close();
    }
  }

  String _modeLabel(String mode) => switch (mode) {
    'Color' => '彩色',
    'Gray' => '灰度',
    'Lineart' => '黑白',
    _ => mode,
  };

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: c,
      builder: (context, _) {
        final selectedDev = c.scanDevices
            .where((d) => d.name == _selectedDevice)
            .firstOrNull;
        final resValues = _options['resolution']?.values.isNotEmpty == true
            ? _options['resolution']!.values
                  .map((v) => v.replaceAll(RegExp(r'[^0-9]'), ''))
                  .where((v) => v.isNotEmpty)
                  .toList()
            : const ['75', '150', '300', '600'];
        final sourceValues = _options['source']?.values ?? const <String>[];

        return AppPageScaffold(
          title: '扫描',
          loading: _busy || (_activeJob?.isRunning ?? false),
          actions: [
            IconButton(
              tooltip: '刷新',
              icon: const GlyphIcon(AppGlyphs.refresh),
              onPressed: () {
                AppHaptics.light();
                _loadAll(forceDevices: true);
              },
            ),
          ],
          body: AppContentView(
            onRefresh: () async {
              AppHaptics.light();
              await _loadAll(forceDevices: true);
            },
            children: [
              generateSection(
                atTop: true,
                title: '设备',
                items: [
                  DecorationListItem(
                    leading: const GlyphBadge(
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
                        : const GlyphIcon(Glyphs.chevronForward),
                    onPressed: c.scanDevices.isEmpty
                        ? () => _loadAll(forceDevices: true)
                        : () async {
                            final picked = await showOptionPickerSheet<String>(
                              context: context,
                              title: '选择扫描仪',
                              selected: _selectedDevice,
                              options: [
                                for (final d in c.scanDevices)
                                  (
                                    value: d.name,
                                    label: d.displayName,
                                    subtitle: null,
                                  ),
                              ],
                            );
                            if (picked != null) {
                              setState(() {
                                _selectedDevice = picked;
                                _probe = null;
                              });
                              await _loadDeviceCapabilities(picked);
                            }
                          },
                  ),
                ],
              ),
              generateSection(
                title: '参数',
                items: [
                  DecorationListItem(
                    title: const Text('色彩'),
                    trailing: Text(
                      _modeLabel(_mode),
                      style: context.listValueStyle,
                    ),
                    onPressed: () async {
                      final v = await showOptionPickerSheet<String>(
                        context: context,
                        title: '色彩',
                        selected: _mode,
                        options: const [
                          (value: 'Color', label: '彩色', subtitle: null),
                          (value: 'Gray', label: '灰度', subtitle: null),
                          (value: 'Lineart', label: '黑白', subtitle: null),
                        ],
                      );
                      if (v != null) setState(() => _mode = v);
                    },
                  ),
                  DecorationListItem(
                    title: const Text('分辨率'),
                    trailing: Text(
                      '$_resolution DPI',
                      style: context.listValueStyle,
                    ),
                    onPressed: () async {
                      final v = await showOptionPickerSheet<String>(
                        context: context,
                        title: '分辨率',
                        selected: _resolution,
                        options: [
                          for (final r in resValues)
                            (value: r, label: '$r DPI', subtitle: null),
                        ],
                      );
                      if (v != null) setState(() => _resolution = v);
                    },
                  ),
                  if (sourceValues.isNotEmpty)
                    DecorationListItem(
                      title: const Text('来源'),
                      trailing: Text(
                        _source.isEmpty ? '默认' : _source,
                        style: context.listValueStyle,
                      ),
                      onPressed: () async {
                        final v = await showOptionPickerSheet<String>(
                          context: context,
                          title: '来源',
                          selected: _source,
                          options: [
                            (value: '', label: '默认', subtitle: null),
                            for (final src in sourceValues)
                              (value: src, label: src, subtitle: null),
                          ],
                        );
                        if (v != null) setState(() => _source = v);
                      },
                    ),
                  DecorationListItem(
                    title: const Text('格式'),
                    trailing: Text(
                      _format.toUpperCase(),
                      style: context.listValueStyle,
                    ),
                    onPressed: () async {
                      final v = await showOptionPickerSheet<String>(
                        context: context,
                        title: '格式',
                        selected: _format,
                        options: const [
                          (value: 'png', label: 'PNG', subtitle: null),
                          (value: 'jpeg', label: 'JPEG', subtitle: null),
                          (value: 'pdf', label: 'PDF', subtitle: null),
                        ],
                      );
                      if (v != null) setState(() => _format = v);
                    },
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
                                !(_activeJob?.isRunning ?? false)
                            ? _startScan
                            : null,
                        icon: const GlyphIcon(AppGlyphs.scan, size: 18),
                        label: Text(
                          (_activeJob?.isRunning ?? false) ? '扫描中…' : '开始扫描',
                        ),
                      ),
                    ),
                    if (_activeJob?.isRunning ?? false)
                      OutlinedButton(
                        onPressed: _cancelActiveScan,
                        child: const Text('取消'),
                      ),
                  ],
                ),
              ),
              if (_activeJob != null)
                generateSection(
                  title: '进度',
                  items: [
                    DecorationListItem(
                      title: Text(_activeJob!.filename),
                      subtitle: _activeJob!.log.isNotEmpty
                          ? Text(
                              _activeJob!.log.trim(),
                              maxLines: 4,
                              overflow: TextOverflow.ellipsis,
                            )
                          : null,
                      trailing: StatusPill(
                        label: _activeJob!.isSucceeded
                            ? '完成'
                            : (_activeJob!.isRunning ? '扫描中' : '失败'),
                        tone: _activeJob!.isSucceeded
                            ? StatusTone.success
                            : (_activeJob!.isRunning
                                  ? StatusTone.accent
                                  : StatusTone.error),
                      ),
                    ),
                  ],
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
                        leading: GlyphBadge(
                          glyph: rec.format == 'pdf'
                              ? AppGlyphs.document
                              : AppGlyphs.image,
                          tone: GlyphTone.data,
                        ),
                        title: Text(rec.filename),
                        subtitle: Text(
                          [
                            '${_modeLabel(rec.mode)} ${rec.resolution} DPI',
                            formatBytes(rec.sizeBytes),
                            formatIsoShort(rec.createdAt),
                          ].join(' · '),
                        ),
                        trailing: IconButton(
                          tooltip: '删除',
                          icon: const GlyphIcon(AppGlyphs.trash, size: 18),
                          onPressed: () => _deleteScanRecord(rec),
                        ),
                        onPressed: rec.status == 'succeeded'
                            ? () => _openScanRecord(rec)
                            : null,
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
