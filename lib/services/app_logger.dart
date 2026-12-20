import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import 'native_bridge.dart';

/// Severity of a log entry, from most verbose to most severe.
enum LogLevel {
  debug,
  info,
  warn,
  error;

  String get label => switch (this) {
    LogLevel.debug => 'DEBUG',
    LogLevel.info => 'INFO',
    LogLevel.warn => 'WARN',
    LogLevel.error => 'ERROR',
  };

  String get displayName => switch (this) {
    LogLevel.debug => '调试',
    LogLevel.info => '信息',
    LogLevel.warn => '警告',
    LogLevel.error => '错误',
  };

  static LogLevel fromLabel(String label) => switch (label.toUpperCase()) {
    'DEBUG' => LogLevel.debug,
    'INFO' => LogLevel.info,
    'WARN' || 'WARNING' => LogLevel.warn,
    'ERROR' => LogLevel.error,
    _ => LogLevel.info,
  };
}

/// One line in the app log (with optional multi-line detail such as a stack
/// trace). Human readable in the log file, and parseable when reloaded.
class LogEntry {
  const LogEntry({
    required this.time,
    required this.level,
    required this.tag,
    required this.message,
    this.detail = '',
  });

  final DateTime time;
  final LogLevel level;
  final String tag;
  final String message;
  final String detail;

  String get timeLabel {
    String two(int v) => v.toString().padLeft(2, '0');
    String three(int v) => v.toString().padLeft(3, '0');
    return '${two(time.hour)}:${two(time.minute)}:${two(time.second)}.'
        '${three(time.millisecond)}';
  }

  String get dateTimeLabel {
    String two(int v) => v.toString().padLeft(2, '0');
    String three(int v) => v.toString().padLeft(3, '0');
    return '${time.year}-${two(time.month)}-${two(time.day)} '
        '${two(time.hour)}:${two(time.minute)}:${two(time.second)}.'
        '${three(time.millisecond)}';
  }

  /// Text written to the log file: one header line plus optional detail lines.
  String toFileText() {
    final head = '$dateTimeLabel [${level.label}] [$tag] $message';
    if (detail.isEmpty) return head;
    return '$head\n$detail';
  }

  static final _linePattern = RegExp(
    r'^(\d{4})-(\d{2})-(\d{2}) (\d{2}):(\d{2}):(\d{2})\.(\d{3}) '
    r'\[([A-Za-z]+)\] \[([^\]]*)\] (.*)$',
  );

  /// Parses a header line. Continuation lines are attached by the logger.
  static ({LogEntry entry, String rawDetail})? parseHeader(String line) {
    final m = _linePattern.firstMatch(line);
    if (m == null) return null;
    final time = DateTime(
      int.parse(m.group(1)!),
      int.parse(m.group(2)!),
      int.parse(m.group(3)!),
      int.parse(m.group(4)!),
      int.parse(m.group(5)!),
      int.parse(m.group(6)!),
      int.parse(m.group(7)!),
    );
    return (
      entry: LogEntry(
        time: time,
        level: LogLevel.fromLabel(m.group(8)!),
        tag: m.group(9)!,
        message: m.group(10)!,
      ),
      rawDetail: line.substring(m.end),
    );
  }
}

/// App-wide logging service: keeps a bounded in-memory tail for the log viewer
/// and appends every entry to a rotating file under `<appStorage>/logs`.
class AppLogger extends ChangeNotifier {
  AppLogger({
    this.maxEntries = 1500,
    this.maxFileBytes = 1024 * 1024,
    this.maxBackupFiles = 3,
  });

  static final AppLogger instance = AppLogger();

  final int maxEntries;
  final int maxFileBytes;
  final int maxBackupFiles;

  final List<LogEntry> _entries = [];
  final StringBuffer _pendingWrite = StringBuffer();
  Future<void> _writeChain = Future<void>.value();
  String? _logDir;
  bool _flushScheduled = false;
  bool _initStarted = false;
  bool _initDone = false;
  Future<void>? _initFuture;

  List<LogEntry> get entries => List<LogEntry>.unmodifiable(_entries);

  /// Directory containing the log files, or null when the logger is running
  /// in memory only (e.g. storage directory could not be resolved yet).
  String? get logDirectory => _logDir;

  String? get logFilePath =>
      _logDir == null ? null : p.join(_logDir!, _currentFileName);

  static const _currentFileName = 'app.log';

  /// Resolves the log directory and loads the existing log file. Safe to call
  /// more than once; only the first call performs the work.
  Future<void> init({String? overrideDirectory}) {
    if (_initStarted) return _initFuture ?? Future<void>.value();
    _initStarted = true;
    _initFuture = _doInit(overrideDirectory);
    return _initFuture!;
  }

  Future<void> _doInit(String? overrideDirectory) async {
    try {
      final base =
          overrideDirectory ?? await NativeBridge.instance.getAppStorageDir();
      if (base == null || base.isEmpty) return;
      final dir = Directory(p.join(base, 'logs'));
      if (!await dir.exists()) await dir.create(recursive: true);

      // Read existing logs (oldest backup first) before starting to append, so
      // entries logged while init is resolving are neither duplicated nor lost.
      final loaded = <LogEntry>[];
      for (var i = maxBackupFiles; i >= 1; i--) {
        final backup = File(p.join(dir.path, 'app.$i.log'));
        if (await backup.exists()) loaded.addAll(await _readFile(backup));
      }
      final file = File(p.join(dir.path, _currentFileName));
      if (await file.exists()) {
        loaded.addAll(await _readFile(file));
      }
      if (loaded.isNotEmpty) {
        _entries.insertAll(0, loaded);
        _trim();
      }
      _logDir = dir.path;
      _scheduleFlush();
      notifyListeners();
    } catch (_) {
      // Logging must never break the app.
    } finally {
      _initDone = true;
      if (_logDir == null) _pendingWrite.clear();
    }
  }

  Future<List<LogEntry>> _readFile(File file) async {
    final lines = await file.readAsLines();
    final result = <LogEntry>[];
    LogEntry? current;
    final detail = StringBuffer();
    void flushCurrent() {
      final entry = current;
      if (entry == null) return;
      result.add(
        LogEntry(
          time: entry.time,
          level: entry.level,
          tag: entry.tag,
          message: entry.message,
          detail: detail.toString(),
        ),
      );
      detail.clear();
    }

    for (final line in lines) {
      final parsed = LogEntry.parseHeader(line);
      if (parsed != null) {
        flushCurrent();
        current = parsed.entry;
        if (parsed.rawDetail.isNotEmpty) detail.write(parsed.rawDetail);
      } else if (current != null) {
        if (detail.isNotEmpty) detail.write('\n');
        detail.write(line);
      }
    }
    flushCurrent();
    return result;
  }

  void _trim() {
    if (_entries.length > maxEntries) {
      _entries.removeRange(0, _entries.length - maxEntries);
    }
  }

  void debug(String tag, String message, {String? detail}) =>
      log(LogLevel.debug, tag, message, detail: detail);

  void info(String tag, String message, {String? detail}) =>
      log(LogLevel.info, tag, message, detail: detail);

  void warn(
    String tag,
    String message, {
    Object? error,
    StackTrace? stackTrace,
    String? detail,
  }) => log(
    LogLevel.warn,
    tag,
    message,
    error: error,
    stackTrace: stackTrace,
    detail: detail,
  );

  void error(
    String tag,
    String message, {
    Object? error,
    StackTrace? stackTrace,
    String? detail,
  }) => log(
    LogLevel.error,
    tag,
    message,
    error: error,
    stackTrace: stackTrace,
    detail: detail,
  );

  void log(
    LogLevel level,
    String tag,
    String message, {
    Object? error,
    StackTrace? stackTrace,
    String? detail,
  }) {
    final buffer = StringBuffer();
    if (detail != null && detail.trim().isNotEmpty) {
      buffer.write(detail.trim());
    }
    if (error != null) {
      if (buffer.isNotEmpty) buffer.write('\n');
      buffer.write('错误: $error');
    }
    if (stackTrace != null) {
      final trace = stackTrace.toString().trimRight();
      if (trace.isNotEmpty) {
        if (buffer.isNotEmpty) buffer.write('\n');
        buffer.write(trace);
      }
    }
    final entry = LogEntry(
      time: DateTime.now(),
      level: level,
      tag: tag,
      message: message,
      detail: buffer.toString(),
    );
    _entries.add(entry);
    _trim();
    notifyListeners();
    _enqueueWrite(entry);
  }

  void _enqueueWrite(LogEntry entry) {
    // Not configured (e.g. pure in-memory use in tests): keep memory only.
    if (!_initStarted) return;
    // Init finished without a writable directory: keep memory only.
    if (_initDone && _logDir == null) return;
    _pendingWrite
      ..write(entry.toFileText())
      ..write('\n');
    // Entries logged before init finishes are buffered and flushed right after
    // the log directory becomes available.
    if (_logDir == null) return;
    _scheduleFlush();
  }

  void _scheduleFlush() {
    if (_pendingWrite.isEmpty || _logDir == null) return;
    if (_flushScheduled) return;
    _flushScheduled = true;
    scheduleMicrotask(_flush);
  }

  /// Waits until every buffered entry has been written to the log file.
  Future<void> flush() async {
    _scheduleFlush();
    await Future<void>.delayed(Duration.zero);
    await _writeChain;
  }

  void _flush() {
    _flushScheduled = false;
    if (_pendingWrite.isEmpty || _logDir == null) return;
    final text = _pendingWrite.toString();
    _pendingWrite.clear();
    _writeChain = _writeChain
        .then((_) => _appendToFile(text))
        .catchError((Object _) {});
  }

  Future<void> _appendToFile(String text) async {
    final dir = _logDir;
    if (dir == null) return;
    try {
      final file = File(p.join(dir, _currentFileName));
      await file.parent.create(recursive: true);
      await _rotateIfNeeded(file);
      await file.writeAsString(text, mode: FileMode.append, flush: true);
    } catch (_) {
      // Ignore disk errors so logging never crashes the app.
    }
  }

  Future<void> _rotateIfNeeded(File file) async {
    try {
      if (!await file.exists()) return;
      if (await file.length() < maxFileBytes) return;
      final dir = file.parent.path;
      for (var i = maxBackupFiles; i >= 1; i--) {
        final target = File(p.join(dir, 'app.$i.log'));
        if (i == maxBackupFiles) {
          if (await target.exists()) await target.delete();
        } else {
          final source = File(p.join(dir, 'app.$i.log'));
          if (await source.exists()) {
            await source.rename(p.join(dir, 'app.${i + 1}.log'));
          }
        }
      }
      await file.rename(p.join(dir, 'app.1.log'));
    } catch (_) {
      // If rotation fails, keep appending to the current file.
    }
  }

  static Set<LogLevel>? _selectedLevels(
    LogLevel? level,
    Set<LogLevel>? levels,
  ) {
    if (levels != null && levels.isNotEmpty) return levels;
    if (level != null) return {level};
    return null;
  }

  /// Entries matching [levels] (or a single [level]) and [query]
  /// (case-insensitive over message, tag and detail). An empty or omitted
  /// level selection matches every level.
  List<LogEntry> filter({
    LogLevel? level,
    Set<LogLevel>? levels,
    String query = '',
  }) {
    final selectedLevels = _selectedLevels(level, levels);
    final q = query.trim().toLowerCase();
    if (selectedLevels == null && q.isEmpty) return entries;
    return _entries
        .where((entry) {
          if (selectedLevels != null &&
              !selectedLevels.contains(entry.level)) {
            return false;
          }
          if (q.isEmpty) return true;
          return entry.message.toLowerCase().contains(q) ||
              entry.tag.toLowerCase().contains(q) ||
              entry.detail.toLowerCase().contains(q);
        })
        .toList(growable: false);
  }

  /// Human-readable export of the currently selected entries.
  String buildExportText({
    LogLevel? level,
    Set<LogLevel>? levels,
    String query = '',
  }) {
    final selected = filter(level: level, levels: levels, query: query);
    final selectedLevels = _selectedLevels(level, levels);
    final levelLabel = selectedLevels == null
        ? '全部级别'
        : LogLevel.values
              .where(selectedLevels.contains)
              .map((l) => l.displayName)
              .join('、');
    final buffer = StringBuffer()
      ..writeln('CUPS Web 运行日志')
      ..writeln('导出时间: ${_formatDateTime(DateTime.now())}')
      ..writeln('平台: ${kIsWeb ? 'web' : Platform.operatingSystem}')
      ..writeln(
        '筛选: $levelLabel'
        '${query.trim().isEmpty ? '' : ' · 搜索「${query.trim()}」'}',
      )
      ..writeln('条目数: ${selected.length}')
      ..writeln('-' * 48);
    for (final entry in selected) {
      buffer.writeln(entry.toFileText());
    }
    return buffer.toString();
  }

  /// Saves the selected entries to Downloads and returns the saved location.
  Future<String?> exportLogs({
    LogLevel? level,
    Set<LogLevel>? levels,
    String query = '',
  }) async {
    final selected = filter(level: level, levels: levels, query: query);
    final text = buildExportText(level: level, levels: levels, query: query);
    final stamp = _formatCompact(DateTime.now());
    final saved = await NativeBridge.instance.saveFileToDownloads(
      filename: 'cups-web-log-$stamp.txt',
      bytes: Uint8List.fromList(utf8.encode(text)),
      mimeType: 'text/plain',
    );
    if (saved != null) {
      info('LOG', '导出日志 ${selected.length} 条 → $saved');
    } else {
      warn('LOG', '导出日志失败（${selected.length} 条）');
    }
    return saved;
  }

  /// Clears both the in-memory tail and the log files on disk.
  Future<void> clear() async {
    _entries.clear();
    _pendingWrite.clear();
    notifyListeners();
    try {
      await _writeChain;
    } catch (_) {}
    final dir = _logDir;
    if (dir != null) {
      final names = <String>[
        _currentFileName,
        for (var i = 1; i <= maxBackupFiles; i++) 'app.$i.log',
      ];
      for (final name in names) {
        try {
          final file = File(p.join(dir, name));
          if (await file.exists()) await file.delete();
        } catch (_) {}
      }
    }
    info('LOG', '日志已清空');
  }

  /// Opens the platform file manager for the logs.
  ///
  /// On desktop this opens the actual log directory. On Android the logs live
  /// in app-private storage, so this opens the public Downloads folder where
  /// exported log files are written.
  Future<bool> openLogDirectory() async {
    if (kIsWeb) return false;
    if (Platform.isAndroid) {
      return NativeBridge.instance.openDownloadsFolder();
    }
    final dir = _logDir;
    if (dir == null) return false;
    try {
      final target = Directory(dir);
      if (!await target.exists()) await target.create(recursive: true);
      if (Platform.isWindows) {
        await Process.start('explorer.exe', [target.path]);
        return true;
      }
      if (Platform.isMacOS) {
        await Process.start('open', [target.path]);
        return true;
      }
      if (Platform.isLinux) {
        await Process.start('xdg-open', [target.path]);
        return true;
      }
    } catch (_) {}
    return false;
  }

  static String _formatDateTime(DateTime time) {
    String two(int v) => v.toString().padLeft(2, '0');
    String three(int v) => v.toString().padLeft(3, '0');
    return '${time.year}-${two(time.month)}-${two(time.day)} '
        '${two(time.hour)}:${two(time.minute)}:${two(time.second)}.'
        '${three(time.millisecond)}';
  }

  static String _formatCompact(DateTime time) {
    String two(int v) => v.toString().padLeft(2, '0');
    return '${time.year}${two(time.month)}${two(time.day)}-'
        '${two(time.hour)}${two(time.minute)}${two(time.second)}';
  }
}
