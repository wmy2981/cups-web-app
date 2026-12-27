import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';

import 'package:cups_web_app/main.dart';
import 'package:cups_web_app/models/cups_models.dart';
import 'package:cups_web_app/models/server_profile.dart';
import 'package:cups_web_app/services/app_logger.dart';
import 'package:cups_web_app/services/app_update_service.dart';
import 'package:cups_web_app/services/cups_api_client.dart';
import 'package:cups_web_app/services/local_storage.dart';
import 'package:cups_web_app/services/native_bridge.dart';
import 'package:cups_web_app/services/supported_files.dart';
import 'package:cups_web_app/state/app_controller.dart';
import 'package:cups_web_app/ui/app_glyphs.dart';
import 'package:cups_web_app/ui/app_l10n.dart';
import 'package:cups_web_app/ui/widgets/common_widgets.dart';

void main() {
  group('ThemeSettings defaults & persistence', () {
    test('defaults to no liquid glass, dynamic color, system dark/light, haptics on', () {
      const defaults = ThemeSettings();
      expect(defaults.liquidGlass, LiquidGlassOption.off);
      expect(defaults.liquidGlass.quality, isNull);
      expect(defaults.useDynamicColor, isTrue);
      expect(defaults.themeMode, ThemeMode.system);
      expect(defaults.hapticEnabled, isTrue);
      expect(defaults.confirmBeforePrint, isTrue);

      final roundTripped = ThemeSettings.fromJson(defaults.toJson());
      expect(roundTripped.liquidGlass, LiquidGlassOption.off);
      expect(roundTripped.useDynamicColor, isTrue);
      expect(roundTripped.themeMode, ThemeMode.system);
      expect(roundTripped.colorStyle, defaults.colorStyle);
      expect(
        ThemeSettings.fromJson(
          defaults.copyWith(confirmBeforePrint: false).toJson(),
        ).confirmBeforePrint,
        isFalse,
      );
      expect(
        ThemeSettings.fromJson(const {'hapticEnabled': false}).confirmBeforePrint,
        isTrue,
        reason: 'older stored settings fall back to confirmation on',
      );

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

  group('Upstream response compatibility', () {
    test('parses auth config, PPD candidates, fnOS queues and driver uploads', () {
      final auth = AuthConfig.fromJson({
        'localDevices': false,
        'passkeyEnabled': true,
        'oidcEnabled': true,
        'localLogin': false,
        'oidcButtonText': 'SSO',
      });
      expect(auth.localDevices, isFalse);
      expect(auth.passkeyEnabled, isTrue);
      expect(auth.oidcEnabled, isTrue);
      expect(auth.localLogin, isFalse);
      expect(auth.oidcButtonText, 'SSO');

      final ppds = PpdCandidatesResponse.fromJson({
        'driverless': {
          'available': true,
          'level': 2,
          'reason': 'ipp',
        },
        'candidates': [
          {
            'ppd': 'HP/hp-laserjet.ppd',
            'makeAndModel': 'HP LaserJet',
            'confidence': 'exact',
            'reason': 'model match',
            'recommended': true,
            'language': 'en',
            'driverdRank': 1,
          },
        ],
        'uploadedPPDs': [
          {'ppd': 'custom.ppd', 'makeAndModel': 'Custom', 'source': 'upload'},
        ],
        'allowRaw': true,
        'matcher': {'driverd': true, 'modelLines': 3},
        'suggestedName': 'HP_LaserJet',
        'existingQueue': '',
      });
      expect(ppds.driverless, isTrue);
      expect(ppds.allowRaw, isTrue);
      expect(ppds.candidates.single.recommended, isTrue);
      expect(ppds.candidates.single.reason, 'model match');
      expect(ppds.uploadedPpds, ['custom.ppd']);
      expect(ppds.matcher, contains('driverd'));
      expect(ppds.suggestedName, 'HP_LaserJet');

      final fnos = FnosQueuesResponse.fromJson({
        'queues': [
          {
            'name': 'HP_LaserJet',
            'uri': 'ipp://localhost:631/printers/HP_LaserJet',
            'info': 'Study',
            'shared': true,
          },
        ],
        'sharing': 'on',
      });
      expect(fnos.sharingState, 'on');
      expect(fnos.queues.single.name, 'HP_LaserJet');
      expect(fnos.queues.single.shared, isTrue);
      expect(fnos.queues.single.uri, contains('HP_LaserJet'));

      final upload = DriverUploadResult.fromJson({
        'ok': true,
        'type': 'deb',
        'filename': 'vendor.deb',
        'warning': 'archive failed',
        'log': 'installed',
      });
      expect(upload.ok, isTrue);
      expect(upload.type, 'deb');
      expect(upload.filename, 'vendor.deb');
      expect(upload.warning, 'archive failed');
      expect(upload.log, 'installed');
    });

    test('parses cups-web v0.3.7 capabilities, fonts, manual scan, SMB and WASM component', () async {
      final splitAuth = AuthConfig.fromJson({
        'localDevices': false,
        'capabilities': {
          'nativeConversion': false,
          'scheduledPrinting': false,
          'scanning': true,
          'driverManagement': true,
        },
      });
      expect(splitAuth.localDevices, isFalse);
      expect(splitAuth.scanningEnabled, isTrue);
      expect(splitAuth.driverManagementEnabled, isTrue);
      expect(splitAuth.nativeConversionEnabled, isFalse);
      expect(splitAuth.scheduledPrintingEnabled, isFalse);

      final scanStatus = ScanJobStatus.fromJson({
        'id': 'JOB123',
        'status': 'awaiting_page',
        'manualPages': true,
        'token': 'TOK1',
        'pageCount': 2,
        'pagesDone': 2,
        'pagesTotal': 0,
        'leaseUntil': '2026-12-27T12:00:00Z',
      });
      expect(scanStatus.isAwaitingPage, isTrue);
      expect(scanStatus.isActive, isTrue);
      expect(scanStatus.manualPages, isTrue);
      expect(scanStatus.token, 'TOK1');
      expect(scanStatus.pageCount, 2);

      final scanRec = ScanRecord.fromJson({
        'id': 7,
        'filename': 'doc.pdf',
        'status': 'succeeded',
        'format': 'pdf',
        'pages': 4,
      });
      expect(scanRec.pages, 4);

      final drivers = DriversOverview.fromJson({
        'currentArch': 'amd64',
        'smb': true,
        'capabilities': {
          'detect': true,
          'install': false,
          'uploadPpd': true,
          'uploadDeb': false,
          'cupsClient': true,
          'reason': 'scripts-missing',
        },
      });
      expect(drivers.smb, isTrue);
      expect(drivers.capabilities?.install, isFalse);
      expect(drivers.capabilities?.reason, 'scripts-missing');

      final missingHeader = base64Encode(utf8.encode(jsonEncode(['宋体', '仿宋'])));
      final mockClient = MockClient((req) async {
        switch (req.url.path) {
          case '/api/convert':
            return http.Response.bytes(
              [0x25, 0x50, 0x44, 0x46],
              200,
              headers: {
                'content-type': 'application/pdf',
                'x-missing-fonts': missingHeader,
              },
            );
          case '/api/fonts/catalog':
            return http.Response(
              jsonEncode([
                {
                  'id': 'lxgw-wenkai',
                  'name': '霞鹜文楷',
                  'family': 'LXGW WenKai',
                  'license': 'SIL OFL 1.1',
                  'sizeBytes': 25928940,
                  'substitutes': ['宋体', '楷体'],
                  'installed': false,
                },
              ]),
              200,
              headers: {'content-type': 'application/json; charset=utf-8'},
            );
          case '/api/fonts/suggest':
            return http.Response(
              jsonEncode([
                {
                  'font': '宋体',
                  'installId': 'lxgw-wenkai',
                  'installName': '霞鹜文楷',
                  'installed': false,
                },
              ]),
              200,
              headers: {'content-type': 'application/json; charset=utf-8'},
            );
          case '/api/scan/jobs/JOB123/continue':
            return http.Response(
              jsonEncode({'id': 'JOB123', 'status': 'finalizing', 'pageCount': 2}),
              200,
            );
          case '/api/admin/drivers/smb/models':
            return http.Response(
              jsonEncode([
                {'label': 'HP LaserJet 1020', 'value': 'drv:///hp.ppd'},
              ]),
              200,
            );
          case '/api/admin/document-component':
            return http.Response(
              jsonEncode({
                'sha256': 'abcdef1234567890',
                'size': 1024000,
                'installed': true,
                'automatic': true,
                'offline': false,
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

      final converted = await api.convertBytes(
        bytes: Uint8List.fromList([1, 2, 3]),
        filename: 'a.docx',
      );
      expect(converted.missingFonts, ['宋体', '仿宋']);

      final catalog = await api.listFontCatalog();
      expect(catalog.single.id, 'lxgw-wenkai');

      final suggestions = await api.suggestFonts(['宋体']);
      expect(suggestions.single.installId, 'lxgw-wenkai');

      final cont = await api.continueScanJob(
        'JOB123',
        action: 'finish',
        token: 'TOK1',
      );
      expect(cont.isFinalizing, isTrue);

      final smbModels = await api.adminSearchSmbModels('HP');
      expect(smbModels.single.value, 'drv:///hp.ppd');

      final comp = await api.adminGetDocumentComponent();
      expect(comp.installed, isTrue);
      expect(comp.sha256, 'abcdef1234567890');
    });

    test('guards scheduled orientation=auto for single-file schedules', () {
      const single = ScheduledPrint(
        id: 1,
        name: 'single',
        source: 'upload',
        printerUri: 'http://localhost:631/printers/HP',
        filename: 'doc.pdf',
        orientation: 'auto',
      );
      expect(single.toUpdatePayload()['orientation'], 'portrait');

      const queue = ScheduledPrint(
        id: 2,
        name: 'queue',
        source: 'upload',
        printerUri: 'http://localhost:631/printers/HP',
        filename: 'a.jpg',
        files: [ScheduledFile(filename: 'a.jpg', thumbnailUrl: '')],
        orientation: 'auto',
      );
      expect(queue.toUpdatePayload()['orientation'], 'auto');

      const bing = ScheduledPrint(
        id: 3,
        name: 'bing',
        source: 'bing',
        printerUri: 'http://localhost:631/printers/HP',
        filename: '',
        orientation: 'auto',
      );
      expect(bing.toUpdatePayload()['orientation'], 'auto');
    });

    test('scheduled payload carries runAt/photosPerRun/startDate and history', () {
      final task = ScheduledPrint.fromJson({
        'id': 9,
        'name': 'weekly',
        'source': 'upload',
        'printerUri': 'http://localhost:631/printers/HP',
        'filename': 'a.jpg',
        'userId': 2,
        'files': [
          {'filename': 'a.jpg', 'thumbnailUrl': '/api/scheduled-prints/9/files/0'},
        ],
        'history': [
          {
            'filename': 'a.jpg',
            'status': 'printed',
            'error': '',
            'runAt': '2026-12-20T08:00:00Z',
          },
        ],
        'createdAt': '2026-12-01T00:00:00Z',
        'updatedAt': '2026-12-20T08:00:00Z',
        'photosPerRun': 3,
        'runAt': '2026-12-21T08:00:00Z',
        'startDate': '2026-12-20',
        'nextFileIndex': 1,
        'submittedCount': 4,
        'loop': true,
      });
      expect(task.userId, 2);
      expect(task.history.single.status, 'printed');
      expect(task.history.single.runAt, '2026-12-20T08:00:00Z');
      expect(task.createdAt, isNotEmpty);
      expect(task.updatedAt, isNotEmpty);
      expect(task.photosPerRun, 3);
      expect(task.startDate, '2026-12-20');
      expect(task.loop, isTrue);

      final payload = task.toUpdatePayload(
        photosPerRunOverride: 5,
        loopOverride: false,
        startDateOverride: '2026-12-25',
        runAtOverride: '2026-12-31T09:30:00Z',
      );
      expect(payload['photosPerRun'], 5);
      expect(payload['loop'], isFalse);
      expect(payload['startDate'], '2026-12-25');
      expect(payload['runAt'], '2026-12-31T09:30:00Z');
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
      ctrl.rotateQueuedItem(ctrl.queue.last.id, delta: -90);
      expect(ctrl.queue.last.rotation, 0);
      ctrl.setQueuedItemRotation(ctrl.queue.last.id, -90);
      expect(ctrl.queue.last.rotation, 270);
      ctrl.setQueuedItemRotation(ctrl.queue.last.id, 90);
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
      expect(find.byType(RefreshScrollView), findsNothing);

      await tester.tap(find.text('设置'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.text('外观与交互'), findsOneWidget);
      expect(find.text('外观与主题'), findsOneWidget);
      expect(find.text('触觉反馈'), findsOneWidget);
      expect(find.text('液态玻璃'), findsNothing);
      expect(find.text('动态取色'), findsNothing);
      expect(find.text('色彩风格'), findsNothing);
      expect(find.text('纯黑背景'), findsNothing);

      await tester.drag(find.byType(ListView).first, const Offset(0, -500));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('通知权限'), findsOneWidget);
      expect(find.text('系统通知设置'), findsOneWidget);
      expect(find.text('测试通知'), findsOneWidget);
      expect(find.text('任务状态通知'), findsOneWidget);
      expect(find.text('打印完成'), findsOneWidget);

      await tester.drag(find.byType(ListView).first, const Offset(0, -700));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('CUPS Web'), findsOneWidget);
      expect(find.text('App 仓库'), findsNothing);
      expect(find.text('上游项目'), findsNothing);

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

    testWidgets('hides scan navigation when localDevices is false', (
      tester,
    ) async {
      final tmpDir = Directory.systemTemp.createTempSync('cups_web_nav_');
      addTearDown(() => tmpDir.deleteSync(recursive: true));

      final ctrl = AppController(
        storage: LocalStorageService(overrideDirectory: tmpDir.path),
      );
      ctrl.authConfig = const AuthConfig(localDevices: false);
      await tester.pumpWidget(CupsWebApp(controller: ctrl));
      await tester.pump();

      expect(find.text('打印'), findsAtLeastNWidgets(1));
      expect(find.text('任务'), findsAtLeastNWidgets(1));
      expect(find.text('扫描'), findsNothing);
      expect(find.text('设置'), findsOneWidget);
    });

    testWidgets('primary tabs render without layout exceptions', (
      tester,
    ) async {
      final tmpDir = Directory.systemTemp.createTempSync('cups_web_tabs_');
      addTearDown(() => tmpDir.deleteSync(recursive: true));

      final ctrl = AppController(
        storage: LocalStorageService(overrideDirectory: tmpDir.path),
      );
      await tester.pumpWidget(CupsWebApp(controller: ctrl));
      await tester.pump();

      for (final label in ['任务', '扫描', '设置', '打印']) {
        await tester.tap(find.text(label).first);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));
        expect(tester.takeException(), isNull, reason: 'tab $label');
      }
    });

    testWidgets('every inline icon renders at the shared app icon size', (
      tester,
    ) async {
      final tmpDir = Directory.systemTemp.createTempSync('cups_web_icons_');
      addTearDown(() => tmpDir.deleteSync(recursive: true));

      final ctrl = AppController(
        storage: LocalStorageService(overrideDirectory: tmpDir.path),
      );
      await tester.pumpWidget(CupsWebApp(controller: ctrl));
      await tester.pump();

      for (final label in ['打印', '任务', '扫描', '设置']) {
        await tester.tap(find.text(label).first);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));
        final icons = tester.widgetList<AppIcon>(
          find.byType(AppIcon),
        );
        expect(icons, isNotEmpty, reason: 'tab $label');
        for (final icon in icons) {
          expect(
            icon.size ?? appIconSize,
            appIconSize,
            reason: 'tab $label keeps every icon at the shared size',
          );
        }
      }

      await tester.drag(find.byType(ListView).first, const Offset(0, -1400));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byType(AppIconBadge), findsWidgets);
      expect(find.text('CUPS Web'), findsOneWidget);
      expect(find.text('App 仓库'), findsNothing);
      expect(find.text('上游项目'), findsNothing);

      await tester.tap(find.text('CUPS Web'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('捐赠'), findsOneWidget);
      expect(find.text('检查更新'), findsOneWidget);

      await tester.drag(find.byType(ListView).last, const Offset(0, -600));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('App 仓库'), findsOneWidget);
      expect(find.text('上游项目'), findsOneWidget);
    });

    testWidgets('settings pickers use anchored dropdown menus', (
      tester,
    ) async {
      final tmpDir = Directory.systemTemp.createTempSync('cups_web_drop_');
      addTearDown(() => tmpDir.deleteSync(recursive: true));

      final ctrl = AppController(
        storage: LocalStorageService(overrideDirectory: tmpDir.path),
      );
      await tester.pumpWidget(CupsWebApp(controller: ctrl));
      await tester.pump();
      await tester.tap(find.text('设置'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));

      await tester.tap(find.text('外观与主题'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      await tester.drag(find.byType(ListView).last, const Offset(0, -650));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      final rowRect = tester.getRect(
        find.ancestor(
          of: find.text('色彩风格'),
          matching: find.byType(DecorationListItem),
        ),
      );

      await tester.tap(find.text('色彩风格'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 32));
      expect(find.byType(PopupMenu), findsOneWidget);
      final earlyRect = tester.getRect(find.byType(PopupMenu));
      expect(
        (earlyRect.right - rowRect.right).abs(),
        lessThanOrEqualTo(12.0),
        reason: 'menu should start growing from the row end, not jump later',
      );

      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('柔和'), findsOneWidget);
      final menuRect = tester.getRect(find.byType(PopupMenu));
      expect(
        (menuRect.right - earlyRect.right).abs(),
        lessThanOrEqualTo(1.5),
        reason: 'menu should stay anchored at the row end, not jump left',
      );
      expect(menuRect.left, greaterThan(rowRect.left + 20));

      await tester.tap(find.text('柔和').last);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(ctrl.themeSettings.colorStyle, ColorStyle.soft);
      expect(find.byType(PopupMenu), findsNothing);
    });

    testWidgets('dropdown menu dismisses on outside tap', (tester) async {
      final tmpDir = Directory.systemTemp.createTempSync('cups_web_dropout_');
      addTearDown(() => tmpDir.deleteSync(recursive: true));

      final ctrl = AppController(
        storage: LocalStorageService(overrideDirectory: tmpDir.path),
      );
      await tester.pumpWidget(CupsWebApp(controller: ctrl));
      await tester.pump();
      await tester.tap(find.text('设置'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));

      await tester.tap(find.text('外观与主题'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      await tester.drag(find.byType(ListView).last, const Offset(0, -650));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      await tester.tap(find.text('色彩风格'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.byType(PopupMenu), findsOneWidget);

      await tester.tapAt(const Offset(4, 4));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.byType(PopupMenu), findsNothing);
      expect(ctrl.themeSettings.colorStyle, ColorStyle.vivid);
    });

    testWidgets('FlClash ThemePage and AboutPage open from settings', (
      tester,
    ) async {
      final tmpDir = Directory.systemTemp.createTempSync('cups_web_fltheme_');
      addTearDown(() => tmpDir.deleteSync(recursive: true));

      final ctrl = AppController(
        storage: LocalStorageService(overrideDirectory: tmpDir.path),
      );
      await tester.pumpWidget(CupsWebApp(controller: ctrl));
      await tester.pump();
      await tester.tap(find.text('设置'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));

      await tester.tap(find.text('外观与主题'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.text('主题模式'), findsOneWidget);
      expect(find.text('纯黑模式'), findsOneWidget);

      await tester.tap(find.text('深色'));
      await tester.pump();
      expect(ctrl.themeSettings.themeMode, ThemeMode.dark);

      await tester.drag(find.byType(ListView).last, const Offset(0, -500));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('主题色'), findsOneWidget);
    });

    testWidgets(
      'text fields unfocus on outside tap and keyboard dismiss',
      (tester) async {
        final tmpDir = Directory.systemTemp.createTempSync('cups_web_focus_');
        addTearDown(() => tmpDir.deleteSync(recursive: true));
        addTearDown(tester.view.resetViewInsets);

        final ctrl = AppController(
          storage: LocalStorageService(overrideDirectory: tmpDir.path),
        );
        await tester.pumpWidget(CupsWebApp(controller: ctrl));
        await tester.pump();
        await tester.tap(find.text('设置'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));

        await tester.drag(find.byType(ListView).first, const Offset(0, 1200));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        await tester.tap(find.text('添加服务器').first);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));

        EditableText? focusedEditor() {
          final context = FocusManager.instance.primaryFocus?.context;
          if (context == null) return null;
          return context.findAncestorWidgetOfExactType<EditableText>();
        }

        await tester.tap(find.byType(EditableText).first);
        await tester.pump();
        expect(focusedEditor(), isNotNull);

        // Tapping a non-interactive area inside the sheet drops focus.
        await tester.tap(find.text('使用 X-API-Key'));
        await tester.pump();
        expect(focusedEditor(), isNull);

        // Dismissing the keyboard (system back / down gesture) drops focus.
        await tester.tap(find.byType(EditableText).at(1));
        await tester.pump();
        expect(focusedEditor(), isNotNull);
        tester.view.viewInsets = const FakeViewPadding(bottom: 320);
        await tester.pump();
        tester.view.viewInsets = FakeViewPadding.zero;
        await tester.pump();
        expect(focusedEditor(), isNull);
      },
      variant: TargetPlatformVariant.only(TargetPlatform.android),
    );

    testWidgets('hides haptic feedback setting on desktop platforms', (
      tester,
    ) async {
      final tmpDir = Directory.systemTemp.createTempSync('cups_web_haptic_');
      addTearDown(() => tmpDir.deleteSync(recursive: true));

      final ctrl = AppController(
        storage: LocalStorageService(overrideDirectory: tmpDir.path),
      );
      await tester.pumpWidget(CupsWebApp(controller: ctrl));
      await tester.pump();
      await tester.tap(find.text('设置'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));

      final isDesktop =
          defaultTargetPlatform == TargetPlatform.windows ||
          defaultTargetPlatform == TargetPlatform.macOS ||
          defaultTargetPlatform == TargetPlatform.linux;
      if (isDesktop) {
        await tester.drag(find.byType(ListView).first, const Offset(0, -1200));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        expect(find.text('交互'), findsNothing);
        expect(find.text('触觉反馈'), findsNothing);
      } else {
        expect(find.text('外观与主题'), findsOneWidget);
        expect(find.text('触觉反馈'), findsOneWidget);
        expect(find.text('交互'), findsNothing);
      }
    }, variant: TargetPlatformVariant({TargetPlatform.android, TargetPlatform.windows}));

    testWidgets('test notification sends a system notification', (
      tester,
    ) async {
      final tmpDir = Directory.systemTemp.createTempSync('cups_web_notify_');
      addTearDown(() => tmpDir.deleteSync(recursive: true));

      final calls = <MethodCall>[];
      const channel = MethodChannel('com.cupsweb.cups_web_app/bridge');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call);
        if (call.method == 'getNotificationPermissionStatus') {
          return {
            'granted': true,
            'systemEnabled': true,
            'canRequest': false,
            'supportsChannels': true,
          };
        }
        return null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

      final ctrl = AppController(
        storage: LocalStorageService(overrideDirectory: tmpDir.path),
      );
      await tester.pumpWidget(CupsWebApp(controller: ctrl));
      await tester.pump();
      await tester.tap(find.text('设置'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));

      await tester.drag(find.byType(ListView).first, const Offset(0, -180));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.text('测试通知'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      final sent = calls
          .where((call) => call.method == 'showNotification')
          .toList();
      expect(sent, hasLength(1));
      final args = sent.single.arguments as Map<Object?, Object?>;
      expect(args['title'], 'CUPS Web 测试通知');
      expect(args['id'], 9001);
    });

    testWidgets('log viewer filters and searches entries', (tester) async {
      final tmpDir = Directory.systemTemp.createTempSync('cups_web_logs_');
      addTearDown(() => tmpDir.deleteSync(recursive: true));

      final logger = AppLogger();
      logger.debug('API', 'GET /api/version');
      logger.info('PRINT', '开始打印 report.pdf');
      logger.error('API', '上传失败', error: 'timeout');

      final ctrl = AppController(
        storage: LocalStorageService(overrideDirectory: tmpDir.path),
        logger: logger,
      );
      await tester.pumpWidget(CupsWebApp(controller: ctrl));
      await tester.pump();
      await tester.tap(find.text('设置'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));

      await tester.drag(find.byType(ListView).first, const Offset(0, -1400));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('运行日志'), findsOneWidget);
      await tester.tap(find.text('运行日志'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.text('日志存储'), findsOneWidget);
      expect(find.text('GET /api/version'), findsOneWidget);
      expect(find.text('开始打印 report.pdf'), findsOneWidget);
      expect(find.text('上传失败'), findsOneWidget);

      // The search field must be the only row in its card so its bottom
      // rounded edge is drawn (not cut off as a middle row).
      final inputPosition = tester
          .widget<ItemPositionProvider>(
            find
                .ancestor(
                  of: find.byType(EditableText),
                  matching: find.byType(ItemPositionProvider),
                )
                .first,
          )
          .position;
      expect(inputPosition, ItemPosition.startAndEnd);

      // Filter to errors only.
      await tester.tap(find.byKey(const ValueKey('log-filter-error')));
      await tester.pump();
      expect(find.text('上传失败'), findsOneWidget);
      expect(find.text('GET /api/version'), findsNothing);
      expect(find.text('开始打印 report.pdf'), findsNothing);

      // Multiple levels combine: adding debug shows debug and error entries.
      await tester.tap(find.byKey(const ValueKey('log-filter-debug')));
      await tester.pump();
      expect(find.text('上传失败'), findsOneWidget);
      expect(find.text('GET /api/version'), findsOneWidget);
      expect(find.text('开始打印 report.pdf'), findsNothing);

      // "全部" clears the multi-selection and shows every level again.
      await tester.tap(find.byKey(const ValueKey('log-filter-all')));
      await tester.pump();
      expect(find.text('开始打印 report.pdf'), findsOneWidget);

      await tester.enterText(find.byType(EditableText), '打印');
      await tester.pump();
      expect(find.text('开始打印 report.pdf'), findsOneWidget);
      expect(find.text('GET /api/version'), findsNothing);
      expect(find.text('上传失败'), findsNothing);

      // Clearing the search shows everything again.
      await tester.enterText(find.byType(EditableText), '');
      await tester.pump();
      expect(find.text('GET /api/version'), findsOneWidget);
    });

    testWidgets('jobs record filter hint stays clear of action buttons', (
      tester,
    ) async {
      final tmpDir = Directory.systemTemp.createTempSync('cups_web_jobs_');
      addTearDown(() => tmpDir.deleteSync(recursive: true));

      final ctrl = AppController(
        storage: LocalStorageService(overrideDirectory: tmpDir.path),
      );
      await tester.pumpWidget(CupsWebApp(controller: ctrl));
      await tester.pump();
      await tester.tap(find.text('任务').first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      await tester.tap(find.text('历史').first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));

      final hint = tester.getRect(
        find.textContaining('日期格式 YYYY-MM-DD'),
      );
      final action = tester.getRect(
        find.widgetWithText(AppTonalButton, '应用筛选'),
      );
      expect(
        hint.bottom,
        lessThanOrEqualTo(action.top + 0.5),
        reason: 'filter hint must not sit under the action buttons',
      );
    });

    testWidgets('image preview rotates and reports the new angle', (
      tester,
    ) async {
      final changes = <int>[];
      final png = base64Decode(
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=',
      );
      final ctrl = AppController();
      await tester.pumpWidget(
        PrismApp(
          title: 'preview test',
          theme: ctrl.buildTheme(Brightness.light),
          darkTheme: ctrl.buildTheme(Brightness.dark),
          themeMode: ThemeMode.light,
          supportedLocales: const [Locale('zh', 'CN'), Locale('en', 'US')],
          localizationsDelegates: const [
            AppUiLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
          ],
          builder: (context, child) => ViewScope(
            size: MediaQuery.sizeOf(context),
            isMobile: true,
            child: child!,
          ),
          home: Builder(
            builder: (ctx) => FilledButton(
              onPressed: () {
                showFilePreviewSheet(
                  context: ctx,
                  filename: 'card.png',
                  bytes: png,
                  mimeType: 'image/png',
                  onRotationChanged: changes.add,
                );
              },
              child: const Text('打开预览'),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.tap(find.text('打开预览'));
      await tester.pumpAndSettle();

      expect(find.text('向左旋转'), findsOneWidget);
      expect(find.text('向右旋转'), findsOneWidget);
      await tester.ensureVisible(find.text('向右旋转'));
      await tester.pump();
      await tester.tap(find.text('向右旋转'));
      await tester.pump();
      expect(find.text('预览旋转 90°'), findsOneWidget);
      expect(changes, [90]);
      await tester.ensureVisible(find.text('向左旋转'));
      await tester.pump();
      await tester.tap(find.text('向左旋转'));
      await tester.pump(const Duration(milliseconds: 200));
      expect(changes, [90, 0]);
    });

    testWidgets('PDF preview swipes between rendered pages', (tester) async {
      final png = base64Decode(
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=',
      );
      final mockClient = MockClient((req) async {
        return http.Response.bytes(
          png,
          200,
          headers: {
            'content-type': 'image/png',
            'x-page-count': '3',
          },
        );
      });
      final api = CupsApiClient(
        profile: const ServerProfile(
          id: 'srv',
          name: 'Home',
          baseUrl: 'http://192.168.1.20:8080',
          apiToken: 'cw_TESTTOKEN123456',
        ),
        httpClient: mockClient,
      );
      final ctrl = AppController();
      await tester.pumpWidget(
        PrismApp(
          title: 'preview test',
          theme: ctrl.buildTheme(Brightness.light),
          darkTheme: ctrl.buildTheme(Brightness.dark),
          themeMode: ThemeMode.light,
          supportedLocales: const [Locale('zh', 'CN'), Locale('en', 'US')],
          localizationsDelegates: const [
            AppUiLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
          ],
          builder: (context, child) => ViewScope(
            size: MediaQuery.sizeOf(context),
            isMobile: true,
            child: child!,
          ),
          home: Builder(
            builder: (ctx) => FilledButton(
              onPressed: () {
                showFilePreviewSheet(
                  context: ctx,
                  filename: 'doc.pdf',
                  bytes: Uint8List.fromList([1, 2, 3]),
                  mimeType: 'application/pdf',
                  apiClient: api,
                );
              },
              child: const Text('打开 PDF'),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.tap(find.text('打开 PDF'));
      await tester.pumpAndSettle();

      expect(find.byType(PageView), findsOneWidget);
      expect(find.text('1 / 3'), findsOneWidget);
      await tester.drag(find.byType(PageView), const Offset(-500, 0));
      await tester.pumpAndSettle();
      expect(find.text('2 / 3'), findsOneWidget);
      expect(find.text('左右滑动切页'), findsOneWidget);
    });

    testWidgets(
      'AppContentView omits section gap above the leading section header',
      (tester) async {
        final ctrl = AppController();
        await tester.pumpWidget(
          PrismApp(
            title: 'section gap test',
            theme: ctrl.buildTheme(Brightness.light),
            darkTheme: ctrl.buildTheme(Brightness.dark),
            themeMode: ThemeMode.light,
            supportedLocales: const [Locale('zh', 'CN'), Locale('en', 'US')],
            localizationsDelegates: const [
              AppUiLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
            ],
            builder: (context, child) => ViewScope(
              size: MediaQuery.sizeOf(context),
              isMobile: false,
              child: child!,
            ),
            home: AppPageScaffold(
              title: '打印',
              body: AppContentView(
                children: [
                  generateSection(
                    title: '打印机',
                    items: const [DecorationListItem(title: Text('EPSON'))],
                  ),
                  generateSection(
                    title: '待打印',
                    items: const [DecorationListItem(title: Text('暂无文件'))],
                  ),
                ],
              ),
            ),
          ),
        );
        await tester.pump();

        final firstHeader = tester.widget<HeaderWithActions>(
          find
              .descendant(
                of: find.byType(ListHeader).first,
                matching: find.byType(HeaderWithActions),
              )
              .first,
        );
        final secondHeader = tester.widget<HeaderWithActions>(
          find
              .descendant(
                of: find.byType(ListHeader).last,
                matching: find.byType(HeaderWithActions),
              )
              .first,
        );
        expect(firstHeader.padding.resolve(TextDirection.ltr).top, 0);
        expect(
          secondHeader.padding.resolve(TextDirection.ltr).top,
          greaterThan(0),
        );
      },
    );

    testWidgets(
      'queued print item opens native PopupAnchor menu without wide-then-shrink jump',
      (tester) async {
        final tmpDir = Directory.systemTemp.createTempSync('cups_web_qmenu_');
        addTearDown(() => tmpDir.deleteSync(recursive: true));

        final samplePdf = File('${tmpDir.path}/contract.pdf')
          ..writeAsBytesSync([0x25, 0x50, 0x44, 0x46]);
        final ctrl = AppController(
          storage: LocalStorageService(overrideDirectory: tmpDir.path),
        );
        ctrl.addNativeFilesToQueue([
          NativeFileInfo(
            path: samplePdf.path,
            filename: 'contract.pdf',
            mimeType: 'application/pdf',
            sizeBytes: 4,
            source: 'picker',
          ),
        ]);

        await tester.pumpWidget(CupsWebApp(controller: ctrl));
        await tester.pump();

        expect(find.text('contract.pdf'), findsOneWidget);
        final rowFinder = find.ancestor(
          of: find.text('contract.pdf'),
          matching: find.byType(DecorationListItem),
        );
        final rowRect = tester.getRect(rowFinder);
        expect(
          find.descendant(of: rowFinder, matching: find.byType(PopupAnchor)),
          findsOneWidget,
        );

        await tester.tap(find.text('contract.pdf'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 32));
        expect(find.byType(PopupMenu), findsOneWidget);
        final earlyRect = tester.getRect(find.byType(PopupMenu));

        await tester.pump(const Duration(milliseconds: 500));
        final settledRect = tester.getRect(find.byType(PopupMenu));

        expect(
          earlyRect.width,
          lessThanOrEqualTo(settledRect.width + 1.0),
          reason: 'menu must not start wider than its settled width and shrink',
        );
        expect(
          settledRect.width,
          lessThan(rowRect.width * 0.7),
          reason: 'menu stays compact instead of spanning the whole row',
        );
        expect(find.text('立即打印'), findsOneWidget);
        expect(find.text('移出队列'), findsOneWidget);

        await tester.tap(find.text('移出队列'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 600));
        expect(ctrl.queue, isEmpty);
        expect(find.byType(PopupMenu), findsNothing);
      },
    );

    testWidgets('print confirmation dialog honors the print confirm setting', (
      tester,
    ) async {
      final tmpDir = Directory.systemTemp.createTempSync('cups_web_pconfirm_');
      addTearDown(() => tmpDir.deleteSync(recursive: true));

      final samplePdf = File('${tmpDir.path}/contract.pdf')
        ..writeAsBytesSync([0x25, 0x50, 0x44, 0x46]);
      final ctrl = AppController(
        storage: LocalStorageService(overrideDirectory: tmpDir.path),
      );
      ctrl.addNativeFilesToQueue([
        NativeFileInfo(
          path: samplePdf.path,
          filename: 'contract.pdf',
          mimeType: 'application/pdf',
          sizeBytes: 4,
          source: 'picker',
        ),
      ]);

      await tester.pumpWidget(CupsWebApp(controller: ctrl));
      await tester.pump();

      Future<void> tapPrintNow() async {
        await tester.tap(find.text('contract.pdf'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
        await tester.tap(find.text('立即打印'));
        await tester.pump();
        // The menu runs its exit animation before invoking the item callback.
        await tester.pump(const Duration(milliseconds: 600));
        await tester.pump(const Duration(milliseconds: 600));
      }

      // On by default: the job must not be submitted until confirmed.
      await tapPrintNow();
      expect(find.text('确认打印'), findsOneWidget);
      expect(find.text('取消'), findsOneWidget);

      await tester.tap(find.text('取消'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('确认打印'), findsNothing);
      expect(ctrl.queue, hasLength(1));

      // Turned off: no dialog at all.
      // Set directly: updateTheme persists via real async IO, which FakeAsync
      // cannot drive to completion.
      ctrl.themeSettings = ctrl.themeSettings.copyWith(confirmBeforePrint: false);
      await tester.pump();
      await tapPrintNow();
      expect(find.text('确认打印'), findsNothing);
    });

    testWidgets(
      'desktop side sheet shows only close action without redundant back button',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final tmpDir = Directory.systemTemp.createTempSync('cups_web_side_');
        addTearDown(() => tmpDir.deleteSync(recursive: true));

        final ctrl = AppController(
          storage: LocalStorageService(overrideDirectory: tmpDir.path),
        );
        await tester.pumpWidget(CupsWebApp(controller: ctrl));
        await tester.pump();

        // Open About side sheet from Settings on desktop layout.
        await tester.tap(find.text('设置').first);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));

        await tester.drag(find.byType(ListView).first, const Offset(0, -1400));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));

        await tester.tap(find.text('CUPS Web'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));

        expect(find.text('App 仓库'), findsOneWidget);
        expect(find.byTooltip('关闭'), findsOneWidget);
        expect(find.byTooltip('返回'), findsNothing);
        expect(find.byTooltip('Back'), findsNothing);

        await tester.tap(find.byTooltip('关闭'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));
        expect(find.text('App 仓库'), findsNothing);
      },
    );

    testWidgets('scan device selection opens a sheet, never a dropdown', (
      tester,
    ) async {
      final tmpDir = Directory.systemTemp.createTempSync('cups_web_scan_');
      addTearDown(() => tmpDir.deleteSync(recursive: true));

      final ctrl = AppController(
        storage: LocalStorageService(overrideDirectory: tmpDir.path),
      );
      ctrl.scanDevices = const [
        ScanDevice(name: 'airscan:e0:HP', vendor: 'HP', model: 'LaserJet M1136'),
        ScanDevice(name: 'escl:http://192.168.1.9', vendor: 'Canon', model: 'MF232'),
      ];
      await tester.pumpWidget(CupsWebApp(controller: ctrl));
      await tester.pump();

      await tester.tap(find.text('扫描').first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));

      await tester.tap(find.text('选择扫描仪'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.byType(PopupMenu), findsNothing);
      expect(find.text('选择扫描仪'), findsWidgets);
      expect(find.text('HP LaserJet M1136'), findsOneWidget);
      expect(find.text('Canon MF232'), findsOneWidget);

      await tester.tap(find.byTooltip('关闭'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.text('Canon MF232'), findsNothing);
    });

    testWidgets(
      'mobile bottom sheet hides close button and relies on swipe dismissal',
      variant: TargetPlatformVariant.only(TargetPlatform.android),
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final tmpDir = Directory.systemTemp.createTempSync('cups_web_mobile_sheet_');
        addTearDown(() => tmpDir.deleteSync(recursive: true));

        final ctrl = AppController(
          storage: LocalStorageService(overrideDirectory: tmpDir.path),
        );
        await tester.pumpWidget(CupsWebApp(controller: ctrl));
        await tester.pump();

        // Switch to Settings and open Add Server bottom sheet on mobile.
        await tester.tap(find.text('设置').first);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));

        await tester.tap(find.byTooltip('添加服务器'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 450));

        expect(find.text('添加服务器'), findsWidgets);
        expect(find.byTooltip('关闭'), findsNothing);
      },
    );

    testWidgets(
      'floating mobile dock updates glyph fill state on tab change',
      variant: TargetPlatformVariant.only(TargetPlatform.android),
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final tmpDir = Directory.systemTemp.createTempSync('cups_web_dock_fill_');
        addTearDown(() => tmpDir.deleteSync(recursive: true));

        final ctrl = AppController(
          storage: LocalStorageService(overrideDirectory: tmpDir.path),
        );
        await tester.pumpWidget(CupsWebApp(controller: ctrl));
        await tester.pump();

        NavigationDock dock() =>
            tester.widget<NavigationDock>(find.byType(NavigationDock));

        bool hasBody(Glyph g) =>
            g.shapes.any((s) => s.role == GlyphRole.body);

        // Initially tab 0 (打印) is filled and others are outlined.
        expect(hasBody(dock().destinations[0].glyph), isTrue);
        expect(hasBody(dock().destinations[1].glyph), isFalse);
        expect(hasBody(dock().destinations[2].glyph), isFalse);
        expect(hasBody(dock().destinations[3].glyph), isFalse);

        // Switch to 设置 tab.
        await tester.tap(find.text('设置').first);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));

        expect(hasBody(dock().destinations[0].glyph), isFalse);
        expect(hasBody(dock().destinations.last.glyph), isTrue);
      },
    );
  });

  group('SupportedPrintFiles upstream alignment', () {
    test('accepts upstream-supported printable formats and rejects unknown ones', () {
      for (final name in const [
        'invoice.pdf',
        'receipt.OFD',
        'report.doc',
        'report.docx',
        'sheet.xls',
        'sheet.xlsx',
        'deck.ppt',
        'deck.pptx',
        'photo.jpg',
        'photo.JPEG',
        'scan.png',
        'anim.gif',
        'pic.webp',
        'pic.heic',
        'notes.txt',
        'readme.md',
        'page.html',
      ]) {
        expect(
          SupportedPrintFiles.isPrintable(filename: name),
          isTrue,
          reason: '$name should be accepted',
        );
      }

      for (final name in const [
        'archive.zip',
        'installer.apk',
        'movie.mp4',
        'music.mp3',
        'program.exe',
        'raw.bin',
        'database.sqlite',
      ]) {
        expect(
          SupportedPrintFiles.isPrintable(filename: name),
          isFalse,
          reason: '$name should be rejected',
        );
      }

      // Extensionless files fall back to MIME type.
      expect(
        SupportedPrintFiles.isPrintable(
          filename: 'document',
          mimeType: 'application/pdf',
        ),
        isTrue,
      );
      expect(
        SupportedPrintFiles.isPrintable(
          filename: 'blob',
          mimeType: 'application/octet-stream',
        ),
        isFalse,
      );
    });

    test('AppController filters unsupported files before adding to queue', () {
      final tmpDir = Directory.systemTemp.createTempSync('cups_web_filter_');
      addTearDown(() => tmpDir.deleteSync(recursive: true));

      final ctrl = AppController(
        storage: LocalStorageService(overrideDirectory: tmpDir.path),
      );
      final banners = <String>[];
      ctrl.onBanner = (msg, _) => banners.add(msg);

      ctrl.addNativeFilesToQueue(const [
        NativeFileInfo(path: '/tmp/a.pdf', filename: 'a.pdf'),
        NativeFileInfo(path: '/tmp/b.apk', filename: 'b.apk'),
      ], notifyBanner: true);

      expect(ctrl.queue, hasLength(1));
      expect(ctrl.queue.single.filename, 'a.pdf');
      expect(banners.last, contains('b.apk'));

      ctrl.addNativeFilesToQueue(const [
        NativeFileInfo(path: '/tmp/c.zip', filename: 'c.zip'),
      ], notifyBanner: true);

      expect(ctrl.queue, hasLength(1));
      expect(banners.last, contains('不支持的文件格式'));
    });
  });

  group('AppUpdateService GitHub Release check', () {
    test('compareSemVer handles v-prefix, build metadata and prereleases', () {
      expect(compareSemVer('v0.6.4', 'v0.6.3'), greaterThan(0));
      expect(compareSemVer('v0.6.3', '0.6.3+14'), 0);
      expect(compareSemVer('v0.6.3', 'v0.7.0'), lessThan(0));
      expect(compareSemVer('v1.0.0', 'v1.0.0-rc.1'), greaterThan(0));
      expect(compareSemVer('v1.0.0-beta.2', 'v1.0.0-beta.1'), greaterThan(0));
    });

    test('detects newer and up-to-date GitHub releases', () async {
      final newerClient = MockClient((req) async {
        expect(req.url.toString(), appLatestReleaseApiUrl);
        return http.Response(
          jsonEncode({
            'tag_name': 'v0.7.0',
            'name': 'v0.7.0',
            'html_url': 'https://github.com/wmy2981/cups-web-app/releases/tag/v0.7.0',
            'body': '新增自动更新检测',
            'published_at': '2026-12-28T08:00:00Z',
          }),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      });

      final newer = await AppUpdateService.checkLatestRelease(
        httpClient: newerClient,
        currentVersion: 'v0.6.3',
      );
      expect(newer.hasUpdate, isTrue);
      expect(newer.latestVersion, 'v0.7.0');
      expect(newer.releaseNotes, '新增自动更新检测');

      final sameClient = MockClient(
        (_) async => http.Response(
          jsonEncode({
            'tag_name': 'v0.6.3',
            'html_url': 'https://github.com/wmy2981/cups-web-app/releases/tag/v0.6.3',
          }),
          200,
        ),
      );
      final same = await AppUpdateService.checkLatestRelease(
        httpClient: sameClient,
        currentVersion: 'v0.6.3',
      );
      expect(same.hasUpdate, isFalse);
    });
  });
}
