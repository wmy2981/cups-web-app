import 'dart:ui' show lerpDouble;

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
  int _direction = 1;
  final Set<int> _mountedTabs = {0};

  late final AnimationController _tabAnim = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 240),
    value: 1.0,
  );

  static const _destinations = [
    NavigationDockDestination(glyph: AppGlyphs.printer, label: '打印'),
    NavigationDockDestination(glyph: AppGlyphs.history, label: '任务'),
    NavigationDockDestination(glyph: AppGlyphs.scan, label: '扫描'),
    NavigationDockDestination(glyph: AppGlyphs.admin, label: '管理'),
    NavigationDockDestination(glyph: AppGlyphs.settings, label: '设置'),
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
      _direction = index > _selectedIndex ? 1 : -1;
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

  Widget _buildTab(int index) => switch (index) {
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

  @override
  Widget build(BuildContext context) {
    final dockInset = NavigationDock.insetOf(context);

    return Surface(
      color: context.colorScheme.surface,
      child: Stack(
        fit: StackFit.expand,
        children: [
          BottomInsetScope(
            inset: dockInset,
            child: AnimatedBuilder(
              animation: _tabAnim,
              builder: (context, _) {
                final t = Curves.easeOutCubic.transform(_tabAnim.value);
                return Stack(
                  fit: StackFit.expand,
                  children: [
                    for (var i = 0; i < _destinations.length; i++)
                      if (_mountedTabs.contains(i))
                        _buildAnimatedLayer(index: i, progress: t),
                  ],
                );
              },
            ),
          ),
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

  Widget _buildAnimatedLayer({required int index, required double progress}) {
    final isCurrent = index == _selectedIndex;
    final isOutgoing = index == _previousIndex && progress < 1.0;
    final visible = isCurrent || isOutgoing;

    final double opacity;
    final double dx;
    final double scale;
    if (isCurrent) {
      opacity = _previousIndex == null ? 1.0 : progress.clamp(0.0, 1.0);
      dx = _previousIndex == null ? 0.0 : lerpDouble(_direction * 16.0, 0.0, progress)!;
      scale = _previousIndex == null ? 1.0 : lerpDouble(0.988, 1.0, progress)!;
    } else if (isOutgoing) {
      opacity = (1.0 - progress * 1.15).clamp(0.0, 1.0);
      dx = lerpDouble(0.0, -_direction * 12.0, progress)!;
      scale = lerpDouble(1.0, 0.992, progress)!;
    } else {
      opacity = 0.0;
      dx = 0.0;
      scale = 1.0;
    }

    Widget child = _buildTab(index);
    if (dx != 0.0 || scale != 1.0) {
      child = Transform.translate(
        offset: Offset(dx, 0),
        child: Transform.scale(scale: scale, child: child),
      );
    }
    if (opacity < 1.0) {
      child = Opacity(opacity: opacity, child: child);
    }

    return Offstage(
      offstage: !visible,
      child: TickerMode(
        enabled: isCurrent,
        child: IgnorePointer(
          ignoring: !isCurrent,
          child: ExcludeSemantics(
            excluding: !isCurrent,
            child: RepaintBoundary(child: child),
          ),
        ),
      ),
    );
  }
}
