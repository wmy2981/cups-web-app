import 'dart:convert';
import 'dart:typed_data';

class CupsApiException implements Exception {
  const CupsApiException(
    this.message, {
    this.statusCode,
    this.code,
    this.jobId,
  });

  final String message;
  final int? statusCode;
  final String? code;
  final String? jobId;

  @override
  String toString() => statusCode != null ? '[$statusCode] $message' : message;
}

class MissingFontsException extends CupsApiException {
  const MissingFontsException(
    super.message, {
    required this.missingFonts,
  }) : super(statusCode: 422, code: 'MISSING_FONTS');

  final List<String> missingFonts;
}

class PublicSettings {
  const PublicSettings({
    this.customCss = '',
    this.guestMode = false,
    this.preprocessAvailable = false,
  });

  final String customCss;
  final bool guestMode;
  final bool preprocessAvailable;

  factory PublicSettings.fromJson(Map<String, dynamic> json) => PublicSettings(
    customCss: json['customCss'] as String? ?? '',
    guestMode: json['guestMode'] as bool? ?? false,
    preprocessAvailable: json['preprocessAvailable'] as bool? ?? false,
  );
}

class UserProfile {
  const UserProfile({
    required this.id,
    required this.username,
    required this.role,
  });

  final int id;
  final String username;
  final String role;

  bool get isAdmin => role == 'admin';

  factory UserProfile.fromJson(Map<String, dynamic> json) => UserProfile(
    id: (json['id'] as num?)?.toInt() ?? 0,
    username: json['username'] as String? ?? '',
    role: json['role'] as String? ?? 'user',
  );
}

class ApiKeyEntry {
  const ApiKeyEntry({
    required this.id,
    required this.name,
    required this.prefix,
    required this.createdAt,
    this.lastUsedAt = '',
    this.lastUsedIp = '',
    this.expiresAt = '',
  });

  final int id;
  final String name;
  final String prefix;
  final String createdAt;
  final String lastUsedAt;
  final String lastUsedIp;
  final String expiresAt;

  factory ApiKeyEntry.fromJson(Map<String, dynamic> json) => ApiKeyEntry(
    id: (json['id'] as num?)?.toInt() ?? 0,
    name: json['name'] as String? ?? '',
    prefix: json['prefix'] as String? ?? '',
    createdAt: json['createdAt'] as String? ?? '',
    lastUsedAt: json['lastUsedAt'] as String? ?? '',
    lastUsedIp: json['lastUsedIp'] as String? ?? '',
    expiresAt: json['expiresAt'] as String? ?? '',
  );
}

class Printer {
  const Printer({
    required this.name,
    required this.uri,
    this.info = '',
    this.location = '',
    this.makeAndModel = '',
    this.shared,
  });

  final String name;
  final String uri;
  final String info;
  final String location;
  final String makeAndModel;
  final bool? shared;

  String get displayName => info.isNotEmpty ? '$name ($info)' : name;

  factory Printer.fromJson(Map<String, dynamic> json) => Printer(
    name: json['name'] as String? ?? '',
    uri: json['uri'] as String? ?? '',
    info: json['info'] as String? ?? '',
    location: json['location'] as String? ?? '',
    makeAndModel: json['makeAndModel'] as String? ?? '',
    shared: json['shared'] as bool?,
  );
}

class PrinterInfo {
  const PrinterInfo({
    required this.name,
    required this.uri,
    required this.state,
    this.stateMessage = '',
    this.stateReasons = const [],
    this.queuedJobs = 0,
    this.firmwareVersion = '',
    this.uptimeSeconds = 0,
    this.stateDurationSeconds = 0,
    this.markerNames = const [],
    this.markerTypes = const [],
    this.markerLevels = const [],
    this.markerColors = const [],
    this.mediaReady = const [],
    this.mediaSourceSupported = const [],
    this.attributes = const {},
  });

  final String name;
  final String uri;
  final String state;
  final String stateMessage;
  final List<String> stateReasons;
  final int queuedJobs;
  final String firmwareVersion;
  final int uptimeSeconds;
  final int stateDurationSeconds;
  final List<String> markerNames;
  final List<String> markerTypes;
  final List<int> markerLevels;
  final List<String> markerColors;
  final List<String> mediaReady;
  final List<String> mediaSourceSupported;
  final Map<String, String> attributes;

  factory PrinterInfo.fromJson(Map<String, dynamic> json) => PrinterInfo(
    name: json['name'] as String? ?? '',
    uri: json['uri'] as String? ?? '',
    state: json['state'] as String? ?? '',
    stateMessage: json['stateMessage'] as String? ?? '',
    stateReasons: _stringList(json['stateReasons']),
    queuedJobs: (json['queuedJobs'] as num?)?.toInt() ?? 0,
    firmwareVersion: json['firmwareVersion'] as String? ?? '',
    uptimeSeconds: (json['uptimeSeconds'] as num?)?.toInt() ?? 0,
    stateDurationSeconds: (json['stateDurationSeconds'] as num?)?.toInt() ?? 0,
    markerNames: _stringList(json['markerNames']),
    markerTypes: _stringList(json['markerTypes']),
    markerLevels: (json['markerLevels'] as List<dynamic>? ?? const [])
        .map((e) => (e as num?)?.toInt() ?? -1)
        .toList(),
    markerColors: _stringList(json['markerColors']),
    mediaReady: _stringList(json['mediaReady']),
    mediaSourceSupported: _stringList(json['mediaSourceSupported']),
    attributes: (json['attributes'] as Map<String, dynamic>? ?? const {}).map(
      (k, v) => MapEntry(k, v?.toString() ?? ''),
    ),
  );
}

class PrinterChoice {
  const PrinterChoice({
    required this.attribute,
    required this.value,
    required this.label,
    this.widthMM,
    this.heightMM,
    this.borderless = false,
    this.margins,
  });

  final String attribute;
  final String value;
  final String label;
  final double? widthMM;
  final double? heightMM;
  final bool borderless;
  final List<int>? margins;

  Map<String, dynamic> toJson() => {
    'attribute': attribute,
    'value': value,
    'label': label,
    if (widthMM != null && widthMM! > 0) 'widthMM': widthMM,
    if (heightMM != null && heightMM! > 0) 'heightMM': heightMM,
    if (borderless) 'borderless': true,
    if (margins != null && margins!.length == 4) 'margins': margins,
  };

  factory PrinterChoice.fromJson(Map<String, dynamic> json) => PrinterChoice(
    attribute: json['attribute'] as String? ?? '',
    value: json['value'] as String? ?? '',
    label: json['label'] as String? ?? (json['value'] as String? ?? ''),
    widthMM: (json['widthMM'] as num?)?.toDouble(),
    heightMM: (json['heightMM'] as num?)?.toDouble(),
    borderless: json['borderless'] as bool? ?? false,
    margins: (json['margins'] as List<dynamic>?)
        ?.map((e) => (e as num).toInt())
        .toList(),
  );

  @override
  bool operator ==(Object other) =>
      other is PrinterChoice &&
      other.attribute == attribute &&
      other.value == value;

  @override
  int get hashCode => Object.hash(attribute, value);
}

class DriverOptions {
  const DriverOptions({this.pageSize, this.mediaType, this.quality});

  final PrinterChoice? pageSize;
  final PrinterChoice? mediaType;
  final PrinterChoice? quality;

  bool get isEmpty => pageSize == null && mediaType == null && quality == null;

  DriverOptions copyWith({
    PrinterChoice? pageSize,
    bool clearPageSize = false,
    PrinterChoice? mediaType,
    bool clearMediaType = false,
    PrinterChoice? quality,
    bool clearQuality = false,
  }) => DriverOptions(
    pageSize: clearPageSize ? null : (pageSize ?? this.pageSize),
    mediaType: clearMediaType ? null : (mediaType ?? this.mediaType),
    quality: clearQuality ? null : (quality ?? this.quality),
  );

  Map<String, dynamic> toJson() => {
    if (pageSize != null) 'pageSize': pageSize!.toJson(),
    if (mediaType != null) 'mediaType': mediaType!.toJson(),
    if (quality != null) 'quality': quality!.toJson(),
  };

  factory DriverOptions.fromJson(Map<String, dynamic>? json) {
    if (json == null) return const DriverOptions();
    return DriverOptions(
      pageSize: json['pageSize'] is Map<String, dynamic>
          ? PrinterChoice.fromJson(json['pageSize'] as Map<String, dynamic>)
          : null,
      mediaType: json['mediaType'] is Map<String, dynamic>
          ? PrinterChoice.fromJson(json['mediaType'] as Map<String, dynamic>)
          : null,
      quality: json['quality'] is Map<String, dynamic>
          ? PrinterChoice.fromJson(json['quality'] as Map<String, dynamic>)
          : null,
    );
  }
}

class PrinterOptions {
  const PrinterOptions({
    this.paperSizes = const [],
    this.mediaTypes = const [],
    this.qualities = const [],
    this.defaults = const DriverOptions(),
    this.source = '',
  });

  final List<PrinterChoice> paperSizes;
  final List<PrinterChoice> mediaTypes;
  final List<PrinterChoice> qualities;
  final DriverOptions defaults;
  final String source;

  factory PrinterOptions.fromJson(Map<String, dynamic> json) => PrinterOptions(
    paperSizes: (json['paperSizes'] as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(PrinterChoice.fromJson)
        .toList(),
    mediaTypes: (json['mediaTypes'] as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(PrinterChoice.fromJson)
        .toList(),
    qualities: (json['qualities'] as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(PrinterChoice.fromJson)
        .toList(),
    defaults: DriverOptions.fromJson(json['defaults'] as Map<String, dynamic>?),
    source: json['source'] as String? ?? '',
  );
}

class PrintSettings {
  const PrintSettings({
    this.printerUri = '',
    this.isColor = true,
    this.sides = 'one-sided',
    this.copies = 1,
    this.orientation = 'auto',
    this.paperSize = 'A4',
    this.paperType = 'plain',
    this.mediaSource = 'auto',
    this.printScaling = 'auto',
    this.scalePercent = 100,
    this.pageRange = '',
    this.pageSet = 'all',
    this.mirror = false,
    this.photoDateWatermark = false,
    this.watermarkText = '',
    this.numberUp = 1,
    this.numberUpLayout = 'lrtb',
    this.pageBorder = 'none',
    this.invert = false,
    this.compressImages = false,
    this.imagesPerPage = 1,
    this.allowFontFallback = false,
    this.preprocess = false,
    this.preprocessTimeoutSec = 0,
    this.driverOptions = const DriverOptions(),
    this.presetName = '',
  });

  final String printerUri;
  final bool isColor;
  final String sides;
  final int copies;
  final String orientation;
  final String paperSize;
  final String paperType;
  final String mediaSource;
  final String printScaling;
  final int scalePercent;
  final String pageRange;
  final String pageSet;
  final bool mirror;
  final bool photoDateWatermark;
  final String watermarkText;
  final int numberUp;
  final String numberUpLayout;
  final String pageBorder;
  final bool invert;
  final bool compressImages;
  final int imagesPerPage;
  final bool allowFontFallback;
  final bool preprocess;
  final int preprocessTimeoutSec;
  final DriverOptions driverOptions;
  final String presetName;

  bool get isDuplex => sides != 'one-sided';

  String get effectivePrintScaling =>
      printScaling == 'custom' ? scalePercent.toString() : printScaling;

  PrintSettings copyWith({
    String? printerUri,
    bool? isColor,
    String? sides,
    int? copies,
    String? orientation,
    String? paperSize,
    String? paperType,
    String? mediaSource,
    String? printScaling,
    int? scalePercent,
    String? pageRange,
    String? pageSet,
    bool? mirror,
    bool? photoDateWatermark,
    String? watermarkText,
    int? numberUp,
    String? numberUpLayout,
    String? pageBorder,
    bool? invert,
    bool? compressImages,
    int? imagesPerPage,
    bool? allowFontFallback,
    bool? preprocess,
    int? preprocessTimeoutSec,
    DriverOptions? driverOptions,
    String? presetName,
  }) => PrintSettings(
    printerUri: printerUri ?? this.printerUri,
    isColor: isColor ?? this.isColor,
    sides: sides ?? this.sides,
    copies: copies ?? this.copies,
    orientation: orientation ?? this.orientation,
    paperSize: paperSize ?? this.paperSize,
    paperType: paperType ?? this.paperType,
    mediaSource: mediaSource ?? this.mediaSource,
    printScaling: printScaling ?? this.printScaling,
    scalePercent: scalePercent ?? this.scalePercent,
    pageRange: pageRange ?? this.pageRange,
    pageSet: pageSet ?? this.pageSet,
    mirror: mirror ?? this.mirror,
    photoDateWatermark: photoDateWatermark ?? this.photoDateWatermark,
    watermarkText: watermarkText ?? this.watermarkText,
    numberUp: numberUp ?? this.numberUp,
    numberUpLayout: numberUpLayout ?? this.numberUpLayout,
    pageBorder: pageBorder ?? this.pageBorder,
    invert: invert ?? this.invert,
    compressImages: compressImages ?? this.compressImages,
    imagesPerPage: imagesPerPage ?? this.imagesPerPage,
    allowFontFallback: allowFontFallback ?? this.allowFontFallback,
    preprocess: preprocess ?? this.preprocess,
    preprocessTimeoutSec: preprocessTimeoutSec ?? this.preprocessTimeoutSec,
    driverOptions: driverOptions ?? this.driverOptions,
    presetName: presetName ?? this.presetName,
  );

  /// Matches `cups-web` preset settings schema (`frontend/src/utils/print-settings.js`).
  Map<String, dynamic> toPresetJson({bool includeWatermark = true}) => {
    if (printerUri.isNotEmpty) 'printerUri': printerUri,
    if (!driverOptions.isEmpty) 'driverOptions': driverOptions.toJson(),
    'isColor': isColor,
    'invert': invert,
    'compressImages': compressImages,
    'duplex': sides,
    'orientation': orientation,
    'copies': copies,
    'paperSize': paperSize,
    'paperType': paperType,
    'mediaSource': mediaSource,
    'printScaling': printScaling,
    'scalePercent': scalePercent,
    'pageSet': pageSet,
    'mirror': mirror,
    'photoDateWatermark': photoDateWatermark,
    if (includeWatermark) 'watermarkText': watermarkText,
    'numberUp': numberUp,
    'numberUpLayout': numberUpLayout,
    'pageBorder': pageBorder,
    'allowFontFallback': allowFontFallback,
  };

  factory PrintSettings.fromPresetJson(
    Map<String, dynamic> json, {
    PrintSettings base = const PrintSettings(),
  }) {
    final rawScaling = json['printScaling'] as String? ?? base.printScaling;
    var scaling = rawScaling;
    var scalePct = (json['scalePercent'] as num?)?.toInt() ?? base.scalePercent;
    final parsedInt = int.tryParse(rawScaling);
    if (parsedInt != null && parsedInt >= 10 && parsedInt <= 400) {
      scaling = 'custom';
      scalePct = parsedInt;
    }
    return base.copyWith(
      printerUri: (json['printerUri'] as String?)?.isNotEmpty == true
          ? json['printerUri'] as String
          : base.printerUri,
      isColor: json['isColor'] as bool? ?? base.isColor,
      sides:
          (json['duplex'] as String?) ??
          (json['sides'] as String?) ??
          base.sides,
      copies: (json['copies'] as num?)?.toInt() ?? base.copies,
      orientation: json['orientation'] as String? ?? base.orientation,
      paperSize: json['paperSize'] as String? ?? base.paperSize,
      paperType: json['paperType'] as String? ?? base.paperType,
      mediaSource: json['mediaSource'] as String? ?? base.mediaSource,
      printScaling: scaling,
      scalePercent: scalePct,
      pageSet: json['pageSet'] as String? ?? base.pageSet,
      mirror: json['mirror'] as bool? ?? base.mirror,
      photoDateWatermark:
          json['photoDateWatermark'] as bool? ?? base.photoDateWatermark,
      watermarkText: json['watermarkText'] as String? ?? base.watermarkText,
      numberUp: (json['numberUp'] as num?)?.toInt() ?? base.numberUp,
      numberUpLayout: json['numberUpLayout'] as String? ?? base.numberUpLayout,
      pageBorder: json['pageBorder'] as String? ?? base.pageBorder,
      invert: json['invert'] as bool? ?? base.invert,
      compressImages: json['compressImages'] as bool? ?? base.compressImages,
      allowFontFallback:
          json['allowFontFallback'] as bool? ?? base.allowFontFallback,
      driverOptions: json['driverOptions'] is Map<String, dynamic>
          ? DriverOptions.fromJson(
              json['driverOptions'] as Map<String, dynamic>,
            )
          : base.driverOptions,
    );
  }
}

class PrintResult {
  const PrintResult({
    required this.ok,
    this.jobId = '',
    this.pages = 1,
    this.sides = 'one-sided',
    this.isDuplex = false,
    this.isColor = false,
    this.copies = 1,
    this.preprocessStatus = '',
    this.missingFonts = const [],
  });

  final bool ok;
  final String jobId;
  final int pages;
  final String sides;
  final bool isDuplex;
  final bool isColor;
  final int copies;
  final String preprocessStatus;
  final List<String> missingFonts;

  factory PrintResult.fromJson(Map<String, dynamic> json) => PrintResult(
    ok: json['ok'] as bool? ?? true,
    jobId: json['jobId'] as String? ?? '',
    pages: (json['pages'] as num?)?.toInt() ?? 1,
    sides: json['sides'] as String? ?? 'one-sided',
    isDuplex: json['isDuplex'] as bool? ?? false,
    isColor: json['isColor'] as bool? ?? false,
    copies: (json['copies'] as num?)?.toInt() ?? 1,
    preprocessStatus: json['preprocessStatus'] as String? ?? '',
    missingFonts: _stringList(json['missingFonts']),
  );
}

class EstimateResult {
  const EstimateResult({required this.pages, required this.estimated});

  final int pages;
  final bool estimated;

  factory EstimateResult.fromJson(Map<String, dynamic> json) => EstimateResult(
    pages: (json['pages'] as num?)?.toInt() ?? 1,
    estimated: json['estimated'] as bool? ?? false,
  );
}

class PreviewPageResult {
  const PreviewPageResult({
    required this.pngBytes,
    this.pageCount,
    this.preprocessStatus = '',
  });

  final Uint8List pngBytes;
  final int? pageCount;
  final String preprocessStatus;
}

class PrintPreset {
  const PrintPreset({
    required this.id,
    required this.name,
    required this.settings,
    this.createdAt = '',
    this.updatedAt = '',
  });

  final int id;
  final String name;
  final Map<String, dynamic> settings;
  final String createdAt;
  final String updatedAt;

  factory PrintPreset.fromJson(Map<String, dynamic> json) => PrintPreset(
    id: (json['id'] as num?)?.toInt() ?? 0,
    name: json['name'] as String? ?? '',
    settings: json['settings'] is Map<String, dynamic>
        ? Map<String, dynamic>.from(json['settings'] as Map<String, dynamic>)
        : const {},
    createdAt: json['createdAt'] as String? ?? '',
    updatedAt: json['updatedAt'] as String? ?? '',
  );
}

class PhotoSourceInfo {
  const PhotoSourceInfo({required this.filename, this.rotation = 0});

  final String filename;
  final int rotation;

  factory PhotoSourceInfo.fromJson(Map<String, dynamic> json) =>
      PhotoSourceInfo(
        filename: json['filename'] as String? ?? '',
        rotation: (json['rotation'] as num?)?.toInt() ?? 0,
      );
}

class PrintRecord {
  const PrintRecord({
    required this.id,
    required this.userId,
    required this.username,
    required this.printerUri,
    required this.filename,
    required this.pages,
    this.jobId = '',
    required this.status,
    this.sides = 'one-sided',
    this.isDuplex = false,
    this.isColor = false,
    this.copies = 1,
    this.orientation = 'auto',
    this.paperSize = 'A4',
    this.paperType = '',
    this.mediaSource = '',
    this.printScaling = '',
    this.pageRange = '',
    this.pageSet = '',
    this.mirror = false,
    this.photoDateWatermark = false,
    this.watermarkText = '',
    this.numberUp = 1,
    this.numberUpLayout = '',
    this.pageBorder = '',
    this.createdAt = '',
    this.photoSources = const [],
    this.imagesPerPage = 1,
    this.invert = false,
    this.compressImages = false,
    this.hasRenderedPdf = false,
    this.driverOptions = const DriverOptions(),
  });

  final int id;
  final int userId;
  final String username;
  final String printerUri;
  final String filename;
  final int pages;
  final String jobId;
  final String status;
  final String sides;
  final bool isDuplex;
  final bool isColor;
  final int copies;
  final String orientation;
  final String paperSize;
  final String paperType;
  final String mediaSource;
  final String printScaling;
  final String pageRange;
  final String pageSet;
  final bool mirror;
  final bool photoDateWatermark;
  final String watermarkText;
  final int numberUp;
  final String numberUpLayout;
  final String pageBorder;
  final String createdAt;
  final List<PhotoSourceInfo> photoSources;
  final int imagesPerPage;
  final bool invert;
  final bool compressImages;
  final bool hasRenderedPdf;
  final DriverOptions driverOptions;

  factory PrintRecord.fromJson(Map<String, dynamic> json) => PrintRecord(
    id: (json['id'] as num?)?.toInt() ?? 0,
    userId: (json['userId'] as num?)?.toInt() ?? 0,
    username: json['username'] as String? ?? '',
    printerUri: json['printerUri'] as String? ?? '',
    filename: json['filename'] as String? ?? '',
    pages: (json['pages'] as num?)?.toInt() ?? 1,
    jobId: json['jobId'] as String? ?? '',
    status: json['status'] as String? ?? '',
    sides: json['sides'] as String? ?? 'one-sided',
    isDuplex: json['isDuplex'] as bool? ?? false,
    isColor: json['isColor'] as bool? ?? false,
    copies: (json['copies'] as num?)?.toInt() ?? 1,
    orientation: json['orientation'] as String? ?? 'auto',
    paperSize: json['paperSize'] as String? ?? 'A4',
    paperType: json['paperType'] as String? ?? '',
    mediaSource: json['mediaSource'] as String? ?? '',
    printScaling: json['printScaling'] as String? ?? '',
    pageRange: json['pageRange'] as String? ?? '',
    pageSet: json['pageSet'] as String? ?? '',
    mirror: json['mirror'] as bool? ?? false,
    photoDateWatermark: json['photoDateWatermark'] as bool? ?? false,
    watermarkText: json['watermarkText'] as String? ?? '',
    numberUp: (json['numberUp'] as num?)?.toInt() ?? 1,
    numberUpLayout: json['numberUpLayout'] as String? ?? '',
    pageBorder: json['pageBorder'] as String? ?? '',
    createdAt: json['createdAt'] as String? ?? '',
    photoSources: (json['photoSources'] as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(PhotoSourceInfo.fromJson)
        .toList(),
    imagesPerPage: (json['imagesPerPage'] as num?)?.toInt() ?? 1,
    invert: json['invert'] as bool? ?? false,
    compressImages: json['compressImages'] as bool? ?? false,
    hasRenderedPdf: json['hasRenderedPDF'] as bool? ?? false,
    driverOptions: DriverOptions.fromJson(
      json['driverOptions'] as Map<String, dynamic>?,
    ),
  );
}

class CupsJob {
  const CupsJob({
    required this.id,
    required this.printerUri,
    required this.printerName,
    required this.name,
    required this.user,
    required this.state,
    required this.stateText,
    this.stateReasons = const [],
    this.sizeKb = 0,
    this.timeAtCreation = 0,
    this.sheetsCompleted = 0,
  });

  final int id;
  final String printerUri;
  final String printerName;
  final String name;
  final String user;
  final int state;
  final String stateText;
  final List<String> stateReasons;
  final int sizeKb;
  final int timeAtCreation;
  final int sheetsCompleted;

  factory CupsJob.fromJson(Map<String, dynamic> json) => CupsJob(
    id: (json['id'] as num?)?.toInt() ?? 0,
    printerUri: json['printerUri'] as String? ?? '',
    printerName: json['printerName'] as String? ?? '',
    name: json['name'] as String? ?? '',
    user: json['user'] as String? ?? '',
    state: (json['state'] as num?)?.toInt() ?? 0,
    stateText: json['stateText'] as String? ?? '',
    stateReasons: _stringList(json['stateReasons']),
    sizeKb: (json['sizeKB'] as num?)?.toInt() ?? 0,
    timeAtCreation: (json['timeAtCreation'] as num?)?.toInt() ?? 0,
    sheetsCompleted: (json['sheetsCompleted'] as num?)?.toInt() ?? 0,
  );
}

class ScheduledFile {
  const ScheduledFile({required this.filename, required this.thumbnailUrl});

  final String filename;
  final String thumbnailUrl;

  factory ScheduledFile.fromJson(Map<String, dynamic> json) => ScheduledFile(
    filename: json['filename'] as String? ?? '',
    thumbnailUrl: json['thumbnailUrl'] as String? ?? '',
  );
}

class ScheduledRun {
  const ScheduledRun({
    this.filename = '',
    this.status = '',
    this.error = '',
    this.runAt = '',
  });

  final String filename;
  final String status;
  final String error;
  final String runAt;

  factory ScheduledRun.fromJson(Map<String, dynamic> json) => ScheduledRun(
    filename: json['filename'] as String? ?? '',
    status: json['status'] as String? ?? '',
    error: json['error'] as String? ?? '',
    runAt: json['runAt'] as String? ?? '',
  );
}

class ScheduledPrint {
  const ScheduledPrint({
    required this.id,
    required this.name,
    required this.source,
    required this.printerUri,
    required this.filename,
    this.userId = 0,
    this.username = '',
    this.files = const [],
    this.history = const [],
    this.createdAt = '',
    this.updatedAt = '',
    this.photosPerRun = 1,
    this.nextFileIndex = 0,
    this.submittedCount = 0,
    this.loop = false,
    this.startDate = '',
    this.completed = false,
    this.running = false,
    this.sides = 'one-sided',
    this.isDuplex = false,
    this.isColor = true,
    this.copies = 1,
    this.orientation = 'auto',
    this.paperSize = 'A4',
    this.paperType = '',
    this.mediaSource = '',
    this.printScaling = '',
    this.pageRange = '',
    this.pageSet = '',
    this.mirror = false,
    this.photoDateWatermark = false,
    this.watermarkText = '',
    this.numberUp = 1,
    this.numberUpLayout = '',
    this.pageBorder = '',
    this.scheduleType = 'daily',
    this.scheduleTime = '08:00',
    this.scheduleWeekday = 1,
    this.scheduleDay = 1,
    this.runAt = '',
    this.nextRunAt = '',
    this.lastRunAt = '',
    this.lastStatus = '',
    this.lastError = '',
    this.enabled = true,
    this.driverOptions = const DriverOptions(),
  });

  final int id;
  final String name;
  final String source;
  final String printerUri;
  final String filename;
  final int userId;
  final String username;
  final List<ScheduledFile> files;
  final List<ScheduledRun> history;
  final String createdAt;
  final String updatedAt;
  final int photosPerRun;
  final int nextFileIndex;
  final int submittedCount;
  final bool loop;
  final String startDate;
  final bool completed;
  final bool running;
  final String sides;
  final bool isDuplex;
  final bool isColor;
  final int copies;
  final String orientation;
  final String paperSize;
  final String paperType;
  final String mediaSource;
  final String printScaling;
  final String pageRange;
  final String pageSet;
  final bool mirror;
  final bool photoDateWatermark;
  final String watermarkText;
  final int numberUp;
  final String numberUpLayout;
  final String pageBorder;
  final String scheduleType;
  final String scheduleTime;
  final int scheduleWeekday;
  final int scheduleDay;
  final String runAt;
  final String nextRunAt;
  final String lastRunAt;
  final String lastStatus;
  final String lastError;
  final bool enabled;
  final DriverOptions driverOptions;

  bool get isPhotoQueue => source != 'bing' && files.isNotEmpty;

  Map<String, dynamic> toUpdatePayload({
    bool? enabledOverride,
    String? nameOverride,
    String? printerUriOverride,
    String? scheduleTypeOverride,
    String? scheduleTimeOverride,
    int? scheduleWeekdayOverride,
    int? scheduleDayOverride,
    String? runAtOverride,
    int? photosPerRunOverride,
    bool? loopOverride,
    String? startDateOverride,
    PrintSettings? printSettingsOverride,
  }) {
    final effSides = printSettingsOverride?.sides ?? sides;
    final rawOri = printSettingsOverride?.orientation ?? orientation;
    final safeOri =
        (!isPhotoQueue && source != 'bing' && rawOri == 'auto')
            ? 'portrait'
            : rawOri;
    return {
      'source': source,
      'photosPerRun': photosPerRunOverride ?? photosPerRun,
      'driverOptions':
          (printSettingsOverride?.driverOptions ?? driverOptions).toJson(),
      'loop': loopOverride ?? loop,
      'startDate': startDateOverride ?? startDate,
      'name': nameOverride ?? name,
      'printerUri': printerUriOverride ?? printerUri,
      'enabled': enabledOverride ?? enabled,
      'sides': effSides,
      'isDuplex': effSides != 'one-sided',
      'isColor': printSettingsOverride?.isColor ?? isColor,
      'copies': printSettingsOverride?.copies ?? copies,
      'orientation': safeOri,
      'paperSize': printSettingsOverride?.paperSize ?? paperSize,
      'paperType': printSettingsOverride?.paperType ?? paperType,
      'mediaSource': printSettingsOverride?.mediaSource ?? mediaSource,
      'printScaling':
          printSettingsOverride?.effectivePrintScaling ?? printScaling,
      'pageRange': printSettingsOverride?.pageRange ?? pageRange,
      'pageSet': printSettingsOverride?.pageSet ?? pageSet,
      'mirror': printSettingsOverride?.mirror ?? mirror,
      'photoDateWatermark':
          printSettingsOverride?.photoDateWatermark ?? photoDateWatermark,
      'watermarkText': printSettingsOverride?.watermarkText ?? watermarkText,
      'numberUp': printSettingsOverride?.numberUp ?? numberUp,
      'numberUpLayout': printSettingsOverride?.numberUpLayout ?? numberUpLayout,
      'pageBorder': printSettingsOverride?.pageBorder ?? pageBorder,
      'scheduleType': scheduleTypeOverride ?? scheduleType,
      'scheduleTime': scheduleTimeOverride ?? scheduleTime,
      'scheduleWeekday': scheduleWeekdayOverride ?? scheduleWeekday,
      'scheduleDay': scheduleDayOverride ?? scheduleDay,
      'runAt': runAtOverride ?? runAt,
    };
  }

  factory ScheduledPrint.fromJson(Map<String, dynamic> json) => ScheduledPrint(
    id: (json['id'] as num?)?.toInt() ?? 0,
    name: json['name'] as String? ?? '',
    source: json['source'] as String? ?? 'upload',
    printerUri: json['printerUri'] as String? ?? '',
    filename: json['filename'] as String? ?? '',
    userId: (json['userId'] as num?)?.toInt() ?? 0,
    username: json['username'] as String? ?? '',
    files: (json['files'] as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(ScheduledFile.fromJson)
        .toList(),
    history: (json['history'] as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(ScheduledRun.fromJson)
        .toList(),
    createdAt: json['createdAt'] as String? ?? '',
    updatedAt: json['updatedAt'] as String? ?? '',
    photosPerRun: (json['photosPerRun'] as num?)?.toInt() ?? 1,
    nextFileIndex: (json['nextFileIndex'] as num?)?.toInt() ?? 0,
    submittedCount: (json['submittedCount'] as num?)?.toInt() ?? 0,
    loop: json['loop'] as bool? ?? false,
    startDate: json['startDate'] as String? ?? '',
    completed: json['completed'] as bool? ?? false,
    running: json['running'] as bool? ?? false,
    sides: json['sides'] as String? ?? 'one-sided',
    isDuplex: json['isDuplex'] as bool? ?? false,
    isColor: json['isColor'] as bool? ?? true,
    copies: (json['copies'] as num?)?.toInt() ?? 1,
    orientation: json['orientation'] as String? ?? 'auto',
    paperSize: json['paperSize'] as String? ?? 'A4',
    paperType: json['paperType'] as String? ?? '',
    mediaSource: json['mediaSource'] as String? ?? '',
    printScaling: json['printScaling'] as String? ?? '',
    pageRange: json['pageRange'] as String? ?? '',
    pageSet: json['pageSet'] as String? ?? '',
    mirror: json['mirror'] as bool? ?? false,
    photoDateWatermark: json['photoDateWatermark'] as bool? ?? false,
    watermarkText: json['watermarkText'] as String? ?? '',
    numberUp: (json['numberUp'] as num?)?.toInt() ?? 1,
    numberUpLayout: json['numberUpLayout'] as String? ?? '',
    pageBorder: json['pageBorder'] as String? ?? '',
    scheduleType: json['scheduleType'] as String? ?? 'daily',
    scheduleTime: json['scheduleTime'] as String? ?? '08:00',
    scheduleWeekday: (json['scheduleWeekday'] as num?)?.toInt() ?? 1,
    scheduleDay: (json['scheduleDay'] as num?)?.toInt() ?? 1,
    runAt: json['runAt'] as String? ?? '',
    nextRunAt: json['nextRunAt'] as String? ?? '',
    lastRunAt: json['lastRunAt'] as String? ?? '',
    lastStatus: json['lastStatus'] as String? ?? '',
    lastError: json['lastError'] as String? ?? '',
    enabled: json['enabled'] as bool? ?? true,
    driverOptions: DriverOptions.fromJson(
      json['driverOptions'] as Map<String, dynamic>?,
    ),
  );
}

class BingWallpaper {
  const BingWallpaper({
    required this.title,
    required this.date,
    required this.copyright,
    required this.imageUrl,
  });

  final String title;
  final String date;
  final String copyright;
  final String imageUrl;

  factory BingWallpaper.fromJson(Map<String, dynamic> json) => BingWallpaper(
    title: json['title'] as String? ?? '',
    date: json['date'] as String? ?? '',
    copyright: json['copyright'] as String? ?? '',
    imageUrl: json['imageUrl'] as String? ?? '',
  );
}

class ScanDevice {
  const ScanDevice({
    required this.name,
    this.vendor = '',
    this.model = '',
    this.kind = '',
  });

  final String name;
  final String vendor;
  final String model;
  final String kind;

  String get displayName {
    final parts = [vendor, model].where((e) => e.isNotEmpty).join(' ');
    return parts.isEmpty ? name : parts;
  }

  factory ScanDevice.fromJson(Map<String, dynamic> json) => ScanDevice(
    name: json['name'] as String? ?? '',
    vendor: json['vendor'] as String? ?? '',
    model: json['model'] as String? ?? '',
    kind: json['kind'] as String? ?? '',
  );
}

class ScanOption {
  const ScanOption({
    required this.name,
    required this.type,
    this.title = '',
    this.values = const [],
    this.min = '',
    this.max = '',
    this.step = '',
    this.unit = '',
    this.defaultValue = '',
  });

  final String name;
  final String type;
  final String title;
  final List<String> values;
  final String min;
  final String max;
  final String step;
  final String unit;
  final String defaultValue;

  factory ScanOption.fromJson(Map<String, dynamic> json) => ScanOption(
    name: json['name'] as String? ?? '',
    type: json['type'] as String? ?? '',
    title: json['title'] as String? ?? '',
    values: _stringList(json['values']),
    min: json['min'] as String? ?? '',
    max: json['max'] as String? ?? '',
    step: json['step'] as String? ?? '',
    unit: json['unit'] as String? ?? '',
    defaultValue: json['default'] as String? ?? '',
  );
}

class ScanProbeResult {
  const ScanProbeResult({
    required this.device,
    required this.healthy,
    this.detail = '',
  });

  final String device;
  final bool healthy;
  final String detail;

  factory ScanProbeResult.fromJson(Map<String, dynamic> json) =>
      ScanProbeResult(
        device: json['device'] as String? ?? '',
        healthy: json['healthy'] as bool? ?? false,
        detail: json['detail'] as String? ?? '',
      );
}

class ScanJobCreated {
  const ScanJobCreated({
    required this.jobId,
    required this.recordId,
    required this.filename,
    this.token = '',
    this.manual = false,
  });

  final String jobId;
  final int recordId;
  final String filename;
  final String token;
  final bool manual;

  factory ScanJobCreated.fromJson(Map<String, dynamic> json) => ScanJobCreated(
    jobId: json['jobId'] as String? ?? '',
    recordId: (json['recordId'] as num?)?.toInt() ?? 0,
    filename: json['filename'] as String? ?? '',
    token: json['token'] as String? ?? '',
    manual: json['manual'] as bool? ?? false,
  );
}

class ScanJobStatus {
  const ScanJobStatus({
    required this.id,
    required this.status,
    this.recordId = 0,
    this.device = '',
    this.mode = '',
    this.resolution = 150,
    this.source = '',
    this.format = 'png',
    this.filename = '',
    this.log = '',
    this.error = '',
    this.sizeBytes = 0,
    this.pagesDone = 0,
    this.pagesTotal = 0,
    this.manualPages = false,
    this.token = '',
    this.leaseUntil = '',
    this.pageCount = 0,
    this.startedAt = '',
    this.finishedAt = '',
  });

  final String id;
  final String status;
  final int recordId;
  final String device;
  final String mode;
  final int resolution;
  final String source;
  final String format;
  final String filename;
  final String log;
  final String error;
  final int sizeBytes;
  final int pagesDone;
  final int pagesTotal;
  final bool manualPages;
  final String token;
  final String leaseUntil;
  final int pageCount;
  final String startedAt;
  final String finishedAt;

  bool get isRunning => status == 'running';
  bool get isAwaitingPage => status == 'awaiting_page';
  bool get isFinalizing => status == 'finalizing';
  bool get isActive => isRunning || isAwaitingPage || isFinalizing;
  bool get isSucceeded => status == 'succeeded';

  factory ScanJobStatus.fromJson(Map<String, dynamic> json) => ScanJobStatus(
    id: json['id'] as String? ?? '',
    status: json['status'] as String? ?? '',
    recordId: (json['recordId'] as num?)?.toInt() ?? 0,
    device: json['device'] as String? ?? '',
    mode: json['mode'] as String? ?? '',
    resolution: (json['resolution'] as num?)?.toInt() ?? 150,
    source: json['source'] as String? ?? '',
    format: json['format'] as String? ?? 'png',
    filename: json['filename'] as String? ?? '',
    log: json['log'] as String? ?? '',
    error: json['error'] as String? ?? '',
    sizeBytes: (json['sizeBytes'] as num?)?.toInt() ?? 0,
    pagesDone: (json['pagesDone'] as num?)?.toInt() ?? 0,
    pagesTotal: (json['pagesTotal'] as num?)?.toInt() ?? 0,
    manualPages: json['manualPages'] as bool? ?? false,
    token: json['token'] as String? ?? '',
    leaseUntil: json['leaseUntil'] as String? ?? '',
    pageCount: (json['pageCount'] as num?)?.toInt() ?? 0,
    startedAt: json['startedAt'] as String? ?? '',
    finishedAt: json['finishedAt'] as String? ?? '',
  );
}

class ScanRecord {
  const ScanRecord({
    required this.id,
    required this.filename,
    required this.status,
    this.userId = 0,
    this.username = '',
    this.device = '',
    this.mode = '',
    this.resolution = 150,
    this.source = '',
    this.format = 'png',
    this.sizeBytes = 0,
    this.pages = 1,
    this.errMsg = '',
    this.createdAt = '',
    this.finishedAt = '',
  });

  final int id;
  final String filename;
  final String status;
  final int userId;
  final String username;
  final String device;
  final String mode;
  final int resolution;
  final String source;
  final String format;
  final int sizeBytes;
  final int pages;
  final String errMsg;
  final String createdAt;
  final String finishedAt;

  factory ScanRecord.fromJson(Map<String, dynamic> json) => ScanRecord(
    id: (json['id'] as num?)?.toInt() ?? 0,
    filename: json['filename'] as String? ?? '',
    status: json['status'] as String? ?? '',
    userId: (json['userId'] as num?)?.toInt() ?? 0,
    username: json['username'] as String? ?? '',
    device: json['device'] as String? ?? '',
    mode: json['mode'] as String? ?? '',
    resolution: (json['resolution'] as num?)?.toInt() ?? 150,
    source: json['source'] as String? ?? '',
    format: json['format'] as String? ?? 'png',
    sizeBytes: (json['sizeBytes'] as num?)?.toInt() ?? 0,
    pages: (json['pages'] as num?)?.toInt() ?? 1,
    errMsg: json['errMsg'] as String? ?? '',
    createdAt: json['createdAt'] as String? ?? '',
    finishedAt: json['finishedAt'] as String? ?? '',
  );
}

class AdminUser {
  const AdminUser({
    required this.id,
    required this.username,
    required this.role,
    this.protected = false,
    this.contactName = '',
    this.phone = '',
    this.email = '',
    this.createdAt = '',
    this.updatedAt = '',
  });

  final int id;
  final String username;
  final String role;
  final bool protected;
  final String contactName;
  final String phone;
  final String email;
  final String createdAt;
  final String updatedAt;

  factory AdminUser.fromJson(Map<String, dynamic> json) => AdminUser(
    id: (json['id'] as num?)?.toInt() ?? 0,
    username: json['username'] as String? ?? '',
    role: json['role'] as String? ?? 'user',
    protected: json['protected'] as bool? ?? false,
    contactName: json['contactName'] as String? ?? '',
    phone: json['phone'] as String? ?? '',
    email: json['email'] as String? ?? '',
    createdAt: json['createdAt'] as String? ?? '',
    updatedAt: json['updatedAt'] as String? ?? '',
  );
}

class AdminSettings {
  const AdminSettings({
    this.retentionDays = 0,
    this.saveHistory = true,
    this.maxPagesPerJob = 0,
    this.maxUploadBytes = 0,
    this.customCss = '',
    this.guestMode = false,
    this.allowFontFallback = false,
    this.uploadPreprocessCmd = '',
    this.uploadPreprocessTimeoutSec = 60,
  });

  final int retentionDays;
  final bool saveHistory;
  final int maxPagesPerJob;
  final int maxUploadBytes;
  final String customCss;
  final bool guestMode;
  final bool allowFontFallback;
  final String uploadPreprocessCmd;
  final int uploadPreprocessTimeoutSec;

  AdminSettings copyWith({
    int? retentionDays,
    bool? saveHistory,
    int? maxPagesPerJob,
    int? maxUploadBytes,
    String? customCss,
    bool? guestMode,
    bool? allowFontFallback,
    String? uploadPreprocessCmd,
    int? uploadPreprocessTimeoutSec,
  }) => AdminSettings(
    retentionDays: retentionDays ?? this.retentionDays,
    saveHistory: saveHistory ?? this.saveHistory,
    maxPagesPerJob: maxPagesPerJob ?? this.maxPagesPerJob,
    maxUploadBytes: maxUploadBytes ?? this.maxUploadBytes,
    customCss: customCss ?? this.customCss,
    guestMode: guestMode ?? this.guestMode,
    allowFontFallback: allowFontFallback ?? this.allowFontFallback,
    uploadPreprocessCmd: uploadPreprocessCmd ?? this.uploadPreprocessCmd,
    uploadPreprocessTimeoutSec:
        uploadPreprocessTimeoutSec ?? this.uploadPreprocessTimeoutSec,
  );

  Map<String, dynamic> toJson() => {
    'retentionDays': retentionDays,
    'saveHistory': saveHistory,
    'maxPagesPerJob': maxPagesPerJob,
    'maxUploadBytes': maxUploadBytes,
    'customCss': customCss,
    'guestMode': guestMode,
    'allowFontFallback': allowFontFallback,
    'uploadPreprocessCmd': uploadPreprocessCmd,
    'uploadPreprocessTimeoutSec': uploadPreprocessTimeoutSec,
  };

  factory AdminSettings.fromJson(Map<String, dynamic> json) => AdminSettings(
    retentionDays: (json['retentionDays'] as num?)?.toInt() ?? 0,
    saveHistory: json['saveHistory'] as bool? ?? true,
    maxPagesPerJob: (json['maxPagesPerJob'] as num?)?.toInt() ?? 0,
    maxUploadBytes: (json['maxUploadBytes'] as num?)?.toInt() ?? 0,
    customCss: json['customCss'] as String? ?? '',
    guestMode: json['guestMode'] as bool? ?? false,
    allowFontFallback: json['allowFontFallback'] as bool? ?? false,
    uploadPreprocessCmd: json['uploadPreprocessCmd'] as String? ?? '',
    uploadPreprocessTimeoutSec:
        (json['uploadPreprocessTimeoutSec'] as num?)?.toInt() ?? 60,
  );
}

class VersionCheckResult {
  const VersionCheckResult({
    this.channel = '',
    this.status = 'unknown',
    this.targetVersion = '',
    this.releaseUrl = '',
  });

  final String channel;
  final String status;
  final String targetVersion;
  final String releaseUrl;

  factory VersionCheckResult.fromJson(Map<String, dynamic> json) =>
      VersionCheckResult(
        channel: json['channel'] as String? ?? '',
        status: json['status'] as String? ?? 'unknown',
        targetVersion: json['targetVersion'] as String? ?? '',
        releaseUrl: json['releaseUrl'] as String? ?? '',
      );
}

class AuthCapabilities {
  const AuthCapabilities({
    this.nativeConversion = true,
    this.scheduledPrinting = true,
    this.scanning = true,
    this.driverManagement = true,
  });

  final bool nativeConversion;
  final bool scheduledPrinting;
  final bool scanning;
  final bool driverManagement;

  factory AuthCapabilities.fromJson(Map<String, dynamic> json) =>
      AuthCapabilities(
        nativeConversion: json['nativeConversion'] as bool? ?? true,
        scheduledPrinting: json['scheduledPrinting'] as bool? ?? true,
        scanning: json['scanning'] as bool? ?? true,
        driverManagement: json['driverManagement'] as bool? ?? true,
      );
}

class AuthConfig {
  const AuthConfig({
    this.localDevices = true,
    this.passkeyEnabled = false,
    this.oidcEnabled = false,
    this.localLogin = true,
    this.oidcButtonText = '',
    this.capabilities,
  });

  final bool localDevices;
  final bool passkeyEnabled;
  final bool oidcEnabled;
  final bool localLogin;
  final String oidcButtonText;
  final AuthCapabilities? capabilities;

  bool get scanningEnabled => capabilities?.scanning ?? localDevices;
  bool get driverManagementEnabled =>
      capabilities?.driverManagement ?? localDevices;
  bool get nativeConversionEnabled => capabilities?.nativeConversion ?? true;
  bool get scheduledPrintingEnabled => capabilities?.scheduledPrinting ?? true;

  factory AuthConfig.fromJson(Map<String, dynamic> json) => AuthConfig(
    localDevices: json['localDevices'] as bool? ?? true,
    passkeyEnabled: json['passkeyEnabled'] as bool? ?? false,
    oidcEnabled: json['oidcEnabled'] as bool? ?? false,
    localLogin: json['localLogin'] as bool? ?? true,
    oidcButtonText: json['oidcButtonText'] as String? ?? '',
    capabilities: json['capabilities'] is Map<String, dynamic>
        ? AuthCapabilities.fromJson(
            json['capabilities'] as Map<String, dynamic>,
          )
        : null,
  );
}

class CustomDebPackage {
  const CustomDebPackage({
    required this.filename,
    this.installedAt = '',
    this.installedArch = '',
    this.sizeBytes = 0,
  });

  final String filename;
  final String installedAt;
  final String installedArch;
  final int sizeBytes;

  factory CustomDebPackage.fromJson(Map<String, dynamic> json) =>
      CustomDebPackage(
        filename: json['filename'] as String? ?? '',
        installedAt: json['installedAt'] as String? ?? '',
        installedArch: json['installedArch'] as String? ?? '',
        sizeBytes: (json['sizeBytes'] as num?)?.toInt() ?? 0,
      );
}

class DriverStatus {
  const DriverStatus({
    required this.name,
    required this.displayName,
    this.description = '',
    this.supported = false,
    this.hasScript = false,
    this.installed = false,
    this.installedAt = '',
    this.installedArch = '',
    this.arch = const [],
    this.needCompile = false,
    this.restoreMode = '',
    this.packageCount = 0,
    this.manifestVersion = 0,
  });

  final String name;
  final String displayName;
  final String description;
  final bool supported;
  final bool hasScript;
  final bool installed;
  final String installedAt;
  final String installedArch;
  final List<String> arch;
  final bool needCompile;
  final String restoreMode;
  final int packageCount;
  final int manifestVersion;

  factory DriverStatus.fromJson(Map<String, dynamic> json) => DriverStatus(
    name: json['name'] as String? ?? '',
    displayName:
        json['displayName'] as String? ?? (json['name'] as String? ?? ''),
    description: json['description'] as String? ?? '',
    supported: json['supported'] as bool? ?? false,
    hasScript: json['hasScript'] as bool? ?? false,
    installed: json['installed'] as bool? ?? false,
    installedAt: json['installedAt'] as String? ?? '',
    installedArch: json['installedArch'] as String? ?? '',
    arch: (json['arch'] as List<dynamic>? ?? const [])
        .map((e) => e.toString())
        .toList(),
    needCompile: json['needCompile'] as bool? ?? false,
    restoreMode: json['restoreMode'] as String? ?? '',
    packageCount: (json['packageCount'] as num?)?.toInt() ?? 0,
    manifestVersion: (json['manifestVersion'] as num?)?.toInt() ?? 0,
  );
}

class HplipPluginStatus {
  const HplipPluginStatus({
    this.version = '',
    this.supported = false,
    this.installed = false,
    this.saved = false,
  });

  final String version;
  final bool supported;
  final bool installed;
  final bool saved;

  factory HplipPluginStatus.fromJson(Map<String, dynamic> json) =>
      HplipPluginStatus(
        version: json['version'] as String? ?? '',
        supported: json['supported'] as bool? ?? false,
        installed: json['installed'] as bool? ?? false,
        saved: json['saved'] as bool? ?? false,
      );
}

class DriverCapabilities {
  const DriverCapabilities({
    this.detect = true,
    this.install = true,
    this.uploadPpd = true,
    this.uploadDeb = true,
    this.cupsClient = true,
    this.reason = '',
  });

  final bool detect;
  final bool install;
  final bool uploadPpd;
  final bool uploadDeb;
  final bool cupsClient;
  final String reason;

  factory DriverCapabilities.fromJson(Map<String, dynamic> json) =>
      DriverCapabilities(
        detect: json['detect'] as bool? ?? true,
        install: json['install'] as bool? ?? true,
        uploadPpd: json['uploadPpd'] as bool? ?? true,
        uploadDeb: json['uploadDeb'] as bool? ?? true,
        cupsClient: json['cupsClient'] as bool? ?? true,
        reason: json['reason'] as String? ?? '',
      );
}

class SmbDriverModel {
  const SmbDriverModel({required this.label, required this.value});

  final String label;
  final String value;

  factory SmbDriverModel.fromJson(Map<String, dynamic> json) => SmbDriverModel(
    label: json['label'] as String? ?? '',
    value: json['value'] as String? ?? '',
  );
}

class DriversOverview {
  const DriversOverview({
    this.currentArch = '',
    this.bundledOnly = false,
    this.smb = false,
    this.drivers = const [],
    this.customDebs = const [],
    this.hplipPlugin,
    this.capabilities,
    this.customDebNotice = '',
  });

  final String currentArch;
  final bool bundledOnly;
  final bool smb;
  final List<DriverStatus> drivers;
  final List<CustomDebPackage> customDebs;
  final HplipPluginStatus? hplipPlugin;
  final DriverCapabilities? capabilities;
  final String customDebNotice;

  factory DriversOverview.fromJson(Map<String, dynamic> json) =>
      DriversOverview(
        currentArch: json['currentArch'] as String? ?? '',
        bundledOnly: json['bundledOnly'] as bool? ?? false,
        smb: json['smb'] as bool? ?? false,
        drivers: (json['drivers'] as List<dynamic>? ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(DriverStatus.fromJson)
            .toList(),
        customDebs: (json['customDebs'] as List<dynamic>? ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(CustomDebPackage.fromJson)
            .toList(),
        hplipPlugin: json['hplipPlugin'] is Map<String, dynamic>
            ? HplipPluginStatus.fromJson(
                json['hplipPlugin'] as Map<String, dynamic>,
              )
            : null,
        capabilities: json['capabilities'] is Map<String, dynamic>
            ? DriverCapabilities.fromJson(
                json['capabilities'] as Map<String, dynamic>,
              )
            : null,
        customDebNotice: json['customDebNotice'] as String? ?? '',
      );
}

class PpdCandidate {
  const PpdCandidate({
    required this.ppd,
    required this.makeAndModel,
    this.source = '',
    this.confidence = '',
    this.score = 0,
    this.reason = '',
    this.recommended = false,
    this.language = '',
    this.driverdRank = 0,
  });

  final String ppd;
  final String makeAndModel;
  final String source;
  final String confidence;
  final int score;
  final String reason;
  final bool recommended;
  final String language;
  final int driverdRank;

  factory PpdCandidate.fromJson(Map<String, dynamic> json) => PpdCandidate(
    ppd: json['ppd'] as String? ?? '',
    makeAndModel:
        json['makeAndModel'] as String? ?? (json['ppd'] as String? ?? ''),
    source: json['source'] as String? ?? '',
    confidence: json['confidence'] as String? ?? '',
    score: (json['score'] as num?)?.toInt() ?? 0,
    reason: json['reason'] as String? ?? '',
    recommended: json['recommended'] as bool? ?? false,
    language: json['language'] as String? ?? '',
    driverdRank: (json['driverdRank'] as num?)?.toInt() ?? 0,
  );
}

class PpdCandidatesResponse {
  const PpdCandidatesResponse({
    this.driverless = false,
    this.candidates = const [],
    this.uploadedPpds = const [],
    this.allowRaw = false,
    this.matcher = '',
    this.suggestedName = '',
    this.existingQueue = '',
  });

  final bool driverless;
  final List<PpdCandidate> candidates;
  final List<String> uploadedPpds;
  final bool allowRaw;
  final String matcher;
  final String suggestedName;
  final String existingQueue;

  factory PpdCandidatesResponse.fromJson(Map<String, dynamic> json) =>
      PpdCandidatesResponse(
        driverless: switch (json['driverless']) {
          final bool value => value,
          final Map<dynamic, dynamic> value => value['available'] == true,
          _ => false,
        },
        candidates: (json['candidates'] as List<dynamic>? ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(PpdCandidate.fromJson)
            .toList(),
        uploadedPpds: (json['uploadedPPDs'] as List<dynamic>? ?? const [])
            .map((e) => e is Map ? (e['ppd'] ?? '').toString() : e.toString())
            .where((e) => e.isNotEmpty)
            .toList(),
        allowRaw: json['allowRaw'] as bool? ?? false,
        matcher: switch (json['matcher']) {
          final String value => value,
          final Map<dynamic, dynamic> value => jsonEncode(value),
          _ => '',
        },
        suggestedName: json['suggestedName'] as String? ?? '',
        existingQueue: json['existingQueue'] as String? ?? '',
      );
}

class FnosQueueInfo {
  const FnosQueueInfo({
    required this.name,
    this.shared = false,
    this.deviceUri = '',
    this.info = '',
    this.uri = '',
    this.location = '',
    this.makeAndModel = '',
  });

  final String name;
  final bool shared;
  final String deviceUri;
  final String info;
  final String uri;
  final String location;
  final String makeAndModel;

  factory FnosQueueInfo.fromJson(Map<String, dynamic> json) => FnosQueueInfo(
    name: json['name'] as String? ?? '',
    shared: json['shared'] as bool? ?? false,
    deviceUri: json['deviceUri'] as String? ?? '',
    info: json['info'] as String? ?? '',
    uri: json['uri'] as String? ?? '',
    location: json['location'] as String? ?? '',
    makeAndModel: json['makeAndModel'] as String? ?? '',
  );
}

class FnosQueuesResponse {
  const FnosQueuesResponse({
    this.queues = const [],
    this.sharing = const {},
    this.sharingState = '',
  });

  final List<FnosQueueInfo> queues;
  final Map<String, bool> sharing;
  final String sharingState;

  factory FnosQueuesResponse.fromJson(Map<String, dynamic> json) {
    final rawSharing = json['sharing'];
    final sharingState = rawSharing is String ? rawSharing.trim() : '';
    final sharingMap = <String, bool>{};
    if (rawSharing is Map) {
      for (final entry in rawSharing.entries) {
        sharingMap[entry.key.toString()] = entry.value == true;
      }
    }
    final rawQueues = json['queues'] as List<dynamic>? ?? const [];
    final queues = <FnosQueueInfo>[];
    for (final item in rawQueues) {
      if (item is Map<String, dynamic>) {
        queues.add(FnosQueueInfo.fromJson(item));
      } else if (item is String && item.isNotEmpty) {
        queues.add(
          FnosQueueInfo(name: item, shared: sharingMap[item] ?? false),
        );
      }
    }
    return FnosQueuesResponse(
      queues: queues,
      sharing: sharingMap,
      sharingState: sharingState,
    );
  }
}

class DriverUploadResult {
  const DriverUploadResult({
    this.ok = true,
    this.type = '',
    this.filename = '',
    this.warning = '',
    this.log = '',
  });

  final bool ok;
  final String type;
  final String filename;
  final String warning;
  final String log;

  factory DriverUploadResult.fromJson(Map<String, dynamic> json) =>
      DriverUploadResult(
        ok: json['ok'] as bool? ?? true,
        type: json['type'] as String? ?? '',
        filename: json['filename'] as String? ?? '',
        warning: json['warning'] as String? ?? '',
        log: json['log'] as String? ?? '',
      );
}

class DetectedPrinter {
  const DetectedPrinter({
    required this.deviceUri,
    this.manufacturer = '',
    this.model = '',
    this.deviceId = '',
    this.scheme = '',
    this.connection = '',
    this.hasDriver = false,
    this.makeAndModel = '',
    this.info = '',
    this.location = '',
    this.candidateCount = 0,
    this.driverState = '',
    this.existingQueue = '',
    this.suggestedName = '',
    this.topCandidate,
    this.matchedDriverName = '',
    this.matchedDriverDisplayName = '',
    this.matchedDriverNeedCompile = false,
  });

  final String deviceUri;
  final String manufacturer;
  final String model;
  final String deviceId;
  final String scheme;
  final String connection;
  final bool hasDriver;
  final String makeAndModel;
  final String info;
  final String location;
  final int candidateCount;
  final String driverState;
  final String existingQueue;
  final String suggestedName;
  final PpdCandidate? topCandidate;
  final String matchedDriverName;
  final String matchedDriverDisplayName;
  final bool matchedDriverNeedCompile;

  String get displayName {
    final name = [manufacturer, model].where((e) => e.isNotEmpty).join(' ');
    if (name.isNotEmpty) return name;
    if (makeAndModel.isNotEmpty) return makeAndModel;
    return deviceUri;
  }

  factory DetectedPrinter.fromJson(Map<String, dynamic> json) {
    final match = json['driverMatch'];
    return DetectedPrinter(
      deviceUri: json['deviceUri'] as String? ?? '',
      manufacturer: json['manufacturer'] as String? ?? '',
      model: json['model'] as String? ?? '',
      deviceId: json['deviceId'] as String? ?? '',
      scheme: json['scheme'] as String? ?? '',
      connection: json['connection'] as String? ?? '',
      hasDriver: json['hasDriver'] as bool? ?? false,
      makeAndModel: json['makeAndModel'] as String? ?? '',
      info: json['info'] as String? ?? '',
      location: json['location'] as String? ?? '',
      candidateCount: (json['candidateCount'] as num?)?.toInt() ?? 0,
      driverState: json['driverState'] as String? ?? '',
      existingQueue: json['existingQueue'] as String? ?? '',
      suggestedName: json['suggestedName'] as String? ?? '',
      topCandidate: json['topCandidate'] is Map<String, dynamic>
          ? PpdCandidate.fromJson(json['topCandidate'] as Map<String, dynamic>)
          : null,
      matchedDriverName: match is Map<String, dynamic>
          ? (match['name'] as String? ?? '')
          : '',
      matchedDriverDisplayName: match is Map<String, dynamic>
          ? (match['displayName'] as String? ?? '')
          : '',
      matchedDriverNeedCompile: match is Map<String, dynamic>
          ? (match['needCompile'] as bool? ?? false)
          : false,
    );
  }
}

class DriverJobView {
  const DriverJobView({
    required this.id,
    required this.kind,
    required this.status,
    this.name = '',
    this.log = '',
    this.error = '',
    this.startedAt = '',
    this.finishedAt = '',
    this.result,
  });

  final String id;
  final String kind;
  final String status;
  final String name;
  final String log;
  final String error;
  final String startedAt;
  final String finishedAt;
  final Map<String, dynamic>? result;

  bool get isRunning => status == 'running';
  bool get isSucceeded => status == 'succeeded';

  factory DriverJobView.fromJson(Map<String, dynamic> json) => DriverJobView(
    id: json['id'] as String? ?? '',
    kind: json['kind'] as String? ?? '',
    status: json['status'] as String? ?? '',
    name: json['name'] as String? ?? '',
    log: json['log'] as String? ?? '',
    error: json['error'] as String? ?? '',
    startedAt: json['startedAt'] as String? ?? '',
    finishedAt: json['finishedAt'] as String? ?? '',
    result: json['result'] is Map<String, dynamic>
        ? Map<String, dynamic>.from(json['result'] as Map<String, dynamic>)
        : null,
  );
}

class CustomFontItem {
  const CustomFontItem({
    required this.name,
    required this.displayName,
    this.family = '',
    this.subfamily = '',
    this.format = '',
    this.sizeBytes = 0,
    this.updatedAt = '',
  });

  final String name;
  final String displayName;
  final String family;
  final String subfamily;
  final String format;
  final int sizeBytes;
  final String updatedAt;

  factory CustomFontItem.fromJson(Map<String, dynamic> json) => CustomFontItem(
    name: json['name'] as String? ?? '',
    displayName:
        json['displayName'] as String? ?? (json['name'] as String? ?? ''),
    family: json['family'] as String? ?? '',
    subfamily: json['subfamily'] as String? ?? '',
    format: json['format'] as String? ?? '',
    sizeBytes: (json['sizeBytes'] as num?)?.toInt() ?? 0,
    updatedAt: json['updatedAt'] as String? ?? '',
  );
}

class FontListResponse {
  const FontListResponse({
    this.fontDir = '',
    this.customFonts = const [],
    this.totalSystemFamilies = 0,
  });

  final String fontDir;
  final List<CustomFontItem> customFonts;
  final int totalSystemFamilies;

  factory FontListResponse.fromJson(Map<String, dynamic> json) =>
      FontListResponse(
        fontDir: json['fontDir'] as String? ?? '',
        customFonts: (json['customFonts'] as List<dynamic>? ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(CustomFontItem.fromJson)
            .toList(),
        totalSystemFamilies:
            (json['totalSystemFamilies'] as num?)?.toInt() ?? 0,
      );
}

class CatalogFont {
  const CatalogFont({
    required this.id,
    required this.name,
    this.family = '',
    this.fileName = '',
    this.license = '',
    this.homepage = '',
    this.sizeBytes = 0,
    this.downloadUrl = '',
    this.substitutes = const [],
    this.installed = false,
  });

  final String id;
  final String name;
  final String family;
  final String fileName;
  final String license;
  final String homepage;
  final int sizeBytes;
  final String downloadUrl;
  final List<String> substitutes;
  final bool installed;

  factory CatalogFont.fromJson(Map<String, dynamic> json) => CatalogFont(
    id: json['id'] as String? ?? '',
    name: json['name'] as String? ?? '',
    family: json['family'] as String? ?? '',
    fileName: json['fileName'] as String? ?? '',
    license: json['license'] as String? ?? '',
    homepage: json['homepage'] as String? ?? '',
    sizeBytes: (json['sizeBytes'] as num?)?.toInt() ?? 0,
    downloadUrl: json['downloadUrl'] as String? ?? '',
    substitutes: _stringList(json['substitutes']),
    installed: json['installed'] as bool? ?? false,
  );
}

class FontSuggestion {
  const FontSuggestion({
    required this.font,
    this.installId = '',
    this.installName = '',
    this.downloadUrl = '',
    this.homepage = '',
    this.searchUrl = '',
    this.installed = false,
  });

  final String font;
  final String installId;
  final String installName;
  final String downloadUrl;
  final String homepage;
  final String searchUrl;
  final bool installed;

  factory FontSuggestion.fromJson(Map<String, dynamic> json) => FontSuggestion(
    font: json['font'] as String? ?? '',
    installId: json['installId'] as String? ?? '',
    installName: json['installName'] as String? ?? '',
    downloadUrl: json['downloadUrl'] as String? ?? '',
    homepage: json['homepage'] as String? ?? '',
    searchUrl: json['searchUrl'] as String? ?? '',
    installed: json['installed'] as bool? ?? false,
  );
}

class DocumentComponentStatus {
  const DocumentComponentStatus({
    this.sha256 = '',
    this.size = 0,
    this.downloadUrl = '',
    this.downloadUrls = const [],
    this.installed = false,
    this.automatic = false,
    this.offline = false,
  });

  final String sha256;
  final int size;
  final String downloadUrl;
  final List<String> downloadUrls;
  final bool installed;
  final bool automatic;
  final bool offline;

  factory DocumentComponentStatus.fromJson(Map<String, dynamic> json) =>
      DocumentComponentStatus(
        sha256: json['sha256'] as String? ?? '',
        size: (json['size'] as num?)?.toInt() ?? 0,
        downloadUrl: json['downloadURL'] as String? ?? '',
        downloadUrls: _stringList(json['downloadURLs']),
        installed: json['installed'] as bool? ?? false,
        automatic: json['automatic'] as bool? ?? false,
        offline: json['offline'] as bool? ?? false,
      );
}

enum QueuedItemStatus { pending, printing, printed, failed }

class QueuedFileItem {
  const QueuedFileItem({
    required this.id,
    required this.path,
    required this.filename,
    this.mimeType = '',
    this.sizeBytes = 0,
    this.source = 'local',
    required this.addedAt,
    this.rotation = 0,
    this.estimatedPages,
    this.status = QueuedItemStatus.pending,
    this.errorMessage = '',
    this.jobId = '',
  });

  final String id;
  final String path;
  final String filename;
  final String mimeType;
  final int sizeBytes;
  final String source;
  final DateTime addedAt;
  final int rotation;
  final int? estimatedPages;
  final QueuedItemStatus status;
  final String errorMessage;
  final String jobId;

  String get extension {
    final dot = filename.lastIndexOf('.');
    return dot < 0 ? '' : filename.substring(dot + 1).toLowerCase();
  }

  bool get isImage =>
      mimeType.startsWith('image/') ||
      const {'jpg', 'jpeg', 'png', 'webp', 'bmp', 'gif', 'heic', 'heif'}
          .contains(extension);

  bool get isPdf => mimeType == 'application/pdf' || extension == 'pdf';

  QueuedFileItem copyWith({
    String? id,
    String? path,
    String? filename,
    String? mimeType,
    int? sizeBytes,
    String? source,
    DateTime? addedAt,
    int? rotation,
    int? estimatedPages,
    QueuedItemStatus? status,
    String? errorMessage,
    String? jobId,
  }) => QueuedFileItem(
    id: id ?? this.id,
    path: path ?? this.path,
    filename: filename ?? this.filename,
    mimeType: mimeType ?? this.mimeType,
    sizeBytes: sizeBytes ?? this.sizeBytes,
    source: source ?? this.source,
    addedAt: addedAt ?? this.addedAt,
    rotation: rotation ?? this.rotation,
    estimatedPages: estimatedPages ?? this.estimatedPages,
    status: status ?? this.status,
    errorMessage: errorMessage ?? this.errorMessage,
    jobId: jobId ?? this.jobId,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'path': path,
    'filename': filename,
    'mimeType': mimeType,
    'sizeBytes': sizeBytes,
    'source': source,
    'addedAt': addedAt.toIso8601String(),
    'rotation': rotation,
    'estimatedPages': estimatedPages,
    'status': status.name,
    'errorMessage': errorMessage,
    'jobId': jobId,
  };

  factory QueuedFileItem.fromJson(Map<String, dynamic> json) => QueuedFileItem(
    id: json['id'] as String? ?? '',
    path: json['path'] as String? ?? '',
    filename: json['filename'] as String? ?? 'file',
    mimeType: json['mimeType'] as String? ?? '',
    sizeBytes: (json['sizeBytes'] as num?)?.toInt() ?? 0,
    source: json['source'] as String? ?? 'local',
    addedAt:
        DateTime.tryParse(json['addedAt'] as String? ?? '') ?? DateTime.now(),
    rotation: (json['rotation'] as num?)?.toInt() ?? 0,
    estimatedPages: (json['estimatedPages'] as num?)?.toInt(),
    status: QueuedItemStatus.values.firstWhere(
      (e) => e.name == json['status'],
      orElse: () => QueuedItemStatus.pending,
    ),
    errorMessage: json['errorMessage'] as String? ?? '',
    jobId: json['jobId'] as String? ?? '',
  );
}

List<String> _stringList(dynamic value) {
  if (value is! List) return const [];
  return value.map((e) => e?.toString() ?? '').where((e) => e.isNotEmpty).toList();
}
