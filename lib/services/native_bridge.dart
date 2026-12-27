import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;

enum AppHapticType { light, medium, heavy, selection, success, warning, error }

enum NotificationCategory {
  printCompleted('cups_print_completed', '打印完成'),
  printFailed('cups_print_failed', '打印异常'),
  printSubmitted('cups_print_submitted', '任务提交'),
  scanCompleted('cups_scan_completed', '扫描完成');

  const NotificationCategory(this.channelId, this.label);

  final String channelId;
  final String label;
}

class NotificationPermissionStatus {
  const NotificationPermissionStatus({
    this.granted = false,
    this.systemEnabled = false,
    this.canRequest = false,
    this.supportsChannels = false,
  });

  final bool granted;
  final bool systemEnabled;
  final bool canRequest;
  final bool supportsChannels;

  factory NotificationPermissionStatus.fromMap(Map<dynamic, dynamic> map) =>
      NotificationPermissionStatus(
        granted: map['granted'] as bool? ?? false,
        systemEnabled: map['systemEnabled'] as bool? ?? false,
        canRequest: map['canRequest'] as bool? ?? false,
        supportsChannels: map['supportsChannels'] as bool? ?? false,
      );
}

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
  static const _windowChannel = MethodChannel('com.cupsweb.cups_web_app/window');
  static const _shareEventChannel = EventChannel(
    'com.cupsweb.cups_web_app/share_events',
  );
  static const _shortcutEventChannel = EventChannel(
    'com.cupsweb.cups_web_app/shortcut_events',
  );
  static const _dropChannel = MethodChannel(
    'com.cupsweb.cups_web_app/drop',
  );

  Stream<List<NativeFileInfo>>? _sharedFilesStream;
  Stream<String>? _shortcutStream;
  StreamController<List<NativeFileInfo>>? _dropController;
  bool _dropHandlerInstalled = false;
  List<String> _startupArguments = const [];
  (bool, int, int)? _lastWindowTheme;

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

  /// Desktop (Windows) files dropped onto the app window via WM_DROPFILES.
  Stream<List<NativeFileInfo>> get desktopDropStream {
    if (kIsWeb || !Platform.isWindows) return const Stream.empty();
    _dropController ??= StreamController<List<NativeFileInfo>>.broadcast();
    if (!_dropHandlerInstalled) {
      _dropHandlerInstalled = true;
      _dropChannel.setMethodCallHandler(_handleDropCall);
    }
    return _dropController!.stream;
  }

  Future<void> _handleDropCall(MethodCall call) async {
    if (call.method != 'onDroppedFiles') return;
    final raw = call.arguments;
    if (raw is! List) return;
    final files = <NativeFileInfo>[];
    for (final item in raw) {
      if (item is! String || item.isEmpty) continue;
      final file = File(item);
      try {
        if (!await file.exists()) continue;
        final stat = await file.stat();
        files.add(
          NativeFileInfo(
            path: file.path,
            filename: p.basename(file.path),
            mimeType: _guessMimeType(file.path),
            sizeBytes: stat.size,
            source: 'drop',
          ),
        );
      } catch (_) {
        // Ignore files that vanished or cannot be stat'ed.
      }
    }
    if (files.isNotEmpty) {
      _dropController?.add(files);
    }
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
    List<String>? allowedExtensions,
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
        return _pickFilesWindows(
          allowMultiple: allowMultiple,
          allowedExtensions: allowedExtensions,
        );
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
        return _resolveWindowsAppDataDir();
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

  /// Opens the system file manager for the public Downloads folder (where
  /// exported logs and files are saved on Android).
  Future<bool> openDownloadsFolder() async {
    if (kIsWeb || !Platform.isAndroid) return false;
    try {
      return await _methodChannel.invokeMethod<bool>(
            'openDownloadsFolder',
          ) ??
          false;
    } on MissingPluginException {
      return false;
    } catch (_) {
      return false;
    }
  }

  /// Opens a web page inside the platform's native in-app browser on mobile
  /// (Chrome Custom Tabs on Android, SFSafariViewController on iOS) and falls
  /// back to the system browser on desktop.
  Future<bool> openInAppBrowser(String url, {Color? toolbarColor}) async {
    if (_isWindows || (!kIsWeb && !Platform.isAndroid && !Platform.isIOS)) {
      return openUrl(url);
    }
    try {
      final ok = await _methodChannel.invokeMethod<bool>('openInAppBrowser', {
        'url': url,
        if (toolbarColor != null) 'toolbarColor': toolbarColor.toARGB32(),
      });
      if (ok == true) return true;
    } on MissingPluginException {
      return openUrl(url);
    } catch (_) {}
    return openUrl(url);
  }

  /// Syncs the native Windows title bar and window background colors with the
  /// active Flutter theme (DWM immersive dark mode, caption color, text color).
  Future<void> syncWindowsWindowTheme({
    required bool isDark,
    required Color captionColor,
    required Color textColor,
  }) async {
    if (!_isWindows) return;
    final captionRgb = captionColor.toARGB32() & 0x00FFFFFF;
    final textRgb = textColor.toARGB32() & 0x00FFFFFF;
    final next = (isDark, captionRgb, textRgb);
    if (_lastWindowTheme == next) return;
    _lastWindowTheme = next;
    try {
      await _windowChannel.invokeMethod<void>('setWindowTheme', {
        'dark': isDark,
        'captionColor': captionRgb,
        'textColor': textRgb,
      });
    } on MissingPluginException {
      // Ignored in tests or non-Windows runners.
    } catch (_) {}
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

  Future<NotificationPermissionStatus> getNotificationPermissionStatus() async {
    try {
      final map = await _methodChannel.invokeMethod<Map<dynamic, dynamic>>(
        'getNotificationPermissionStatus',
      );
      if (map != null) return NotificationPermissionStatus.fromMap(map);
    } on MissingPluginException {
      if (_isWindows) {
        final enabled = await _isWindowsToastEnabled();
        return NotificationPermissionStatus(
          granted: enabled,
          systemEnabled: enabled,
          canRequest: false,
          supportsChannels: false,
        );
      }
    } catch (_) {}
    return const NotificationPermissionStatus();
  }

  Future<bool> requestNotificationPermission() async {
    try {
      final ok = await _methodChannel.invokeMethod<bool>(
        'requestNotificationPermission',
      );
      if (ok != null) return ok;
    } on MissingPluginException {
      if (_isWindows) return _isWindowsToastEnabled();
    } catch (_) {}
    return false;
  }

  Future<bool> openNotificationSettings({String? channelId}) async {
    try {
      final ok = await _methodChannel.invokeMethod<bool>(
        'openNotificationSettings',
        {'channelId': ?channelId},
      );
      if (ok == true) return true;
    } on MissingPluginException {
      if (_isWindows) {
        try {
          await Process.start('cmd', ['/c', 'start', '', 'ms-settings:notifications']);
          return true;
        } catch (_) {}
      }
    } catch (_) {}
    return false;
  }

  Future<void> showNotification({
    required String title,
    required String body,
    NotificationCategory category = NotificationCategory.printCompleted,
    int id = 1001,
  }) async {
    try {
      await _methodChannel.invokeMethod<void>('showNotification', {
        'id': id,
        'title': title,
        'body': body,
        'channelId': category.channelId,
      });
    } on MissingPluginException {
      if (_isWindows) {
        await _showWindowsToast(title: title, body: body);
      }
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
        notificationsSupported: _isWindows,
      );
    } catch (_) {}
    return const DeviceBridgeInfo();
  }

  // ── Windows Desktop Native Helpers ───────────────────────────────────────

  bool _windowsAumidRegistered = false;

  /// Resolves the canonical Windows AppData storage directory (%APPDATA%\CUPS Web)
  /// and migrates legacy %LOCALAPPDATA%\cups_web_app data on first launch.
  Future<String> _resolveWindowsAppDataDir() async {
    final roaming =
        Platform.environment['APPDATA'] ??
        Platform.environment['LOCALAPPDATA'] ??
        Directory.systemTemp.path;
    final targetDir = Directory(p.join(roaming, 'CUPS Web'));
    if (!await targetDir.exists()) {
      await targetDir.create(recursive: true);
    }

    final targetState = File(p.join(targetDir.path, 'cups_web_app_state.json'));
    if (!await targetState.exists()) {
      final local = Platform.environment['LOCALAPPDATA'];
      if (local != null && local.isNotEmpty) {
        final legacyDir = Directory(p.join(local, 'cups_web_app'));
        final legacyState = File(
          p.join(legacyDir.path, 'cups_web_app_state.json'),
        );
        if (await legacyState.exists()) {
          try {
            await legacyState.copy(targetState.path);
            final legacyQueue = Directory(p.join(legacyDir.path, 'print_queue'));
            if (await legacyQueue.exists()) {
              final targetQueue = Directory(
                p.join(targetDir.path, 'print_queue'),
              );
              await targetQueue.create(recursive: true);
              await for (final entity in legacyQueue.list()) {
                if (entity is File) {
                  await entity.copy(
                    p.join(targetQueue.path, p.basename(entity.path)),
                  );
                }
              }
            }
          } catch (_) {}
        }
      }
    }
    return targetDir.path;
  }

  Future<bool> _isWindowsToastEnabled() async {
    try {
      final res = await Process.run('reg.exe', [
        'query',
        r'HKCU\Software\Microsoft\Windows\CurrentVersion\PushNotifications',
        '/v',
        'ToastEnabled',
      ]);
      if (res.exitCode != 0) return true;
      final match = RegExp(r'0x([0-9a-fA-F]+)').firstMatch(res.stdout.toString());
      if (match == null) return true;
      return int.parse(match.group(1)!, radix: 16) != 0;
    } catch (_) {
      return true;
    }
  }

  Future<void> _ensureWindowsAumid() async {
    if (_windowsAumidRegistered) return;
    _windowsAumidRegistered = true;
    try {
      const regKey = r'HKCU\Software\Classes\AppUserModelId\com.cupsweb.cups_web_app';
      await Process.run('reg.exe', [
        'add',
        regKey,
        '/v',
        'DisplayName',
        '/t',
        'REG_SZ',
        '/d',
        'CUPS Web',
        '/f',
      ]);
    } catch (_) {}
  }

  Future<void> _showWindowsToast({
    required String title,
    required String body,
  }) async {
    try {
      await _ensureWindowsAumid();
      String xmlEscape(String input) => input
          .replaceAll('&', '&amp;')
          .replaceAll('<', '&lt;')
          .replaceAll('>', '&gt;')
          .replaceAll('"', '&quot;')
          .replaceAll("'", '&apos;');
      final safeTitle = xmlEscape(title);
      final safeBody = xmlEscape(body);
      final b64Xml = base64Encode(
        utf8.encode(
          '<toast><visual><binding template="ToastGeneric">'
          '<text>$safeTitle</text><text>$safeBody</text>'
          '</binding></visual></toast>',
        ),
      );
      final script =
          '''
[Windows.UI.Notifications.ToastNotificationManager, Windows.UI.Notifications, ContentType = WindowsRuntime] | Out-Null
[Windows.Data.Xml.Dom.XmlDocument, Windows.Data.Xml.Dom.XmlDocument, ContentType = WindowsRuntime] | Out-Null
\$xml = New-Object Windows.Data.Xml.Dom.XmlDocument
\$xml.LoadXml([System.Text.Encoding]::UTF8.GetString([System.Convert]::FromBase64String('$b64Xml')))
\$toast = [Windows.UI.Notifications.ToastNotification]::new(\$xml)
[Windows.UI.Notifications.ToastNotificationManager]::CreateToastNotifier('com.cupsweb.cups_web_app').Show(\$toast)
''';
      await Process.start('powershell.exe', [
        '-NoProfile',
        '-NonInteractive',
        '-WindowStyle',
        'Hidden',
        '-Command',
        script,
      ]);
    } catch (_) {}
  }

  Future<List<NativeFileInfo>> _pickFilesWindows({
    required bool allowMultiple,
    List<String>? allowedExtensions,
  }) async {
    final filter = _buildWindowsFilter(allowedExtensions);
    final script =
        '''
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
Add-Type -AssemblyName System.Windows.Forms
\$dlg = New-Object System.Windows.Forms.OpenFileDialog
\$dlg.Multiselect = \$${allowMultiple ? 'true' : 'false'}
\$dlg.Filter = '$filter'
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

  String _buildWindowsFilter(List<String>? allowedExtensions) {
    if (allowedExtensions != null && allowedExtensions.isNotEmpty) {
      final clean = [
        for (final raw in allowedExtensions)
          raw.trim().toLowerCase().replaceFirst(RegExp(r'^\.+'), ''),
      ].where((e) => RegExp(r'^[a-z0-9]+$').hasMatch(e)).toSet().toList();
      if (clean.isNotEmpty) {
        final pattern = clean.map((e) => '*.$e').join(';');
        return 'Supported Files ($pattern)|$pattern';
      }
    }
    return 'Supported Files (*.pdf;*.ofd;*.doc;*.docx;*.xls;*.xlsx;*.ppt;*.pptx;*.jpg;*.jpeg;*.png;*.gif;*.webp;*.bmp;*.tif;*.tiff;*.heic;*.heif;*.txt;*.md;*.html;*.htm)|*.pdf;*.ofd;*.doc;*.docx;*.xls;*.xlsx;*.ppt;*.pptx;*.jpg;*.jpeg;*.png;*.gif;*.webp;*.bmp;*.tif;*.tiff;*.heic;*.heif;*.txt;*.md;*.html;*.htm|All Files (*.*)|*.*';
  }

  String _guessMimeType(String path) {
    final ext = p.extension(path).toLowerCase();
    return switch (ext) {
      '.pdf' => 'application/pdf',
      '.ofd' => 'application/ofd',
      '.png' => 'image/png',
      '.jpg' || '.jpeg' => 'image/jpeg',
      '.webp' => 'image/webp',
      '.gif' => 'image/gif',
      '.bmp' => 'image/bmp',
      '.tif' || '.tiff' => 'image/tiff',
      '.heic' => 'image/heic',
      '.heif' => 'image/heif',
      '.txt' => 'text/plain',
      '.md' => 'text/markdown',
      '.html' || '.htm' => 'text/html',
      '.doc' => 'application/msword',
      '.docx' =>
        'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
      '.xls' => 'application/vnd.ms-excel',
      '.xlsx' =>
        'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
      '.ppt' => 'application/vnd.ms-powerpoint',
      '.pptx' =>
        'application/vnd.openxmlformats-officedocument.presentationml.presentation',
      _ => 'application/octet-stream',
    };
  }
}
