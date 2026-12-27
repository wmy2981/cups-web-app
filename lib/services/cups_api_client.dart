import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;

import '../models/cups_models.dart';
import '../models/server_profile.dart';
import 'app_logger.dart';

class DownloadedFile {
  const DownloadedFile({
    required this.bytes,
    required this.filename,
    required this.contentType,
    this.preprocessStatus = '',
    this.missingFonts = const [],
  });

  final Uint8List bytes;
  final String filename;
  final String contentType;
  final String preprocessStatus;
  final List<String> missingFonts;
}

class CupsApiClient {
  CupsApiClient({
    required this.profile,
    http.Client? httpClient,
    AppLogger? logger,
    this.defaultTimeout = const Duration(seconds: 30),
    this.uploadTimeout = const Duration(seconds: 120),
  }) : _client = httpClient ?? http.Client(),
       _logger = logger ?? AppLogger.instance;

  final ServerProfile profile;
  final http.Client _client;
  final AppLogger _logger;
  final Duration defaultTimeout;
  final Duration uploadTimeout;

  String get baseUrl => profile.normalizedBaseUrl;

  Map<String, String> _headers({bool jsonContent = false, bool auth = true}) {
    final headers = <String, String>{'Accept': 'application/json'};
    if (jsonContent) {
      headers['Content-Type'] = 'application/json; charset=utf-8';
    }
    if (auth && profile.apiToken.trim().isNotEmpty) {
      final token = profile.apiToken.trim();
      if (profile.useXApiKeyHeader) {
        headers['X-API-Key'] = token;
      } else {
        headers['Authorization'] = 'Bearer $token';
      }
    }
    return headers;
  }

  Uri _uri(String path, [Map<String, String>? queryParameters]) {
    if (baseUrl.isEmpty) {
      throw const CupsApiException('请先配置服务器地址');
    }
    final normalizedPath = path.startsWith('/') ? path : '/$path';
    final parsed = Uri.parse('$baseUrl$normalizedPath');
    if (queryParameters == null || queryParameters.isEmpty) return parsed;
    final clean = Map<String, String>.fromEntries(
      queryParameters.entries.where((e) => e.value.isNotEmpty),
    );
    return parsed.replace(queryParameters: clean.isEmpty ? null : clean);
  }

  Future<dynamic> _requestJson(
    String method,
    String path, {
    Map<String, String>? query,
    Object? body,
    bool auth = true,
    Duration? timeout,
  }) async {
    final stopwatch = Stopwatch()..start();
    try {
      final req = http.Request(method, _uri(path, query));
      req.headers.addAll(_headers(jsonContent: body != null, auth: auth));
      if (body != null) {
        req.body = jsonEncode(body);
      }
      final streamed = await _client
          .send(req)
          .timeout(timeout ?? defaultTimeout);
      final res = await http.Response.fromStream(streamed);
      _checkError(res);
      _logger.debug(
        'API',
        '$method $path → ${res.statusCode} '
            '(${stopwatch.elapsedMilliseconds}ms)',
      );
      if (res.bodyBytes.isEmpty) return const <String, dynamic>{};
      return jsonDecode(utf8.decode(res.bodyBytes));
    } on MissingFontsException {
      _logger.warn(
        'API',
        '$method $path → 缺少字体 (${stopwatch.elapsedMilliseconds}ms)',
      );
      rethrow;
    } catch (e, st) {
      _logger.error(
        'API',
        '$method $path 请求失败 (${stopwatch.elapsedMilliseconds}ms)',
        error: e,
        stackTrace: st,
      );
      rethrow;
    }
  }

  Future<DownloadedFile> _requestBinary(
    String path, {
    Map<String, String>? query,
    String fallbackFilename = 'download.bin',
    Duration? timeout,
  }) async {
    final stopwatch = Stopwatch()..start();
    try {
      final req = http.Request('GET', _uri(path, query));
      req.headers.addAll(_headers(auth: true));
      final streamed = await _client
          .send(req)
          .timeout(timeout ?? uploadTimeout);
      final res = await http.Response.fromStream(streamed);
      _checkError(res);
      _logger.debug(
        'API',
        'GET $path → ${res.statusCode} (${res.bodyBytes.length} B, '
            '${stopwatch.elapsedMilliseconds}ms)',
      );
      return DownloadedFile(
        bytes: res.bodyBytes,
        filename: _parseDispositionFilename(
          res.headers['content-disposition'],
          fallbackFilename,
        ),
        contentType:
            res.headers['content-type'] ?? 'application/octet-stream',
        preprocessStatus: res.headers['x-preprocess-status'] ?? '',
      );
    } on MissingFontsException {
      _logger.warn(
        'API',
        'GET $path → 缺少字体 (${stopwatch.elapsedMilliseconds}ms)',
      );
      rethrow;
    } catch (e, st) {
      _logger.error(
        'API',
        'GET $path 下载失败 (${stopwatch.elapsedMilliseconds}ms)',
        error: e,
        stackTrace: st,
      );
      rethrow;
    }
  }

  Future<http.Response> _sendMultipart(
    http.MultipartRequest req, {
    Duration? timeout,
  }) async {
    final stopwatch = Stopwatch()..start();
    try {
      req.headers.addAll(_headers(auth: true));
      final streamed = await _client
          .send(req)
          .timeout(timeout ?? uploadTimeout);
      final res = await http.Response.fromStream(streamed);
      _checkError(res);
      _logger.debug(
        'API',
        '${req.method} ${req.url.path} → ${res.statusCode} '
            '(${stopwatch.elapsedMilliseconds}ms)',
      );
      return res;
    } on MissingFontsException {
      _logger.warn(
        'API',
        '${req.method} ${req.url.path} → 缺少字体 '
            '(${stopwatch.elapsedMilliseconds}ms)',
      );
      rethrow;
    } catch (e, st) {
      _logger.error(
        'API',
        '${req.method} ${req.url.path} 上传失败 '
            '(${stopwatch.elapsedMilliseconds}ms)',
        error: e,
        stackTrace: st,
      );
      rethrow;
    }
  }

  void _checkError(http.Response res) {
    if (res.statusCode >= 200 && res.statusCode < 300) return;
    final bodyText = utf8.decode(res.bodyBytes, allowMalformed: true).trim();
    try {
      final parsed = jsonDecode(bodyText);
      if (parsed is Map<String, dynamic>) {
        final code = parsed['code'] as String?;
        final message =
            (parsed['message'] as String?) ??
            (parsed['error'] as String?) ??
            'HTTP ${res.statusCode}';
        if (code == 'MISSING_FONTS') {
          final fonts = (parsed['missingFonts'] as List<dynamic>? ?? const [])
              .map((e) => e.toString())
              .toList();
          throw MissingFontsException(message, missingFonts: fonts);
        }
        throw CupsApiException(
          message,
          statusCode: res.statusCode,
          code: code,
          jobId: parsed['jobId'] as String?,
        );
      }
    } on CupsApiException {
      rethrow;
    } catch (_) {
      // Fall through to plain text error.
    }
    throw CupsApiException(
      bodyText.isNotEmpty ? bodyText : 'HTTP ${res.statusCode}',
      statusCode: res.statusCode,
    );
  }

  String _parseDispositionFilename(String? header, String fallback) {
    if (header == null || header.isEmpty) return fallback;
    final starMatch = RegExp(
      r"filename\*=UTF-8''([^;\s]+)",
      caseSensitive: false,
    ).firstMatch(header);
    if (starMatch != null) {
      try {
        return Uri.decodeComponent(starMatch.group(1)!);
      } catch (_) {}
    }
    final plainMatch = RegExp(
      r'filename="?([^";]+)"?',
      caseSensitive: false,
    ).firstMatch(header);
    if (plainMatch != null && plainMatch.group(1)!.isNotEmpty) {
      return plainMatch.group(1)!;
    }
    return fallback;
  }

  List<String> _parseMissingFontsHeader(String? header) {
    if (header == null || header.trim().isEmpty) return const [];
    try {
      final decoded = utf8.decode(base64Decode(header.trim()));
      final parsed = jsonDecode(decoded);
      if (parsed is List) {
        return parsed
            .map((e) => e.toString().trim())
            .where((e) => e.isNotEmpty)
            .toList();
      }
    } catch (_) {}
    return const [];
  }

  void close() => _client.close();

  // ── Public & Auth / Account ──────────────────────────────────────────────

  Future<String> getVersion() async {
    final data = await _requestJson('GET', '/api/version', auth: false);
    if (data is Map<String, dynamic>) {
      return data['version'] as String? ?? 'unknown';
    }
    return 'unknown';
  }

  Future<PublicSettings> getPublicSettings() async {
    final data = await _requestJson(
      'GET',
      '/api/public-settings',
      auth: false,
    );
    return PublicSettings.fromJson(
      data is Map<String, dynamic> ? data : const {},
    );
  }

  Future<AuthConfig> getAuthConfig() async {
    final data = await _requestJson('GET', '/api/auth/config', auth: false);
    return data is Map<String, dynamic>
        ? AuthConfig.fromJson(data)
        : const AuthConfig();
  }

  Future<UserProfile> getMe() async {
    final data = await _requestJson('GET', '/api/me');
    return UserProfile.fromJson(data as Map<String, dynamic>);
  }

  Future<List<ApiKeyEntry>> listApiKeys() async {
    final data = await _requestJson('GET', '/api/api-keys');
    return (data as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(ApiKeyEntry.fromJson)
        .toList();
  }

  Future<Map<String, dynamic>> createApiKey({
    required String name,
    int? expiresInDays,
  }) async {
    final data = await _requestJson(
      'POST',
      '/api/api-keys',
      body: {
        'name': name,
        'expiresInDays': ?expiresInDays,
      },
    );
    return data as Map<String, dynamic>;
  }

  Future<void> deleteApiKey(int id) async {
    await _requestJson('DELETE', '/api/api-keys/$id');
  }

  // ── Printers ─────────────────────────────────────────────────────────────

  Future<List<Printer>> listPrinters() async {
    final data = await _requestJson('GET', '/api/printers');
    return (data as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(Printer.fromJson)
        .toList();
  }

  Future<PrinterInfo> getPrinterInfo(String printerUri) async {
    final data = await _requestJson(
      'GET',
      '/api/printer-info',
      query: {'uri': printerUri},
    );
    return PrinterInfo.fromJson(data as Map<String, dynamic>);
  }

  Future<PrinterOptions> getPrinterOptions(
    String printerUri, {
    bool force = false,
  }) async {
    final data = await _requestJson(
      'GET',
      '/api/printer-options',
      query: {'uri': printerUri, if (force) 'force': '1'},
    );
    return PrinterOptions.fromJson(data as Map<String, dynamic>);
  }

  // ── Print / Convert / Compose / Estimate / Preview ───────────────────────

  void _applyPrintFields(
    Map<String, String> fields,
    PrintSettings s, {
    bool includePrinter = true,
  }) {
    if (includePrinter && s.printerUri.isNotEmpty) {
      fields['printer'] = s.printerUri;
    }
    fields['sides'] = s.sides;
    fields['duplex'] = s.isDuplex.toString();
    fields['color'] = s.isColor.toString();
    fields['copies'] = s.copies.toString();
    fields['orientation'] = s.orientation;
    if (s.paperSize.isNotEmpty) fields['paper_size'] = s.paperSize;
    if (s.paperType.isNotEmpty) fields['paper_type'] = s.paperType;
    if (s.mediaSource.isNotEmpty) fields['media_source'] = s.mediaSource;
    if (s.effectivePrintScaling.isNotEmpty) {
      fields['print_scaling'] = s.effectivePrintScaling;
    }
    if (s.pageRange.trim().isNotEmpty) {
      fields['page_range'] = s.pageRange.trim();
    }
    if (s.pageSet.isNotEmpty) fields['page_set'] = s.pageSet;
    fields['mirror'] = s.mirror.toString();
    fields['photo_date_watermark'] = s.photoDateWatermark.toString();
    if (s.watermarkText.trim().isNotEmpty) {
      fields['watermark_text'] = s.watermarkText.trim();
    }
    fields['number_up'] = s.numberUp.toString();
    if (s.numberUp > 1) {
      fields['number_up_layout'] = s.numberUpLayout;
      fields['page_border'] = s.pageBorder;
    }
    if (s.invert) fields['invert'] = 'true';
    if (s.compressImages) fields['compress_images'] = 'true';
    if (s.imagesPerPage > 1) fields['per_page'] = s.imagesPerPage.toString();
    if (s.allowFontFallback) fields['allow_font_fallback'] = 'true';
    if (s.preprocess) {
      fields['preprocess'] = 'true';
      if (s.preprocessTimeoutSec > 0) {
        fields['preprocess_timeout'] = s.preprocessTimeoutSec.toString();
      }
    }
    if (!s.driverOptions.isEmpty) {
      fields['driver_options'] = jsonEncode(s.driverOptions.toJson());
    }
    if (s.presetName.trim().isNotEmpty) {
      fields['preset_name'] = s.presetName.trim();
    }
  }

  Future<PrintResult> printFile({
    required File file,
    required PrintSettings settings,
    String? filename,
    int rotation = 0,
  }) async {
    final req = http.MultipartRequest('POST', _uri('/api/print'));
    _applyPrintFields(req.fields, settings);
    if (rotation != 0) {
      req.fields['rotations'] = jsonEncode([rotation]);
    }
    req.files.add(
      await http.MultipartFile.fromPath(
        'file',
        file.path,
        filename: filename ?? p.basename(file.path),
      ),
    );
    final res = await _sendMultipart(req);
    return PrintResult.fromJson(
      jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>,
    );
  }

  Future<PrintResult> printBytes({
    required Uint8List bytes,
    required String filename,
    required PrintSettings settings,
    int rotation = 0,
  }) async {
    final req = http.MultipartRequest('POST', _uri('/api/print'));
    _applyPrintFields(req.fields, settings);
    if (rotation != 0) {
      req.fields['rotations'] = jsonEncode([rotation]);
    }
    req.files.add(
      http.MultipartFile.fromBytes('file', bytes, filename: filename),
    );
    final res = await _sendMultipart(req);
    return PrintResult.fromJson(
      jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>,
    );
  }

  Future<PrintResult> printPhotos({
    required List<({File file, String filename, int rotation})> photos,
    required PrintSettings settings,
    String? mergedName,
  }) async {
    final req = http.MultipartRequest('POST', _uri('/api/print'));
    _applyPrintFields(req.fields, settings);
    req.fields['rotations'] = photos.map((e) => e.rotation).join(',');
    if (mergedName != null && mergedName.trim().isNotEmpty) {
      req.fields['name'] = mergedName.trim();
    }
    for (final item in photos) {
      req.files.add(
        await http.MultipartFile.fromPath(
          'files',
          item.file.path,
          filename: item.filename,
        ),
      );
    }
    final res = await _sendMultipart(req);
    return PrintResult.fromJson(
      jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>,
    );
  }

  Future<DownloadedFile> convertFile({
    required File file,
    String? filename,
    String orientation = 'auto',
    String paperSize = 'A4',
    bool normalize = false,
    bool invert = false,
    bool compressImages = false,
    bool photoDateWatermark = false,
    bool borderless = false,
    String printScaling = 'auto',
    bool allowFontFallback = false,
    bool preprocess = false,
    int preprocessTimeoutSec = 0,
    int rotation = 0,
    List<String?>? photoDates,
    String watermarkText = '',
    bool reverseEven = false,
    int? scalePercent,
  }) async {
    final req = http.MultipartRequest('POST', _uri('/api/convert'));
    req.fields['orientation'] = orientation;
    req.fields['paper_size'] = paperSize;
    if (normalize) req.fields['normalize'] = 'true';
    if (invert) req.fields['invert'] = 'true';
    if (compressImages) req.fields['compress_images'] = 'true';
    if (photoDateWatermark) req.fields['photo_date_watermark'] = 'true';
    if (borderless) req.fields['borderless'] = 'true';
    if (printScaling.isNotEmpty) req.fields['print_scaling'] = printScaling;
    if (allowFontFallback) req.fields['allow_font_fallback'] = 'true';
    if (watermarkText.trim().isNotEmpty) {
      req.fields['watermark_text'] = watermarkText.trim();
    }
    if (reverseEven) req.fields['reverse_even'] = 'true';
    if (scalePercent != null) {
      req.fields['scale_percent'] = scalePercent.toString();
    }
    if (preprocess) {
      req.fields['preprocess'] = 'true';
      if (preprocessTimeoutSec > 0) {
        req.fields['preprocess_timeout'] = preprocessTimeoutSec.toString();
      }
    }
    if (rotation != 0) req.fields['rotations'] = jsonEncode([rotation]);
    if (photoDates != null && photoDates.isNotEmpty) {
      req.fields['photo_dates'] = jsonEncode(photoDates);
    }
    req.files.add(
      await http.MultipartFile.fromPath(
        'file',
        file.path,
        filename: filename ?? p.basename(file.path),
      ),
    );
    final res = await _sendMultipart(req);
    return DownloadedFile(
      bytes: res.bodyBytes,
      filename: _parseDispositionFilename(
        res.headers['content-disposition'],
        '${p.basenameWithoutExtension(filename ?? file.path)}.pdf',
      ),
      contentType: res.headers['content-type'] ?? 'application/pdf',
      preprocessStatus: res.headers['x-preprocess-status'] ?? '',
      missingFonts: _parseMissingFontsHeader(res.headers['x-missing-fonts']),
    );
  }

  Future<DownloadedFile> convertBytes({
    required Uint8List bytes,
    required String filename,
    String orientation = 'auto',
    String paperSize = 'A4',
    bool allowFontFallback = false,
    bool preprocess = false,
    int preprocessTimeoutSec = 0,
  }) async {
    final req = http.MultipartRequest('POST', _uri('/api/convert'));
    req.fields['orientation'] = orientation;
    req.fields['paper_size'] = paperSize;
    if (allowFontFallback) req.fields['allow_font_fallback'] = 'true';
    if (preprocess) {
      req.fields['preprocess'] = 'true';
      if (preprocessTimeoutSec > 0) {
        req.fields['preprocess_timeout'] = preprocessTimeoutSec.toString();
      }
    }
    req.files.add(
      http.MultipartFile.fromBytes('file', bytes, filename: filename),
    );
    final res = await _sendMultipart(req);
    return DownloadedFile(
      bytes: res.bodyBytes,
      filename: _parseDispositionFilename(
        res.headers['content-disposition'],
        '${p.basenameWithoutExtension(filename)}.pdf',
      ),
      contentType: res.headers['content-type'] ?? 'application/pdf',
      preprocessStatus: res.headers['x-preprocess-status'] ?? '',
      missingFonts: _parseMissingFontsHeader(res.headers['x-missing-fonts']),
    );
  }

  Future<DownloadedFile> convertMultipleImages({
    required List<({File file, String filename, int rotation})> images,
    String orientation = 'auto',
    String paperSize = 'A4',
    int perPage = 1,
    bool invert = false,
    bool compressImages = false,
    bool photoDateWatermark = false,
    bool borderless = false,
    String printScaling = 'auto',
    String name = '合并图片.pdf',
    List<String?>? photoDates,
    bool allowFontFallback = false,
    bool preprocess = false,
    int preprocessTimeoutSec = 0,
  }) async {
    final req = http.MultipartRequest('POST', _uri('/api/convert'));
    req.fields['orientation'] = orientation;
    req.fields['paper_size'] = paperSize;
    req.fields['per_page'] = perPage.toString();
    req.fields['rotations'] = images.map((e) => e.rotation).join(',');
    req.fields['name'] = name;
    if (invert) req.fields['invert'] = 'true';
    if (compressImages) req.fields['compress_images'] = 'true';
    if (photoDateWatermark) req.fields['photo_date_watermark'] = 'true';
    if (borderless) req.fields['borderless'] = 'true';
    if (printScaling.isNotEmpty) req.fields['print_scaling'] = printScaling;
    if (photoDates != null && photoDates.isNotEmpty) {
      req.fields['photo_dates'] = jsonEncode(photoDates);
    }
    if (allowFontFallback) req.fields['allow_font_fallback'] = 'true';
    if (preprocess) {
      req.fields['preprocess'] = 'true';
      if (preprocessTimeoutSec > 0) {
        req.fields['preprocess_timeout'] = preprocessTimeoutSec.toString();
      }
    }
    for (final item in images) {
      req.files.add(
        await http.MultipartFile.fromPath(
          'files',
          item.file.path,
          filename: item.filename,
        ),
      );
    }
    final res = await _sendMultipart(req);
    return DownloadedFile(
      bytes: res.bodyBytes,
      filename: _parseDispositionFilename(
        res.headers['content-disposition'],
        name,
      ),
      contentType: 'application/pdf',
      preprocessStatus: res.headers['x-preprocess-status'] ?? '',
    );
  }

  Future<DownloadedFile> compose({
    required String mode, // 'invoice' | 'id_card'
    required List<({File file, String filename})> files,
    String paper = 'A4',
  }) async {
    final req = http.MultipartRequest('POST', _uri('/api/compose'));
    req.fields['mode'] = mode;
    if (mode == 'id_card') {
      req.fields['paper'] = paper;
    }
    for (final item in files) {
      req.files.add(
        await http.MultipartFile.fromPath(
          'files',
          item.file.path,
          filename: item.filename,
        ),
      );
    }
    final res = await _sendMultipart(req);
    return DownloadedFile(
      bytes: res.bodyBytes,
      filename: _parseDispositionFilename(
        res.headers['content-disposition'],
        mode == 'invoice' ? '发票拼版.pdf' : '证件排版.pdf',
      ),
      contentType: 'application/pdf',
    );
  }

  Future<EstimateResult> estimatePages(File file, {String? filename}) async {
    final req = http.MultipartRequest('POST', _uri('/api/estimate'));
    req.files.add(
      await http.MultipartFile.fromPath(
        'file',
        file.path,
        filename: filename ?? p.basename(file.path),
      ),
    );
    final res = await _sendMultipart(req);
    return EstimateResult.fromJson(
      jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>,
    );
  }

  Future<PreviewPageResult> previewPdfPage({
    required Uint8List pdfBytes,
    required String filename,
    int page = 1,
    bool preprocess = false,
    int preprocessTimeoutSec = 0,
  }) async {
    final req = http.MultipartRequest('POST', _uri('/api/preview-page'));
    req.fields['page'] = page.toString();
    if (preprocess) {
      req.fields['preprocess'] = 'true';
      if (preprocessTimeoutSec > 0) {
        req.fields['preprocess_timeout'] = preprocessTimeoutSec.toString();
      }
    }
    req.files.add(
      http.MultipartFile.fromBytes('file', pdfBytes, filename: filename),
    );
    final res = await _sendMultipart(req);
    final pageCountHeader = res.headers['x-page-count'];
    return PreviewPageResult(
      pngBytes: res.bodyBytes,
      pageCount: pageCountHeader != null ? int.tryParse(pageCountHeader) : null,
      preprocessStatus: res.headers['x-preprocess-status'] ?? '',
    );
  }

  // ── Print Presets & Default ──────────────────────────────────────────────

  Future<List<PrintPreset>> listPrintPresets() async {
    final data = await _requestJson('GET', '/api/print-presets');
    return (data as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(PrintPreset.fromJson)
        .toList();
  }

  Future<PrintPreset> createPrintPreset({
    required String name,
    required Map<String, dynamic> settings,
  }) async {
    final data = await _requestJson(
      'POST',
      '/api/print-presets',
      body: {'name': name, 'settings': settings},
    );
    return PrintPreset.fromJson(data as Map<String, dynamic>);
  }

  Future<PrintPreset> updatePrintPreset(
    int id, {
    String? name,
    Map<String, dynamic>? settings,
  }) async {
    final data = await _requestJson(
      'PUT',
      '/api/print-presets/$id',
      body: {
        'name': ?name,
        'settings': ?settings,
      },
    );
    return PrintPreset.fromJson(data as Map<String, dynamic>);
  }

  Future<void> deletePrintPreset(int id) async {
    await _requestJson('DELETE', '/api/print-presets/$id');
  }

  Future<PrintPreset?> getDefaultPrintPreset() async {
    final data = await _requestJson('GET', '/api/print-default');
    if (data is Map<String, dynamic> &&
        data['preset'] is Map<String, dynamic>) {
      return PrintPreset.fromJson(data['preset'] as Map<String, dynamic>);
    }
    return null;
  }

  Future<PrintPreset?> adminSetDefaultPrintPreset(int presetId) async {
    final data = await _requestJson(
      'PUT',
      '/api/admin/print-default',
      body: {'presetId': presetId},
    );
    if (data is Map<String, dynamic> &&
        data['preset'] is Map<String, dynamic>) {
      return PrintPreset.fromJson(data['preset'] as Map<String, dynamic>);
    }
    return null;
  }

  // ── Print Records & Active CUPS Jobs ─────────────────────────────────────

  Future<List<PrintRecord>> listPrintRecords({
    String? startDate,
    String? endDate,
    bool adminAll = false,
    String? username,
  }) async {
    final path = adminAll ? '/api/admin/print-records' : '/api/print-records';
    final data = await _requestJson(
      'GET',
      path,
      query: {
        if (startDate != null && startDate.isNotEmpty) 'start': startDate,
        if (endDate != null && endDate.isNotEmpty) 'end': endDate,
        if (adminAll && username != null && username.isNotEmpty)
          'username': username,
      },
    );
    return (data as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(PrintRecord.fromJson)
        .toList();
  }

  Future<DownloadedFile> downloadPrintRecordFile(
    int id, {
    String fallbackFilename = 'record.pdf',
    bool renderedVariant = false,
    int? sourceIndex,
  }) async {
    return _requestBinary(
      '/api/print-records/$id/file',
      query: {
        if (renderedVariant) 'variant': 'rendered',
        if (sourceIndex != null) 'source': sourceIndex.toString(),
      },
      fallbackFilename: fallbackFilename,
    );
  }

  Future<PrintResult> reprintRecord(
    int id, {
    required PrintSettings settings,
  }) async {
    final data = await _requestJson(
      'POST',
      '/api/print-records/$id/reprint',
      body: {
        'printer': settings.printerUri,
        'sides': settings.sides,
        'duplex': settings.isDuplex,
        'color': settings.isColor,
        'copies': settings.copies,
        'orientation': settings.orientation,
        'paperSize': settings.paperSize,
        'paperType': settings.paperType,
        'mediaSource': settings.mediaSource,
        'printScaling': settings.effectivePrintScaling,
        'pageRange': settings.pageRange,
        'pageSet': settings.pageSet,
        'mirror': settings.mirror,
        'photoDateWatermark': settings.photoDateWatermark,
        'watermarkText': settings.watermarkText,
        'numberUp': settings.numberUp,
        'numberUpLayout': settings.numberUpLayout,
        'pageBorder': settings.pageBorder,
        'imagesPerPage': settings.imagesPerPage,
        'invert': settings.invert,
        'compressImages': settings.compressImages,
        if (!settings.driverOptions.isEmpty)
          'driverOptions': settings.driverOptions.toJson(),
      },
      timeout: uploadTimeout,
    );
    return PrintResult.fromJson(data as Map<String, dynamic>);
  }

  Future<List<CupsJob>> listCupsJobs() async {
    final data = await _requestJson('GET', '/api/cups-jobs');
    return (data as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(CupsJob.fromJson)
        .toList();
  }

  Future<void> cancelCupsJob({
    required String printerUri,
    required int jobId,
  }) async {
    await _requestJson(
      'POST',
      '/api/cups-jobs/cancel',
      body: {'printerUri': printerUri, 'jobId': jobId},
    );
  }

  // ── Scheduled Prints & Bing Wallpaper ────────────────────────────────────

  Future<List<ScheduledPrint>> listScheduledPrints() async {
    final data = await _requestJson('GET', '/api/scheduled-prints');
    return (data as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(ScheduledPrint.fromJson)
        .toList();
  }

  Future<ScheduledPrint> createScheduledPrint({
    required String name,
    required PrintSettings printSettings,
    required String scheduleType, // once | daily | weekly | monthly
    String scheduleTime = '08:00',
    int scheduleWeekday = 1,
    int scheduleDay = 1,
    String runAt = '',
    String source = 'upload', // upload | bing
    List<({File file, String filename})> files = const [],
    bool isPhotoQueue = false,
    int photosPerRun = 1,
    bool loop = false,
    String startDate = '',
  }) async {
    final usePhotoFiles =
        source != 'bing' && (isPhotoQueue || files.length > 1);
    final safeSettings =
        (!usePhotoFiles &&
            source != 'bing' &&
            printSettings.orientation == 'auto')
        ? printSettings.copyWith(orientation: 'portrait')
        : printSettings;
    final req = http.MultipartRequest('POST', _uri('/api/scheduled-prints'));
    _applyPrintFields(req.fields, safeSettings);
    req.fields['name'] = name;
    req.fields['source'] = source;
    req.fields['schedule_type'] = scheduleType;
    if (scheduleTime.isNotEmpty) req.fields['schedule_time'] = scheduleTime;
    req.fields['schedule_weekday'] = scheduleWeekday.toString();
    req.fields['schedule_day'] = scheduleDay.toString();
    if (runAt.isNotEmpty) req.fields['run_at'] = runAt;
    req.fields['photos_per_run'] = photosPerRun.toString();
    req.fields['loop'] = loop.toString();
    if (startDate.isNotEmpty) req.fields['start_date'] = startDate;
    if (source != 'bing') {
      if (!usePhotoFiles && files.length == 1) {
        req.files.add(
          await http.MultipartFile.fromPath(
            'file',
            files.first.file.path,
            filename: files.first.filename,
          ),
        );
      } else {
        for (final f in files) {
          req.files.add(
            await http.MultipartFile.fromPath(
              'files',
              f.file.path,
              filename: f.filename,
            ),
          );
        }
      }
    }
    final res = await _sendMultipart(req);
    return ScheduledPrint.fromJson(
      jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>,
    );
  }

  Future<ScheduledPrint> updateScheduledPrint(
    int id,
    Map<String, dynamic> payload,
  ) async {
    final data = await _requestJson(
      'PUT',
      '/api/scheduled-prints/$id',
      body: payload,
    );
    return ScheduledPrint.fromJson(data as Map<String, dynamic>);
  }

  Future<void> deleteScheduledPrint(int id) async {
    await _requestJson('DELETE', '/api/scheduled-prints/$id');
  }

  Future<void> runScheduledPrintNow(int id) async {
    await _requestJson('POST', '/api/scheduled-prints/$id/run');
  }

  Future<Uint8List> getScheduledThumbnail(int id, int index) async {
    final res = await _requestBinary('/api/scheduled-prints/$id/files/$index');
    return res.bytes;
  }

  Future<BingWallpaper> getBingPreview() async {
    final data = await _requestJson('GET', '/api/scheduled-prints/bing/preview');
    return BingWallpaper.fromJson(data as Map<String, dynamic>);
  }

  Future<Uint8List> getBingImage(String imageUrlOrId) async {
    final path = imageUrlOrId.startsWith('/')
        ? imageUrlOrId
        : '/api/scheduled-prints/bing/image/$imageUrlOrId';
    final res = await _requestBinary(path, fallbackFilename: 'bing.jpg');
    return res.bytes;
  }

  // ── Remote SANE Scanner ──────────────────────────────────────────────────

  Future<List<ScanDevice>> listScanDevices({bool force = false}) async {
    final data = await _requestJson(
      'GET',
      '/api/scan/devices',
      query: {if (force) 'force': '1'},
      timeout: const Duration(seconds: 40),
    );
    final list = (data as Map<String, dynamic>)['devices'] as List<dynamic>? ??
        const [];
    return list
        .whereType<Map<String, dynamic>>()
        .map(ScanDevice.fromJson)
        .toList();
  }

  Future<ScanProbeResult> probeScanDevice(String device) async {
    final data = await _requestJson(
      'GET',
      '/api/scan/devices/probe',
      query: {'device': device},
      timeout: const Duration(seconds: 30),
    );
    return ScanProbeResult.fromJson(data as Map<String, dynamic>);
  }

  Future<Map<String, ScanOption>> getScanOptions(String device) async {
    final data = await _requestJson(
      'GET',
      '/api/scan/options',
      query: {'device': device},
      timeout: const Duration(seconds: 35),
    );
    final raw = (data as Map<String, dynamic>)['options']
        as Map<String, dynamic>? ??
        const {};
    return raw.map(
      (k, v) => MapEntry(k, ScanOption.fromJson(v as Map<String, dynamic>)),
    );
  }

  Future<ScanJobCreated> createScanJob({
    required String device,
    String mode = 'Color',
    String resolution = '150',
    String source = '',
    String format = 'png',
    String filename = '',
    int pages = 1,
    bool manual = false,
  }) async {
    final data = await _requestJson(
      'POST',
      '/api/scan/jobs',
      body: {
        'device': device,
        'mode': mode,
        'resolution': resolution,
        'source': source,
        'format': format,
        'filename': filename,
        if (pages > 1) 'pages': pages,
        if (manual) 'manual': true,
      },
    );
    return ScanJobCreated.fromJson(data as Map<String, dynamic>);
  }

  Future<ScanJobStatus> getScanJob(String jobId) async {
    final data = await _requestJson('GET', '/api/scan/jobs/$jobId');
    return ScanJobStatus.fromJson(data as Map<String, dynamic>);
  }

  Future<ScanJobStatus> continueScanJob(
    String jobId, {
    required String action,
    required String token,
  }) async {
    final data = await _requestJson(
      'POST',
      '/api/scan/jobs/$jobId/continue',
      body: {'action': action, 'token': token},
    );
    return ScanJobStatus.fromJson(data as Map<String, dynamic>);
  }

  Future<Uint8List> getScanPagePreview(String jobId, int page) async {
    final res = await _requestBinary(
      '/api/scan/jobs/$jobId/pages/$page/preview',
      fallbackFilename: 'page-$page.png',
    );
    return res.bytes;
  }

  Future<void> cancelScanJob(String jobId) async {
    await _requestJson('DELETE', '/api/scan/jobs/$jobId');
  }

  Future<List<ScanRecord>> listScanRecords({
    int limit = 200,
    String? startDate,
    String? endDate,
    String? username,
  }) async {
    final data = await _requestJson(
      'GET',
      '/api/scan/records',
      query: {
        'limit': limit.toString(),
        if (startDate != null && startDate.isNotEmpty) 'start': startDate,
        if (endDate != null && endDate.isNotEmpty) 'end': endDate,
        if (username != null && username.isNotEmpty) 'username': username,
      },
    );
    final list = (data as Map<String, dynamic>)['records'] as List<dynamic>? ??
        const [];
    return list
        .whereType<Map<String, dynamic>>()
        .map(ScanRecord.fromJson)
        .toList();
  }

  Future<DownloadedFile> downloadScanRecord(
    int id, {
    String fallbackFilename = 'scan.png',
  }) async {
    return _requestBinary(
      '/api/scan/records/$id/file',
      fallbackFilename: fallbackFilename,
    );
  }

  Future<void> deleteScanRecord(int id) async {
    await _requestJson('DELETE', '/api/scan/records/$id');
  }

  // ── Admin: Version Check, Users, Settings, Cleanup ───────────────────────

  Future<VersionCheckResult> adminVersionCheck() async {
    final data = await _requestJson('GET', '/api/admin/version-check');
    return VersionCheckResult.fromJson(data as Map<String, dynamic>);
  }

  Future<List<AdminUser>> adminListUsers() async {
    final data = await _requestJson('GET', '/api/admin/users');
    return (data as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(AdminUser.fromJson)
        .toList();
  }

  Future<AdminUser> adminCreateUser({
    required String username,
    required String password,
    String role = 'user',
    String contactName = '',
    String phone = '',
    String email = '',
  }) async {
    final data = await _requestJson(
      'POST',
      '/api/admin/users',
      body: {
        'username': username,
        'password': password,
        'role': role,
        'contactName': contactName,
        'phone': phone,
        'email': email,
      },
    );
    return AdminUser.fromJson(data as Map<String, dynamic>);
  }

  Future<AdminUser> adminUpdateUser(
    int id, {
    required String username,
    String password = '',
    String role = 'user',
    String contactName = '',
    String phone = '',
    String email = '',
  }) async {
    final data = await _requestJson(
      'PUT',
      '/api/admin/users/$id',
      body: {
        'username': username,
        'password': password,
        'role': role,
        'contactName': contactName,
        'phone': phone,
        'email': email,
      },
    );
    return AdminUser.fromJson(data as Map<String, dynamic>);
  }

  Future<void> adminDeleteUser(int id) async {
    await _requestJson('DELETE', '/api/admin/users/$id');
  }

  Future<AdminSettings> adminGetSettings() async {
    final data = await _requestJson('GET', '/api/admin/settings');
    return AdminSettings.fromJson(data as Map<String, dynamic>);
  }

  Future<void> adminUpdateSettings(AdminSettings settings) async {
    await _requestJson('PUT', '/api/admin/settings', body: settings.toJson());
  }

  Future<int> adminCleanup() async {
    final data = await _requestJson('POST', '/api/admin/cleanup');
    return ((data as Map<String, dynamic>)['deleted'] as num?)?.toInt() ?? 0;
  }

  // ── Admin: Drivers & Printer Setup ───────────────────────────────────────

  Future<DriversOverview> adminListDrivers() async {
    final data = await _requestJson('GET', '/api/admin/drivers');
    return DriversOverview.fromJson(data as Map<String, dynamic>);
  }

  Future<String> adminInstallDriver(String name) async {
    final data = await _requestJson(
      'POST',
      '/api/admin/drivers/install',
      body: {'name': name},
    );
    return (data as Map<String, dynamic>)['jobId'] as String? ?? '';
  }

  Future<String> adminRemoveDriver(String name) async {
    final data = await _requestJson(
      'POST',
      '/api/admin/drivers/remove',
      body: {'name': name},
    );
    return (data as Map<String, dynamic>)['jobId'] as String? ?? '';
  }

  Future<String> adminPrepareHplipPlugin() async {
    final data = await _requestJson(
      'POST',
      '/api/admin/drivers/hplip-plugin/prepare',
    );
    return (data as Map<String, dynamic>)['jobId'] as String? ?? '';
  }

  Future<String> adminInstallHplipPlugin({
    required bool acceptedLicense,
    required String digest,
  }) async {
    final data = await _requestJson(
      'POST',
      '/api/admin/drivers/hplip-plugin/install',
      body: {'acceptedLicense': acceptedLicense, 'digest': digest},
    );
    return (data as Map<String, dynamic>)['jobId'] as String? ?? '';
  }

  Future<List<DetectedPrinter>> adminDetectPrinters() async {
    final data = await _requestJson(
      'GET',
      '/api/admin/drivers/detect',
      timeout: const Duration(seconds: 40),
    );
    return (data as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(DetectedPrinter.fromJson)
        .toList();
  }

  Future<PpdCandidatesResponse> adminListPpdCandidates({
    required String deviceUri,
    String deviceId = '',
    String manufacturer = '',
    String model = '',
    int limit = 12,
  }) async {
    final data = await _requestJson(
      'GET',
      '/api/admin/drivers/ppds',
      query: {
        'deviceUri': deviceUri,
        'deviceId': deviceId,
        'manufacturer': manufacturer,
        'model': model,
        'limit': limit.toString(),
      },
      timeout: const Duration(seconds: 30),
    );
    return PpdCandidatesResponse.fromJson(data as Map<String, dynamic>);
  }

  Future<DriverUploadResult> adminUploadDriver(
    File file, {
    String? filename,
  }) async {
    final req = http.MultipartRequest('POST', _uri('/api/admin/drivers/upload'));
    req.files.add(
      await http.MultipartFile.fromPath(
        'file',
        file.path,
        filename: filename ?? p.basename(file.path),
      ),
    );
    final res = await _sendMultipart(req);
    return DriverUploadResult.fromJson(
      jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>,
    );
  }

  Future<String> adminSetupPrinter({
    required String deviceUri,
    String driverName = '',
    String manufacturer = '',
    String model = '',
    String deviceId = '',
    String ppdUri = '',
    String printerName = '',
    bool allowRaw = false,
  }) async {
    final data = await _requestJson(
      'POST',
      '/api/admin/drivers/setup',
      body: {
        'deviceUri': deviceUri,
        'driverName': driverName,
        'manufacturer': manufacturer,
        'model': model,
        'deviceId': deviceId,
        'ppdUri': ppdUri,
        'printerName': printerName,
        'allowRaw': allowRaw,
      },
    );
    return (data as Map<String, dynamic>)['jobId'] as String? ?? '';
  }

  Future<DriverJobView> adminGetDriverJob(String jobId) async {
    final data = await _requestJson('GET', '/api/admin/drivers/jobs/$jobId');
    return DriverJobView.fromJson(data as Map<String, dynamic>);
  }

  Future<FnosQueuesResponse> adminListFnosQueues() async {
    final data = await _requestJson('GET', '/api/admin/drivers/queues');
    return FnosQueuesResponse.fromJson(data as Map<String, dynamic>);
  }

  Future<void> adminSetFnosQueueSharing(String name, bool shared) async {
    await _requestJson(
      'PUT',
      '/api/admin/drivers/queues/$name/sharing',
      body: {'shared': shared},
    );
  }

  // ── Admin: Windows Shared Printer (SMB) ──────────────────────────────────

  Future<void> adminTestSmbPrinter({
    required String server,
    required String share,
    String domain = '',
    required String username,
    required String password,
  }) async {
    await _requestJson(
      'POST',
      '/api/admin/drivers/smb/test',
      body: {
        'server': server,
        'share': share,
        'domain': domain,
        'username': username,
        'password': password,
      },
      timeout: const Duration(seconds: 25),
    );
  }

  Future<List<SmbDriverModel>> adminSearchSmbModels(String query) async {
    final data = await _requestJson(
      'GET',
      '/api/admin/drivers/smb/models',
      query: {'q': query},
      timeout: const Duration(seconds: 30),
    );
    return (data as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(SmbDriverModel.fromJson)
        .toList();
  }

  Future<String> adminSetupSmbPrinter({
    required String server,
    required String share,
    String domain = '',
    required String username,
    required String password,
    required String queue,
    required String model,
  }) async {
    final data = await _requestJson(
      'POST',
      '/api/admin/drivers/smb/setup',
      body: {
        'server': server,
        'share': share,
        'domain': domain,
        'username': username,
        'password': password,
        'queue': queue,
        'model': model,
      },
      timeout: const Duration(seconds: 30),
    );
    return (data as Map<String, dynamic>)['jobId'] as String? ?? '';
  }

  // ── Open-Source Font Catalog & Suggestions (All Signed-In Users) ─────────

  Future<List<CatalogFont>> listFontCatalog() async {
    final data = await _requestJson('GET', '/api/fonts/catalog');
    return (data as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(CatalogFont.fromJson)
        .toList();
  }

  Future<List<FontSuggestion>> suggestFonts(List<String> fonts) async {
    final data = await _requestJson(
      'POST',
      '/api/fonts/suggest',
      body: {'fonts': fonts},
    );
    return (data as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(FontSuggestion.fromJson)
        .toList();
  }

  Future<Map<String, dynamic>> installCatalogFont(String id) async {
    final data = await _requestJson(
      'POST',
      '/api/fonts/install',
      body: {'id': id},
      timeout: const Duration(minutes: 5),
    );
    return data is Map<String, dynamic> ? data : const {};
  }

  Future<Map<String, dynamic>> uploadUserFonts(
    List<({File file, String filename})> fonts,
  ) async {
    final req = http.MultipartRequest('POST', _uri('/api/fonts/upload'));
    for (final f in fonts) {
      req.files.add(
        await http.MultipartFile.fromPath(
          'files',
          f.file.path,
          filename: f.filename,
        ),
      );
    }
    final res = await _sendMultipart(req);
    return jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
  }

  // ── Admin: Document Component (WASM) ─────────────────────────────────────

  Future<DocumentComponentStatus> adminGetDocumentComponent() async {
    final data = await _requestJson('GET', '/api/admin/document-component');
    return DocumentComponentStatus.fromJson(data as Map<String, dynamic>);
  }

  Future<DocumentComponentStatus> adminConfigureDocumentComponent({
    required bool automatic,
  }) async {
    final data = await _requestJson(
      'PUT',
      '/api/admin/document-component',
      body: {'automatic': automatic},
    );
    return DocumentComponentStatus.fromJson(data as Map<String, dynamic>);
  }

  Future<DocumentComponentStatus> adminDownloadDocumentComponent() async {
    final data = await _requestJson(
      'POST',
      '/api/admin/document-component/download',
      timeout: const Duration(seconds: 120),
    );
    return DocumentComponentStatus.fromJson(data as Map<String, dynamic>);
  }

  Future<DocumentComponentStatus> adminUploadDocumentComponent(
    Uint8List bytes,
  ) async {
    final stopwatch = Stopwatch()..start();
    try {
      final req = http.Request('POST', _uri('/api/admin/document-component/upload'));
      req.headers.addAll(_headers(auth: true));
      req.headers['Content-Type'] = 'application/octet-stream';
      req.bodyBytes = bytes;
      final streamed = await _client.send(req).timeout(uploadTimeout);
      final res = await http.Response.fromStream(streamed);
      _checkError(res);
      _logger.debug(
        'API',
        'POST /api/admin/document-component/upload → ${res.statusCode} '
            '(${stopwatch.elapsedMilliseconds}ms)',
      );
      return DocumentComponentStatus.fromJson(
        jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>,
      );
    } catch (e, st) {
      _logger.error(
        'API',
        'POST /api/admin/document-component/upload 上传失败',
        error: e,
        stackTrace: st,
      );
      rethrow;
    }
  }

  // ── Admin: Custom Fonts ──────────────────────────────────────────────────

  Future<FontListResponse> adminListFonts() async {
    final data = await _requestJson('GET', '/api/admin/fonts');
    return FontListResponse.fromJson(data as Map<String, dynamic>);
  }

  Future<Map<String, dynamic>> adminUploadFonts(
    List<({File file, String filename})> fonts,
  ) async {
    final req = http.MultipartRequest('POST', _uri('/api/admin/fonts/upload'));
    for (final f in fonts) {
      req.files.add(
        await http.MultipartFile.fromPath(
          'files',
          f.file.path,
          filename: f.filename,
        ),
      );
    }
    final res = await _sendMultipart(req);
    return jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
  }

  Future<void> adminDeleteFont(String name) async {
    await _requestJson(
      'DELETE',
      '/api/admin/fonts/${Uri.encodeComponent(name)}',
    );
  }

  Future<int> adminRefreshFonts() async {
    final data = await _requestJson('POST', '/api/admin/fonts/refresh');
    return ((data as Map<String, dynamic>)['totalSystemFamilies'] as num?)
            ?.toInt() ??
        0;
  }
}
