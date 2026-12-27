import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';

import 'app_logger.dart';

/// Installed app version as `vX.Y.Z`, resolved from the package metadata at
/// startup so the value shown in the app always matches `pubspec.yaml`.
String appCurrentVersion = '';

/// Fills [appCurrentVersion] from the platform package info. Safe to call
/// once before `runApp`; leaves the placeholder when the platform fails.
Future<void> initAppVersion() async {
  try {
    final info = await PackageInfo.fromPlatform();
    appCurrentVersion = 'v${info.version}';
  } catch (_) {}
}

/// GitHub repository used for App release update checks.
const String appGitHubRepo = 'wmy2981/cups-web-app';
const String appReleasesUrl = 'https://github.com/$appGitHubRepo/releases';
const String appLatestReleaseApiUrl =
    'https://api.github.com/repos/$appGitHubRepo/releases/latest';

class AppUpdateInfo {
  const AppUpdateInfo({
    required this.currentVersion,
    required this.latestVersion,
    required this.hasUpdate,
    required this.releaseUrl,
    this.releaseName = '',
    this.releaseNotes = '',
    this.publishedAt = '',
    required this.checkedAt,
  });

  final String currentVersion;
  final String latestVersion;
  final bool hasUpdate;
  final String releaseUrl;
  final String releaseName;
  final String releaseNotes;
  final String publishedAt;
  final DateTime checkedAt;
}

class AppUpdateException implements Exception {
  const AppUpdateException(this.message);
  final String message;

  @override
  String toString() => message;
}

/// Compares two SemVer 2.0.0 strings (optional leading `v` and `+build` metadata).
/// Returns negative if [a] < [b], 0 if equal, positive if [a] > [b].
int compareSemVer(String a, String b) {
  final pa = _ParsedSemVer.parse(a);
  final pb = _ParsedSemVer.parse(b);
  if (pa.major != pb.major) return pa.major.compareTo(pb.major);
  if (pa.minor != pb.minor) return pa.minor.compareTo(pb.minor);
  if (pa.patch != pb.patch) return pa.patch.compareTo(pb.patch);
  if (pa.prerelease.isEmpty && pb.prerelease.isEmpty) return 0;
  if (pa.prerelease.isEmpty) return 1;
  if (pb.prerelease.isEmpty) return -1;
  final len = pa.prerelease.length < pb.prerelease.length
      ? pa.prerelease.length
      : pb.prerelease.length;
  for (var i = 0; i < len; i++) {
    final sa = pa.prerelease[i];
    final sb = pb.prerelease[i];
    if (sa == sb) continue;
    final na = int.tryParse(sa);
    final nb = int.tryParse(sb);
    if (na != null && nb != null) return na.compareTo(nb);
    if (na != null) return -1;
    if (nb != null) return 1;
    return sa.compareTo(sb);
  }
  return pa.prerelease.length.compareTo(pb.prerelease.length);
}

class _ParsedSemVer {
  const _ParsedSemVer(this.major, this.minor, this.patch, this.prerelease);

  final int major;
  final int minor;
  final int patch;
  final List<String> prerelease;

  static _ParsedSemVer parse(String raw) {
    var s = raw.trim();
    if (s.startsWith('v') || s.startsWith('V')) {
      s = s.substring(1);
    }
    final plusIdx = s.indexOf('+');
    if (plusIdx >= 0) {
      s = s.substring(0, plusIdx);
    }
    var pre = const <String>[];
    final dashIdx = s.indexOf('-');
    if (dashIdx >= 0) {
      final preStr = s.substring(dashIdx + 1).trim();
      if (preStr.isNotEmpty) {
        pre = preStr.split('.');
      }
      s = s.substring(0, dashIdx);
    }
    final parts = s.split('.');
    int partAt(int i) => i < parts.length ? (int.tryParse(parts[i]) ?? 0) : 0;
    return _ParsedSemVer(partAt(0), partAt(1), partAt(2), pre);
  }
}

/// Checks whether a newer release of `cups-web-app` is available on GitHub Releases.
class AppUpdateService {
  static Future<AppUpdateInfo> checkLatestRelease({
    http.Client? httpClient,
    String? currentVersion,
    AppLogger? logger,
  }) async {
    currentVersion ??= appCurrentVersion;
    final ownClient = httpClient == null;
    final client = httpClient ?? http.Client();
    try {
      final uri = Uri.parse(appLatestReleaseApiUrl);
      final resp = await client
          .get(
            uri,
            headers: {
              'Accept': 'application/vnd.github+json',
              'X-GitHub-Api-Version': '2022-11-28',
              'User-Agent': 'cups-web-app/$currentVersion',
            },
          )
          .timeout(const Duration(seconds: 10));

      if (resp.statusCode == 404) {
        throw const AppUpdateException('尚未发布正式版本');
      }
      if (resp.statusCode == 403) {
        throw const AppUpdateException('GitHub 接口请求受限，请稍后再试');
      }
      if (resp.statusCode < 200 || resp.statusCode >= 300) {
        throw AppUpdateException('检测失败（HTTP ${resp.statusCode}）');
      }

      final decoded = jsonDecode(resp.body);
      if (decoded is! Map<String, dynamic>) {
        throw const AppUpdateException('返回数据格式无效');
      }
      final tagName = (decoded['tag_name'] as String? ?? '').trim();
      if (tagName.isEmpty) {
        throw const AppUpdateException('未解析到发布版本号');
      }
      final htmlUrl = (decoded['html_url'] as String? ?? '').trim();
      final releaseName = (decoded['name'] as String? ?? '').trim();
      final body = (decoded['body'] as String? ?? '').trim();
      final publishedAt = (decoded['published_at'] as String? ?? '').trim();
      final hasUpdate = compareSemVer(tagName, currentVersion) > 0;

      logger?.info(
        'UPDATE',
        'GitHub Release 检测完成：当前 $currentVersion，最新 $tagName（${hasUpdate ? '有更新' : '已是最新'}）',
      );
      return AppUpdateInfo(
        currentVersion: currentVersion,
        latestVersion: tagName,
        hasUpdate: hasUpdate,
        releaseUrl: htmlUrl.isNotEmpty ? htmlUrl : appReleasesUrl,
        releaseName: releaseName,
        releaseNotes: body,
        publishedAt: publishedAt,
        checkedAt: DateTime.now(),
      );
    } on TimeoutException {
      throw const AppUpdateException('连接 GitHub 超时，请检查网络');
    } on AppUpdateException {
      rethrow;
    } catch (e) {
      throw AppUpdateException('连接 GitHub 失败：$e');
    } finally {
      if (ownClient) client.close();
    }
  }
}
