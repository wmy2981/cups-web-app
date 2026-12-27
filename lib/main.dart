import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:prism_ui/prism_ui.dart';

import 'services/app_logger.dart';
import 'services/app_update_service.dart';
import 'services/native_bridge.dart';
import 'state/app_controller.dart';
import 'ui/app_glyphs.dart';
import 'ui/app_l10n.dart';
import 'ui/pages/home_shell.dart';

Future<void> main(List<String> args) async {
  LucideIcons.forceCompileTimeTreeShaking();
  WidgetsFlutterBinding.ensureInitialized();
  final logger = AppLogger.instance;
  FlutterError.onError = (details) {
    logger.error(
      'FLUTTER',
      details.exceptionAsString(),
      error: details.exception,
      stackTrace: details.stack,
    );
    FlutterError.presentError(details);
  };
  WidgetsBinding.instance.platformDispatcher.onError = (error, stack) {
    logger.error('APP', '未捕获异常：$error', error: error, stackTrace: stack);
    return true;
  };
  await logger.init();
  logger.info('APP', '应用启动 (${Platform.operatingSystem})');
  await initAppVersion();
  runZonedGuarded(
    () {
      NativeBridge.instance.setStartupArguments(args);
      final controller = AppController();
      controller.init();
      runApp(CupsWebApp(controller: controller));
    },
    (error, stack) {
      logger.error('APP', '未捕获异常：$error', error: error, stackTrace: stack);
    },
  );
}

class CupsWebApp extends StatelessWidget {
  const CupsWebApp({super.key, required this.controller});

  final AppController controller;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final settings = controller.themeSettings;
        final isDesktop =
            !kIsWeb &&
            (defaultTargetPlatform == TargetPlatform.windows ||
                defaultTargetPlatform == TargetPlatform.macOS ||
                defaultTargetPlatform == TargetPlatform.linux);
        return PrismApp(
          title: 'CUPS Web',
          debugShowCheckedModeBanner: false,
          theme: controller.buildTheme(Brightness.light),
          darkTheme: controller.buildTheme(Brightness.dark),
          themeMode: settings.themeMode,
          liquidGlass: settings.liquidGlass.quality,
          stackedBanners: isDesktop,
          supportedLocales: const [Locale('zh', 'CN'), Locale('en', 'US')],
          localizationsDelegates: const [
            AppUiLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
          ],
          builder: (context, child) {
            return RepaintBoundary(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final size = constraints.biggest;
                  final isMobile = size.width <= 600;
                  return ViewScope(
                    size: size,
                    isMobile: isMobile,
                    child: ListLeadingStyle(
                      toneOf: settings.filledPrefixIcons
                          ? appGlyphToneOf
                          : null,
                      child: RepaintBoundary(
                        child: _SystemUiChrome(
                          child: _FocusDismissScope(
                            child: _WindowThemeSync(child: child!),
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            );
          },
          onGenerateRoute: (routeSettings) => HomeRoute(
            settings: routeSettings,
            builder: (_) => KeyboardInsetHold(
              child: HomeShell(controller: controller),
            ),
          ),
        );
      },
    );
  }
}

/// Edge-to-edge transparent Android status/navigation bar styling matching FlClash.
class _SystemUiChrome extends StatelessWidget {
  const _SystemUiChrome({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
      return child;
    }
    final brightness = context.colorScheme.brightness;
    final iconBrightness = brightness == Brightness.light
        ? Brightness.dark
        : Brightness.light;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: iconBrightness,
        systemNavigationBarIconBrightness: iconBrightness,
        systemNavigationBarColor: Colors.transparent,
        systemNavigationBarDividerColor: Colors.transparent,
        systemNavigationBarContrastEnforced: true,
      ),
      sized: false,
      child: child,
    );
  }
}

class _WindowThemeSync extends StatefulWidget {
  const _WindowThemeSync({required this.child});

  final Widget child;

  @override
  State<_WindowThemeSync> createState() => _WindowThemeSyncState();
}

class _WindowThemeSyncState extends State<_WindowThemeSync> {
  void _sync() {
    if (!mounted) return;
    final cs = context.colorScheme;
    final isDark = cs.brightness == Brightness.dark;
    final caption = cs.chromeSurface;
    NativeBridge.instance.syncWindowsWindowTheme(
      isDark: isDark,
      captionColor: caption,
      textColor: cs.onSurface,
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    WidgetsBinding.instance.addPostFrameCallback((_) => _sync());
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// Makes every text field give up focus when the user taps elsewhere or
/// dismisses the soft keyboard, so closing a sheet never restores a stale
/// focus and pops the keyboard back up.
class _FocusDismissScope extends StatefulWidget {
  const _FocusDismissScope({required this.child});

  final Widget child;

  @override
  State<_FocusDismissScope> createState() => _FocusDismissScopeState();
}

class _FocusDismissScopeState extends State<_FocusDismissScope>
    with WidgetsBindingObserver {
  bool _keyboardVisible = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _keyboardVisible = _keyboardInset > 0;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  double get _keyboardInset {
    final views = WidgetsBinding.instance.platformDispatcher.views;
    if (views.isEmpty) return 0;
    return views.first.viewInsets.bottom;
  }

  @override
  void didChangeMetrics() {
    final visible = _keyboardInset > 0;
    final wasVisible = _keyboardVisible;
    _keyboardVisible = visible;
    if (!wasVisible || visible) return;
    final focus = FocusManager.instance.primaryFocus;
    if (focus != null && _isEditable(focus)) focus.unfocus();
  }

  bool _isEditable(FocusNode focus) {
    final context = focus.context;
    if (context == null || !context.mounted) return false;
    return context.findAncestorWidgetOfExactType<EditableText>() != null;
  }

  @override
  Widget build(BuildContext context) {
    return Actions(
      actions: {
        EditableTextTapOutsideIntent:
            CallbackAction<EditableTextTapOutsideIntent>(
              onInvoke: (intent) {
                intent.focusNode.unfocus();
                return null;
              },
            ),
      },
      child: widget.child,
    );
  }
}
