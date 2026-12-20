import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:prism_ui/prism_ui.dart';

import 'services/native_bridge.dart';
import 'state/app_controller.dart';
import 'ui/app_l10n.dart';
import 'ui/pages/home_shell.dart';

void main(List<String> args) {
  WidgetsFlutterBinding.ensureInitialized();
  NativeBridge.instance.setStartupArguments(args);
  final controller = AppController();
  controller.init();
  runApp(CupsWebApp(controller: controller));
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
        return PrismApp(
          title: 'CUPS Web',
          debugShowCheckedModeBanner: false,
          theme: controller.buildTheme(Brightness.light),
          darkTheme: controller.buildTheme(Brightness.dark),
          themeMode: settings.themeMode,
          liquidGlass: settings.liquidGlass.quality,
          supportedLocales: const [Locale('zh', 'CN'), Locale('en', 'US')],
          localizationsDelegates: const [
            AppUiLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
          ],
          builder: (context, child) {
            final size = MediaQuery.sizeOf(context);
            return ViewScope(
              size: size,
              isMobile: size.width < 600,
              child: _WindowThemeSync(child: child!),
            );
          },
          home: HomeShell(controller: controller),
        );
      },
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
