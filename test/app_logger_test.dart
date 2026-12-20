import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import 'package:cups_web_app/services/app_logger.dart';

void main() {
  group('AppLogger', () {
    test('records leveled entries, filters and searches them', () {
      final logger = AppLogger();
      logger.debug('API', 'GET /api/printers');
      logger.info('PRINT', '打印任务已提交');
      logger.warn('API', '缺少字体', error: 'SimSun');
      logger.error('API', '连接失败', detail: 'socket timeout');

      expect(logger.entries, hasLength(4));
      expect(logger.entries.map((e) => e.level), [
        LogLevel.debug,
        LogLevel.info,
        LogLevel.warn,
        LogLevel.error,
      ]);
      expect(logger.filter(level: LogLevel.error), hasLength(1));
      expect(
        logger.filter(levels: {LogLevel.warn, LogLevel.error}),
        hasLength(2),
      );
      expect(
        logger.filter(levels: {LogLevel.debug, LogLevel.warn}, query: '字体'),
        hasLength(1),
      );
      expect(
        logger.filter(levels: {LogLevel.info, LogLevel.warn}),
        hasLength(2),
      );
      expect(logger.filter(query: '打印'), hasLength(1));
      expect(logger.filter(query: 'simsun'), hasLength(1));
      expect(logger.filter(level: LogLevel.warn, query: '字体'), hasLength(1));
      expect(logger.filter(query: '不存在'), isEmpty);
    });

    test('builds readable export text and respects filters', () {
      final logger = AppLogger();
      logger.info('APP', '启动');
      logger.warn('API', '缺少字体');
      logger.error('API', 'GET /x 请求失败', error: 'boom');

      final text = logger.buildExportText();
      expect(text, contains('CUPS Web 运行日志'));
      expect(text, contains('条目数: 3'));
      expect(text, contains('[INFO] [APP] 启动'));
      expect(text, contains('[ERROR] [API] GET /x 请求失败'));
      expect(text, contains('错误: boom'));

      final onlyErrors = logger.buildExportText(level: LogLevel.error);
      expect(onlyErrors, contains('条目数: 1'));
      expect(onlyErrors, contains('[ERROR] [API] GET /x 请求失败'));
      expect(onlyErrors, isNot(contains('[INFO] [APP] 启动')));

      final searched = logger.buildExportText(query: 'boom');
      expect(searched, contains('条目数: 1'));
      expect(searched, contains('搜索「boom」'));

      final multi = logger.buildExportText(
        levels: {LogLevel.warn, LogLevel.error},
      );
      expect(multi, contains('筛选: 警告、错误'));
      expect(multi, contains('条目数: 2'));
      expect(multi, contains('[WARN] [API] 缺少字体'));
      expect(multi, contains('[ERROR] [API] GET /x 请求失败'));
      expect(multi, isNot(contains('[INFO] [APP] 启动')));
    });

    test('persists entries to a rotating log file and reloads them', () async {
      final tmp = Directory.systemTemp.createTempSync('cups_log_test_');
      addTearDown(() => tmp.deleteSync(recursive: true));
      final logger = AppLogger(maxFileBytes: 1);
      await logger.init(overrideDirectory: tmp.path);
      expect(logger.logDirectory, isNotNull);
      expect(logger.logDirectory, endsWith('logs'));

      logger.debug('APP', '第一条');
      logger.error('API', '第二条', error: 'bad');
      await logger.flush();

      final logFile = File(p.join(tmp.path, 'logs', 'app.log'));
      expect(logFile.existsSync(), isTrue);
      final firstContent = logFile.readAsStringSync();
      expect(firstContent, contains('[DEBUG] [APP] 第一条'));
      expect(firstContent, contains('[ERROR] [API] 第二条'));
      expect(firstContent, contains('错误: bad'));

      logger.info('APP', '第三条');
      await logger.flush();
      final backup = File(p.join(tmp.path, 'logs', 'app.1.log'));
      expect(backup.existsSync(), isTrue);
      expect(backup.readAsStringSync(), contains('第一条'));
      expect(backup.readAsStringSync(), contains('第二条'));
      expect(logFile.readAsStringSync(), contains('第三条'));
      expect(logFile.readAsStringSync(), isNot(contains('第一条')));

      // A fresh logger restores rotated files and the current file in order.
      final reloaded = AppLogger();
      await reloaded.init(overrideDirectory: tmp.path);
      expect(reloaded.entries.map((e) => e.message).toList(), [
        '第一条',
        '第二条',
        '第三条',
      ]);
      expect(reloaded.entries[1].detail, contains('错误: bad'));
      expect(reloaded.entries[2].level, LogLevel.info);

      // Clearing removes the files and the memory tail together.
      await reloaded.clear();
      await reloaded.flush();
      expect(backup.existsSync(), isFalse);
      expect(reloaded.entries.map((e) => e.message).toList(), ['日志已清空']);
      expect(logFile.readAsStringSync(), contains('日志已清空'));
      final fresh = AppLogger();
      await fresh.init(overrideDirectory: tmp.path);
      expect(fresh.entries.map((e) => e.message).toList(), ['日志已清空']);
    });

    test('bounds the in-memory tail to maxEntries', () {
      final logger = AppLogger(maxEntries: 3);
      for (var i = 0; i < 10; i++) {
        logger.info('APP', '第 $i 条');
      }
      expect(logger.entries, hasLength(3));
      expect(logger.entries.first.message, '第 7 条');
      expect(logger.entries.last.message, '第 9 条');
    });
  });
}
