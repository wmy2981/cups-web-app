import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:prism_ui/prism_ui.dart';

import 'package:cups_web_app/main.dart';
import 'package:cups_web_app/models/cups_models.dart';
import 'package:cups_web_app/models/server_profile.dart';
import 'package:cups_web_app/services/cups_api_client.dart';
import 'package:cups_web_app/services/local_storage.dart';
import 'package:cups_web_app/services/native_bridge.dart';
import 'package:cups_web_app/state/app_controller.dart';

void main() {
  group('ThemeSettings defaults & persistence', () {
    test('defaults to no liquid glass, dynamic color, system dark/light, haptics on', () {
      const defaults = ThemeSettings();
      expect(defaults.liquidGlass, LiquidGlassOption.off);
      expect(defaults.liquidGlass.quality, isNull);
      expect(defaults.useDynamicColor, isTrue);
      expect(defaults.themeMode, ThemeMode.system);
      expect(defaults.hapticEnabled, isTrue);

      final roundTripped = ThemeSettings.fromJson(defaults.toJson());
      expect(roundTripped.liquidGlass, LiquidGlassOption.off);
      expect(roundTripped.useDynamicColor, isTrue);
      expect(roundTripped.themeMode, ThemeMode.system);
      expect(roundTripped.colorStyle, defaults.colorStyle);

      const notifDefaults = NotificationSettings();
      expect(notifDefaults.enabled, isTrue);
      expect(notifDefaults.printCompleted, isTrue);
      expect(notifDefaults.printFailed, isTrue);
      expect(notifDefaults.printSubmitted, isFalse);
      expect(notifDefaults.scanCompleted, isTrue);
      expect(
        notifDefaults.isCategoryEnabled(NotificationCategory.printCompleted),
        isTrue,
      );
      expect(
        notifDefaults.isCategoryEnabled(NotificationCategory.printSubmitted),
        isFalse,
      );
      final notifRoundTripped = NotificationSettings.fromJson(
        notifDefaults.copyWith(printSubmitted: true).toJson(),
      );
      expect(notifRoundTripped.printSubmitted, isTrue);
    });
  });

  group('ServerProfile HTTP & HTTPS handling', () {
    test('allows cleartext http:// and normalizes trailing slashes', () {
      const httpServer = ServerProfile(
        id: '1',
        name: 'LAN',
        baseUrl: 'http://192.168.1.50:8080/',
        apiToken: 'cw_ABCDEF1234567890',
      );
      expect(httpServer.isHttp, isTrue);
      expect(httpServer.normalizedBaseUrl, 'http://192.168.1.50:8080');

      const bareHost = ServerProfile(
        id: '2',
        name: 'Bare',
        baseUrl: '10.0.0.5:8080',
        apiToken: 'cw_1234567890ABCDEF',
      );
      expect(bareHost.normalizedBaseUrl, 'http://10.0.0.5:8080');
    });
  });

  group('CupsApiClient full endpoint contract', () {
    test('sends Bearer or X-API-Key headers and parses core & admin APIs', () async {
      final recordedRequests = <http.Request>[];
      final mockClient = MockClient((req) async {
        recordedRequests.add(req);
        switch (req.url.path) {
          case '/api/version':
            return http.Response(jsonEncode({'version': 'v2.4.0'}), 200);
          case '/api/me':
            return http.Response(
              jsonEncode({'id': 1, 'username': 'admin', 'role': 'admin'}),
              200,
            );
          case '/api/printers':
            return http.Response(
              jsonEncode([
                {
                  'name': 'HP_LaserJet',
                  'uri': 'http://localhost:631/printers/HP_LaserJet',
                  'info': 'Study Printer',
                  'makeAndModel': 'HP M1136',
                },
              ]),
              200,
            );
          case '/api/cups-jobs':
            return http.Response(
              jsonEncode([
                {
                  'id': 42,
                  'printerUri': 'ipp://localhost:631/printers/HP_LaserJet',
                  'printerName': 'HP_LaserJet',
                  'name': 'report.pdf',
                  'user': 'admin',
                  'state': 5,
                  'stateText': 'processing',
                  'sizeKB': 128,
                },
              ]),
              200,
            );
          case '/api/print':
            return http.Response(
              jsonEncode({
                'ok': false,
                'code': 'MISSING_FONTS',
                'message': 'missing fonts',
                'missingFonts': ['SimSun', 'FangSong'],
              }),
              422,
            );
          case '/api/scan/devices':
            return http.Response(
              jsonEncode({
                'devices': [
                  {
                    'name': 'hpaio:/usb/HP_M1136',
                    'vendor': 'HP',
                    'model': 'M1136',
                  },
                ],
              }),
              200,
            );
          case '/api/admin/settings':
            return http.Response(
              jsonEncode({
                'retentionDays': 30,
                'saveHistory': true,
                'maxPagesPerJob': 50,
                'maxUploadBytes': 20971520,
                'guestMode': false,
              }),
              200,
            );
          default:
            return http.Response(jsonEncode({'ok': true}), 200);
        }
      });

      const profile = ServerProfile(
        id: 'srv1',
        name: 'Home',
        baseUrl: 'http://192.168.1.20:8080',
        apiToken: 'cw_TESTTOKEN123456',
      );
      final api = CupsApiClient(profile: profile, httpClient: mockClient);

      expect(await api.getVersion(), 'v2.4.0');
      final me = await api.getMe();
      expect(me.username, 'admin');
      expect(me.isAdmin, isTrue);
      expect(
        recordedRequests.last.headers['Authorization'],
        'Bearer cw_TESTTOKEN123456',
      );

      final printers = await api.listPrinters();
      expect(printers, hasLength(1));
      expect(printers.first.name, 'HP_LaserJet');

      final jobs = await api.listCupsJobs();
      expect(jobs.single.id, 42);

      final scanners = await api.listScanDevices();
      expect(scanners.single.model, 'M1136');

      final settings = await api.adminGetSettings();
      expect(settings.retentionDays, 30);

      await expectLater(
        () => api.printBytes(
          bytes: Uint8List.fromList([1, 2, 3]),
          filename: 'doc.pdf',
          settings: const PrintSettings(
            printerUri: 'http://localhost:631/printers/HP_LaserJet',
          ),
        ),
        throwsA(
          isA<MissingFontsException>().having(
            (e) => e.missingFonts,
            'missingFonts',
            ['SimSun', 'FangSong'],
          ),
        ),
      );
    });
  });

  group('Print candidate queue & widget smoke test', () {
    test('adds multiple shared files to print candidate queue and persists', () async {
      final tmpDir = await Directory.systemTemp.createTemp('cups_web_test_');
      addTearDown(() => tmpDir.delete(recursive: true));

      final f1 = File('${tmpDir.path}/a.pdf')..writeAsBytesSync([1, 2, 3]);
      final f2 = File('${tmpDir.path}/b.jpg')..writeAsBytesSync([4, 5, 6]);

      final storage = LocalStorageService(overrideDirectory: tmpDir.path);
      final ctrl = AppController(storage: storage);
      ctrl.addNativeFilesToQueue([
        NativeFileInfo(
          path: f1.path,
          filename: 'a.pdf',
          mimeType: 'application/pdf',
          sizeBytes: 3,
          source: 'share',
        ),
        NativeFileInfo(
          path: f2.path,
          filename: 'b.jpg',
          mimeType: 'image/jpeg',
          sizeBytes: 3,
          source: 'share',
        ),
      ]);

      expect(ctrl.queue, hasLength(2));
      expect(ctrl.queue.first.source, 'share');
      expect(ctrl.queue.last.isImage, isTrue);

      ctrl.rotateQueuedItem(ctrl.queue.last.id);
      expect(ctrl.queue.last.rotation, 90);
    });

    testWidgets('CupsWebApp renders prism_ui shell and navigates to settings', (
      tester,
    ) async {
      final tmpDir = Directory.systemTemp.createTempSync('cups_web_ui_');
      addTearDown(() => tmpDir.deleteSync(recursive: true));

      final ctrl = AppController(
        storage: LocalStorageService(overrideDirectory: tmpDir.path),
      );
      await tester.pumpWidget(CupsWebApp(controller: ctrl));
      await tester.pump();

      expect(find.text('打印'), findsAtLeastNWidgets(1));
      expect(find.text('设置'), findsOneWidget);
      expect(find.byType(NavigationSidebar), findsOneWidget);
      expect(find.byType(NavigationDock), findsNothing);
      expect(find.byType(PullRefresh), findsNothing);

      await tester.tap(find.text('设置'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.text('外观'), findsOneWidget);
      expect(find.text('液态玻璃'), findsOneWidget);
      expect(find.text('动态取色'), findsOneWidget);

      await tester.drag(find.byType(ListView).first, const Offset(0, -500));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('通知权限'), findsOneWidget);
      expect(find.text('系统通知设置'), findsOneWidget);
      expect(find.text('任务状态通知'), findsOneWidget);
      expect(find.text('打印完成'), findsOneWidget);

      await tester.drag(find.byType(ListView).first, const Offset(0, -700));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('App 仓库'), findsOneWidget);
      expect(find.text('上游项目'), findsOneWidget);

      await tester.drag(find.byType(ListView).first, const Offset(0, 1200));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      await tester.tap(find.text('添加服务器').first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.text('家用打印机'), findsNothing);
      final editors = tester.widgetList<EditableText>(
        find.byType(EditableText),
      );
      expect(editors, hasLength(3));
      for (final editor in editors) {
        expect(editor.controller.text, isEmpty);
      }
      expect(find.text('测试连接'), findsOneWidget);
    });
  });
}
