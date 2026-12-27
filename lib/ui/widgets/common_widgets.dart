import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';

import '../../models/cups_models.dart';
import '../../services/cups_api_client.dart';
import '../../services/haptics.dart';
import '../../services/native_bridge.dart';
import '../app_glyphs.dart';

String formatBytes(int bytes) {
  if (bytes <= 0) return '0 B';
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
  return '${(bytes / (1024 * 1024)).toStringAsFixed(2)} MB';
}

String formatIsoShort(String iso) {
  if (iso.isEmpty) return '';
  final dt = DateTime.tryParse(iso)?.toLocal();
  if (dt == null) return iso;
  String pad(int n) => n.toString().padLeft(2, '0');
  return '${dt.year}-${pad(dt.month)}-${pad(dt.day)} ${pad(dt.hour)}:${pad(dt.minute)}';
}

String formatDurationShort(int seconds) {
  if (seconds <= 0) return '';
  final days = seconds ~/ 86400;
  final hours = (seconds % 86400) ~/ 3600;
  final mins = (seconds % 3600) ~/ 60;
  if (days > 0) return '$days 天 $hours 小时';
  if (hours > 0) return '$hours 小时 $mins 分钟';
  if (mins > 0) return '$mins 分钟';
  return '$seconds 秒';
}

String localizeTrayName(String raw) {
  final lower = raw.trim().toLowerCase();
  if (lower.isEmpty || lower == 'auto' || lower == 'automatic') return '自动';
  return switch (lower) {
    'main' || 'main-tray' => '主纸盒',
    'alternate' || 'alternate-tray' => '备用纸盒',
    'by-pass-tray' || 'bypass-tray' || 'manual' || 'manual-feed' => '手动进纸',
    'photo' || 'photo-tray' => '照片纸盒',
    'envelope' || 'envelope-tray' => '信封纸盒',
    'top' => '上层纸盒',
    'middle' => '中层纸盒',
    'bottom' => '下层纸盒',
    'rear' || 'rear-tray' => '后部进纸',
    'front' => '前部进纸',
    'left' => '左侧纸盒',
    'right' => '右侧纸盒',
    'large-capacity' => '大容量纸盒',
    _ => RegExp(r'^tray-(\d+)$').hasMatch(lower)
        ? '纸盒 ${RegExp(r'^tray-(\d+)$').firstMatch(lower)!.group(1)}'
        : raw,
  };
}

String normalizePageRange(String input) {
  return input
      .trim()
      .replaceAll('，', ',')
      .replaceAll('、', ',')
      .replaceAll('－', '-')
      .replaceAll('–', '-')
      .replaceAll('—', '-')
      .replaceAll('~', '-')
      .replaceAll(RegExp(r'\s+'), '');
}

void showPreprocessStatusToast(BuildContext context, String status) {
  final s = status.trim().toLowerCase();
  if (s.isEmpty || s == 'ok' || s == 'applied' || s == 'none') return;
  final (msg, level) = switch (s) {
    'timeout' => ('预处理超时，已使用原文件', BannerLevel.warning),
    'failed' || 'error' => ('预处理失败，已使用原文件', BannerLevel.warning),
    'unchanged' => ('预处理未修改文件', BannerLevel.info),
    'disabled' => ('服务端未启用预处理', BannerLevel.info),
    _ => ('预处理状态：$status', BannerLevel.info),
  };
  showAppToast(context, msg, level: level);
}

/// Shows a floating Apple-style toast banner via PrismApp's root BannerHost.
void showAppToast(
  BuildContext context,
  String message, {
  BannerLevel level = BannerLevel.info,
}) {
  if (message.isEmpty) return;
  BannerHost.maybeOf(context)?.show(message, level: level);
}

enum StatusTone { neutral, accent, success, warning, error }

/// A [TonalButton] whose icon is drawn at the app's single icon size.
class AppTonalButton extends StatelessWidget {
  const AppTonalButton({
    super.key,
    this.size = TonalButtonSize.section,
    this.icon,
    required this.label,
    required this.onPressed,
  });

  final TonalButtonSize size;
  final IconData? icon;
  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final icon = this.icon;
    final label = Text(this.label);
    return ElasticPress(
      enabled: onPressed != null,
      child: DecoratedBox(
        decoration: ShapeDecoration(
          color: context.raisedSurfaceLevel.colorOf(context.colorScheme),
          shape: AppShape.full,
        ),
        child: TonalButtonTheme(
          grouped: true,
          size: size,
          child: icon == null
              ? FilledButton(onPressed: onPressed, child: label)
              : FilledButton.icon(
                  onPressed: onPressed,
                  icon: AppIcon(icon),
                  label: label,
                ),
        ),
      ),
    );
  }
}

class StatusPill extends StatelessWidget {
  const StatusPill({
    super.key,
    required this.label,
    this.tone = StatusTone.neutral,
    this.onPressed,
  });

  final String label;
  final StatusTone tone;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final cs = context.colorScheme;
    final (bg, fg) = switch (tone) {
      StatusTone.neutral => (cs.surfaceContainerHighest, cs.onSurfaceVariant),
      StatusTone.accent => (cs.primaryContainer, cs.onPrimaryContainer),
      StatusTone.success => (cs.successContainer, cs.onSuccessContainer),
      StatusTone.warning => (cs.warningContainer, cs.onWarningContainer),
      StatusTone.error => (cs.errorContainer, cs.onErrorContainer),
    };
    return TonalChip(
      label: label,
      color: bg,
      foregroundColor: fg,
      onPressed: onPressed,
    );
  }
}

/// Bouncing scroll behavior without Android stretch glow so [PullRefresh] works
/// smoothly on Android, iOS, and Windows alike.
class AppScrollBehavior extends BaseScrollBehavior {
  const AppScrollBehavior({this.physics});

  final ScrollPhysics? physics;

  @override
  ScrollPhysics getScrollPhysics(BuildContext context) =>
      physics ?? super.getScrollPhysics(context);

  @override
  Widget buildOverscrollIndicator(
    BuildContext context,
    Widget child,
    ScrollableDetails details,
  ) => child;
}

/// Consistent page/sheet scroll body that clears the floating app bar or sheet
/// toolbar without title overlap, and enables bouncing pull-to-refresh when
/// [onRefresh] is provided.
///
/// PullRefresh state is tracked exclusively for real pull gestures so unrelated
/// background or initial loads never shift the list downward.
class AppContentView extends StatefulWidget {
  const AppContentView({
    super.key,
    required this.children,
    this.bottom = 24,
    this.onRefresh,
    this.controller,
  });

  final List<Widget> children;
  final double bottom;
  final Future<void> Function()? onRefresh;
  final ScrollController? controller;

  @override
  State<AppContentView> createState() => _AppContentViewState();
}

class _AppContentViewState extends State<AppContentView> {
  bool _pullRefreshing = false;
  ScrollController? _ownedController;

  ScrollController get _controller =>
      widget.controller ?? (_ownedController ??= ScrollController());

  @override
  void dispose() {
    _ownedController?.dispose();
    super.dispose();
  }

  Future<void> _handlePullRefresh() async {
    final cb = widget.onRefresh;
    if (cb == null || _pullRefreshing) return;
    setState(() => _pullRefreshing = true);
    try {
      await cb();
    } finally {
      if (mounted) setState(() => _pullRefreshing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final top = context.contentTopPadding;
    final padding = context.listInsets.page(
      top: top,
      bottom: widget.bottom + context.bottomInset,
    );
    final isDesktop =
        !kIsWeb && (Platform.isWindows || Platform.isLinux || Platform.isMacOS);
    final enablePullRefresh = widget.onRefresh != null && !isDesktop;

    if (!enablePullRefresh) {
      return ScrollConfiguration(
        behavior: AppScrollBehavior(
          physics: isDesktop
              ? const ClampingScrollPhysics()
              : const BouncingScrollPhysics(),
        ),
        child: SectionsView(
          controller: widget.controller,
          bottom: widget.bottom,
          children: widget.children,
        ),
      );
    }

    return ScrollConfiguration(
      behavior: const AppScrollBehavior(),
      child: RefreshScrollView(
        controller: _controller,
        padding: padding,
        semanticChildCount: widget.children.length,
        bounces: true,
        refreshing: _pullRefreshing,
        onRefresh: _handlePullRefresh,
        label: '刷新',
        sliver: TopInsetScope(
          inset: 0,
          child: SliverSections(
            padded: false,
            slivers: [
              for (final child in widget.children)
                SliverToBoxAdapter(child: child),
            ],
          ),
        ),
      ),
    );
  }
}

/// Seamless iOS-style inline input row designed for [generateSection], sharing
/// exact grouped corners, surface color, and hairline dividers with adjacent
/// [DecorationListItem] rows.
class AppInputListItem extends StatefulWidget {
  const AppInputListItem({
    super.key,
    required this.controller,
    this.label,
    this.hintText,
    this.keyboardType,
    this.obscureText = false,
    this.maxLines = 1,
    this.textAlign = TextAlign.start,
    this.textInputAction,
    this.onSubmitted,
    this.inputFormatters,
    this.autofocus = false,
  });

  final TextEditingController controller;
  final String? label;
  final String? hintText;
  final TextInputType? keyboardType;
  final bool obscureText;
  final int maxLines;
  final TextAlign textAlign;
  final TextInputAction? textInputAction;
  final ValueChanged<String>? onSubmitted;
  final List<TextInputFormatter>? inputFormatters;
  final bool autofocus;

  @override
  State<AppInputListItem> createState() => _AppInputListItemState();
}

class _AppInputListItemState extends State<AppInputListItem> {
  final FocusNode _focusNode = FocusNode();
  late bool _obscured = widget.obscureText;

  @override
  void dispose() {
    _focusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cs = context.colorScheme;
    final multiline = widget.maxLines > 1 && !_obscured;
    final field = TextField(
      controller: widget.controller,
      focusNode: _focusNode,
      autofocus: widget.autofocus,
      obscureText: _obscured,
      keyboardType: widget.obscureText
          ? TextInputType.visiblePassword
          : widget.keyboardType,
      autocorrect: !widget.obscureText &&
          widget.keyboardType != TextInputType.url,
      enableIMEPersonalizedLearning: !widget.obscureText,
      maxLines: _obscured ? 1 : widget.maxLines,
      minLines: 1,
      textAlign: widget.textAlign,
      textInputAction: widget.textInputAction,
      onSubmitted: widget.onSubmitted,
      inputFormatters: widget.inputFormatters,
      style: context.listTitleStyle,
      decoration: InputDecoration.collapsed(
        hintText: widget.hintText,
      ),
    );

    final Widget titleWidget;
    if (widget.label == null) {
      titleWidget = field;
    } else if (multiline) {
      titleWidget = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 8,
        children: [
          Text(widget.label!, style: context.listTitleStyle),
          field,
        ],
      );
    } else {
      titleWidget = Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        spacing: 12,
        children: [
          ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 72, maxWidth: 116),
            child: Text(
              widget.label!,
              style: context.listTitleStyle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          Expanded(child: field),
        ],
      );
    }

    return DecorationListItem(
      alignment: multiline ? ListRowAlignment.top : ListRowAlignment.center,
      minVerticalPadding: multiline ? 14 : null,
      onPressed: _focusNode.requestFocus,
      title: titleWidget,
      trailing: widget.obscureText
          ? IconButton(
              tooltip: _obscured ? '显示' : '隐藏',
              icon: AppIcon(
                _obscured ? AppIcons.eye : AppIcons.eyeOff,
                size: 20,
                color: cs.onSurfaceVariant,
              ),
              onPressed: () {
                AppHaptics.selection();
                setState(() => _obscured = !_obscured);
              },
            )
          : null,
    );
  }
}

class AppPageScaffold extends StatefulWidget {
  const AppPageScaffold({
    super.key,
    required this.title,
    required this.body,
    this.actions = const [],
    this.iconActions = const [],
    this.menuItems = const [],
    this.leading,
    this.loading = false,
    this.foot,
    this.footInset = 0,
    this.headerBuilder,
    this.backgroundColor,
  });

  final String title;
  final Widget body;
  final List<Widget> actions;
  final List<IconButtonData> iconActions;
  final List<PopupMenuItem> menuItems;
  final Widget? leading;
  final bool loading;
  final Widget? foot;
  final double footInset;
  final Widget? Function(BuildContext context)? headerBuilder;
  final Color? backgroundColor;

  @override
  State<AppPageScaffold> createState() => _AppPageScaffoldState();
}

class _AppPageScaffoldState extends State<AppPageScaffold> {
  static final _staticListenable = Listenable.merge(const []);
  late final ValueNotifier<bool> _loadingNotifier = ValueNotifier<bool>(
    widget.loading,
  );
  SheetCover? _cover;

  bool get _inSheet => ScaffoldSurface.of(context).isModal;

  void _syncLoading([AnimationStatus? _]) {
    _loadingNotifier.value =
        widget.loading && !_inSheet && (_cover?.isDismissed ?? true);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final cover = sheetCoverOf(context);
    if (!identical(cover, _cover)) {
      _cover?.removeStatusListener(_syncLoading);
      _cover = cover..addStatusListener(_syncLoading);
    }
    _syncLoading();
  }

  @override
  void didUpdateWidget(covariant AppPageScaffold oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.loading != widget.loading) {
      _syncLoading();
    }
  }

  @override
  void dispose() {
    _cover?.removeStatusListener(_syncLoading);
    _loadingNotifier.dispose();
    super.dispose();
  }

  Widget? _buildLeading(BuildContext context, ScaffoldSurface surface) {
    final explicit = widget.leading;
    if (explicit != null) {
      return Center(
        child: BarItemPresence(child: ElasticPress(child: explicit)),
      );
    }
    final route = ModalRoute.of(context);
    if (!surface.isModal &&
        !surface.isCompact &&
        route?.impliesAppBarDismissal == true) {
      final useClose = route is PageRoute && route.fullscreenDialog;
      final l10n = UiLocalizations.of(context);
      return Center(
        child: BarItemPresence(
          child: ElasticPress(
            child: AppBarActionButton(
              data: IconButtonData(
                glyph: useClose
                    ? Glyphs.close
                    : Glyphs.backFor(defaultTargetPlatform),
                tooltip: useClose ? l10n.close : l10n.back,
                onPressed: () => Navigator.maybePop(context),
              ),
            ),
          ),
        ),
      );
    }
    return null;
  }

  List<Widget> _buildBarActions(BuildContext context) {
    final items = <Widget>[];
    final icons = widget.iconActions;
    Widget buildIconBtn(IconButtonData data) {
      final glyph = data.isSelected == true
          ? (data.selectedGlyph ?? data.glyph)
          : data.glyph;
      final iconData = AppGlyphs.iconDataFor(glyph);
      return AppBarActionButton(
        data: data,
        icon: iconData != null
            ? AppIcon(iconData)
            : GlyphIcon(glyph, size: appIconSize),
      );
    }
    if (icons.length > 1) {
      items.add(
        TonalButtonGroup(
          children: [for (final data in icons.take(2)) buildIconBtn(data)],
        ),
      );
      for (final data in icons.skip(2)) {
        items.add(
          ElasticPress(
            enabled: !data.isLoading &&
                (data.onPressed != null || data.menuItems != null),
            child: buildIconBtn(data),
          ),
        );
      }
    } else if (icons.length == 1) {
      final data = icons.first;
      items.add(
        ElasticPress(
          enabled: !data.isLoading &&
              (data.onPressed != null || data.menuItems != null),
          child: buildIconBtn(data),
        ),
      );
    }
    for (final action in widget.actions) {
      items.add(ElasticPress(child: action));
    }
    if (widget.menuItems.isNotEmpty) {
      items.add(
        ElasticPress(
          child: PopupAnchor(
            targetBuilder: (open) => IconButton(
              tooltip: UiLocalizations.of(context).more,
              onPressed: open,
              icon: const BarItemGlyph(child: AppIcon(AppIcons.more)),
            ),
            popupBuilder: (_) => PopupMenu(items: widget.menuItems),
          ),
        ),
      );
    }
    if (items.isEmpty) return const <Widget>[];
    final uncovered = ReverseAnimation(sheetCoverOf(context));
    final spaced = genActions(items, edge: AppBarActionEdge.container);
    return [
      for (final action in spaced)
        action is SizedBox || action is ActionEdgeGap
            ? action
            : BarItemPresence(
                child: FadeTransition(opacity: uncovered, child: action),
              ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final surface = ScaffoldSurface.of(context);
    final isCompact = surface.isCompact;
    final isMobileView = ViewScope.isMobileOf(context);
    final pushed =
        !surface.isModal &&
        isMobileView &&
        ModalRoute.of(context)?.impliesAppBarDismissal == true;
    final compactTitle = isCompact || pushed;
    final titleStyle = compactTitle
        ? AppTextStyle.headline.of(context)
        : AppTextStyle.pageTitle.of(context);
    final titleEndInset = appBarActionInset(
      context,
      isCompactBar(context, isMobileView),
    );

    return PrismScaffold(
      backgroundColor: widget.backgroundColor,
      bar: ScaffoldBar(
        isCompact: isCompact,
        backgroundColor: widget.backgroundColor,
        listenable: _staticListenable,
        loading: _loadingNotifier,
        builder: (context) {
          final leading = _buildLeading(context, surface);
          final titleWidget = BarItemPresence.title(child: Text(widget.title));
          return TonalButtonTheme(
            glass: LiquidGlassScope.of(context),
            child: AppBar(
              clipBehavior: Clip.none,
              toolbarHeight: isCompact ? sheetToolbarHeight : null,
              centerTitle: isCompact,
              titleTextStyle: titleStyle,
              leading: leading,
              titleSpacing: leading == null ? null : 0,
              title: leading == null || isCompact
                  ? titleWidget
                  : Padding(
                      padding: EdgeInsetsDirectional.only(end: titleEndInset),
                      child: titleWidget,
                    ),
              actions: _buildBarActions(context),
            ),
          );
        },
      ),
      headerBuilder: widget.headerBuilder,
      foot: widget.foot,
      footInset: widget.footInset,
      body: widget.body,
    );
  }
}

Future<bool> showConfirmDialog({
  required BuildContext context,
  required String title,
  required String message,
  String confirmLabel = '确定',
  String cancelLabel = '取消',
  bool destructive = false,
}) async {
  AppHaptics.light();
  final result = await showFloatingDialog<bool>(
    context: context,
    child: AlertDialog(
      title: title,
      destructive: destructive,
      actions: [
        TextButton(
          onPressed: () {
            AppHaptics.selection();
            Navigator.of(context).pop(false);
          },
          child: Text(cancelLabel),
        ),
        TextButton(
          onPressed: () {
            AppHaptics.medium();
            Navigator.of(context).pop(true);
          },
          child: Text(confirmLabel),
        ),
      ],
      child: Text(message),
    ),
  );
  return result == true;
}

Future<String?> showTextInputDialog({
  required BuildContext context,
  required String title,
  String? hintText,
  String initialValue = '',
  String confirmLabel = '确定',
  bool obscureText = false,
  TextInputType? keyboardType,
}) async {
  final controller = TextEditingController(text: initialValue);
  AppHaptics.light();
  final result = await showFloatingDialog<String>(
    context: context,
    child: AlertDialog(
      title: title,
      hasFields: true,
      actions: [
        TextButton(
          onPressed: () {
            AppHaptics.selection();
            Navigator.of(context).pop();
          },
          child: const Text('取消'),
        ),
        TextButton(
          onPressed: () {
            AppHaptics.selection();
            Navigator.of(context).pop(controller.text.trim());
          },
          child: Text(confirmLabel),
        ),
      ],
      child: obscureText
          ? SecretTextFormField(
              controller: controller,
              decoration: InputDecoration(hintText: hintText),
            )
          : TextField(
              controller: controller,
              keyboardType: keyboardType,
              decoration: InputDecoration(hintText: hintText),
              autofocus: true,
            ),
    ),
  );
  controller.dispose();
  return result;
}

Future<T?> showOptionPickerSheet<T>({
  required BuildContext context,
  required String title,
  required List<({T value, String label, String? subtitle})> options,
  required T? selected,
}) {
  AppHaptics.light();
  return showSheet<T>(
    context: context,
    builder: (sheetCtx) => AppPageScaffold(
      title: title,
      actions: [
        IconButton(
          onPressed: () => Navigator.of(sheetCtx).pop(),
          icon: const AppIcon(AppIcons.close),
          tooltip: '关闭',
        ),
      ],
      body: AppContentView(
        children: [
          generateSection(
            items: [
              for (final opt in options)
                DecorationListItem(
                  title: Text(opt.label),
                  subtitle: opt.subtitle != null && opt.subtitle!.isNotEmpty
                      ? Text(opt.subtitle!)
                      : null,
                  isSelected: opt.value == selected,
                  trailing: opt.value == selected
                      ? AppIcon(
                          AppIcons.check,
                          color: sheetCtx.colorScheme.primary,
                          size: 20,
                        )
                      : null,
                  onPressed: () {
                    AppHaptics.selection();
                    Navigator.of(sheetCtx).pop(opt.value);
                  },
                ),
            ],
          ),
        ],
      ),
    ),
  );
}

/// Opens a compact dropdown menu anchored to the end of [context]'s widget
/// instead of a full-height sheet, so pickers inside sheets never stack
/// another sheet on top. The menu always grows out of its top-right corner at
/// the row's right side (near the value/chevron), FlClash style, falling back
/// to [showOptionPickerSheet] when no render box is available.
Future<T?> showDropdownPicker<T>({
  required BuildContext context,
  required List<({T value, String label, String? subtitle})> options,
  required T? selected,
}) async {
  if (options.isEmpty) return null;
  final navigator = Navigator.maybeOf(context);
  final box = context.findRenderObject();
  final navigatorBox = navigator?.context.findRenderObject();
  if (navigator == null ||
      box is! RenderBox ||
      !box.hasSize ||
      navigatorBox is! RenderBox) {
    return showOptionPickerSheet<T>(
      context: context,
      title: '请选择',
      selected: selected,
      options: options,
    );
  }
  AppHaptics.light();
  final anchor = MatrixUtils.transformRect(
    box.getTransformTo(navigatorBox),
    Offset.zero & box.size,
  );
  T? picked;
  final route = _DropdownMenuRoute<void>(
    barrierLabel: '关闭',
    anchor: anchor,
    elevated: ElevatedSurfaceTheme.isIn(context),
    builder: (_) => PopupMenu(
      maxVisibleItems:
          options.length > 8 &&
              options.every(
                (o) => o.subtitle == null || o.subtitle!.isEmpty,
              )
          ? 8
          : null,
      items: [
        for (final opt in options)
          PopupMenuItem(
            label: opt.label,
            subtitle: opt.subtitle,
            checked: opt.value == selected,
            onPressed: () {
              picked = opt.value;
            },
          ),
      ],
    ),
  );
  await navigator.push(route);
  return picked;
}

/// A lightweight dropdown route that anchors the menu to the end of the
/// tapped row and scales/fades it in from its top-right corner, so the menu
/// visibly unfolds from the right edge instead of morphing across the screen.
class _DropdownMenuRoute<T> extends PopupRoute<T> {
  _DropdownMenuRoute({
    required this.anchor,
    required this.builder,
    required this.elevated,
    required this.barrierLabel,
  });

  final Rect anchor;
  final WidgetBuilder builder;
  final bool elevated;

  @override
  final String? barrierLabel;

  @override
  Color? get barrierColor => null;

  @override
  bool get barrierDismissible => true;

  @override
  Duration get transitionDuration => const Duration(milliseconds: 160);

  @override
  Duration get reverseTransitionDuration => const Duration(milliseconds: 120);

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) {
    final media = MediaQuery.of(context);
    final curve = CurveTween(curve: Curves.easeOutCubic);
    final fade = animation.drive(curve);
    final scale = fade.drive(Tween<double>(begin: 0.92, end: 1.0));
    Widget menu = FadeTransition(
      opacity: fade,
      child: ScaleTransition(
        scale: scale,
        alignment: Alignment.topRight,
        child: Builder(builder: builder),
      ),
    );
    if (elevated) {
      menu = ElevatedSurfaceTheme(child: menu);
    }
    return SurfaceScope(
      level: SurfaceLevel.floatingOf(context.colorScheme),
      child: CustomSingleChildLayout(
        delegate: _DropdownMenuLayout(
          anchor: anchor,
          insets: media.padding + const EdgeInsets.all(16),
        ),
        child: menu,
      ),
    );
  }
}

class _DropdownMenuLayout extends SingleChildLayoutDelegate {
  const _DropdownMenuLayout({required this.anchor, required this.insets});

  final Rect anchor;
  final EdgeInsets insets;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) {
    return BoxConstraints.loose(
      Size(
        math.max(0, constraints.maxWidth - insets.horizontal),
        math.max(0, constraints.maxHeight - insets.vertical),
      ),
    );
  }

  @override
  Offset getPositionForChild(Size size, Size childSize) {
    final maxX = size.width - insets.right - childSize.width;
    final maxY = size.height - insets.bottom - childSize.height;
    final x = (anchor.right - childSize.width)
        .clamp(insets.left, math.max(insets.left, maxX))
        .toDouble();
    final y = (anchor.top - 8)
        .clamp(insets.top, math.max(insets.top, maxY))
        .toDouble();
    return Offset(x, y);
  }

  @override
  bool shouldRelayout(_DropdownMenuLayout oldDelegate) =>
      anchor != oldDelegate.anchor || insets != oldDelegate.insets;
}

Future<bool> showMissingFontsDialog({
  required BuildContext context,
  required List<String> missingFonts,
}) async {
  AppHaptics.warning();
  final result = await showFloatingDialog<bool>(
    context: context,
    child: AlertDialog(
      title: '缺少字体',
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('取消'),
        ),
        TextButton(
          onPressed: () {
            AppHaptics.medium();
            Navigator.of(context).pop(true);
          },
          child: const Text('继续打印'),
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        spacing: 6,
        children: [
          const Text('以下字体未安装，将使用替代字体打印：'),
          for (final font in missingFonts)
            Text(
              '• $font',
              style: AppTextStyle.footnote
                  .of(context, emphasized: true)
                  .copyWith(color: context.colorScheme.onSurface),
            ),
        ],
      ),
    ),
  );
  return result == true;
}

/// Interactive missing-fonts suggestion & one-click open-source font installer
/// sheet aligned with `hanxi/cups-web` v0.3.x (`/api/fonts/suggest`, `/api/fonts/install`, `/api/fonts/upload`).
Future<void> showReportedMissingFontsSheet({
  required BuildContext context,
  required List<String> missingFonts,
  required CupsApiClient? Function() createApiClient,
  bool canInstall = true,
  Future<void> Function()? onFontsInstalled,
}) {
  if (missingFonts.isEmpty) return Future<void>.value();
  AppHaptics.warning();
  return showSheet<void>(
    context: context,
    props: const SheetProps(detents: [0.65, 0.9]),
    builder: (_) => _MissingFontsInstallSheet(
      missingFonts: missingFonts,
      createApiClient: createApiClient,
      canInstall: canInstall,
      onFontsInstalled: onFontsInstalled,
    ),
  );
}

class _MissingFontsInstallSheet extends StatefulWidget {
  const _MissingFontsInstallSheet({
    required this.missingFonts,
    required this.createApiClient,
    required this.canInstall,
    this.onFontsInstalled,
  });

  final List<String> missingFonts;
  final CupsApiClient? Function() createApiClient;
  final bool canInstall;
  final Future<void> Function()? onFontsInstalled;

  @override
  State<_MissingFontsInstallSheet> createState() =>
      _MissingFontsInstallSheetState();
}

class _MissingFontsInstallSheetState extends State<_MissingFontsInstallSheet> {
  bool _loading = true;
  bool _busy = false;
  String? _installingId;
  List<FontSuggestion> _suggestions = const [];

  @override
  void initState() {
    super.initState();
    Future.microtask(_loadSuggestions);
  }

  Future<void> _loadSuggestions() async {
    final client = widget.createApiClient();
    if (client == null) {
      if (mounted) {
        setState(() {
          _loading = false;
          _suggestions = [
            for (final f in widget.missingFonts) FontSuggestion(font: f),
          ];
        });
      }
      return;
    }
    try {
      final list = await client.suggestFonts(widget.missingFonts);
      if (mounted) {
        setState(() {
          _suggestions = list.isNotEmpty
              ? list
              : [for (final f in widget.missingFonts) FontSuggestion(font: f)];
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _suggestions = [
            for (final f in widget.missingFonts) FontSuggestion(font: f),
          ];
          _loading = false;
        });
      }
    } finally {
      client.close();
    }
  }

  Future<void> _installFont(FontSuggestion s) async {
    final client = widget.createApiClient();
    if (client == null || s.installId.isEmpty) return;
    setState(() {
      _busy = true;
      _installingId = s.installId;
    });
    try {
      await client.installCatalogFont(s.installId);
      AppHaptics.success();
      if (mounted) {
        showAppToast(
          context,
          '已安装 ${s.installName.isNotEmpty ? s.installName : s.installId}，下次转换或重打将自动生效',
          level: BannerLevel.success,
        );
      }
      await widget.onFontsInstalled?.call();
      await _loadSuggestions();
    } catch (e) {
      AppHaptics.error();
      if (mounted) {
        showAppToast(context, '字体安装失败：$e', level: BannerLevel.error);
      }
    } finally {
      client.close();
      if (mounted) {
        setState(() {
          _busy = false;
          _installingId = null;
        });
      }
    }
  }

  Future<void> _uploadFont() async {
    final files = await NativeBridge.instance.pickFiles(allowMultiple: true);
    if (files.isEmpty || !mounted) return;
    const allowed = {'ttf', 'ttc', 'otf'};
    for (final f in files) {
      final dot = f.filename.lastIndexOf('.');
      final ext = dot < 0 ? '' : f.filename.substring(dot + 1).toLowerCase();
      if (!allowed.contains(ext)) {
        if (mounted) {
          showAppToast(
            context,
            '仅支持 .ttf / .ttc / .otf 字体文件：${f.filename}',
            level: BannerLevel.error,
          );
        }
        return;
      }
    }
    final client = widget.createApiClient();
    if (client == null) return;
    setState(() => _busy = true);
    try {
      await client.uploadUserFonts([
        for (final f in files) (file: File(f.path), filename: f.filename),
      ]);
      AppHaptics.success();
      if (mounted) {
        showAppToast(context, '字体已上传，可重新转换或打印', level: BannerLevel.success);
      }
      await widget.onFontsInstalled?.call();
      await _loadSuggestions();
    } catch (e) {
      AppHaptics.error();
      if (mounted) {
        showAppToast(context, '上传失败：$e', level: BannerLevel.error);
      }
    } finally {
      client.close();
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AppPageScaffold(
      title: '检测到缺失字体',
      loading: _loading || _busy,
      actions: [
        if (widget.canInstall)
          IconButton(
            tooltip: '上传字体',
            icon: const AppIcon(AppIcons.add),
            onPressed: _busy ? null : _uploadFont,
          ),
        IconButton(
          tooltip: '关闭',
          icon: const AppIcon(AppIcons.close),
          onPressed: () => Navigator.of(context).pop(),
        ),
      ],
      body: AppContentView(
        children: [
          generateSection(
            title: '说明',
            items: const [
              DecorationListItem(
                leading: AppIcon(AppIcons.info, size: 20),
                title: Text('已使用替代字体继续处理'),
                subtitle: Text('安装推荐的开源替代字体或上传对应 TrueType 字体后，重新打印即可还原排版。'),
              ),
            ],
          ),
          generateSection(
            title: '缺失字体 (${_suggestions.length})',
            last: true,
            items: [
              for (final s in _suggestions)
                DecorationListItem(
                  leading: const AppIconBadge(
                    icon: AppIcons.font,
                    tone: GlyphTone.system,
                  ),
                  title: Text(s.font),
                  subtitle: Text(
                    s.installName.isNotEmpty
                        ? '推荐替代：${s.installName}'
                        : '暂无开源替代字体，可自行下载后点击右上角上传',
                  ),
                  trailing: s.installId.isNotEmpty
                      ? (s.installed
                            ? const StatusPill(
                                label: '已安装',
                                tone: StatusTone.success,
                              )
                            : AppTonalButton(
                                label: _installingId == s.installId
                                    ? '安装中…'
                                    : '一键安装',
                                onPressed: (widget.canInstall && !_busy)
                                    ? () => _installFont(s)
                                    : null,
                              ))
                      : (s.searchUrl.isNotEmpty
                            ? AppTonalButton(
                                label: '搜索字体',
                                onPressed: () {
                                  AppHaptics.selection();
                                  NativeBridge.instance.openInAppBrowser(
                                    s.searchUrl,
                                    toolbarColor: context.colorScheme.surface,
                                  );
                                },
                              )
                            : null),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Previews raw images directly or PDFs page-by-page with Save / Share / Open / Queue actions.
Future<void> showFilePreviewSheet({
  required BuildContext context,
  required String filename,
  required Uint8List bytes,
  required String mimeType,
  CupsApiClient? apiClient,
  bool preprocess = false,
  int preprocessTimeoutSec = 0,
  int initialRotation = 0,
  ValueChanged<int>? onRotationChanged,
  Future<void> Function()? onAddToQueue,
  Future<void> Function(Uint8List bytes, String filename, String mimeType)?
  onAddToQueueData,
}) {
  AppHaptics.light();
  return showSheet<void>(
    context: context,
    props: const SheetProps(detents: [0.85, 0.96]),
    builder: (ctx) => _FilePreviewSheet(
      filename: filename,
      bytes: bytes,
      mimeType: mimeType,
      apiClient: apiClient,
      preprocess: preprocess,
      preprocessTimeoutSec: preprocessTimeoutSec,
      initialRotation: initialRotation,
      onRotationChanged: onRotationChanged,
      onAddToQueue: onAddToQueue,
      onAddToQueueData: onAddToQueueData,
    ),
  );
}

class _FilePreviewSheet extends StatefulWidget {
  const _FilePreviewSheet({
    required this.filename,
    required this.bytes,
    required this.mimeType,
    this.apiClient,
    this.preprocess = false,
    this.preprocessTimeoutSec = 0,
    this.initialRotation = 0,
    this.onRotationChanged,
    this.onAddToQueue,
    this.onAddToQueueData,
  });

  final String filename;
  final Uint8List bytes;
  final String mimeType;
  final CupsApiClient? apiClient;
  final bool preprocess;
  final int preprocessTimeoutSec;
  final int initialRotation;
  final ValueChanged<int>? onRotationChanged;
  final Future<void> Function()? onAddToQueue;
  final Future<void> Function(Uint8List bytes, String filename, String mimeType)?
  onAddToQueueData;

  @override
  State<_FilePreviewSheet> createState() => _FilePreviewSheetState();
}

class _FilePreviewSheetState extends State<_FilePreviewSheet> {
  int _page = 1;
  int? _totalPages;
  Uint8List? _renderedPage;
  bool _loadingPage = false;
  String? _error;
  int _rotation = 0;
  final Map<int, Uint8List> _pageCache = {};
  PageController? _pageController;

  bool get _isImage {
    final lower = widget.filename.toLowerCase();
    return widget.mimeType.startsWith('image/') ||
        lower.endsWith('.png') ||
        lower.endsWith('.jpg') ||
        lower.endsWith('.jpeg') ||
        lower.endsWith('.webp');
  }

  bool get _isPdf =>
      widget.mimeType == 'application/pdf' ||
      widget.filename.toLowerCase().endsWith('.pdf');

  @override
  void initState() {
    super.initState();
    _rotation = ((widget.initialRotation % 360) + 360) % 360;
    if (_isPdf && widget.apiClient != null) {
      _loadPdfPage(1);
    }
  }

  @override
  void dispose() {
    _pageController?.dispose();
    super.dispose();
  }

  void _setRotation(int next) {
    final normalized = ((next % 360) + 360) % 360;
    if (normalized == _rotation) return;
    setState(() => _rotation = normalized);
    widget.onRotationChanged?.call(_rotation);
  }

  PageController get _pdfController =>
      _pageController ??= PageController(initialPage: math.max(0, _page - 1));

  Future<void> _loadPdfPage(int page) async {
    final client = widget.apiClient;
    if (client == null) return;
    final cached = _pageCache[page];
    if (cached != null) {
      setState(() {
        _page = page;
        _renderedPage = cached;
        _loadingPage = false;
        _error = null;
      });
      return;
    }
    setState(() {
      _page = page;
      _renderedPage = null;
      _loadingPage = true;
      _error = null;
    });
    try {
      final res = await client.previewPdfPage(
        pdfBytes: widget.bytes,
        filename: widget.filename,
        page: page,
        preprocess: widget.preprocess,
        preprocessTimeoutSec: widget.preprocessTimeoutSec,
      );
      if (!mounted) return;
      _pageCache[page] = res.pngBytes;
      setState(() {
        _page = page;
        _renderedPage = res.pngBytes;
        _totalPages = res.pageCount ?? _totalPages;
        _loadingPage = false;
      });
      if (res.preprocessStatus.isNotEmpty) {
        showPreprocessStatusToast(context, res.preprocessStatus);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loadingPage = false;
      });
    }
  }

  Future<void> _goToPage(int page) async {
    if (page < 1) return;
    final total = _totalPages;
    if (total != null && total > 1) {
      await _pdfController.animateToPage(
        page - 1,
        duration: const Duration(milliseconds: 240),
        curve: Curves.easeOutCubic,
      );
    } else {
      await _loadPdfPage(page);
    }
  }

  Future<({Uint8List bytes, String filename, String mimeType})>
  _exportPayload() async {
    final unchanged = (
      bytes: widget.bytes,
      filename: widget.filename,
      mimeType: widget.mimeType,
    );
    if (!_isImage || _rotation % 360 == 0) return unchanged;
    try {
      final codec = await ui.instantiateImageCodec(widget.bytes);
      final frame = await codec.getNextFrame();
      final image = frame.image;
      final swapped = _rotation % 180 != 0;
      final width = swapped ? image.height : image.width;
      final height = swapped ? image.width : image.height;
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);
      canvas.translate(width / 2, height / 2);
      canvas.rotate(_rotation * math.pi / 180);
      canvas.translate(-image.width / 2, -image.height / 2);
      canvas.drawImage(image, Offset.zero, Paint());
      final picture = recorder.endRecording();
      final output = await picture.toImage(width, height);
      final data = await output.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      output.dispose();
      if (data == null) return unchanged;
      final name = widget.filename;
      final dot = name.lastIndexOf('.');
      final stem = dot > 0 ? name.substring(0, dot) : name;
      return (
        bytes: data.buffer.asUint8List(),
        filename: '$stem.png',
        mimeType: 'image/png',
      );
    } catch (_) {
      return unchanged;
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = context.colorScheme;
    return AppPageScaffold(
      title: widget.filename,
      loading: _loadingPage,
      actions: [
        IconButton(
          tooltip: '关闭',
          icon: const AppIcon(AppIcons.close),
          onPressed: () => Navigator.of(context).pop(),
        ),
      ],
      body: AppContentView(
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                AppTonalButton(
                  icon: AppIcons.download,
                  label: '保存',
                  onPressed: () async {
                    AppHaptics.medium();
                    final payload = await _exportPayload();
                    final saved = await NativeBridge.instance
                        .saveFileToDownloads(
                          filename: payload.filename,
                          bytes: payload.bytes,
                          mimeType: payload.mimeType,
                        );
                    if (!context.mounted) return;
                    showAppToast(
                      context,
                      saved != null ? '已保存' : '保存失败',
                      level: saved != null
                          ? BannerLevel.success
                          : BannerLevel.error,
                    );
                  },
                ),
                AppTonalButton(
                  icon: AppIcons.share,
                  label: '分享',
                  onPressed: () async {
                    AppHaptics.selection();
                    final payload = await _exportPayload();
                    await NativeBridge.instance.shareFile(
                      filename: payload.filename,
                      bytes: payload.bytes,
                      mimeType: payload.mimeType,
                    );
                  },
                ),
                AppTonalButton(
                  icon: AppIcons.externalLink,
                  label: '打开',
                  onPressed: () async {
                    AppHaptics.selection();
                    final payload = await _exportPayload();
                    await NativeBridge.instance.openFile(
                      filename: payload.filename,
                      bytes: payload.bytes,
                      mimeType: payload.mimeType,
                    );
                  },
                ),
                if (_isImage) ...[
                  AppTonalButton(
                    icon: AppIcons.rotateLeft,
                    label: '向左旋转',
                    onPressed: () {
                      AppHaptics.selection();
                      _setRotation(_rotation - 90);
                    },
                  ),
                  AppTonalButton(
                    icon: AppIcons.rotateRight,
                    label: '向右旋转',
                    onPressed: () {
                      AppHaptics.selection();
                      _setRotation(_rotation + 90);
                    },
                  ),
                ],
                if (widget.onAddToQueue != null ||
                    widget.onAddToQueueData != null)
                  FilledButton.icon(
                    icon: const AppIcon(AppIcons.printer),
                    label: const Text('加入队列'),
                    onPressed: () async {
                      if (widget.onAddToQueueData != null) {
                        final payload = await _exportPayload();
                        await widget.onAddToQueueData!(
                          payload.bytes,
                          payload.filename,
                          payload.mimeType,
                        );
                      } else {
                        await widget.onAddToQueue!();
                      }
                      if (context.mounted) Navigator.of(context).pop();
                    },
                  ),
              ],
            ),
          ),
          if (_isImage) ...[
            ClipRSuperellipse(
              borderRadius: AppRadius.all(AppCorner.lg),
              child: Surface(
                color: cs.surfaceContainerHigh,
                child: RotatedBox(
                  quarterTurns: ((_rotation ~/ 90) % 4 + 4) % 4,
                  child: Image.memory(widget.bytes, fit: BoxFit.contain),
                ),
              ),
            ),
            if (_rotation != 0) ...[
              const SizedBox(height: 8),
              Text(
                '预览旋转 $_rotation°',
                textAlign: TextAlign.center,
                style: context.listSubtitleStyle,
              ),
            ],
          ] else if (_isPdf) ...[
            if (_error != null)
              Card(
                isError: true,
                inert: true,
                padding: const EdgeInsets.all(16),
                child: Text('预览失败：$_error'),
              )
            else if (_totalPages != null && _totalPages! > 1)
              SizedBox(
                height: math.min(
                  MediaQuery.sizeOf(context).height * 0.52,
                  560,
                ),
                child: PageView.builder(
                  controller: _pdfController,
                  itemCount: _totalPages,
                  onPageChanged: (index) {
                    AppHaptics.selection();
                    _loadPdfPage(index + 1);
                  },
                  itemBuilder: (ctx, index) {
                    final bytes = _pageCache[index + 1];
                    if (bytes != null) {
                      return Center(
                        child: ClipRSuperellipse(
                          borderRadius: AppRadius.all(AppCorner.lg),
                          child: Surface(
                            color: cs.surfaceContainerLowest,
                            child: Image.memory(bytes, fit: BoxFit.contain),
                          ),
                        ),
                      );
                    }
                    return const Center(child: ActivityIndicator());
                  },
                ),
              )
            else if (_renderedPage != null)
              ClipRSuperellipse(
                borderRadius: AppRadius.all(AppCorner.lg),
                child: Surface(
                  color: cs.surfaceContainerLowest,
                  child: Image.memory(_renderedPage!, fit: BoxFit.contain),
                ),
              )
            else
              const Padding(
                padding: EdgeInsets.all(32),
                child: Center(child: ActivityIndicator()),
              ),
            const SizedBox(height: 14),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              spacing: 12,
              children: [
                AppTonalButton(
                  label: '上一页',
                  onPressed: _page > 1 && !_loadingPage
                      ? () {
                          AppHaptics.selection();
                          _goToPage(_page - 1);
                        }
                      : null,
                ),
                Text(
                  _totalPages != null ? '$_page / $_totalPages' : '第 $_page 页',
                  style: AppTextStyle.subheadline.of(context, emphasized: true),
                ),
                AppTonalButton(
                  label: '下一页',
                  onPressed:
                      (_totalPages == null || _page < _totalPages!) &&
                          !_loadingPage
                      ? () {
                          AppHaptics.selection();
                          _goToPage(_page + 1);
                        }
                      : null,
                ),
              ],
            ),
            if (_totalPages != null && _totalPages! > 1)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  '左右滑动切页',
                  textAlign: TextAlign.center,
                  style: context.listSubtitleStyle,
                ),
              ),
          ] else
            Card(
              inert: true,
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 6,
                children: [
                  Text(
                    widget.filename,
                    style: AppTextStyle.headline.of(context),
                  ),
                  Text(
                    formatBytes(widget.bytes.length),
                    style: context.listSubtitleStyle,
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
