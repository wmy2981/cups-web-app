import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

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
      if (result == null) return const [];
      return result
          .whereType<Map<dynamic, dynamic>>()
          .map(NativeFileInfo.fromMap)
          .where((f) => f.path.isNotEmpty)
          .toList();
    } on MissingPluginException {
      return const [];
    } catch (_) {
      return const [];
    }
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
      if (result == null) return const [];
      return result
          .whereType<Map<dynamic, dynamic>>()
          .map(NativeFileInfo.fromMap)
          .where((f) => f.path.isNotEmpty)
          .toList();
    } on MissingPluginException {
      return const [];
    }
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
      if (argb == null || argb == 0) return null;
      return Color(argb | 0xFF000000);
    } on MissingPluginException {
      return null;
    } catch (_) {
      return null;
    }
  }

  Future<String?> getAppStorageDir() async {
    try {
      return await _methodChannel.invokeMethod<String>('getAppStorageDir');
    } on MissingPluginException {
      return null;
    } catch (_) {
      return null;
    }
  }

  Future<String?> saveFileToDownloads({
    required String filename,
    required Uint8List bytes,
    String mimeType = 'application/octet-stream',
  }) async {
    try {
      return await _methodChannel.invokeMethod<String>('saveFileToDownloads', {
        'filename': filename,
        'bytes': bytes,
        'mimeType': mimeType,
      });
    } on MissingPluginException {
      return null;
    }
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
      return false;
    }
  }

  Future<bool> openUrl(String url) async {
    try {
      return await _methodChannel.invokeMethod<bool>('openUrl', {'url': url}) ??
          false;
    } on MissingPluginException {
      return false;
    }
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
      if (result == null) return const DeviceBridgeInfo();
      return DeviceBridgeInfo.fromMap(result);
    } on MissingPluginException {
      return DeviceBridgeInfo(
        platform: Platform.operatingSystem,
        cleartextHttpEnabled: true,
      );
    } catch (_) {
      return const DeviceBridgeInfo();
    }
  }
}
