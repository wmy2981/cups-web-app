import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;

enum AppHapticType { light, medium, heavy, selection, success, warning, error }

class NativeFileInfo {
  const NativeFileInfo({
    required this.path,
    required this.filename,
    this.mimeType = '',
    this.sizeBytes = 0,
    this.source = 'local',
  });

  final String path;
  final String filename;
  final String mimeType;
  final int sizeBytes;
  final String source;

  factory NativeFileInfo.fromMap(Map<dynamic, dynamic> map) => NativeFileInfo(
    path: map['path'] as String? ?? '',
    filename: map['filename'] as String? ?? 'file',
    mimeType: map['mimeType'] as String? ?? '',
    sizeBytes: (map['sizeBytes'] as num?)?.toInt() ?? 0,
    source: map['source'] as String? ?? 'share',
  );
}

class DeviceBridgeInfo {
  const DeviceBridgeInfo({
    this.platform = 'unknown',
    this.sdkInt = 0,
    this.dynamicColorSupported = false,
    this.cleartextHttpEnabled = true,
    this.shortcutsSupported = false,
    this.notificationsSupported = false,
  });

  final String platform;
  final int sdkInt;
  final bool dynamicColorSupported;
  final bool cleartextHttpEnabled;
  final bool shortcutsSupported;
  final bool notificationsSupported;

  factory DeviceBridgeInfo.fromMap(Map<dynamic, dynamic> map) =>
      DeviceBridgeInfo(
        platform: map['platform'] as String? ?? 'unknown',
        sdkInt: (map['sdkInt'] as num?)?.toInt() ?? 0,
        dynamicColorSupported: map['dynamicColorSupported'] as bool? ?? false,
        cleartextHttpEnabled: map['cleartextHttpEnabled'] as bool? ?? true,
        shortcutsSupported: map['shortcutsSupported'] as bool? ?? false,
        notificationsSupported: map['notificationsSupported'] as bool? ?? false,
      );
}

class NativeBridge {
  NativeBridge._();
  static final NativeBridge instance = NativeBridge._();

  static const _methodChannel = MethodChannel('com.cupsweb.cups_web_app/bridge');
  static const _shareEventChannel = EventChannel(
    'com.cupsweb.cups_web_app/share_events',
  );
  static const _shortcutEventChannel = EventChannel(
    'com.cupsweb.cups_web_app/shortcut_events',
  );

  Stream<List<NativeFileInfo>>? _sharedFilesStream;
  Stream<String>? _shortcutStream;
  List<String> _startupArguments = const [];

  bool get _isWindows => !kIsWeb && Platform.isWindows;

  /// Captures command-line arguments passed on desktop (e.g. Windows "Open With"
  /// or dropping files onto the executable).
  void setStartupArguments(List<String> args) {
    _startupArguments = List.unmodifiable(args);
  }

  Stream<List<NativeFileInfo>> get sharedFilesStream {
    if (kIsWeb || (!Platform.isAndroid && !Platform.isIOS)) {
      return const Stream.empty();
    }
    return _sharedFilesStream ??= _shareEventChannel
        .receiveBroadcastStream()
        .map((event) {
          if (event is List) {
            return event
                .whereType<Map<dynamic, dynamic>>()
                .map(NativeFileInfo.fromMap)
                .where((f) => f.path.isNotEmpty)
                .toList();
          }
          return const <NativeFileInfo>[];
        })
        .handleError((_) {});
  }

  Stream<String> get shortcutActionsStream {
    if (kIsWeb || (!Platform.isAndroid && !Platform.isIOS)) {
      return const Stream.empty();
    }
    return _shortcutStream ??= _shortcutEventChannel
        .receiveBroadcastStream()
        .map((event) => event?.toString() ?? '')
        .where((s) => s.isNotEmpty)
        .handleError((_) {});
  }

  Future<List<NativeFileInfo>> getInitialSharedFiles() async {
    try {
      final result = await _methodChannel.invokeMethod<List<dynamic>>(
        'getInitialSharedFiles',
      );
      if (result != null) {
        return result
            .whereType<Map<dynamic, dynamic>>()
            .map(NativeFileInfo.fromMap)
            .where((f) => f.path.isNotEmpty)
            .toList();
      }
    } on MissingPluginException {
      // Desktop fallback below.
    } catch (_) {}

    if (_isWindows && _startupArguments.isNotEmpty) {
      final files = <NativeFileInfo>[];
      for (final arg in _startupArguments) {
        if (arg.startsWith('-')) continue;
        final f = File(arg);
        if (await f.exists()) {
          final stat = await f.stat();
          files.add(
            NativeFileInfo(
              path: f.path,
              filename: p.basename(f.path),
              mimeType: _guessMimeType(f.path),
              sizeBytes: stat.size,
              source: 'view',
            ),
          );
        }
      }
      _startupArguments = const [];
      return files;
    }
    return const [];
  }

  Future<String?> getInitialShortcutAction() async {
    try {
      return await _methodChannel.invokeMethod<String>(
        'getInitialShortcutAction',
      );
    } on MissingPluginException {
      return null;
    } catch (_) {
      return null;
    }
  }

  Future<List<NativeFileInfo>> pickFiles({
    bool allowMultiple = true,
    List<String> mimeTypes = const ['*/*'],
  }) async {
    try {
      final result = await _methodChannel.invokeMethod<List<dynamic>>(
        'pickFiles',
        {'allowMultiple': allowMultiple, 'mimeTypes': mimeTypes},
      );
      if (result != null) {
        return result
            .whereType<Map<dynamic, dynamic>>()
            .map(NativeFileInfo.fromMap)
            .where((f) => f.path.isNotEmpty)
            .toList();
      }
    } on MissingPluginException {
      if (_isWindows) {
        return _pickFilesWindows(allowMultiple: allowMultiple);
      }
    }
    return const [];
  }

  Future<NativeFileInfo?> capturePhoto() async {
    try {
      final result = await _methodChannel.invokeMethod<Map<dynamic, dynamic>>(
        'capturePhoto',
      );
      if (result == null) return null;
      final info = NativeFileInfo.fromMap(result);
      return info.path.isEmpty ? null : info;
    } on MissingPluginException {
      return null;
    }
  }

  Future<Color?> getDynamicSeedColor() async {
    try {
      final argb = await _methodChannel.invokeMethod<int>(
        'getDynamicSeedColor',
      );
      if (argb != null && argb != 0) {
        return Color(argb | 0xFF000000);
      }
    } on MissingPluginException {
      if (_isWindows) {
        return _getWindowsAccentColor();
      }
    } catch (_) {}
    return null;
  }

  Future<String?> getAppStorageDir() async {
    try {
      final dir = await _methodChannel.invokeMethod<String>('getAppStorageDir');
      if (dir != null && dir.isNotEmpty) return dir;
    } on MissingPluginException {
      if (_isWindows) {
        final base =
            Platform.environment['LOCALAPPDATA'] ??
            Platform.environment['APPDATA'] ??
            Directory.systemTemp.path;
        return p.join(base, 'cups_web_app');
      }
    } catch (_) {}
    return null;
  }

  Future<String?> saveFileToDownloads({
    required String filename,
    required Uint8List bytes,
    String mimeType = 'application/octet-stream',
  }) async {
    try {
      final res = await _methodChannel.invokeMethod<String>(
        'saveFileToDownloads',
        {'filename': filename, 'bytes': bytes, 'mimeType': mimeType},
      );
      if (res != null) return res;
    } on MissingPluginException {
      if (_isWindows) {
        return _saveToDownloadsWindows(filename, bytes);
      }
    }
    return null;
  }

  Future<bool> shareFile({
    required String filename,
    required Uint8List bytes,
    String mimeType = 'application/octet-stream',
  }) async {
    try {
      return await _methodChannel.invokeMethod<bool>('shareFile', {
            'filename': filename,
            'bytes': bytes,
            'mimeType': mimeType,
          }) ??
          false;
    } on MissingPluginException {
      if (_isWindows) {
        final saved = await _saveToDownloadsWindows(filename, bytes);
        if (saved == null) return false;
        await Process.start('explorer.exe', ['/select,$saved']);
        return true;
      }
      return false;
    }
  }

  Future<bool> openFile({
    required String filename,
    required Uint8List bytes,
    String mimeType = 'application/octet-stream',
  }) async {
    try {
      return await _methodChannel.invokeMethod<bool>('openFile', {
            'filename': filename,
            'bytes': bytes,
            'mimeType': mimeType,
          }) ??
          false;
    } on MissingPluginException {
      if (_isWindows) {
        final tempDir = Directory(
          p.join(Directory.systemTemp.path, 'cups_web_open'),
        );
        if (!await tempDir.exists()) await tempDir.create(recursive: true);
        final safeName = filename.replaceAll(RegExp(r'[<>:"/\\|?*]'), '_');
        final outFile = File(p.join(tempDir.path, safeName));
        await outFile.writeAsBytes(bytes, flush: true);
        await Process.start('cmd', ['/c', 'start', '', outFile.path]);
        return true;
      }
      return false;
    }
  }

  Future<bool> openUrl(String url) async {
    try {
      final ok = await _methodChannel.invokeMethod<bool>('openUrl', {
        'url': url,
      });
      if (ok == true) return true;
    } on MissingPluginException {
      if (_isWindows) {
        final uri = Uri.tryParse(url);
        if (uri == null ||
            (uri.scheme != 'http' && uri.scheme != 'https')) {
          return false;
        }
        await Process.start('cmd', ['/c', 'start', '', uri.toString()]);
        return true;
      }
    } catch (_) {}
    return false;
  }

  Future<void> setKeepScreenOn(bool enabled) async {
    try {
      await _methodChannel.invokeMethod<void>('setKeepScreenOn', {
        'enabled': enabled,
      });
    } on MissingPluginException {
      // No-op on unsupported platforms.
    } catch (_) {}
  }

  Future<void> showNotification({
    required String title,
    required String body,
    int id = 1001,
  }) async {
    try {
      await _methodChannel.invokeMethod<void>('showNotification', {
        'id': id,
        'title': title,
        'body': body,
      });
    } on MissingPluginException {
      // No-op.
    } catch (_) {}
  }

  Future<void> performHaptic(AppHapticType type) async {
    if (_isWindows) return;
    try {
      final handled = await _methodChannel.invokeMethod<bool>('performHaptic', {
        'type': type.name,
      });
      if (handled == true) return;
    } on MissingPluginException {
      // Fall back to Flutter's built-in HapticFeedback below.
    } catch (_) {}
    switch (type) {
      case AppHapticType.light:
        await HapticFeedback.lightImpact();
      case AppHapticType.medium:
        await HapticFeedback.mediumImpact();
      case AppHapticType.heavy:
      case AppHapticType.error:
        await HapticFeedback.heavyImpact();
      case AppHapticType.selection:
      case AppHapticType.success:
      case AppHapticType.warning:
        await HapticFeedback.selectionClick();
    }
  }

  Future<DeviceBridgeInfo> getDeviceBridgeInfo() async {
    try {
      final result = await _methodChannel.invokeMethod<Map<dynamic, dynamic>>(
        'getDeviceBridgeInfo',
      );
      if (result != null) return DeviceBridgeInfo.fromMap(result);
    } on MissingPluginException {
      return DeviceBridgeInfo(
        platform: Platform.operatingSystem,
        dynamicColorSupported: _isWindows,
        cleartextHttpEnabled: true,
      );
    } catch (_) {}
    return const DeviceBridgeInfo();
  }

  // ── Windows Desktop Native Helpers ───────────────────────────────────────

  Future<List<NativeFileInfo>> _pickFilesWindows({
    required bool allowMultiple,
  }) async {
    final script =
        '''
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
Add-Type -AssemblyName System.Windows.Forms
\$dlg = New-Object System.Windows.Forms.OpenFileDialog
\$dlg.Multiselect = \$${allowMultiple ? 'true' : 'false'}
\$dlg.Filter = 'All Files (*.*)|*.*|PDF (*.pdf)|*.pdf|Images (*.png;*.jpg;*.jpeg;*.webp)|*.png;*.jpg;*.jpeg;*.webp|Documents (*.doc;*.docx;*.xls;*.xlsx;*.ppt;*.pptx;*.txt)|*.doc;*.docx;*.xls;*.xlsx;*.ppt;*.pptx;*.txt'
if (\$dlg.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK) {
  foreach (\$f in \$dlg.FileNames) { [Console]::WriteLine(\$f) }
}
''';
    try {
      final res = await Process.run(
        'powershell.exe',
        [
          '-NoProfile',
          '-STA',
          '-NonInteractive',
          '-WindowStyle',
          'Hidden',
          '-Command',
          script,
        ],
        stdoutEncoding: utf8,
      );
      if (res.exitCode != 0) return const [];
      final lines = (res.stdout as String)
          .split(RegExp(r'\r?\n'))
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty);
      final picked = <NativeFileInfo>[];
      for (final filePath in lines) {
        final f = File(filePath);
        if (!await f.exists()) continue;
        final stat = await f.stat();
        picked.add(
          NativeFileInfo(
            path: f.path,
            filename: p.basename(f.path),
            mimeType: _guessMimeType(f.path),
            sizeBytes: stat.size,
            source: 'picker',
          ),
        );
      }
      return picked;
    } catch (_) {
      return const [];
    }
  }

  Future<Color?> _getWindowsAccentColor() async {
    try {
      final res = await Process.run('reg.exe', [
        'query',
        r'HKCU\Software\Microsoft\Windows\DWM',
        '/v',
        'AccentColor',
      ]);
      if (res.exitCode != 0) return null;
      final out = res.stdout.toString();
      final match = RegExp(r'0x([0-9a-fA-F]{6,8})').firstMatch(out);
      if (match == null) return null;
      final abgr = int.parse(match.group(1)!, radix: 16);
      final r = abgr & 0xFF;
      final g = (abgr >> 8) & 0xFF;
      final b = (abgr >> 16) & 0xFF;
      return Color.fromARGB(0xFF, r, g, b);
    } catch (_) {
      return null;
    }
  }

  Future<String?> _saveToDownloadsWindows(
    String filename,
    Uint8List bytes,
  ) async {
    try {
      final home =
          Platform.environment['USERPROFILE'] ?? Directory.systemTemp.path;
      final dir = Directory(p.join(home, 'Downloads'));
      if (!await dir.exists()) await dir.create(recursive: true);
      final safe = filename.replaceAll(RegExp(r'[<>:"/\\|?*]'), '_');
      final stem = p.basenameWithoutExtension(safe);
      final ext = p.extension(safe);
      var candidate = File(p.join(dir.path, safe));
      var index = 1;
      while (await candidate.exists()) {
        candidate = File(p.join(dir.path, '$stem ($index)$ext'));
        index++;
      }
      await candidate.writeAsBytes(bytes, flush: true);
      return candidate.path;
    } catch (_) {
      return null;
    }
  }

  String _guessMimeType(String path) {
    final ext = p.extension(path).toLowerCase();
    return switch (ext) {
      '.pdf' => 'application/pdf',
      '.png' => 'image/png',
      '.jpg' || '.jpeg' => 'image/jpeg',
      '.webp' => 'image/webp',
      '.gif' => 'image/gif',
      '.bmp' => 'image/bmp',
      '.txt' => 'text/plain',
      '.docx' =>
        'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
      '.xlsx' =>
        'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
      '.pptx' =>
        'application/vnd.openxmlformats-officedocument.presentationml.presentation',
      _ => 'application/octet-stream',
    };
  }
}
