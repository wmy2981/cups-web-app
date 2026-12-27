import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';

import '../../models/server_profile.dart';
import '../../services/haptics.dart';
import '../../services/native_bridge.dart';
import '../../state/app_controller.dart';
import '../app_glyphs.dart';
import 'admin_page.dart';
import 'jobs_page.dart';
import 'print_page.dart';
import 'scan_page.dart';
import 'settings_page.dart';

const _maxMobileWidth = 600.0;
const _maxLaptopWidth = 840.0;
const _restingDelta = 0.001;

class HomeShell extends StatefulWidget {
  const HomeShell({super.key, required this.controller});

  final AppController controller;

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _selectedIndex = 0;
  final Map<int, Widget> _tabCache = {};
  late PageController _pageController;
  final _switching = ValueNotifier<bool>(false);
  List<int>? _order;
  int _slide = 0;
  List<int> _lastVisibleTabs = const [0, 1, 2, 4];
  StreamSubscription<List<NativeFileInfo>>? _dropSubscription;

  static const _destinations = [
    NavigationDockDestination(glyph: AppGlyphs.printer, label: '打印'),
    NavigationDockDestination(glyph: AppGlyphs.history, label: '任务'),
    NavigationDockDestination(glyph: AppGlyphs.scan, label: '扫描'),
    NavigationDockDestination(glyph: AppGlyphs.admin, label: '管理'),
    NavigationDockDestination(glyph: AppGlyphs.settings, label: '设置'),
  ];

  static const _sidebarDestinations = [
    SidebarDestination(glyph: AppGlyphs.printer, label: '打印'),
    SidebarDestination(glyph: AppGlyphs.history, label: '任务'),
    SidebarDestination(glyph: AppGlyphs.scan, label: '扫描'),
    SidebarDestination(glyph: AppGlyphs.admin, label: '管理'),
    SidebarDestination(glyph: AppGlyphs.settings, label: '设置'),
  ];

  @override
  void initState() {
    super.initState();
    _lastVisibleTabs = _visibleTabIndices();
    _pageController = PageController(
      initialPage: math.max(0, _lastVisibleTabs.indexOf(_selectedIndex)),
    );
    widget.controller.addListener(_handleControllerChange);
    widget.controller.onBanner = (message, level) {
      if (!mounted) return;
      BannerHost.maybeOf(context)?.show(message, level: level);
    };
    widget.controller.onShortcutAction = _handleShortcut;
    _dropSubscription = NativeBridge.instance.desktopDropStream.listen((files) {
      if (!mounted || files.isEmpty) return;
      widget.controller.addNativeFilesToQueue(files, notifyBanner: true);
      _selectTab(0, haptic: false);
    });
  }

  @override
  void dispose() {
    _dropSubscription?.cancel();
    _pageController.dispose();
    _switching.dispose();
    widget.controller.removeListener(_handleControllerChange);
    widget.controller.onBanner = null;
    widget.controller.onShortcutAction = null;
    super.dispose();
  }

  void _handleShortcut(String action) {
    if (!mounted) return;
    switch (action) {
      case 'print_queue':
        _selectTab(0, haptic: false);
      case 'pick_files':
        _selectTab(0, haptic: false);
        Future.microtask(widget.controller.pickFilesToQueue);
      case 'camera':
        _selectTab(0, haptic: false);
        Future.microtask(widget.controller.capturePhotoToQueue);
      case 'scan':
        if (_visibleTabIndices().contains(2)) {
          _selectTab(2, haptic: false);
        }
    }
  }

  List<int> _visibleTabIndices() {
    final c = widget.controller;
    return [
      0,
      1,
      if (c.authConfig.scanningEnabled) 2,
      if (c.isAdmin) 3,
      4,
    ];
  }

  void _handleControllerChange() {
    if (!mounted) return;
    final visible = _visibleTabIndices();
    final tabsChanged = !listEquals(visible, _lastVisibleTabs);
    _lastVisibleTabs = visible;
    if (!visible.contains(_selectedIndex)) {
      _selectedIndex = visible.first;
      _order = null;
      _switching.value = false;
      if (_pageController.hasClients) {
        _pageController.jumpToPage(0);
      }
      setState(() {});
    } else if (tabsChanged) {
      _order = null;
      _switching.value = false;
      final pageIndex = visible.indexOf(_selectedIndex);
      if (_pageController.hasClients && pageIndex >= 0) {
        _pageController.jumpToPage(pageIndex);
      }
      setState(() {});
    }
  }

  Future<void> _selectTab(int targetTabId, {bool haptic = true}) async {
    if (!mounted || _selectedIndex == targetTabId) return;
    final visible = _visibleTabIndices();
    final targetPage = visible.indexOf(targetTabId);
    if (targetPage == -1) return;
    if (haptic) AppHaptics.selection();

    final isDesktop =
        !kIsWeb && (Platform.isWindows || Platform.isLinux || Platform.isMacOS);
    final isMobile = !isDesktop && ViewScope.isMobileOf(context);
    final fade =
        widget.controller.themeSettings.tabAnimation == TabAnimationOption.fade;
    final disableAnim = context.disableAnimations;

    final slide = ++_slide;
    final page = _pageController.hasClients
        ? _pageController.page?.round() ?? targetPage
        : targetPage;
    final current = _order?[page] ?? page;
    if (_order != null) {
      setState(() => _order = null);
      if (_pageController.hasClients) {
        _pageController.jumpToPage(current);
      }
    }

    setState(() => _selectedIndex = targetTabId);

    if (!isMobile || disableAnim || !_pageController.hasClients) {
      _switching.value = false;
      if (_pageController.hasClients) {
        _pageController.jumpToPage(targetPage);
      }
      return;
    }

    // FlClash's adjacent-swap trick so distant tabs cross-fade / slide directly
    // without building or painting intermediate pages along the way.
    if ((targetPage - current).abs() > 1) {
      final adjacent = targetPage > current ? targetPage - 1 : targetPage + 1;
      setState(() {
        _order = List.generate(visible.length, (i) => i)
          ..[adjacent] = current
          ..[current] = adjacent;
      });
      _pageController.jumpToPage(adjacent);
    }

    _switching.value = true;
    await _pageController.animateToPage(
      targetPage,
      duration: fade ? fadeTabDuration : kTabScrollDuration,
      curve: fade ? fadeTabCurve : Curves.easeOut,
    );
    if (!mounted || slide != _slide) return;
    _switching.value = false;
    if (_order != null) {
      setState(() => _order = null);
    }
  }

  Widget _tabWidget(int index) {
    return _tabCache.putIfAbsent(index, () {
      return switch (index) {
        0 => PrintPage(
          key: const ValueKey('tab_print'),
          controller: widget.controller,
          onOpenSettings: () => _selectTab(4),
        ),
        1 => JobsPage(
          key: const ValueKey('tab_jobs'),
          controller: widget.controller,
        ),
        2 => ScanPage(
          key: const ValueKey('tab_scan'),
          controller: widget.controller,
        ),
        3 => AdminPage(
          key: const ValueKey('tab_admin'),
          controller: widget.controller,
        ),
        4 => SettingsPage(
          key: const ValueKey('tab_settings'),
          controller: widget.controller,
        ),
        _ => const SizedBox.shrink(),
      };
    });
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final theme = widget.controller.themeSettings;
        final width = MediaQuery.sizeOf(context).width;
        final isDesktop =
            !kIsWeb &&
            (Platform.isWindows || Platform.isLinux || Platform.isMacOS);
        final hasSidebar = width > _maxMobileWidth;
        final canExpand = width > _maxLaptopWidth || (isDesktop && width >= 760);
        final floatingBar = theme.floatingNavigationBar;
        final fade = theme.tabAnimation == TabAnimationOption.fade;
        final isLtr = Directionality.of(context) == TextDirection.ltr;

        final visibleTabs = _visibleTabIndices();
        final currentIndex = math.max(0, visibleTabs.indexOf(_selectedIndex));
        final dockDestinations = [
          for (final (pos, index) in visibleTabs.indexed)
            NavigationDockDestination(
              glyph: pos == currentIndex
                  ? _destinations[index].glyph
                  : AppGlyphs.outlinedOf(_destinations[index].glyph),
              label: _destinations[index].label,
            ),
        ];
        final barDestinations = [
          for (final index in visibleTabs) _destinations[index],
        ];
        final sidebarDestinations = [
          for (final index in visibleTabs) _sidebarDestinations[index],
        ];
        void selectByPosition(int pos) {
          if (pos < 0 || pos >= visibleTabs.length) return;
          _selectTab(visibleTabs[pos]);
        }

        final pageView = PageView.builder(
          controller: _pageController,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: visibleTabs.length,
          findChildIndexCallback: (key) {
            if (key is! ValueKey<int>) return null;
            final index = visibleTabs.indexOf(key.value);
            if (index == -1) return null;
            return _order?.indexOf(index) ?? index;
          },
          itemBuilder: (context, position) {
            final logicalPos = _order?[position] ?? position;
            final tabId = visibleTabs[logicalPos];
            final isActive = tabId == _selectedIndex;
            final view = KeepScope(
              key: ValueKey('keep_$tabId'),
              child: PageFocusScope(
                child: PageActivityScope(
                  isActive: isActive,
                  child: TickerMode(
                    enabled: isActive,
                    child: ExcludeFocus(
                      excluding: !isActive,
                      child: KeyboardInsetHold(child: _tabWidget(tabId)),
                    ),
                  ),
                ),
              ),
            );
            return _FadeTabPage(
              key: ValueKey<int>(tabId),
              controller: _pageController,
              switching: _switching,
              position: position,
              enabled: fade,
              child: view,
            );
          },
        );

        final showBottomBar = !hasSidebar;
        final bodyShell = Surface(
          color: SurfaceLevel.page.colorOf(context.colorScheme),
          child: Column(
            children: [
              Expanded(
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: FocusTraversalGroup(
                        policy: PageTraversalPolicy(),
                        child: BottomInsetScope(
                          inset: showBottomBar && floatingBar
                              ? NavigationDock.insetOf(context)
                              : 0,
                          child: MediaQuery.removePadding(
                            removeTop: false,
                            removeBottom: showBottomBar,
                            removeLeft: showBottomBar,
                            removeRight: showBottomBar,
                            context: context,
                            child: pageView,
                          ),
                        ),
                      ),
                    ),
                    if (showBottomBar && floatingBar)
                      PositionedDirectional(
                        start: 0,
                        end: 0,
                        bottom: 0,
                        child: AnimatedVisibility.bottomNavigation(
                          visible: true,
                          child: BarItemPresence.held(
                            child: MediaQuery.removePadding(
                              removeTop: true,
                              removeBottom: false,
                              removeLeft: true,
                              removeRight: true,
                              context: context,
                              child: NavigationDock(
                                destinations: dockDestinations,
                                selectedIndex: currentIndex,
                                onSelected: selectByPosition,
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              if (showBottomBar && !floatingBar)
                AnimatedVisibility.bottomNavigation(
                  visible: true,
                  child: MediaQuery.removePadding(
                    removeTop: true,
                    removeBottom: false,
                    removeLeft: true,
                    removeRight: true,
                    context: context,
                    child: NavigationBar(
                      destinations: [
                        for (final (i, dest) in barDestinations.indexed)
                          NavigationDestination(
                            icon: GlyphIcon(
                              dest.glyph,
                              size: appIconSize,
                              fill: i == currentIndex ? 1 : 0,
                            ),
                            label: dest.label,
                          ),
                      ],
                      selectedIndex: currentIndex,
                      onDestinationSelected: selectByPosition,
                    ),
                  ),
                ),
            ],
          ),
        );

        return Container(
          color: SurfaceLevel.page.colorOf(context.colorScheme),
          child: Row(
            children: [
              if (hasSidebar)
                AnimatedVisibility.sidebar(
                  visible: true,
                  child: Surface(
                    color: context.colorScheme.chromeSurface,
                    shape: BorderDirectional(
                      end: Divider.createBorderSide(context),
                    ),
                    child: MediaQuery.removePadding(
                      context: context,
                      removeLeft: !isLtr,
                      removeRight: isLtr,
                      child: NavigationSidebar(
                        destinations: sidebarDestinations,
                        selectedIndex: currentIndex,
                        expanded: canExpand && theme.sidebarExpanded,
                        onSelected: selectByPosition,
                        onToggle: canExpand
                            ? () {
                                AppHaptics.selection();
                                widget.controller.updateTheme(
                                  theme.copyWith(
                                    sidebarExpanded: !theme.sidebarExpanded,
                                  ),
                                );
                              }
                            : null,
                      ),
                    ),
                  ),
                ),
              Expanded(
                child: ClipRect(
                  child: MediaQuery.removePadding(
                    context: context,
                    removeLeft: hasSidebar && isLtr,
                    removeRight: hasSidebar && !isLtr,
                    child: bodyShell,
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Direct port of FlClash's `_FadeTabPage` + `FadeSnapshotPainter`
/// (`lib/pages/home.dart`): supports both slide and in-place snapshot fade
/// transitions and hosts [LiquidGlassHost] per tab.
class _FadeTabPage extends StatefulWidget {
  const _FadeTabPage({
    super.key,
    required this.controller,
    required this.switching,
    required this.position,
    required this.enabled,
    required this.child,
  });

  final PageController controller;
  final ValueListenable<bool> switching;
  final int position;
  final bool enabled;
  final Widget child;

  @override
  State<_FadeTabPage> createState() => _FadeTabPageState();
}

class _FadeSnapshotPainter extends SnapshotPainter {
  double _opacity = 1;
  final _layer = LayerHandle<OpacityLayer>();

  double get opacity => _opacity;

  set opacity(double value) {
    if (_opacity == value) return;
    _opacity = value;
    notifyListeners();
  }

  @override
  void dispose() {
    _layer.layer = null;
    super.dispose();
  }

  @override
  void paintSnapshot(
    PaintingContext context,
    Offset offset,
    Size size,
    ui.Image image,
    Size sourceSize,
    double pixelRatio,
  ) {
    _layer.layer = null;
    final alpha = ui.Color.getAlphaFromOpacity(_opacity);
    if (alpha == 0) return;
    final src = Rect.fromLTWH(0, 0, sourceSize.width, sourceSize.height);
    final paint = Paint()
      ..filterQuality = FilterQuality.medium
      ..color = ui.Color.fromARGB(alpha, 0, 0, 0);
    context.canvas.drawImageRect(image, src, offset & size, paint);
  }

  @override
  void paint(
    PaintingContext context,
    Offset offset,
    Size size,
    PaintingContextCallback painter,
  ) {
    final alpha = ui.Color.getAlphaFromOpacity(_opacity);
    if (alpha == 0) {
      _layer.layer = null;
      return;
    }
    if (alpha == 255) {
      _layer.layer = null;
      painter(context, offset);
      return;
    }
    _layer.layer = context.pushOpacity(
      offset,
      alpha,
      painter,
      oldLayer: _layer.layer,
    );
  }

  @override
  bool shouldRepaint(_FadeSnapshotPainter oldPainter) =>
      oldPainter._opacity != _opacity;
}

class _FadeTabPageState extends State<_FadeTabPage> {
  final _snapshot = SnapshotController();
  final _painter = _FadeSnapshotPainter();

  @override
  void dispose() {
    _painter.dispose();
    _snapshot.dispose();
    super.dispose();
  }

  double get _delta {
    final controller = widget.controller;
    if (!controller.hasClients) return 0;
    final metrics = controller.position;
    if (!metrics.hasContentDimensions || metrics.viewportDimension == 0) {
      return 0;
    }
    final page = metrics.pixels / metrics.viewportDimension;
    return (widget.position - page).clamp(-1.0, 1.0);
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: Listenable.merge([widget.controller, widget.switching]),
      builder: (_, child) {
        final offset = _delta;
        _snapshot.allowSnapshotting =
            widget.switching.value || offset.abs() > _restingDelta;
        final delta = widget.enabled ? offset : 0.0;
        _painter.opacity = 1 - delta.abs();
        return FractionalTranslation(
          translation: Offset(-delta, 0),
          child: child,
        );
      },
      child: SnapshotWidget(
        controller: _snapshot,
        painter: _painter,
        mode: SnapshotMode.permissive,
        autoresize: true,
        child: LiquidGlassHost(
          enabled: LiquidGlassScope.of(context),
          child: widget.child,
        ),
      ),
    );
  }
}
