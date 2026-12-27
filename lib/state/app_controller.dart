import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:prism_ui/prism_ui.dart';

import '../models/cups_models.dart';
import '../models/server_profile.dart';
import '../services/app_logger.dart';
import '../services/app_update_service.dart';
import '../services/cups_api_client.dart';
import '../services/haptics.dart';
import '../services/local_storage.dart';
import '../services/native_bridge.dart';
import '../services/supported_files.dart';

typedef BannerCallback = void Function(String message, BannerLevel level);

class _TrackedPrintJob {
  _TrackedPrintJob({
    required this.key,
    required this.rawJobId,
    required this.title,
    required this.printerName,
    required this.startedAt,
    this.seenInCups = false,
  });

  final String key;
  final String rawJobId;
  final String title;
  final String printerName;
  final DateTime startedAt;
  bool seenInCups;
}

class AppController extends ChangeNotifier {
  AppController({
    LocalStorageService? storage,
    CupsApiClient Function(ServerProfile)? clientFactory,
    Future<AppUpdateInfo> Function()? appUpdateChecker,
    AppLogger? logger,
  }) : _storage = storage ?? LocalStorageService(),
       _logger = logger ?? AppLogger.instance,
       _appUpdateChecker = appUpdateChecker {
    _clientFactory =
        clientFactory ??
        ((p) => CupsApiClient(profile: p, logger: _logger));
  }

  final LocalStorageService _storage;
  final AppLogger _logger;
  late final CupsApiClient Function(ServerProfile) _clientFactory;
  final Future<AppUpdateInfo> Function()? _appUpdateChecker;

  AppLogger get logger => _logger;

  StreamSubscription<List<NativeFileInfo>>? _shareSub;
  StreamSubscription<String>? _shortcutSub;

  BannerCallback? onBanner;
  ValueChanged<String>? onShortcutAction;

  bool initialized = false;
  bool loading = false;

  // Theme, Notifications & Native Bridge state
  ThemeSettings themeSettings = const ThemeSettings();
  NotificationSettings notificationSettings = const NotificationSettings();
  NotificationPermissionStatus notificationPermission =
      const NotificationPermissionStatus();
  Color? systemDynamicSeedColor;
  DeviceBridgeInfo bridgeInfo = const DeviceBridgeInfo();

  // Print job completion monitor
  final Map<String, _TrackedPrintJob> _trackedJobs = {};
  final Set<String> _notifiedJobKeys = {};
  final Set<String> _userCanceledJobKeys = {};
  Timer? _jobMonitorTimer;
  bool _jobPollInFlight = false;
  int _notificationIdCounter = 2000;

  // Multi-server & Auth state
  List<ServerProfile> servers = [];
  String activeServerId = '';
  UserProfile? currentUser;
  String serverVersion = '';
  PublicSettings publicSettings = const PublicSettings();
  AuthConfig authConfig = const AuthConfig();
  String? connectionError;
  bool _hasLocalPrintSettings = false;

  // Printers & Print Settings
  List<Printer> printers = [];
  PrinterInfo? selectedPrinterInfo;
  PrinterOptions? selectedPrinterOptions;
  List<PrintPreset> presets = [];
  PrintPreset? defaultPreset;
  PrintSettings printSettings = const PrintSettings();

  // Local Print Candidate Queue (populated by Share Sheet, Open-With, Picker, Camera, Scan, Compose)
  List<QueuedFileItem> queue = [];
  bool isPrintingQueue = false;
  bool mergeQueuePhotos = false;

  // Jobs, History, Scheduled
  List<CupsJob> cupsJobs = [];
  List<PrintRecord> printRecords = [];
  List<ScheduledPrint> scheduledPrints = [];
  BingWallpaper? bingWallpaper;

  // Scan
  List<ScanDevice> scanDevices = [];
  Map<String, ScanOption> scanOptions = {};
  ScanProbeResult? scanProbe;
  ScanJobStatus? activeScanJob;
  List<ScanRecord> scanRecords = [];
  bool scanUnsupported = false;

  // Admin
  VersionCheckResult? versionCheck;
  List<AdminUser> adminUsers = [];
  AdminSettings? adminSettings;
  DriversOverview? driversOverview;
  FnosQueuesResponse? fnosQueues;
  List<DetectedPrinter> detectedPrinters = [];
  FontListResponse? fontList;
  List<CatalogFont> fontCatalog = [];
  DocumentComponentStatus? documentComponent;
  List<ApiKeyEntry> apiKeys = [];

  // App release update check (GitHub Releases)
  AppUpdateInfo? appUpdateInfo;
  bool checkingAppUpdate = false;
  String? appUpdateError;

  int _idCounter = 0;

  ServerProfile? get activeServer {
    if (servers.isEmpty) return null;
    for (final s in servers) {
      if (s.id == activeServerId) return s;
    }
    return servers.first;
  }

  CupsApiClient? get api {
    final s = activeServer;
    if (s == null || s.normalizedBaseUrl.isEmpty) return null;
    return _clientFactory(s);
  }

  bool get isConnected => currentUser != null && activeServer != null;
  bool get isAdmin => currentUser?.isAdmin ?? (activeServer?.isAdmin ?? false);
  bool get isGuest {
    final user = currentUser;
    if (user == null) return false;
    return user.role == 'guest' || user.username.toLowerCase() == 'guest';
  }

  final Map<Brightness, ({Object key, ThemeData theme})> _themeCache = {};

  Color get effectiveSeedColor {
    if (themeSettings.useDynamicColor && systemDynamicSeedColor != null) {
      return systemDynamicSeedColor!;
    }
    return themeSettings.seedColor;
  }

  ColorScheme buildColorScheme(
    Brightness brightness, {
    bool? pureBlackOverride,
    Color? seedOverride,
    ColorStyle? styleOverride,
  }) {
    var scheme = ColorScheme.fromSeed(
      seedColor: seedOverride ?? effectiveSeedColor,
      brightness: brightness,
      style: styleOverride ?? themeSettings.colorStyle,
    );
    final pureBlack = pureBlackOverride ?? themeSettings.pureBlackDark;
    if (brightness == Brightness.dark && pureBlack) {
      scheme = scheme.toPureBlack(true);
    }
    return scheme;
  }

  ThemeData buildTheme(Brightness brightness) {
    final key = (
      effectiveSeedColor.toARGB32(),
      themeSettings.colorStyle,
      brightness == Brightness.dark && themeSettings.pureBlackDark,
    );
    final cached = _themeCache[brightness];
    if (cached != null && cached.key == key) {
      return cached.theme;
    }
    final theme = ThemeData(colorScheme: buildColorScheme(brightness));
    _themeCache[brightness] = (key: key, theme: theme);
    return theme;
  }

  int get pendingQueueCount =>
      queue.where((e) => e.status == QueuedItemStatus.pending).length;

  Future<void> init() async {
    if (initialized) return;
    final persisted = await _storage.load();
    servers = List.of(persisted.servers);
    activeServerId = persisted.activeServerId;
    if (activeServerId.isEmpty && servers.isNotEmpty) {
      activeServerId = servers.first.id;
    }
    themeSettings = persisted.theme;
    notificationSettings = persisted.notifications;
    AppHaptics.enabled = themeSettings.hapticEnabled;
    if (persisted.lastPrintSettings != null) {
      _hasLocalPrintSettings = true;
      printSettings = PrintSettings.fromPresetJson(
        persisted.lastPrintSettings!,
      );
    }
    queue = persisted.queue
        .where((item) => item.path.isNotEmpty && File(item.path).existsSync())
        .toList();

    bridgeInfo = await NativeBridge.instance.getDeviceBridgeInfo();
    systemDynamicSeedColor = await NativeBridge.instance.getDynamicSeedColor();
    notificationPermission = await NativeBridge.instance
        .getNotificationPermissionStatus();

    // Receive cold-start shared files
    final initialShared = await NativeBridge.instance.getInitialSharedFiles();
    if (initialShared.isNotEmpty) {
      addNativeFilesToQueue(initialShared, notifyBanner: true);
    }
    _shareSub = NativeBridge.instance.sharedFilesStream.listen((files) {
      if (files.isNotEmpty) {
        addNativeFilesToQueue(files, notifyBanner: true);
      }
    });

    // App Shortcuts
    final initialShortcut = await NativeBridge.instance
        .getInitialShortcutAction();
    if (initialShortcut != null && initialShortcut.isNotEmpty) {
      Future.microtask(() => onShortcutAction?.call(initialShortcut));
    }
    _shortcutSub = NativeBridge.instance.shortcutActionsStream.listen((action) {
      onShortcutAction?.call(action);
    });

    initialized = true;
    _logger.info(
      'APP',
      '初始化完成：服务器 ${servers.length} 个'
      '${activeServer != null ? '，当前 ${activeServer!.name}' : ''}',
    );
    notifyListeners();

    if (activeServer != null) {
      await refreshServerOverview(silent: true);
    }
  }

  @override
  void dispose() {
    _jobMonitorTimer?.cancel();
    _shareSub?.cancel();
    _shortcutSub?.cancel();
    super.dispose();
  }

  Future<void> _persist() async {
    await _storage.save(
      PersistedAppState(
        servers: servers,
        activeServerId: activeServerId,
        theme: themeSettings,
        notifications: notificationSettings,
        queue: queue,
        lastPrintSettings: printSettings.toPresetJson(includeWatermark: false),
      ),
    );
  }

  void _banner(String text, [BannerLevel level = BannerLevel.info]) {
    onBanner?.call(text, level);
  }

  // ── Theme & Haptics ──────────────────────────────────────────────────────

  Future<void> updateTheme(ThemeSettings next) async {
    themeSettings = next;
    AppHaptics.enabled = next.hapticEnabled;
    _logger.debug(
      'UI',
      '更新主题：${next.themeMode.name} / ${next.liquidGlass.name} / '
          '${next.colorStyle.name}',
    );
    notifyListeners();
    await _persist();
  }

  Future<void> refreshDynamicSeedColor() async {
    systemDynamicSeedColor = await NativeBridge.instance.getDynamicSeedColor();
    notifyListeners();
  }

  // ── Notifications & Job Completion Monitor ───────────────────────────────

  Future<void> updateNotificationSettings(NotificationSettings next) async {
    notificationSettings = next;
    _logger.debug('NOTIFY', '更新通知设置：任务通知=${next.enabled}');
    notifyListeners();
    await _persist();
  }

  Future<void> refreshNotificationPermission() async {
    notificationPermission = await NativeBridge.instance
        .getNotificationPermissionStatus();
    notifyListeners();
  }

  Future<bool> requestNotificationPermission() async {
    final granted = await NativeBridge.instance.requestNotificationPermission();
    await refreshNotificationPermission();
    return granted || notificationPermission.granted;
  }

  Future<void> dispatchNotification({
    required NotificationCategory category,
    required String title,
    required String body,
    int? id,
  }) async {
    if (!notificationSettings.isCategoryEnabled(category)) {
      _logger.debug('NOTIFY', '跳过通知「$title」：${category.label} 未开启');
      return;
    }
    final notifId = id ?? ++_notificationIdCounter;
    await NativeBridge.instance.showNotification(
      id: notifId,
      title: title,
      body: body,
      category: category,
    );
    _logger.info('NOTIFY', '发送通知 [${category.label}] $title：$body');
  }

  /// Sends a test system notification regardless of the task toggles, so the
  /// user can verify that system notifications are delivered.
  Future<bool> sendTestNotification() async {
    await refreshNotificationPermission();
    if (!notificationPermission.granted) {
      _logger.warn('NOTIFY', '测试通知未发送：系统通知未开启');
      return false;
    }
    await NativeBridge.instance.showNotification(
      id: 9001,
      title: 'CUPS Web 测试通知',
      body: '系统通知工作正常，打印与扫描任务会像这样提醒你。',
      category: NotificationCategory.printCompleted,
    );
    _logger.info('NOTIFY', '已发送测试通知');
    return true;
  }

  static String _normalizeJobKey(String rawJobId) {
    final trimmed = rawJobId.trim();
    if (trimmed.isEmpty) return '';
    final match = RegExp(r'(\d+)$').firstMatch(trimmed);
    return match != null ? match.group(1)! : trimmed;
  }

  void trackSubmittedJob({
    required String jobId,
    required String filename,
    String printerName = '',
  }) {
    final key = _normalizeJobKey(jobId);
    if (key.isEmpty || _notifiedJobKeys.contains(key)) return;
    _trackedJobs[key] = _TrackedPrintJob(
      key: key,
      rawJobId: jobId,
      title: filename.isEmpty ? '打印任务 #$key' : filename,
      printerName: printerName,
      startedAt: DateTime.now(),
    );
    _ensureJobMonitorRunning();
  }

  void _syncActiveJobsToMonitor(List<CupsJob> activeJobs) {
    for (final job in activeJobs) {
      final key = job.id.toString();
      // IPP active job states: 3=pending, 4=pending-held, 5=processing, 6=stopped
      if (job.state >= 3 && job.state <= 6 && !_notifiedJobKeys.contains(key)) {
        final existing = _trackedJobs[key];
        if (existing != null) {
          existing.seenInCups = true;
        } else {
          _trackedJobs[key] = _TrackedPrintJob(
            key: key,
            rawJobId: key,
            title: job.name.isNotEmpty ? job.name : '打印任务 #$key',
            printerName: job.printerName,
            startedAt: DateTime.now(),
            seenInCups: true,
          );
        }
      }
    }
    if (_trackedJobs.isNotEmpty) {
      _ensureJobMonitorRunning();
    }
  }

  void _ensureJobMonitorRunning() {
    if (_jobMonitorTimer != null || _trackedJobs.isEmpty) return;
    _jobMonitorTimer = Timer.periodic(
      const Duration(seconds: 4),
      (_) => _pollTrackedJobs(),
    );
  }

  void _stopJobMonitorIfIdle() {
    if (_trackedJobs.isEmpty) {
      _jobMonitorTimer?.cancel();
      _jobMonitorTimer = null;
    }
  }

  Future<void> _pollTrackedJobs() async {
    if (_jobPollInFlight || _trackedJobs.isEmpty) {
      _stopJobMonitorIfIdle();
      return;
    }
    final client = api;
    if (client == null) {
      _trackedJobs.clear();
      _stopJobMonitorIfIdle();
      return;
    }
    _jobPollInFlight = true;
    try {
      final active = await client.listCupsJobs();
      cupsJobs = active;
      final activeByKey = <String, CupsJob>{
        for (final j in active) j.id.toString(): j,
      };
      final now = DateTime.now();
      final missing = <_TrackedPrintJob>[];

      for (final entry in _trackedJobs.entries.toList()) {
        final key = entry.key;
        final tracked = entry.value;
        final live = activeByKey[key];

        if (live != null) {
          tracked.seenInCups = true;
          if (live.state == 9) {
            _trackedJobs.remove(key);
            if (_notifiedJobKeys.add(key)) {
              await _notifyJobFinished(tracked, completed: true);
            }
          } else if (live.state == 8) {
            _trackedJobs.remove(key);
            if (_notifiedJobKeys.add(key)) {
              final reason = live.stateReasons.isNotEmpty
                  ? live.stateReasons.join(', ')
                  : live.stateText;
              await _notifyJobFinished(
                tracked,
                completed: false,
                detail: reason.isNotEmpty ? '打印异常：$reason' : '打印中止',
              );
            }
          } else if (live.state == 7) {
            _trackedJobs.remove(key);
            if (!_userCanceledJobKeys.remove(key) && _notifiedJobKeys.add(key)) {
              await _notifyJobFinished(
                tracked,
                completed: false,
                detail: '任务已取消',
              );
            }
          } else if (now.difference(tracked.startedAt) >
              const Duration(minutes: 15)) {
            _trackedJobs.remove(key);
          }
        } else {
          // Wait at least 5s after submission if never observed in active queue
          // before treating disappearance as completion.
          if (tracked.seenInCups ||
              now.difference(tracked.startedAt) >= const Duration(seconds: 5)) {
            missing.add(tracked);
            _trackedJobs.remove(key);
          }
        }
      }

      if (missing.isNotEmpty) {
        List<PrintRecord> recentRecords = const [];
        try {
          recentRecords = await client.listPrintRecords();
        } catch (_) {}

        for (final tracked in missing) {
          if (_userCanceledJobKeys.remove(tracked.key)) continue;
          if (!_notifiedJobKeys.add(tracked.key)) continue;

          PrintRecord? matched;
          for (final rec in recentRecords) {
            if (_normalizeJobKey(rec.jobId) == tracked.key) {
              matched = rec;
              break;
            }
          }
          final status = matched?.status.toLowerCase() ?? '';
          if (status.contains('fail') ||
              status.contains('error') ||
              status.contains('abort')) {
            await _notifyJobFinished(
              tracked,
              completed: false,
              detail: '打印失败',
            );
          } else if (status.contains('cancel')) {
            await _notifyJobFinished(
              tracked,
              completed: false,
              detail: '任务已取消',
            );
          } else {
            await _notifyJobFinished(tracked, completed: true);
          }
        }
      }

      notifyListeners();
    } catch (_) {
      // Transient poll failure: retry on next tick.
    } finally {
      client.close();
      _jobPollInFlight = false;
      _stopJobMonitorIfIdle();
    }
  }

  Future<void> _notifyJobFinished(
    _TrackedPrintJob job, {
    required bool completed,
    String? detail,
  }) async {
    final printerSuffix = job.printerName.isNotEmpty
        ? ' · ${job.printerName}'
        : '';
    if (completed) {
      await dispatchNotification(
        category: NotificationCategory.printCompleted,
        title: '打印完成',
        body: '${job.title}$printerSuffix',
      );
    } else {
      await dispatchNotification(
        category: NotificationCategory.printFailed,
        title: detail ?? '打印异常',
        body: '${job.title}$printerSuffix',
      );
    }
  }

  // ── Server Management ────────────────────────────────────────────────────

  Future<({UserProfile user, String version, PublicSettings publicSettings})>
  testServerProfile(ServerProfile profile) async {
    final client = _clientFactory(profile);
    try {
      final version = await client.getVersion();
      final pub = await client.getPublicSettings();
      final user = await client.getMe();
      _logger.info(
        'SERVER',
        '测试连接成功：${profile.normalizedBaseUrl}'
            '（${user.username} · $version）',
      );
      return (user: user, version: version, publicSettings: pub);
    } finally {
      client.close();
    }
  }

  Future<void> upsertServer(
    ServerProfile profile, {
    bool activate = true,
  }) async {
    final idx = servers.indexWhere((s) => s.id == profile.id);
    if (idx >= 0) {
      servers[idx] = profile;
    } else {
      servers = [...servers, profile];
    }
    if (activate || activeServerId.isEmpty) {
      activeServerId = profile.id;
    }
    _logger.info(
      'SERVER',
      '保存服务器「${profile.name}」：${profile.normalizedBaseUrl}',
    );
    notifyListeners();
    await _persist();
    if (activate) {
      await refreshServerOverview();
    }
  }

  Future<void> removeServer(String id) async {
    final removedName = servers
        .where((s) => s.id == id)
        .map((s) => s.name)
        .firstOrNull;
    servers = servers.where((s) => s.id != id).toList();
    if (activeServerId == id) {
      activeServerId = servers.isNotEmpty ? servers.first.id : '';
      currentUser = null;
      printers = [];
      selectedPrinterInfo = null;
      selectedPrinterOptions = null;
    }
    _logger.info('SERVER', '删除服务器：${removedName ?? id}');
    notifyListeners();
    await _persist();
    if (activeServer != null) {
      await refreshServerOverview(silent: true);
    }
  }

  Future<void> selectServer(String id) async {
    if (activeServerId == id) return;
    final nextName = servers
        .where((s) => s.id == id)
        .map((s) => s.name)
        .firstOrNull;
    activeServerId = id;
    currentUser = null;
    printers = [];
    selectedPrinterInfo = null;
    selectedPrinterOptions = null;
    presets = [];
    cupsJobs = [];
    _trackedJobs.clear();
    _stopJobMonitorIfIdle();
    printRecords = [];
    scheduledPrints = [];
    scanDevices = [];
    scanRecords = [];
    scanUnsupported = false;
    connectionError = null;
    _logger.info('SERVER', '切换服务器：${nextName ?? id}');
    notifyListeners();
    await _persist();
    await refreshServerOverview();
  }

  Future<AppUpdateInfo?> checkAppUpdate({bool silent = false}) async {
    if (checkingAppUpdate) return appUpdateInfo;
    checkingAppUpdate = true;
    if (!silent) appUpdateError = null;
    notifyListeners();
    try {
      final info = await (_appUpdateChecker != null
          ? _appUpdateChecker()
          : AppUpdateService.checkLatestRelease(logger: _logger));
      appUpdateInfo = info;
      appUpdateError = null;
      return info;
    } catch (e) {
      final msg = e.toString();
      _logger.warn('UPDATE', '应用更新检测失败：$msg');
      if (!silent) appUpdateError = msg;
      return null;
    } finally {
      checkingAppUpdate = false;
      notifyListeners();
    }
  }

  Future<void> refreshServerOverview({bool silent = false}) async {
    final client = api;
    final profile = activeServer;
    if (client == null || profile == null) return;
    loading = true;
    connectionError = null;
    notifyListeners();
    try {
      final results = await Future.wait<dynamic>([
        client.getVersion().catchError((_) => ''),
        client.getPublicSettings().catchError((_) => const PublicSettings()),
        client.getAuthConfig().catchError((_) => const AuthConfig()),
        client.getMe(),
      ]);
      serverVersion = results[0] as String;
      publicSettings = results[1] as PublicSettings;
      authConfig = results[2] as AuthConfig;
      currentUser = results[3] as UserProfile;

      final updatedProfile = profile.copyWith(
        lastUsername: currentUser!.username,
        lastRole: currentUser!.role,
        lastVersion: serverVersion,
      );
      final idx = servers.indexWhere((s) => s.id == profile.id);
      if (idx >= 0) {
        servers[idx] = updatedProfile;
      }

      // Fetch printers, presets, default preset, active jobs in parallel
      final secondary = await Future.wait<dynamic>([
        client.listPrinters().catchError((_) => <Printer>[]),
        client.listPrintPresets().catchError((_) => <PrintPreset>[]),
        client.getDefaultPrintPreset().catchError((_) => null),
        client.listCupsJobs().catchError((_) => <CupsJob>[]),
      ]);
      printers = secondary[0] as List<Printer>;
      presets = secondary[1] as List<PrintPreset>;
      defaultPreset = secondary[2] as PrintPreset?;
      cupsJobs = secondary[3] as List<CupsJob>;
      _syncActiveJobsToMonitor(cupsJobs);

      if (!_hasLocalPrintSettings && defaultPreset != null) {
        printSettings = PrintSettings.fromPresetJson(
          defaultPreset!.settings,
          base: printSettings,
        );
      }

      if (printers.isNotEmpty) {
        final hasSelected = printers.any(
          (p) => p.uri == printSettings.printerUri,
        );
        if (!hasSelected) {
          printSettings = printSettings.copyWith(printerUri: printers.first.uri);
        }
        await loadPrinterDetails(printSettings.printerUri);
      }

      await _persist();
      _logger.info(
        'SERVER',
        '已连接 ${profile.name}：${currentUser?.username} · $serverVersion · '
            '打印机 ${printers.length} 台',
      );
      if (!silent) {
        AppHaptics.success();
      }
    } catch (e, st) {
      _logger.error(
        'SERVER',
        '连接服务器失败：${profile.name}',
        error: e,
        stackTrace: st,
      );
      connectionError = e.toString();
      if (!silent) {
        AppHaptics.error();
        _banner('连接失败：$e', BannerLevel.error);
      }
    } finally {
      client.close();
      loading = false;
      notifyListeners();
    }
  }

  Future<void> loadPrinterDetails(
    String printerUri, {
    bool forceOptions = false,
  }) async {
    final client = api;
    if (client == null || printerUri.isEmpty) return;
    try {
      final res = await Future.wait<dynamic>([
        client.getPrinterInfo(printerUri).then<PrinterInfo?>((v) => v, onError: (_) => null),
        client
            .getPrinterOptions(printerUri, force: forceOptions)
            .then<PrinterOptions?>((v) => v, onError: (_) => null),
      ]);
      selectedPrinterInfo = res[0] as PrinterInfo?;
      selectedPrinterOptions = res[1] as PrinterOptions?;
      notifyListeners();
    } finally {
      client.close();
    }
  }

  void updatePrintSettings(PrintSettings next, {bool reloadPrinter = false}) {
    final printerChanged = next.printerUri != printSettings.printerUri;
    _hasLocalPrintSettings = true;
    printSettings = next;
    notifyListeners();
    _persist();
    if ((printerChanged || reloadPrinter) && next.printerUri.isNotEmpty) {
      loadPrinterDetails(next.printerUri);
    }
  }

  void resetPrintSettingsToDefault() {
    final currentPrinter = printSettings.printerUri;
    final next = defaultPreset != null
        ? PrintSettings.fromPresetJson(
            defaultPreset!.settings,
            base: PrintSettings(printerUri: currentPrinter),
          )
        : PrintSettings(printerUri: currentPrinter);
    updatePrintSettings(next);
  }

  // ── Print Candidate Queue ────────────────────────────────────────────────

  void addNativeFilesToQueue(
    List<NativeFileInfo> files, {
    bool notifyBanner = false,
  }) {
    if (files.isEmpty) return;
    final partitioned = SupportedPrintFiles.partitionPrintable(files);
    final accepted = partitioned.accepted;
    final rejected = partitioned.rejected;
    if (rejected.isNotEmpty) {
      final names = SupportedPrintFiles.formatRejectedNames(rejected);
      _logger.warn('QUEUE', '已忽略不支持的文件：$names');
      // Remove temporary private copies created by share/open-with intake.
      for (final f in rejected) {
        if (f.source == 'share' || f.source == 'view') {
          try {
            final file = File(f.path);
            if (file.existsSync()) file.deleteSync();
          } catch (_) {}
        }
      }
    }
    if (accepted.isEmpty) {
      if (notifyBanner && rejected.isNotEmpty) {
        AppHaptics.warning();
        final names = SupportedPrintFiles.formatRejectedNames(rejected);
        _banner(
          '不支持的文件格式：$names（仅支持${SupportedPrintFiles.printableFormatsHint}）',
          BannerLevel.warning,
        );
      }
      return;
    }
    final added = <QueuedFileItem>[];
    for (final f in accepted) {
      final item = QueuedFileItem(
        id: 'q_${DateTime.now().microsecondsSinceEpoch}_${_idCounter++}',
        path: f.path,
        filename: f.filename,
        mimeType: f.mimeType,
        sizeBytes: f.sizeBytes,
        source: f.source,
        addedAt: DateTime.now(),
      );
      added.add(item);
    }
    queue = [...queue, ...added];
    _logger.info(
      'QUEUE',
      '加入打印队列：${added.map((e) => e.filename).join('、')}',
    );
    notifyListeners();
    _persist();
    if (notifyBanner) {
      if (rejected.isNotEmpty) {
        AppHaptics.warning();
        final names = SupportedPrintFiles.formatRejectedNames(rejected);
        _banner(
          '已加入 ${added.length} 个文件，已忽略不支持的文件：$names',
          BannerLevel.warning,
        );
      } else {
        AppHaptics.success();
        final msg = added.length == 1
            ? '已加入队列：${added.first.filename}'
            : '已加入 ${added.length} 个文件';
        _banner(msg, BannerLevel.success);
      }
    }
  }

  Future<QueuedFileItem> addBytesToQueue(
    Uint8List bytes,
    String filename, {
    String mimeType = 'application/pdf',
    String source = 'generated',
  }) async {
    final file = await _storage.saveQueuedBytes(bytes, filename);
    final item = QueuedFileItem(
      id: 'q_${DateTime.now().microsecondsSinceEpoch}_${_idCounter++}',
      path: file.path,
      filename: filename,
      mimeType: mimeType,
      sizeBytes: bytes.length,
      source: source,
      addedAt: DateTime.now(),
    );
    queue = [...queue, item];
    _logger.info('QUEUE', '加入打印队列：$filename（${bytes.length} 字节）');
    notifyListeners();
    await _persist();
    AppHaptics.success();
    _banner('已加入队列：$filename', BannerLevel.success);
    return item;
  }

  Future<void> pickFilesToQueue() async {
    AppHaptics.selection();
    final files = await NativeBridge.instance.pickFiles(
      allowMultiple: true,
      mimeTypes: SupportedPrintFiles.printablePickerMimeTypes,
      allowedExtensions: SupportedPrintFiles.printableExtensionsList,
    );
    if (files.isNotEmpty) {
      addNativeFilesToQueue(files, notifyBanner: true);
    }
  }

  Future<void> capturePhotoToQueue() async {
    AppHaptics.selection();
    final photo = await NativeBridge.instance.capturePhoto();
    if (photo != null) {
      addNativeFilesToQueue([photo], notifyBanner: true);
    }
  }

  void rotateQueuedItem(String id, {int delta = 90}) {
    AppHaptics.selection();
    queue = [
      for (final item in queue)
        if (item.id == id)
          item.copyWith(rotation: (item.rotation + delta + 360) % 360)
        else
          item,
    ];
    notifyListeners();
    _persist();
  }

  void setQueuedItemRotation(String id, int rotation) {
    final normalized = ((rotation % 360) + 360) % 360;
    final idx = queue.indexWhere((e) => e.id == id);
    if (idx < 0 || queue[idx].rotation == normalized) return;
    queue = [
      for (final item in queue)
        if (item.id == id) item.copyWith(rotation: normalized) else item,
    ];
    notifyListeners();
    _persist();
  }

  void moveQueuedItem(String id, int offset) {
    final idx = queue.indexWhere((e) => e.id == id);
    if (idx < 0) return;
    final target = idx + offset;
    if (target < 0 || target >= queue.length) return;
    final list = List.of(queue);
    final moved = list.removeAt(idx);
    list.insert(target, moved);
    queue = list;
    AppHaptics.selection();
    notifyListeners();
    _persist();
  }

  void reorderQueue(int oldIndex, int newIndex) {
    if (oldIndex < newIndex) newIndex -= 1;
    final list = List.of(queue);
    final moved = list.removeAt(oldIndex);
    list.insert(newIndex, moved);
    queue = list;
    AppHaptics.selection();
    notifyListeners();
    _persist();
  }

  void removeQueuedItem(String id) {
    AppHaptics.light();
    queue = queue.where((e) => e.id != id).toList();
    notifyListeners();
    _persist();
  }

  void clearQueue({bool onlyCompleted = false}) {
    AppHaptics.medium();
    _logger.info('QUEUE', onlyCompleted ? '清除已完成打印项' : '清空打印队列');
    if (onlyCompleted) {
      queue = queue.where((e) => e.status != QueuedItemStatus.printed).toList();
    } else {
      queue = [];
    }
    notifyListeners();
    _persist();
  }

  void setMergeQueuePhotos(bool value) {
    mergeQueuePhotos = value;
    AppHaptics.selection();
    notifyListeners();
  }

  void resetQueuedItemStatus(String id) {
    queue = [
      for (final item in queue)
        if (item.id == id)
          item.copyWith(
            status: QueuedItemStatus.pending,
            errorMessage: '',
            jobId: '',
          )
        else
          item,
    ];
    notifyListeners();
    _persist();
  }

  Future<EstimateResult?> estimateQueuedItem(QueuedFileItem item) async {
    final client = api;
    if (client == null) return null;
    try {
      final res = await client.estimatePages(
        File(item.path),
        filename: item.filename,
      );
      queue = [
        for (final q in queue)
          if (q.id == item.id) q.copyWith(estimatedPages: res.pages) else q,
      ];
      notifyListeners();
      await _persist();
      return res;
    } catch (e) {
      _logger.warn('PRINT', '页数预估失败：${item.filename}', error: e);
      _banner('页数预估失败：$e', BannerLevel.warning);
      return null;
    } finally {
      client.close();
    }
  }

  Future<PrintResult> printSingleItem(
    QueuedFileItem item, {
    bool allowFontFallbackOverride = false,
  }) async {
    final client = api;
    if (client == null) throw const CupsApiException('请先配置服务器');
    if (printSettings.printerUri.isEmpty) {
      throw const CupsApiException('请先选择打印机');
    }
    final settings = allowFontFallbackOverride
        ? printSettings.copyWith(allowFontFallback: true)
        : printSettings;
    final printerLabel = printers
        .where((p) => p.uri == settings.printerUri)
        .map((p) => p.name)
        .firstOrNull ?? settings.printerUri;
    _logger.info('PRINT', '开始打印 ${item.filename} → $printerLabel');

    queue = [
      for (final q in queue)
        if (q.id == item.id)
          q.copyWith(status: QueuedItemStatus.printing, errorMessage: '')
        else
          q,
    ];
    notifyListeners();

    await NativeBridge.instance.setKeepScreenOn(true);
    try {
      final result = await client.printFile(
        file: File(item.path),
        filename: item.filename,
        settings: settings,
        rotation: item.rotation,
      );
      queue = [
        for (final q in queue)
          if (q.id == item.id)
            q.copyWith(
              status: QueuedItemStatus.printed,
              jobId: result.jobId,
              estimatedPages: result.pages,
              errorMessage: '',
            )
          else
            q,
      ];
      notifyListeners();
      await _persist();
      _logger.info(
        'PRINT',
        '打印任务已提交：${item.filename}'
            '（任务 ${result.jobId}，${result.pages} 页 × ${result.copies} 份）',
      );
      AppHaptics.success();
      final printerName = printers
          .where((p) => p.uri == settings.printerUri)
          .map((p) => p.name)
          .firstOrNull ?? '';
      trackSubmittedJob(
        jobId: result.jobId,
        filename: item.filename,
        printerName: printerName,
      );
      await dispatchNotification(
        category: NotificationCategory.printSubmitted,
        title: '打印任务已提交',
        body: '${item.filename} (${result.pages} 页 × ${result.copies} 份)',
      );
      return result;
    } catch (e, st) {
      queue = [
        for (final q in queue)
          if (q.id == item.id)
            q.copyWith(
              status: QueuedItemStatus.failed,
              errorMessage: e.toString(),
            )
          else
            q,
      ];
      notifyListeners();
      await _persist();
      if (e is MissingFontsException) {
        _logger.warn(
          'PRINT',
          '打印缺少字体：${item.filename}（${e.missingFonts.join('、')}）',
        );
      } else {
        _logger.error(
          'PRINT',
          '打印失败：${item.filename}',
          error: e,
          stackTrace: st,
        );
      }
      AppHaptics.error();
      if (e is! MissingFontsException) {
        await dispatchNotification(
          category: NotificationCategory.printFailed,
          title: '打印失败',
          body: '${item.filename}：$e',
        );
      }
      rethrow;
    } finally {
      await NativeBridge.instance.setKeepScreenOn(false);
      client.close();
    }
  }

  Future<({
    int succeeded,
    int failed,
    MissingFontsException? missingFonts,
    QueuedFileItem? missingItem,
    String preprocessStatus,
    List<String> reportedMissingFonts,
  })>
  printAllPending({bool allowFontFallbackOverride = false}) async {
    final pending = queue
        .where((e) => e.status != QueuedItemStatus.printed)
        .toList();
    if (pending.isEmpty) {
      return (
        succeeded: 0,
        failed: 0,
        missingFonts: null,
        missingItem: null,
        preprocessStatus: '',
        reportedMissingFonts: const <String>[],
      );
    }
    if (printSettings.printerUri.isEmpty) {
      _banner('请先选择打印机', BannerLevel.warning);
      return (
        succeeded: 0,
        failed: pending.length,
        missingFonts: null,
        missingItem: null,
        preprocessStatus: '',
        reportedMissingFonts: const <String>[],
      );
    }

    isPrintingQueue = true;
    _logger.info('PRINT', '开始批量打印 ${pending.length} 个任务');
    notifyListeners();
    await NativeBridge.instance.setKeepScreenOn(true);
    try {
      // Multi-photo merged printing when enabled & all pending are images & >1
      if (mergeQueuePhotos &&
          pending.length > 1 &&
          pending.every((e) => e.isImage)) {
        final client = api!;
        try {
          final result = await client.printPhotos(
            photos: [
              for (final item in pending)
                (
                  file: File(item.path),
                  filename: item.filename,
                  rotation: item.rotation,
                ),
            ],
            settings: printSettings,
            mergedName: '合并照片_${pending.length}张.pdf',
          );
          final ids = pending.map((e) => e.id).toSet();
          queue = [
            for (final q in queue)
              if (ids.contains(q.id))
                q.copyWith(
                  status: QueuedItemStatus.printed,
                  jobId: result.jobId,
                  errorMessage: '',
                )
              else
                q,
          ];
          await _persist();
          _logger.info(
            'PRINT',
            '合并照片打印已提交：${pending.length} 张'
                '（任务 ${result.jobId}，${result.pages} 页）',
          );
          AppHaptics.success();
          _banner('已合并提交 ${pending.length} 张照片（${result.pages} 页）', BannerLevel.success);
          final printerName = printers
              .where((p) => p.uri == printSettings.printerUri)
              .map((p) => p.name)
              .firstOrNull ?? '';
          trackSubmittedJob(
            jobId: result.jobId,
            filename: '合并照片（${pending.length} 张）',
            printerName: printerName,
          );
          await dispatchNotification(
            category: NotificationCategory.printSubmitted,
            title: '合并照片打印已提交',
            body: '共 ${pending.length} 张照片 · ${result.pages} 页',
          );
          return (
            succeeded: pending.length,
            failed: 0,
            missingFonts: null,
            missingItem: null,
            preprocessStatus: result.preprocessStatus,
            reportedMissingFonts: result.missingFonts,
          );
        } catch (e, st) {
          _logger.error('PRINT', '合并照片打印失败', error: e, stackTrace: st);
          AppHaptics.error();
          _banner('合并打印失败：$e', BannerLevel.error);
          return (
            succeeded: 0,
            failed: pending.length,
            missingFonts: null,
            missingItem: null,
            preprocessStatus: '',
            reportedMissingFonts: const <String>[],
          );
        } finally {
          client.close();
        }
      }

      var okCount = 0;
      var failCount = 0;
      var preprocessStatus = '';
      final reportedMissing = <String>[];
      for (final item in pending) {
        try {
          final res = await printSingleItem(
            item,
            allowFontFallbackOverride: allowFontFallbackOverride,
          );
          if (preprocessStatus.isEmpty && res.preprocessStatus.isNotEmpty) {
            preprocessStatus = res.preprocessStatus;
          }
          for (final font in res.missingFonts) {
            if (!reportedMissing.contains(font)) {
              reportedMissing.add(font);
            }
          }
          okCount++;
        } on MissingFontsException catch (mf) {
          return (
            succeeded: okCount,
            failed: failCount + 1,
            missingFonts: mf,
            missingItem: item,
            preprocessStatus: preprocessStatus,
            reportedMissingFonts: reportedMissing,
          );
        } catch (_) {
          failCount++;
        }
      }
      if (failCount == 0 && okCount > 0) {
        _banner('全部 $okCount 个任务已提交打印', BannerLevel.success);
      } else if (okCount > 0 && failCount > 0) {
        _banner('成功 $okCount 个，失败 $failCount 个', BannerLevel.warning);
      } else if (failCount > 0) {
        _banner('打印失败，请检查打印机状态', BannerLevel.error);
      }
      _logger.info('PRINT', '批量打印完成：成功 $okCount，失败 $failCount');
      return (
        succeeded: okCount,
        failed: failCount,
        missingFonts: null,
        missingItem: null,
        preprocessStatus: preprocessStatus,
        reportedMissingFonts: reportedMissing,
      );
    } finally {
      isPrintingQueue = false;
      await NativeBridge.instance.setKeepScreenOn(false);
      notifyListeners();
    }
  }

  // ── Jobs & History & Scheduled ───────────────────────────────────────────

  Future<void> refreshCupsJobs() async {
    final client = api;
    if (client == null) return;
    try {
      cupsJobs = await client.listCupsJobs();
      _syncActiveJobsToMonitor(cupsJobs);
      notifyListeners();
    } catch (e, st) {
      _logger.error('JOB', '刷新活动任务失败', error: e, stackTrace: st);
      _banner('刷新活动任务失败：$e', BannerLevel.error);
    } finally {
      client.close();
    }
  }

  Future<void> cancelCupsJob(CupsJob job) async {
    final client = api;
    if (client == null) return;
    try {
      _userCanceledJobKeys.add(job.id.toString());
      await client.cancelCupsJob(printerUri: job.printerUri, jobId: job.id);
      _logger.info('PRINT', '取消任务 #${job.id}（${job.name}）');
      AppHaptics.success();
      _banner('已取消任务 #${job.id}', BannerLevel.success);
      await refreshCupsJobs();
    } catch (e, st) {
      _userCanceledJobKeys.remove(job.id.toString());
      _logger.error(
        'PRINT',
        '取消任务失败 #${job.id}',
        error: e,
        stackTrace: st,
      );
      AppHaptics.error();
      _banner('取消任务失败：$e', BannerLevel.error);
    } finally {
      client.close();
    }
  }

  Future<void> refreshPrintRecords({
    String? startDate,
    String? endDate,
    bool adminAll = false,
    String? username,
  }) async {
    final client = api;
    if (client == null) return;
    try {
      printRecords = await client.listPrintRecords(
        startDate: startDate,
        endDate: endDate,
        adminAll: adminAll,
        username: username,
      );
      notifyListeners();
    } catch (e, st) {
      _logger.error('JOB', '获取打印记录失败', error: e, stackTrace: st);
      _banner('获取打印记录失败：$e', BannerLevel.error);
    } finally {
      client.close();
    }
  }

  Future<void> refreshScheduledPrints() async {
    final client = api;
    if (client == null) return;
    try {
      scheduledPrints = await client.listScheduledPrints();
      notifyListeners();
    } catch (e, st) {
      _logger.error('JOB', '获取定时打印失败', error: e, stackTrace: st);
      _banner('获取定时打印失败：$e', BannerLevel.error);
    } finally {
      client.close();
    }
  }

  Future<void> refreshPresets() async {
    final client = api;
    if (client == null) return;
    try {
      presets = await client.listPrintPresets();
      defaultPreset = await client.getDefaultPrintPreset();
      notifyListeners();
    } catch (e, st) {
      _logger.error('JOB', '刷新预置失败', error: e, stackTrace: st);
      _banner('刷新预置失败：$e', BannerLevel.error);
    } finally {
      client.close();
    }
  }

  // ── Scan ─────────────────────────────────────────────────────────────────

  Future<void> refreshScanDevices({bool force = false}) async {
    final client = api;
    if (client == null) return;
    try {
      scanDevices = await client.listScanDevices(force: force);
      scanUnsupported = false;
      notifyListeners();
    } catch (e, st) {
      if (e is CupsApiException && e.statusCode == 501) {
        markScanUnsupported();
      } else {
        _logger.error('SCAN', '获取扫描仪列表失败', error: e, stackTrace: st);
        _banner('获取扫描仪列表失败：$e', BannerLevel.error);
      }
    } finally {
      client.close();
    }
  }

  Future<void> refreshScanRecords({
    int limit = 50,
    String? startDate,
    String? endDate,
    String? username,
  }) async {
    final client = api;
    if (client == null) return;
    try {
      scanRecords = await client.listScanRecords(
        limit: limit,
        startDate: startDate,
        endDate: endDate,
        username: username,
      );
      scanUnsupported = false;
      notifyListeners();
    } catch (e, st) {
      if (e is CupsApiException && e.statusCode == 501) {
        markScanUnsupported();
      } else {
        _logger.error('SCAN', '获取扫描记录失败', error: e, stackTrace: st);
        _banner('获取扫描记录失败：$e', BannerLevel.error);
      }
    } finally {
      client.close();
    }
  }

  void markScanUnsupported() {
    if (scanUnsupported) return;
    scanUnsupported = true;
    _logger.warn('SCAN', '服务器不支持扫描功能');
    notifyListeners();
  }

  void updateDocumentComponent(DocumentComponentStatus status) {
    documentComponent = status;
    notifyListeners();
  }

  // ── Admin ────────────────────────────────────────────────────────────────

  Future<void> refreshAdminData() async {
    final client = api;
    if (client == null) return;
    try {
      apiKeys = await client.listApiKeys().catchError((_) => <ApiKeyEntry>[]);
      if (isAdmin) {
        final res = await Future.wait<dynamic>([
          client.adminVersionCheck().then<VersionCheckResult?>((v) => v, onError: (_) => null),
          client.adminListUsers().catchError((_) => <AdminUser>[]),
          client.adminGetSettings().then<AdminSettings?>((v) => v, onError: (_) => null),
          client.adminListDrivers().then<DriversOverview?>((v) => v, onError: (_) => null),
          client.adminListFonts().then<FontListResponse?>((v) => v, onError: (_) => null),
          client.adminListFnosQueues().then<FnosQueuesResponse?>((v) => v, onError: (_) => null),
          client.listFontCatalog().catchError((_) => <CatalogFont>[]),
          client.adminGetDocumentComponent().then<DocumentComponentStatus?>((v) => v, onError: (_) => null),
        ]);
        versionCheck = res[0] as VersionCheckResult?;
        adminUsers = res[1] as List<AdminUser>;
        adminSettings = res[2] as AdminSettings?;
        driversOverview = res[3] as DriversOverview?;
        fontList = res[4] as FontListResponse?;
        fnosQueues = res[5] as FnosQueuesResponse?;
        fontCatalog = res[6] as List<CatalogFont>;
        documentComponent = res[7] as DocumentComponentStatus?;
      }
      _logger.debug('ADMIN', '管理数据已刷新');
      notifyListeners();
    } finally {
      client.close();
    }
  }
}
