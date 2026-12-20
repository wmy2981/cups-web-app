import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:prism_ui/prism_ui.dart';

import '../../services/haptics.dart';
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
    widget.controller.onBanner = (message, level) {
      if (!mounted) return;
      BannerHost.maybeOf(context)?.show(message, level: level);
    };
    widget.controller.onShortcutAction = _handleShortcut;
  }

  @override
  void dispose() {
    _tabAnim.removeStatusListener(_handleAnimStatus);
    _tabAnim.dispose();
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
        _selectTab(2, haptic: false);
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
    final isDesktop =
        !kIsWeb && (Platform.isWindows || Platform.isLinux || Platform.isMacOS);
    final useSidebar = isDesktop || !ViewScope.isMobileOf(context);
    final canExpand = MediaQuery.sizeOf(context).width >= 760;
    final dockInset = useSidebar ? 0.0 : NavigationDock.insetOf(context);
    final isLtr = Directionality.of(context) == TextDirection.ltr;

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
                child: ListenableBuilder(
                  listenable: widget.controller,
                  builder: (context, _) {
                    final expanded =
                        canExpand &&
                        widget.controller.themeSettings.sidebarExpanded;
                    return NavigationSidebar(
                      destinations: _sidebarDestinations,
                      selectedIndex: _selectedIndex,
                      expanded: expanded,
                      onSelected: _selectTab,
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
              destinations: _destinations,
              selectedIndex: _selectedIndex,
              onSelected: _selectTab,
            ),
          ),
        ],
      ),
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
