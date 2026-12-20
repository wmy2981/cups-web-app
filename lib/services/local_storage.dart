import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;

import '../models/cups_models.dart';
import '../models/server_profile.dart';
import 'native_bridge.dart';

class PersistedAppState {
  const PersistedAppState({
    this.servers = const [],
    this.activeServerId = '',
    this.theme = const ThemeSettings(),
    this.notifications = const NotificationSettings(),
    this.queue = const [],
    this.lastPrintSettings,
  });

  final List<ServerProfile> servers;
  final String activeServerId;
  final ThemeSettings theme;
  final NotificationSettings notifications;
  final List<QueuedFileItem> queue;
  final Map<String, dynamic>? lastPrintSettings;

  Map<String, dynamic> toJson() => {
    'servers': servers.map((e) => e.toJson()).toList(),
    'activeServerId': activeServerId,
    'theme': theme.toJson(),
    'notifications': notifications.toJson(),
    'queue': queue.map((e) => e.toJson()).toList(),
    if (lastPrintSettings != null) 'lastPrintSettings': lastPrintSettings,
  };

  factory PersistedAppState.fromJson(Map<String, dynamic> json) =>
      PersistedAppState(
        servers: (json['servers'] as List<dynamic>? ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(ServerProfile.fromJson)
            .toList(),
        activeServerId: json['activeServerId'] as String? ?? '',
        theme: ThemeSettings.fromJson(json['theme'] as Map<String, dynamic>?),
        notifications: NotificationSettings.fromJson(
          json['notifications'] as Map<String, dynamic>?,
        ),
        queue: (json['queue'] as List<dynamic>? ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(QueuedFileItem.fromJson)
            .toList(),
        lastPrintSettings: json['lastPrintSettings'] is Map<String, dynamic>
            ? Map<String, dynamic>.from(
                json['lastPrintSettings'] as Map<String, dynamic>,
              )
            : null,
      );
}

class LocalStorageService {
  LocalStorageService({String? overrideDirectory})
    : _overrideDirectory = overrideDirectory;

  final String? _overrideDirectory;
  String? _resolvedDir;

  Future<Directory?> _storageDir() async {
    if (_overrideDirectory != null) {
      final dir = Directory(_overrideDirectory);
      if (!await dir.exists()) {
        await dir.create(recursive: true);
      }
      return dir;
    }
    _resolvedDir ??= await NativeBridge.instance.getAppStorageDir();
    if (_resolvedDir == null || _resolvedDir!.isEmpty) return null;
    final dir = Directory(_resolvedDir!);
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  Future<File?> _stateFile() async {
    final dir = await _storageDir();
    if (dir == null) return null;
    return File(p.join(dir.path, 'cups_web_app_state.json'));
  }

  Future<PersistedAppState> load() async {
    try {
      final file = await _stateFile();
      if (file == null || !await file.exists()) {
        return const PersistedAppState();
      }
      final raw = await file.readAsString();
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        return PersistedAppState.fromJson(decoded);
      }
    } catch (_) {}
    return const PersistedAppState();
  }

  Future<void> save(PersistedAppState state) async {
    try {
      final file = await _stateFile();
      if (file == null) return;
      final tmp = File('${file.path}.tmp');
      await tmp.writeAsString(jsonEncode(state.toJson()), flush: true);
      if (await file.exists()) {
        await file.delete();
      }
      await tmp.rename(file.path);
    } catch (_) {}
  }

  /// Stores a temporary binary file inside the app's queue directory so it can
  /// be added directly to the print candidate queue (e.g. composed/converted/scanned).
  Future<File> saveQueuedBytes(Uint8List bytes, String filename) async {
    final base = await _storageDir() ?? Directory.systemTemp;
    final queueDir = Directory(p.join(base.path, 'print_queue'));
    if (!await queueDir.exists()) {
      await queueDir.create(recursive: true);
    }
    final safe = filename.replaceAll(RegExp(r'[^\w\.\-\u4e00-\u9fff]'), '_');
    final stamp = DateTime.now().millisecondsSinceEpoch;
    final out = File(p.join(queueDir.path, '${stamp}_$safe'));
    await out.writeAsBytes(bytes, flush: true);
    return out;
  }
}
