import 'package:flutter/widgets.dart';
import 'package:prism_ui/prism_ui.dart';

import '../services/native_bridge.dart';

enum LiquidGlassOption {
  off,
  standard,
  ultra;

  LiquidGlassQuality? get quality => switch (this) {
    LiquidGlassOption.off => null,
    LiquidGlassOption.standard => LiquidGlassQuality.standard,
    LiquidGlassOption.ultra => LiquidGlassQuality.ultra,
  };

  static LiquidGlassOption fromName(String? name) {
    return LiquidGlassOption.values.firstWhere(
      (e) => e.name == name,
      orElse: () => LiquidGlassOption.off,
    );
  }
}

enum TabAnimationOption {
  slide,
  fade;

  static TabAnimationOption fromName(String? name) {
    return TabAnimationOption.values.firstWhere(
      (e) => e.name == name,
      orElse: () => TabAnimationOption.slide,
    );
  }
}

class ThemeSettings {
  const ThemeSettings({
    this.themeMode = ThemeMode.system,
    this.colorStyle = ColorStyle.vivid,
    this.useDynamicColor = true,
    this.seedColorValue = 0xFF007AFF,
    this.liquidGlass = LiquidGlassOption.off,
    this.pureBlackDark = false,
    this.hapticEnabled = true,
    this.confirmBeforePrint = true,
    this.sidebarExpanded = true,
    this.floatingNavigationBar = true,
    this.tabAnimation = TabAnimationOption.slide,
    this.filledPrefixIcons = true,
  });

  final ThemeMode themeMode;
  final ColorStyle colorStyle;
  final bool useDynamicColor;
  final int seedColorValue;
  final LiquidGlassOption liquidGlass;
  final bool pureBlackDark;
  final bool hapticEnabled;
  /// Ask for confirmation in a dialog before a print job is submitted.
  final bool confirmBeforePrint;
  final bool sidebarExpanded;
  final bool floatingNavigationBar;
  final TabAnimationOption tabAnimation;
  final bool filledPrefixIcons;

  Color get seedColor => Color(seedColorValue);

  ThemeSettings copyWith({
    ThemeMode? themeMode,
    ColorStyle? colorStyle,
    bool? useDynamicColor,
    int? seedColorValue,
    LiquidGlassOption? liquidGlass,
    bool? pureBlackDark,
    bool? hapticEnabled,
    bool? confirmBeforePrint,
    bool? sidebarExpanded,
    bool? floatingNavigationBar,
    TabAnimationOption? tabAnimation,
    bool? filledPrefixIcons,
  }) {
    return ThemeSettings(
      themeMode: themeMode ?? this.themeMode,
      colorStyle: colorStyle ?? this.colorStyle,
      useDynamicColor: useDynamicColor ?? this.useDynamicColor,
      seedColorValue: seedColorValue ?? this.seedColorValue,
      liquidGlass: liquidGlass ?? this.liquidGlass,
      pureBlackDark: pureBlackDark ?? this.pureBlackDark,
      hapticEnabled: hapticEnabled ?? this.hapticEnabled,
      confirmBeforePrint: confirmBeforePrint ?? this.confirmBeforePrint,
      sidebarExpanded: sidebarExpanded ?? this.sidebarExpanded,
      floatingNavigationBar:
          floatingNavigationBar ?? this.floatingNavigationBar,
      tabAnimation: tabAnimation ?? this.tabAnimation,
      filledPrefixIcons: filledPrefixIcons ?? this.filledPrefixIcons,
    );
  }

  Map<String, dynamic> toJson() => {
    'themeMode': themeMode.name,
    'colorStyle': colorStyle.name,
    'useDynamicColor': useDynamicColor,
    'seedColorValue': seedColorValue,
    'liquidGlass': liquidGlass.name,
    'pureBlackDark': pureBlackDark,
    'hapticEnabled': hapticEnabled,
    'confirmBeforePrint': confirmBeforePrint,
    'sidebarExpanded': sidebarExpanded,
    'floatingNavigationBar': floatingNavigationBar,
    'tabAnimation': tabAnimation.name,
    'filledPrefixIcons': filledPrefixIcons,
  };

  factory ThemeSettings.fromJson(Map<String, dynamic>? json) {
    if (json == null) return const ThemeSettings();
    return ThemeSettings(
      themeMode: ThemeMode.values.firstWhere(
        (e) => e.name == json['themeMode'],
        orElse: () => ThemeMode.system,
      ),
      colorStyle: ColorStyle.values.firstWhere(
        (e) => e.name == json['colorStyle'],
        orElse: () => ColorStyle.vivid,
      ),
      useDynamicColor: json['useDynamicColor'] as bool? ?? true,
      seedColorValue: json['seedColorValue'] as int? ?? 0xFF007AFF,
      liquidGlass: LiquidGlassOption.fromName(json['liquidGlass'] as String?),
      pureBlackDark: json['pureBlackDark'] as bool? ?? false,
      hapticEnabled: json['hapticEnabled'] as bool? ?? true,
      confirmBeforePrint: json['confirmBeforePrint'] as bool? ?? true,
      sidebarExpanded: json['sidebarExpanded'] as bool? ?? true,
      floatingNavigationBar: json['floatingNavigationBar'] as bool? ?? true,
      tabAnimation: TabAnimationOption.fromName(
        json['tabAnimation'] as String?,
      ),
      filledPrefixIcons: json['filledPrefixIcons'] as bool? ?? true,
    );
  }
}

class NotificationSettings {
  const NotificationSettings({
    this.enabled = true,
    this.printCompleted = true,
    this.printFailed = true,
    this.printSubmitted = false,
    this.scanCompleted = true,
  });

  final bool enabled;
  final bool printCompleted;
  final bool printFailed;
  final bool printSubmitted;
  final bool scanCompleted;

  bool isCategoryEnabled(NotificationCategory category) {
    if (!enabled) return false;
    return switch (category) {
      NotificationCategory.printCompleted => printCompleted,
      NotificationCategory.printFailed => printFailed,
      NotificationCategory.printSubmitted => printSubmitted,
      NotificationCategory.scanCompleted => scanCompleted,
    };
  }

  NotificationSettings copyWith({
    bool? enabled,
    bool? printCompleted,
    bool? printFailed,
    bool? printSubmitted,
    bool? scanCompleted,
  }) {
    return NotificationSettings(
      enabled: enabled ?? this.enabled,
      printCompleted: printCompleted ?? this.printCompleted,
      printFailed: printFailed ?? this.printFailed,
      printSubmitted: printSubmitted ?? this.printSubmitted,
      scanCompleted: scanCompleted ?? this.scanCompleted,
    );
  }

  Map<String, dynamic> toJson() => {
    'enabled': enabled,
    'printCompleted': printCompleted,
    'printFailed': printFailed,
    'printSubmitted': printSubmitted,
    'scanCompleted': scanCompleted,
  };

  factory NotificationSettings.fromJson(Map<String, dynamic>? json) {
    if (json == null) return const NotificationSettings();
    return NotificationSettings(
      enabled: json['enabled'] as bool? ?? true,
      printCompleted: json['printCompleted'] as bool? ?? true,
      printFailed: json['printFailed'] as bool? ?? true,
      printSubmitted: json['printSubmitted'] as bool? ?? false,
      scanCompleted: json['scanCompleted'] as bool? ?? true,
    );
  }
}

class ServerProfile {
  const ServerProfile({
    required this.id,
    required this.name,
    required this.baseUrl,
    required this.apiToken,
    this.useXApiKeyHeader = false,
    this.lastUsername = '',
    this.lastRole = '',
    this.lastVersion = '',
  });

  final String id;
  final String name;
  final String baseUrl;
  final String apiToken;
  final bool useXApiKeyHeader;
  final String lastUsername;
  final String lastRole;
  final String lastVersion;

  bool get isHttp => baseUrl.trim().toLowerCase().startsWith('http://');
  bool get isAdmin => lastRole == 'admin';

  String get normalizedBaseUrl {
    var trimmed = baseUrl.trim();
    if (trimmed.isEmpty) return '';
    if (!trimmed.startsWith('http://') && !trimmed.startsWith('https://')) {
      trimmed = 'http://$trimmed';
    }
    while (trimmed.endsWith('/')) {
      trimmed = trimmed.substring(0, trimmed.length - 1);
    }
    return trimmed;
  }

  String get maskedToken {
    final t = apiToken.trim();
    if (t.length <= 12) return t.isEmpty ? '未配置' : '••••••';
    return '${t.substring(0, 8)}…${t.substring(t.length - 4)}';
  }

  ServerProfile copyWith({
    String? id,
    String? name,
    String? baseUrl,
    String? apiToken,
    bool? useXApiKeyHeader,
    String? lastUsername,
    String? lastRole,
    String? lastVersion,
  }) {
    return ServerProfile(
      id: id ?? this.id,
      name: name ?? this.name,
      baseUrl: baseUrl ?? this.baseUrl,
      apiToken: apiToken ?? this.apiToken,
      useXApiKeyHeader: useXApiKeyHeader ?? this.useXApiKeyHeader,
      lastUsername: lastUsername ?? this.lastUsername,
      lastRole: lastRole ?? this.lastRole,
      lastVersion: lastVersion ?? this.lastVersion,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'baseUrl': baseUrl,
    'apiToken': apiToken,
    'useXApiKeyHeader': useXApiKeyHeader,
    'lastUsername': lastUsername,
    'lastRole': lastRole,
    'lastVersion': lastVersion,
  };

  factory ServerProfile.fromJson(Map<String, dynamic> json) {
    return ServerProfile(
      id: json['id'] as String? ?? '',
      name: json['name'] as String? ?? 'CUPS Server',
      baseUrl: json['baseUrl'] as String? ?? '',
      apiToken: json['apiToken'] as String? ?? '',
      useXApiKeyHeader: json['useXApiKeyHeader'] as bool? ?? false,
      lastUsername: json['lastUsername'] as String? ?? '',
      lastRole: json['lastRole'] as String? ?? '',
      lastVersion: json['lastVersion'] as String? ?? '',
    );
  }
}

const List<({String name, int color})> presetSeedColors = [
  (name: '天蓝', color: 0xFF007AFF),
  (name: '靛青', color: 0xFF5856D6),
  (name: '翡翠', color: 0xFF34C759),
  (name: '青碧', color: 0xFF00A896),
  (name: '琥珀', color: 0xFFFF9500),
  (name: '珊瑚', color: 0xFFFF3B30),
  (name: '绯红', color: 0xFFE91E63),
  (name: '石板', color: 0xFF607D8B),
];
