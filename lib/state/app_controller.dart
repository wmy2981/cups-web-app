import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:prism_ui/prism_ui.dart';

import '../models/cups_models.dart';
import '../models/server_profile.dart';
import '../services/cups_api_client.dart';
import '../services/haptics.dart';
import '../services/local_storage.dart';
import '../services/native_bridge.dart';

typedef BannerCallback = void Function(String message, BannerLevel level);

class AppController extends ChangeNotifier {
  AppController({
    LocalStorageService? storage,
    CupsApiClient Function(ServerProfile)? clientFactory,
  }) : _storage = storage ?? LocalStorageService(),
       _clientFactory = clientFactory ?? ((p) => CupsApiClient(profile: p));

  final LocalStorageService _storage;
  final CupsApiClient Function(ServerProfile) _clientFactory;

  StreamSubscription<List<NativeFileInfo>>? _shareSub;
  StreamSubscription<String>? _shortcutSub;

  BannerCallback? onBanner;
  ValueChanged<String>? onShortcutAction;

  bool initialized = false;
  bool loading = false;

  // Theme & Native Bridge state
  ThemeSettings themeSettings = const ThemeSettings();
  Color? systemDynamicSeedColor;
  DeviceBridgeInfo bridgeInfo = const DeviceBridgeInfo();

  // Multi-server & Auth state
  List<ServerProfile> servers = [];
  String activeServerId = '';
  UserProfile? currentUser;
  String serverVersion = '';
  PublicSettings publicSettings = const PublicSettings();
  String? connectionError;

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

  // Admin
  VersionCheckResult? versionCheck;
  List<AdminUser> adminUsers = [];
  AdminSettings? adminSettings;
  DriversOverview? driversOverview;
  List<DetectedPrinter> detectedPrinters = [];
  FontListResponse? fontList;
  List<ApiKeyEntry> apiKeys = [];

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

  Color get effectiveSeedColor {
    if (themeSettings.useDynamicColor && systemDynamicSeedColor != null) {
      return systemDynamicSeedColor!;
    }
    return themeSettings.seedColor;
  }

  ThemeData buildTheme(Brightness brightness) {
    var scheme = ColorScheme.fromSeed(
      seedColor: effectiveSeedColor,
      brightness: brightness,
      style: themeSettings.colorStyle,
    );
    if (brightness == Brightness.dark && themeSettings.pureBlackDark) {
      scheme = scheme.toPureBlack(true);
    }
    return ThemeData(colorScheme: scheme);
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
    AppHaptics.enabled = themeSettings.hapticEnabled;
    if (persisted.lastPrintSettings != null) {
      printSettings = PrintSettings.fromPresetJson(
        persisted.lastPrintSettings!,
      );
    }
    queue = persisted.queue
        .where((item) => item.path.isNotEmpty && File(item.path).existsSync())
        .toList();

    bridgeInfo = await NativeBridge.instance.getDeviceBridgeInfo();
    systemDynamicSeedColor = await NativeBridge.instance.getDynamicSeedColor();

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
    notifyListeners();

    if (activeServer != null) {
      await refreshServerOverview(silent: true);
    }
  }

  @override
  void dispose() {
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
    notifyListeners();
    await _persist();
  }

  Future<void> refreshDynamicSeedColor() async {
    systemDynamicSeedColor = await NativeBridge.instance.getDynamicSeedColor();
    notifyListeners();
  }

  // ── Server Management ────────────────────────────────────────────────────

  Future<({UserProfile user, String version, PublicSettings publicSettings})>
  testServerProfile(ServerProfile profile) async {
    final client = _clientFactory(profile);
    try {
      final version = await client.getVersion();
      final pub = await client.getPublicSettings();
      final user = await client.getMe();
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
    notifyListeners();
    await _persist();
    if (activate) {
      await refreshServerOverview();
    }
  }

  Future<void> removeServer(String id) async {
    servers = servers.where((s) => s.id != id).toList();
    if (activeServerId == id) {
      activeServerId = servers.isNotEmpty ? servers.first.id : '';
      currentUser = null;
      printers = [];
      selectedPrinterInfo = null;
      selectedPrinterOptions = null;
    }
    notifyListeners();
    await _persist();
    if (activeServer != null) {
      await refreshServerOverview(silent: true);
    }
  }

  Future<void> selectServer(String id) async {
    if (activeServerId == id) return;
    activeServerId = id;
    currentUser = null;
    printers = [];
    selectedPrinterInfo = null;
    selectedPrinterOptions = null;
    presets = [];
    cupsJobs = [];
    printRecords = [];
    scheduledPrints = [];
    scanDevices = [];
    scanRecords = [];
    connectionError = null;
    notifyListeners();
    await _persist();
    await refreshServerOverview();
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
        client.getMe(),
      ]);
      serverVersion = results[0] as String;
      publicSettings = results[1] as PublicSettings;
      currentUser = results[2] as UserProfile;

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
      if (!silent) {
        AppHaptics.success();
      }
    } catch (e) {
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
    printSettings = next;
    notifyListeners();
    _persist();
    if ((printerChanged || reloadPrinter) && next.printerUri.isNotEmpty) {
      loadPrinterDetails(next.printerUri);
    }
  }

  // ── Print Candidate Queue ────────────────────────────────────────────────

  void addNativeFilesToQueue(
    List<NativeFileInfo> files, {
    bool notifyBanner = false,
  }) {
    if (files.isEmpty) return;
    final added = <QueuedFileItem>[];
    for (final f in files) {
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
    notifyListeners();
    _persist();
    if (notifyBanner) {
      AppHaptics.success();
      final msg = added.length == 1
          ? '已加入打印候选队列：${added.first.filename}'
          : '已加入 ${added.length} 个文件到打印候选队列';
      _banner(msg, BannerLevel.success);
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
    notifyListeners();
    await _persist();
    AppHaptics.success();
    _banner('已添加到打印候选队列：$filename', BannerLevel.success);
    return item;
  }

  Future<void> pickFilesToQueue() async {
    AppHaptics.selection();
    final files = await NativeBridge.instance.pickFiles(allowMultiple: true);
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

  void rotateQueuedItem(String id) {
    AppHaptics.selection();
    queue = [
      for (final item in queue)
        if (item.id == id)
          item.copyWith(rotation: (item.rotation + 90) % 360)
        else
          item,
    ];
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
      AppHaptics.success();
      await NativeBridge.instance.showNotification(
        title: '打印任务已提交',
        body: '${item.filename} (${result.pages} 页 × ${result.copies} 份)',
      );
      return result;
    } catch (e) {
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
      AppHaptics.error();
      rethrow;
    } finally {
      await NativeBridge.instance.setKeepScreenOn(false);
      client.close();
    }
  }

  Future<({int succeeded, int failed, MissingFontsException? missingFonts, QueuedFileItem? missingItem})>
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
      );
    }
    if (printSettings.printerUri.isEmpty) {
      _banner('请先选择打印机', BannerLevel.warning);
      return (
        succeeded: 0,
        failed: pending.length,
        missingFonts: null,
        missingItem: null,
      );
    }

    isPrintingQueue = true;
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
          AppHaptics.success();
          _banner('已合并提交 ${pending.length} 张照片（${result.pages} 页）', BannerLevel.success);
          await NativeBridge.instance.showNotification(
            title: '合并照片打印已提交',
            body: '共 ${pending.length} 张照片 · ${result.pages} 页',
          );
          return (
            succeeded: pending.length,
            failed: 0,
            missingFonts: null,
            missingItem: null,
          );
        } catch (e) {
          AppHaptics.error();
          _banner('合并打印失败：$e', BannerLevel.error);
          return (
            succeeded: 0,
            failed: pending.length,
            missingFonts: null,
            missingItem: null,
          );
        } finally {
          client.close();
        }
      }

      var okCount = 0;
      var failCount = 0;
      for (final item in pending) {
        try {
          await printSingleItem(
            item,
            allowFontFallbackOverride: allowFontFallbackOverride,
          );
          okCount++;
        } on MissingFontsException catch (mf) {
          return (
            succeeded: okCount,
            failed: failCount + 1,
            missingFonts: mf,
            missingItem: item,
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
        _banner('打印提交失败，请检查打印机和队列详情', BannerLevel.error);
      }
      return (
        succeeded: okCount,
        failed: failCount,
        missingFonts: null,
        missingItem: null,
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
      notifyListeners();
    } catch (e) {
      _banner('刷新活动任务失败：$e', BannerLevel.error);
    } finally {
      client.close();
    }
  }

  Future<void> cancelCupsJob(CupsJob job) async {
    final client = api;
    if (client == null) return;
    try {
      await client.cancelCupsJob(printerUri: job.printerUri, jobId: job.id);
      AppHaptics.success();
      _banner('已取消任务 #${job.id}', BannerLevel.success);
      await refreshCupsJobs();
    } catch (e) {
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
    } catch (e) {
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
    } catch (e) {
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
    } catch (e) {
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
      notifyListeners();
    } catch (e) {
      _banner('获取扫描仪列表失败：$e', BannerLevel.error);
    } finally {
      client.close();
    }
  }

  Future<void> refreshScanRecords() async {
    final client = api;
    if (client == null) return;
    try {
      scanRecords = await client.listScanRecords();
      notifyListeners();
    } catch (e) {
      _banner('获取扫描记录失败：$e', BannerLevel.error);
    } finally {
      client.close();
    }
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
        ]);
        versionCheck = res[0] as VersionCheckResult?;
        adminUsers = res[1] as List<AdminUser>;
        adminSettings = res[2] as AdminSettings?;
        driversOverview = res[3] as DriversOverview?;
        fontList = res[4] as FontListResponse?;
      }
      notifyListeners();
    } finally {
      client.close();
    }
  }
}
