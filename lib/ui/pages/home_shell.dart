import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:prism_ui/prism_ui.dart';

import '../../services/haptics.dart';
import '../../services/native_bridge.dart';
import '../../state/app_controller.dart';
import '../app_glyphs.dart';
import 'admin_page.dart';
import 'jobs_page.dart';
import 'print_page.dart';
import 'scan_page.dart';
import 'settings_page.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({super.key, required this.controller});

  final AppController controller;

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell>
    with SingleTickerProviderStateMixin {
  int _selectedIndex = 0;
  int? _previousIndex;
  final Set<int> _mountedTabs = {0};
  final Map<int, Widget> _tabCache = {};
  StreamSubscription<List<NativeFileInfo>>? _dropSubscription;

  late final AnimationController _tabAnim = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 210),
    value: 1.0,
  );

  // Sequential fade-through curves: outgoing fades out completely before
  // incoming fades in with a crisp subtle scale, preventing double-AppBar
  // ghosting while keeping every tab's State and scroll position intact.
  late final Animation<double> _outgoingOpacity = Tween<double>(
    begin: 1.0,
    end: 0.0,
  ).animate(
    CurvedAnimation(
      parent: _tabAnim,
      curve: const Interval(0.0, 0.34, curve: Curves.easeOut),
    ),
  );

  late final Animation<double> _incomingOpacity = Tween<double>(
    begin: 0.0,
    end: 1.0,
  ).animate(
    CurvedAnimation(
      parent: _tabAnim,
      curve: const Interval(0.30, 1.0, curve: Curves.easeOutCubic),
    ),
  );

  late final Animation<double> _incomingScale = Tween<double>(
    begin: 0.985,
    end: 1.0,
  ).animate(
    CurvedAnimation(
      parent: _tabAnim,
      curve: const Interval(0.30, 1.0, curve: Curves.easeOutCubic),
    ),
  );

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
    _tabAnim.addStatusListener(_handleAnimStatus);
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
    _tabAnim.removeStatusListener(_handleAnimStatus);
    _tabAnim.dispose();
    widget.controller.removeListener(_handleControllerChange);
    widget.controller.onBanner = null;
    widget.controller.onShortcutAction = null;
    super.dispose();
  }

  void _handleAnimStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed && _previousIndex != null) {
      setState(() => _previousIndex = null);
    }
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
    if (!visible.contains(_selectedIndex)) {
      setState(() {
        _selectedIndex = visible.first;
        _previousIndex = null;
        _tabAnim.value = 1.0;
      });
    }
  }

  void _selectTab(int index, {bool haptic = true}) {
    if (_selectedIndex == index) return;
    if (haptic) AppHaptics.selection();
    final disableAnim = context.disableAnimations;
    setState(() {
      _previousIndex = disableAnim ? null : _selectedIndex;
      _selectedIndex = index;
      _mountedTabs.add(index);
    });
    if (disableAnim) {
      _tabAnim.value = 1.0;
    } else {
      _tabAnim.forward(from: 0.0);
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
        final isDesktop =
            !kIsWeb &&
            (Platform.isWindows || Platform.isLinux || Platform.isMacOS);
        final useSidebar = isDesktop || !ViewScope.isMobileOf(context);
        final canExpand = MediaQuery.sizeOf(context).width >= 760;
        final dockInset = useSidebar ? 0.0 : NavigationDock.insetOf(context);
        final isLtr = Directionality.of(context) == TextDirection.ltr;
        final visibleTabs = _visibleTabIndices();
        final dockIndex = math.max(0, visibleTabs.indexOf(_selectedIndex));
        final dockDestinations = [
          for (final index in visibleTabs) _destinations[index],
        ];
        final sidebarDestinations = [
          for (final index in visibleTabs) _sidebarDestinations[index],
        ];
        void selectDockTab(int index) {
          if (index < 0 || index >= visibleTabs.length) return;
          _selectTab(visibleTabs[index]);
        }

        final pageStack = BottomInsetScope(
          inset: dockInset,
          child: Stack(
            fit: StackFit.expand,
            children: [
              for (var i = 0; i < _destinations.length; i++)
                if (_mountedTabs.contains(i)) _buildTabLayer(i),
            ],
          ),
        );

        if (useSidebar) {
          return Surface(
            color: SurfaceLevel.page.colorOf(context.colorScheme),
            child: Row(
              children: [
                Surface(
                  color: context.colorScheme.chromeSurface,
                  shape: BorderDirectional(
                    end: Divider.createBorderSide(context),
                  ),
                  child: MediaQuery.removePadding(
                    context: context,
                    removeLeft: !isLtr,
                    removeRight: isLtr,
                    child: Builder(
                      builder: (context) {
                        final expanded =
                            canExpand &&
                            widget.controller.themeSettings.sidebarExpanded;
                        return NavigationSidebar(
                          destinations: sidebarDestinations,
                          selectedIndex: dockIndex,
                          expanded: expanded,
                          onSelected: selectDockTab,
                          onToggle: canExpand
                              ? () {
                                  AppHaptics.selection();
                                  final theme = widget.controller.themeSettings;
                                  widget.controller.updateTheme(
                                    theme.copyWith(
                                      sidebarExpanded: !theme.sidebarExpanded,
                                    ),
                                  );
                                }
                              : null,
                        );
                      },
                    ),
                  ),
                ),
                Expanded(child: pageStack),
              ],
            ),
          );
        }

        return Surface(
          color: SurfaceLevel.page.colorOf(context.colorScheme),
          child: Stack(
            fit: StackFit.expand,
            children: [
              pageStack,
              Align(
                alignment: Alignment.bottomCenter,
                child: NavigationDock(
                  destinations: dockDestinations,
                  selectedIndex: dockIndex,
                  onSelected: selectDockTab,
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildTabLayer(int index) {
    final isCurrent = index == _selectedIndex;
    final isOutgoing = index == _previousIndex;
    final visible = isCurrent || isOutgoing;

    final Animation<double> opacity;
    final Animation<double> scale;
    if (isCurrent) {
      opacity = _previousIndex == null
          ? kAlwaysCompleteAnimation
          : _incomingOpacity;
      scale = _previousIndex == null
          ? kAlwaysCompleteAnimation
          : _incomingScale;
    } else if (isOutgoing) {
      opacity = _outgoingOpacity;
      scale = kAlwaysCompleteAnimation;
    } else {
      opacity = kAlwaysDismissedAnimation;
      scale = kAlwaysCompleteAnimation;
    }

    // Keep widget tree structure strictly invariant so tabs never remount or
    // lose scroll position across transitions.
    return Offstage(
      key: ValueKey('tab_layer_$index'),
      offstage: !visible,
      child: TickerMode(
        enabled: isCurrent,
        child: IgnorePointer(
          ignoring: !isCurrent,
          child: ExcludeSemantics(
            excluding: !isCurrent,
            child: RepaintBoundary(
              child: FadeTransition(
                opacity: opacity,
                child: ScaleTransition(
                  scale: scale,
                  child: _tabWidget(index),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
