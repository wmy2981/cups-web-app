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

class _HomeShellState extends State<HomeShell> {
  int _selectedIndex = 0;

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
    widget.controller.onBanner = (message, level) {
      if (!mounted) return;
      BannerHost.maybeOf(context)?.show(message, level: level);
    };
    widget.controller.onShortcutAction = _handleShortcut;
  }

  @override
  void dispose() {
    widget.controller.onBanner = null;
    widget.controller.onShortcutAction = null;
    super.dispose();
  }

  void _handleShortcut(String action) {
    if (!mounted) return;
    switch (action) {
      case 'print_queue':
        setState(() => _selectedIndex = 0);
      case 'pick_files':
        setState(() => _selectedIndex = 0);
        Future.microtask(widget.controller.pickFilesToQueue);
      case 'camera':
        setState(() => _selectedIndex = 0);
        Future.microtask(widget.controller.capturePhotoToQueue);
      case 'scan':
        setState(() => _selectedIndex = 2);
    }
  }

  void _selectTab(int index) {
    if (_selectedIndex == index) return;
    AppHaptics.selection();
    setState(() => _selectedIndex = index);
  }

  @override
  Widget build(BuildContext context) {
    final dockInset = NavigationDock.insetOf(context);
    final pages = [
      PrintPage(
        controller: widget.controller,
        onOpenSettings: () => _selectTab(4),
      ),
      JobsPage(controller: widget.controller),
      ScanPage(controller: widget.controller),
      AdminPage(controller: widget.controller),
      SettingsPage(controller: widget.controller),
    ];

    return Surface(
      color: context.colorScheme.surface,
      child: Stack(
        fit: StackFit.expand,
        children: [
          BottomInsetScope(
            inset: dockInset,
            child: IndexedStack(index: _selectedIndex, children: pages),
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
}
