import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';

import '../../models/server_profile.dart';
import '../../services/haptics.dart';
import '../../state/app_controller.dart';
import '../app_glyphs.dart';
import '../widgets/common_widgets.dart';
import '../widgets/flclash_list_item.dart';

const _infoSectionSpacing = 24.0;
const _infoSectionContentGap = 8.0;

String colorStyleLabel(ColorStyle style) => switch (style) {
  ColorStyle.vivid => '鲜明',
  ColorStyle.tinted => '浸润',
  ColorStyle.soft => '柔和',
  ColorStyle.monochrome => '单色',
};

/// Pixel-level port of FlClash's `ThemeView` (`lib/views/theme.dart` +
/// `theme_preview.dart` + `theme_summary.dart` + `theme_color.dart`).
class ThemePage extends StatelessWidget {
  const ThemePage({super.key, required this.controller});

  final AppController controller;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final theme = controller.themeSettings;
        final isCompact = context.isInCompactSheet;
        return AppPageScaffold(
          title: '外观与主题',
          actions: isCompact
              ? [
                  IconButton(
                    tooltip: '关闭',
                    icon: const AppGlyphIcon(Glyphs.close),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ]
              : const [],
          body: ListView(
            padding: EdgeInsets.only(
              top: context.contentTopPadding + (isCompact ? 4 : 8),
              bottom: 32 + context.bottomInset,
            ),
            children: [
              _ThemeLivePreview(controller: controller),
              const SizedBox(height: _infoSectionSpacing),
              _ThemeModeSection(controller: controller, theme: theme),
              const SizedBox(height: _infoSectionSpacing),
              _PureBlackSection(controller: controller, theme: theme),
              const SizedBox(height: _infoSectionSpacing),
              _ThemePrimaryColorSection(controller: controller, theme: theme),
              const SizedBox(height: _infoSectionSpacing),
              _NavigationBarSection(controller: controller, theme: theme),
              const SizedBox(height: _infoSectionSpacing),
              _TabAnimationSection(controller: controller, theme: theme),
              const SizedBox(height: _infoSectionSpacing),
              _LiquidGlassSection(controller: controller, theme: theme),
              const SizedBox(height: _infoSectionSpacing),
              _FilledPrefixIconsSection(controller: controller, theme: theme),
            ],
          ),
        );
      },
    );
  }
}

class _PreviewChoice<T> {
  const _PreviewChoice({
    required this.value,
    required this.label,
    required this.pictogram,
  });

  final T value;
  final String label;
  final Widget pictogram;
}

class _PreviewChoiceGroup<T> extends StatelessWidget {
  const _PreviewChoiceGroup({
    required this.title,
    required this.glyph,
    required this.choices,
    required this.value,
    required this.onChanged,
  });

  final String title;
  final Glyph glyph;
  final List<_PreviewChoice<T>> choices;
  final T value;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        InfoHeader(info: Info(label: title, glyph: glyph)),
        Padding(
          padding: context.listInsets.page(top: _infoSectionContentGap),
          child: generateGroup([
            for (final choice in choices)
              DecorationListItem(
                leading: ExcludeSemantics(child: choice.pictogram),
                title: Text(choice.label),
                isSelected: choice.value == value,
                trailing: choice.value == value ? const SelectionCheck() : null,
                onPressed: () {
                  AppHaptics.selection();
                  onChanged(choice.value);
                },
              ),
          ]),
        ),
      ],
    );
  }
}

class _ThemeModeSection extends StatelessWidget {
  const _ThemeModeSection({required this.controller, required this.theme});

  final AppController controller;
  final ThemeSettings theme;

  @override
  Widget build(BuildContext context) {
    final floatingBar = theme.floatingNavigationBar;
    final liquidGlass = theme.liquidGlass != LiquidGlassOption.off;
    final light = _MiniScreen(
      colorScheme: controller.buildColorScheme(Brightness.light),
      floatingBar: floatingBar,
      liquidGlass: liquidGlass,
    );
    final dark = _MiniScreen(
      colorScheme: controller.buildColorScheme(Brightness.dark),
      floatingBar: floatingBar,
      liquidGlass: liquidGlass,
    );
    return _PreviewChoiceGroup<ThemeMode>(
      title: '主题模式',
      glyph: AppGlyphs.sparkles,
      value: theme.themeMode,
      choices: [
        _PreviewChoice(
          value: ThemeMode.system,
          label: '跟随系统',
          pictogram: _MiniScreenThumb(
            screen: _MiniSplitScreen(light: light, dark: dark),
          ),
        ),
        _PreviewChoice(
          value: ThemeMode.light,
          label: '浅色',
          pictogram: _MiniScreenThumb(screen: light),
        ),
        _PreviewChoice(
          value: ThemeMode.dark,
          label: '深色',
          pictogram: _MiniScreenThumb(screen: dark),
        ),
      ],
      onChanged: (value) =>
          controller.updateTheme(theme.copyWith(themeMode: value)),
    );
  }
}

class _PureBlackSection extends StatelessWidget {
  const _PureBlackSection({required this.controller, required this.theme});

  final AppController controller;
  final ThemeSettings theme;

  @override
  Widget build(BuildContext context) {
    final floatingBar = theme.floatingNavigationBar;
    final liquidGlass = theme.liquidGlass != LiquidGlassOption.off;
    Widget preview(bool pureBlack) => _MiniScreenThumb(
      screen: _MiniScreen(
        colorScheme: controller.buildColorScheme(
          Brightness.dark,
          pureBlackOverride: pureBlack,
        ),
        floatingBar: floatingBar,
        liquidGlass: liquidGlass,
      ),
    );
    return _PreviewChoiceGroup<bool>(
      title: '纯黑模式',
      glyph: AppGlyphs.palette,
      value: theme.pureBlackDark,
      choices: [
        _PreviewChoice(
          value: false,
          label: '标准',
          pictogram: preview(false),
        ),
        _PreviewChoice(
          value: true,
          label: '纯黑',
          pictogram: preview(true),
        ),
      ],
      onChanged: (value) =>
          controller.updateTheme(theme.copyWith(pureBlackDark: value)),
    );
  }
}

class _ThemePrimaryColorSection extends StatelessWidget {
  const _ThemePrimaryColorSection({
    required this.controller,
    required this.theme,
  });

  final AppController controller;
  final ThemeSettings theme;

  @override
  Widget build(BuildContext context) {
    final systemColor =
        controller.systemDynamicSeedColor ?? const Color(0xFF007AFF);
    final selectedColor = theme.useDynamicColor ? null : theme.seedColorValue;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const InfoHeader(
          info: Info(label: '主题色', glyph: AppGlyphs.palette),
        ),
        Padding(
          padding: context.listInsets.page(top: _infoSectionContentGap),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 8,
            children: [
              _ColorSwatches(
                colors: [null, for (final s in presetSeedColors) s.color],
                selected: selectedColor,
                systemColor: systemColor,
                onSelect: (color) async {
                  AppHaptics.selection();
                  if (color == null) {
                    await controller.updateTheme(
                      theme.copyWith(useDynamicColor: true),
                    );
                    await controller.refreshDynamicSeedColor();
                  } else {
                    await controller.updateTheme(
                      theme.copyWith(
                        useDynamicColor: false,
                        seedColorValue: color,
                      ),
                    );
                  }
                },
              ),
              generateGroup([
                FlListItem<ColorStyle>.options(
                  title: const Text('色彩风格'),
                  options: ColorStyle.values,
                  value: theme.colorStyle,
                  textBuilder: colorStyleLabel,
                  onChanged: (style) =>
                      controller.updateTheme(theme.copyWith(colorStyle: style)),
                ),
              ]),
            ],
          ),
        ),
      ],
    );
  }
}

class _ColorSwatches extends StatelessWidget {
  const _ColorSwatches({
    required this.colors,
    required this.selected,
    required this.systemColor,
    required this.onSelect,
  });

  static const double _minGap = 6;
  static const double _ring = (_ColorSwatch.size - _ColorSwatch.dot) / 2;

  final List<int?> colors;
  final int? selected;
  final Color systemColor;
  final ValueChanged<int?> onSelect;

  @override
  Widget build(BuildContext context) {
    final colorScheme = context.colorScheme;
    final level = context.raisedSurfaceLevel;
    return Container(
      padding: EdgeInsets.all(context.listInsets.leading - _ring),
      decoration: ShapeDecoration(
        color: level.colorOf(colorScheme),
        shape: AppShape.xl,
      ),
      child: SurfaceScope(
        level: level,
        child: LayoutBuilder(
          builder: (_, constraints) {
            const cell = _ColorSwatch.size;
            final width = constraints.maxWidth;
            final columns = math.max(
              1,
              ((width + _minGap) / (cell + _minGap)).floor(),
            );
            final gap = columns > 1
                ? ((width - columns * cell) / (columns - 1)).floorToDouble()
                : 0.0;
            return Wrap(
              spacing: gap,
              runSpacing: gap,
              children: [
                for (final color in colors)
                  _ColorSwatch(
                    color: color == null ? null : Color(color),
                    systemColor: systemColor,
                    isSelected: color == selected,
                    label: color == null ? '跟随系统' : '#${color.toRadixString(16)}',
                    onPressed: () => onSelect(color),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _ColorSwatch extends StatelessWidget {
  const _ColorSwatch({
    required this.color,
    required this.systemColor,
    required this.isSelected,
    required this.label,
    required this.onPressed,
  });

  static const double size = 44;
  static const double dot = 32;
  static const double _ring = 2.5;
  static const _duration = Duration(milliseconds: 200);
  static const double _badge = 20;

  final Color? color;
  final Color systemColor;
  final bool isSelected;
  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final fill = color ?? systemColor;
    final selected = isSelected;
    final check = ThemeData.estimateBrightnessForColor(fill) == Brightness.dark
        ? Colors.white
        : Colors.black;
    return SizedBox.square(
      dimension: size,
      child: PressSurface(
        fill: Colors.transparent,
        shape: AppShape.circle,
        ringStandsOff: selected,
        selected: selected,
        childFills: true,
        onPressed: onPressed,
        child: Semantics(
          label: label,
          child: Stack(
            alignment: Alignment.center,
            children: [
              AnimatedOpacity(
                opacity: selected ? 1 : 0,
                duration: _duration,
                child: DecoratedBox(
                  decoration: ShapeDecoration(
                    shape: AppShape.circle.copyWith(
                      side: BorderSide(color: fill, width: _ring),
                    ),
                  ),
                  child: const SizedBox.expand(),
                ),
              ),
              SizedBox.square(
                dimension: dot,
                child: DecoratedBox(
                  decoration: ShapeDecoration(
                    color: fill,
                    shape: AppShape.circle,
                  ),
                ),
              ),
              if (color == null)
                const Positioned(
                  right: 0,
                  bottom: 0,
                  child: _DynamicBadge(size: _badge),
                ),
              AnimatedScale(
                scale: selected ? 1 : 0,
                duration: _duration,
                curve: Curves.easeOutBack,
                child: AppGlyphIcon(
                  Glyphs.check,
                  size: 18,
                  fill: 1,
                  color: check,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DynamicBadge extends StatelessWidget {
  const _DynamicBadge({required this.size});

  static const double _gap = 2;
  final double size;

  @override
  Widget build(BuildContext context) {
    final colorScheme = context.colorScheme;
    return Container(
      width: size,
      height: size,
      padding: const EdgeInsets.all(_gap),
      decoration: ShapeDecoration(
        color: context.surfaceLevel.colorOf(colorScheme),
        shape: AppShape.circle,
      ),
      child: DecoratedBox(
        decoration: ShapeDecoration(
          color: context.raisedSurfaceLevel.colorOf(colorScheme),
          shape: AppShape.circle,
        ),
        child: Center(
          child: AppGlyphIcon(
            AppGlyphs.sparkles,
            size: size - _gap * 2 - 4,
            color: colorScheme.onSurface,
          ),
        ),
      ),
    );
  }
}

class _NavigationBarSection extends StatelessWidget {
  const _NavigationBarSection({required this.controller, required this.theme});

  final AppController controller;
  final ThemeSettings theme;

  @override
  Widget build(BuildContext context) {
    final liquidGlass = theme.liquidGlass != LiquidGlassOption.off;
    final colorScheme = context.colorScheme;
    return _PreviewChoiceGroup<bool>(
      title: '导航栏样式',
      glyph: AppGlyphs.compose,
      value: theme.floatingNavigationBar,
      choices: [
        _PreviewChoice(
          value: true,
          label: '悬浮',
          pictogram: _MiniScreenThumb(
            screen: _MiniScreen(
              colorScheme: colorScheme,
              floatingBar: true,
              liquidGlass: liquidGlass,
            ),
          ),
        ),
        _PreviewChoice(
          value: false,
          label: '固定',
          pictogram: _MiniScreenThumb(
            screen: _MiniScreen(colorScheme: colorScheme, floatingBar: false),
          ),
        ),
      ],
      onChanged: (value) =>
          controller.updateTheme(theme.copyWith(floatingNavigationBar: value)),
    );
  }
}

class _TabAnimationSection extends StatelessWidget {
  const _TabAnimationSection({required this.controller, required this.theme});

  final AppController controller;
  final ThemeSettings theme;

  @override
  Widget build(BuildContext context) {
    final floatingBar = theme.floatingNavigationBar;
    final liquidGlass = theme.liquidGlass != LiquidGlassOption.off;
    final colorScheme = context.colorScheme;
    Widget switching(TabAnimationOption anim) => _MiniScreenThumb(
      screen: _MiniScreen(
        colorScheme: colorScheme,
        floatingBar: floatingBar,
        liquidGlass: liquidGlass,
        selected: 1,
        previous: 0,
        progress: 0.55,
        tabAnimation: anim,
      ),
    );
    return _PreviewChoiceGroup<TabAnimationOption>(
      title: '标签切换动画',
      glyph: AppGlyphs.sliders,
      value: theme.tabAnimation,
      choices: [
        _PreviewChoice(
          value: TabAnimationOption.slide,
          label: '滑动',
          pictogram: switching(TabAnimationOption.slide),
        ),
        _PreviewChoice(
          value: TabAnimationOption.fade,
          label: '淡入淡出',
          pictogram: switching(TabAnimationOption.fade),
        ),
      ],
      onChanged: (value) =>
          controller.updateTheme(theme.copyWith(tabAnimation: value)),
    );
  }
}

class _LiquidGlassSection extends StatelessWidget {
  const _LiquidGlassSection({required this.controller, required this.theme});

  final AppController controller;
  final ThemeSettings theme;

  @override
  Widget build(BuildContext context) {
    final colorScheme = context.colorScheme;
    Widget preview(bool liquidGlass) => _MiniScreenThumb(
      screen: _MiniScreen(
        colorScheme: colorScheme,
        floatingBar: true,
        liquidGlass: liquidGlass,
        selected: 1,
      ),
    );
    return _PreviewChoiceGroup<LiquidGlassOption>(
      title: '液态玻璃',
      glyph: AppGlyphs.sparkles,
      value: theme.liquidGlass,
      choices: [
        _PreviewChoice(
          value: LiquidGlassOption.off,
          label: '关闭',
          pictogram: preview(false),
        ),
        _PreviewChoice(
          value: LiquidGlassOption.standard,
          label: '标准',
          pictogram: preview(true),
        ),
        _PreviewChoice(
          value: LiquidGlassOption.ultra,
          label: '高精',
          pictogram: preview(true),
        ),
      ],
      onChanged: (value) =>
          controller.updateTheme(theme.copyWith(liquidGlass: value)),
    );
  }
}

class _FilledPrefixIconsSection extends StatelessWidget {
  const _FilledPrefixIconsSection({
    required this.controller,
    required this.theme,
  });

  final AppController controller;
  final ThemeSettings theme;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const InfoHeader(info: Info(label: '列表图标', glyph: AppGlyphs.compose)),
        Padding(
          padding: context.listInsets.page(top: _infoSectionContentGap),
          child: generateGroup([
            FlListItem.toggle(
              title: const Text('彩色填充图标'),
              value: theme.filledPrefixIcons,
              onChanged: (value) => controller.updateTheme(
                theme.copyWith(filledPrefixIcons: value),
              ),
            ),
          ]),
        ),
      ],
    );
  }
}

// ── Live interactive phone preview (ported from FlClash theme_preview.dart) ──

class _ColorSchemeTween extends Tween<ColorScheme> {
  _ColorSchemeTween({super.end});

  @override
  ColorScheme lerp(double t) => ColorScheme.lerp(begin!, end!, t);
}

class _ThemeLivePreview extends StatefulWidget {
  const _ThemeLivePreview({required this.controller});

  final AppController controller;

  @override
  State<_ThemeLivePreview> createState() => _ThemeLivePreviewState();
}

class _ThemeLivePreviewState extends State<_ThemeLivePreview>
    with SingleTickerProviderStateMixin {
  static const _duration = Duration(milliseconds: 300);

  late final AnimationController _slide = AnimationController(
    vsync: this,
    duration: kTabScrollDuration,
  );
  late final CurvedAnimation _slideCurve = CurvedAnimation(
    parent: _slide,
    curve: Curves.easeOut,
  );
  int _selected = 0;
  int? _previous;
  late TabAnimationOption _observedAnim;

  @override
  void initState() {
    super.initState();
    _observedAnim = widget.controller.themeSettings.tabAnimation;
    widget.controller.addListener(_onControllerChanged);
  }

  void _onControllerChanged() {
    final next = widget.controller.themeSettings.tabAnimation;
    if (next != _observedAnim) {
      _observedAnim = next;
      _select((_selected + 1) % _MiniScreen.destinationCount);
    }
  }

  Future<void> _select(int index) async {
    if (index == _selected || !mounted) return;
    final fade =
        widget.controller.themeSettings.tabAnimation == TabAnimationOption.fade;
    _slide.duration = fade ? fadeTabDuration : kTabScrollDuration;
    _slideCurve.curve = fade ? fadeTabCurve : Curves.easeOut;
    setState(() {
      _previous = _selected;
      _selected = index;
    });
    await _slide.forward(from: 0).orCancel.catchError((_) {});
    if (mounted && _selected == index) {
      setState(() => _previous = null);
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onControllerChanged);
    _slideCurve.dispose();
    _slide.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = widget.controller.themeSettings;
    final brightness = switch (theme.themeMode) {
      ThemeMode.light => Brightness.light,
      ThemeMode.dark => Brightness.dark,
      ThemeMode.system => MediaQuery.platformBrightnessOf(context),
    };
    final colorScheme = widget.controller.buildColorScheme(brightness);
    final floatingBar = theme.floatingNavigationBar;
    final liquidGlass = theme.liquidGlass != LiquidGlassOption.off;

    return _ThemeSummary(
      colorScheme: colorScheme,
      theme: theme,
      screen: AspectRatio(
        aspectRatio: 9 / 17,
        child: Container(
          clipBehavior: Clip.antiAlias,
          decoration: ShapeDecoration(
            shape: AppShape.lg,
            shadows: dockShadows(context.colorScheme),
          ),
          child: TweenAnimationBuilder<ColorScheme>(
            tween: _ColorSchemeTween(end: colorScheme),
            duration: _duration,
            builder: (_, animatedScheme, _) => AnimatedSwitcher(
              duration: _duration,
              child: AnimatedBuilder(
                key: ValueKey((floatingBar, liquidGlass)),
                animation: _slideCurve,
                builder: (_, _) => _MiniScreen(
                  colorScheme: animatedScheme,
                  floatingBar: floatingBar,
                  liquidGlass: liquidGlass,
                  selected: _selected,
                  previous: _previous,
                  progress: _previous == null ? 1 : _slideCurve.value,
                  tabAnimation: theme.tabAnimation,
                  onSelect: _select,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ThemeSummary extends StatelessWidget {
  const _ThemeSummary({
    required this.colorScheme,
    required this.theme,
    required this.screen,
  });

  final ColorScheme colorScheme;
  final ThemeSettings theme;
  final Widget screen;

  Widget _dot(double size, Color color) => Container(
    width: size,
    height: size,
    decoration: ShapeDecoration(shape: AppShape.circle, color: color),
  );

  Widget _bar(ColorScheme colors) {
    final floating = theme.floatingNavigationBar;
    return Container(
      width: 26,
      height: 14,
      alignment: floating ? Alignment.center : Alignment.bottomCenter,
      decoration: ShapeDecoration(
        shape: AppShape.xs,
        color: colors.surfaceContainerHigh,
      ),
      child: Container(
        width: floating ? 21 : 26,
        height: 6,
        decoration: ShapeDecoration(
          shape: floating
              ? AppShape.full
              : AppShape.vertical(bottom: AppCorner.xs),
          color: colors.surface,
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            _dot(3, colorScheme.primary),
            for (var i = 0; i < 3; i++) _dot(2, colors.outline),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colorScheme;
    final mobile = ViewScope.isMobileOf(context);
    final floating = theme.floatingNavigationBar;

    Widget capsule(Widget icon, String text) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: ShapeDecoration(
        shape: AppShape.full,
        color: context.raisedSurfaceLevel.colorOf(colors),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 7,
        children: [
          ExcludeSemantics(child: icon),
          Flexible(
            child: Text(
              text,
              style: AppTextStyle.footnote.of(context, emphasized: true),
            ),
          ),
        ],
      ),
    );

    const width = 120.0;
    const horizontalGap = 20.0;
    final phone = SizedBox(width: width, child: screen);
    return Padding(
      padding: context.listInsets.page(),
      child: LayoutBuilder(
        builder: (_, constraints) {
          final stacked = constraints.maxWidth < width + horizontalGap + 150;
          final center = mobile && stacked;
          final summary = Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: center
                ? CrossAxisAlignment.center
                : CrossAxisAlignment.start,
            spacing: 14,
            children: [
              Wrap(
                alignment: center ? WrapAlignment.center : WrapAlignment.start,
                crossAxisAlignment: WrapCrossAlignment.end,
                spacing: 10,
                children: [
                  Text(
                    'Aa',
                    style: AppTextStyle.display.of(context, emphasized: true),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Text(
                      'CUPS Web',
                      style: AppTextStyle.footnote
                          .of(context)
                          .copyWith(color: colors.onSurfaceVariant),
                    ),
                  ),
                ],
              ),
              Wrap(
                alignment: center ? WrapAlignment.center : WrapAlignment.start,
                spacing: 8,
                runSpacing: 8,
                children: [
                  capsule(
                    _dot(16, colorScheme.primary),
                    colorStyleLabel(theme.colorStyle),
                  ),
                  capsule(_bar(colors), floating ? '悬浮底栏' : '固定底栏'),
                  capsule(
                    const AppGlyphIcon(AppGlyphs.sparkles, size: 16),
                    switch (theme.liquidGlass) {
                      LiquidGlassOption.off => '无玻璃',
                      LiquidGlassOption.standard => '标准玻璃',
                      LiquidGlassOption.ultra => '高精玻璃',
                    },
                  ),
                ],
              ),
            ],
          );
          return Flex(
            direction: stacked ? Axis.vertical : Axis.horizontal,
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: mobile
                ? MainAxisAlignment.center
                : MainAxisAlignment.start,
            crossAxisAlignment: stacked && !mobile
                ? CrossAxisAlignment.start
                : CrossAxisAlignment.center,
            spacing: stacked ? 16 : horizontalGap,
            children: [
              phone,
              if (stacked) summary else Flexible(child: summary),
            ],
          );
        },
      ),
    );
  }
}

class _MiniScreenThumb extends StatelessWidget {
  const _MiniScreenThumb({required this.screen});

  static const Size _screenSize = Size(96, 128);
  static const double _shownHeight = 66;
  static const double _height = 30;

  final Widget screen;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: _height,
      width: _height * _screenSize.width / _shownHeight,
      child: ClipRSuperellipse(
        borderRadius: AppRadius.sm,
        child: FittedBox(
          child: SizedBox(
            width: _screenSize.width,
            height: _shownHeight,
            child: ClipRect(
              child: OverflowBox(
                alignment: Alignment.bottomCenter,
                minHeight: _screenSize.height,
                maxHeight: _screenSize.height,
                child: screen,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _MiniSplitScreen extends StatelessWidget {
  const _MiniSplitScreen({required this.light, required this.dark});

  final Widget light;
  final Widget dark;

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        light,
        ClipPath(clipper: _DiagonalClipper(), child: dark),
      ],
    );
  }
}

class _DiagonalClipper extends CustomClipper<Path> {
  @override
  Path getClip(Size size) {
    return Path()
      ..moveTo(size.width * 0.7, 0)
      ..lineTo(size.width, 0)
      ..lineTo(size.width, size.height)
      ..lineTo(size.width * 0.3, size.height)
      ..close();
  }

  @override
  bool shouldReclip(_DiagonalClipper oldClipper) => false;
}

class _MiniScreen extends StatelessWidget {
  const _MiniScreen({
    required this.colorScheme,
    required this.floatingBar,
    this.liquidGlass = false,
    this.selected = 0,
    this.previous,
    this.progress = 1,
    this.tabAnimation = TabAnimationOption.slide,
    this.onSelect,
  });

  static const int destinationCount = 4;

  final ColorScheme colorScheme;
  final bool floatingBar;
  final bool liquidGlass;
  final int selected;
  final int? previous;
  final double progress;
  final TabAnimationOption tabAnimation;
  final ValueChanged<int>? onSelect;

  @override
  Widget build(BuildContext context) {
    final sketch = SizedBox.expand(
      child: CustomPaint(
        painter: _MiniScreenPainter(
          colorScheme: colorScheme,
          floatingBar: floatingBar,
          liquidGlass: liquidGlass,
          selected: selected,
          previous: previous,
          progress: progress,
          tabAnimation: tabAnimation,
        ),
      ),
    );
    final onSelect = this.onSelect;
    if (onSelect == null) return sketch;
    return LayoutBuilder(
      builder: (_, constraints) {
        final geometry = _MiniGeometry(
          constraints.biggest,
          floatingBar: floatingBar,
        );
        return Stack(
          children: [
            sketch,
            Positioned.fromRect(
              rect: geometry.bar,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var i = 0; i < destinationCount; i++)
                    Expanded(
                      child: MouseRegion(
                        cursor: SystemMouseCursors.click,
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () => onSelect(i),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

class _MiniGeometry {
  _MiniGeometry(this.size, {required bool floatingBar})
    : unit = size.width / 20 {
    margin = unit * 1.5;
    final barHeight = floatingBar ? unit * 3.2 : unit * 3.6;
    pageBottom = floatingBar ? 0 : barHeight;
    bar = floatingBar
        ? Rect.fromLTWH(
            margin,
            size.height - margin - barHeight,
            size.width - margin * 2,
            barHeight,
          )
        : Rect.fromLTWH(0, size.height - barHeight, size.width, barHeight);
  }

  final Size size;
  final double unit;
  late final double margin;
  late final double pageBottom;
  late final Rect bar;
}

class _MiniScreenPainter extends CustomPainter {
  const _MiniScreenPainter({
    required this.colorScheme,
    required this.floatingBar,
    required this.liquidGlass,
    required this.selected,
    required this.previous,
    required this.progress,
    required this.tabAnimation,
  });

  final ColorScheme colorScheme;
  final bool floatingBar;
  final bool liquidGlass;
  final int selected;
  final int? previous;
  final double progress;
  final TabAnimationOption tabAnimation;

  bool get _glass => floatingBar && liquidGlass;

  static void _fill(
    Canvas canvas,
    Rect rect,
    Color color,
    ShapeBorder shape, {
    List<BoxShadow>? shadows,
    MaskFilter? blur,
  }) {
    if (blur != null) {
      shape.paintInterior(
        canvas,
        rect,
        Paint()
          ..color = color
          ..maskFilter = blur,
      );
      return;
    }
    ShapeDecoration(color: color, shape: shape, shadows: shadows)
        .createBoxPainter(() {})
        .paint(canvas, rect.topLeft, ImageConfiguration(size: rect.size));
  }

  @override
  void paint(Canvas canvas, Size size) {
    final geometry = _MiniGeometry(size, floatingBar: floatingBar);
    _paintPages(canvas, geometry);
    final unit = geometry.unit;
    final dock = SurfaceLevel.floatingOf(colorScheme).colorOf(colorScheme);
    final shadow = BoxShadow(
      color: colorScheme.shadow.withValues(alpha: 0.12),
      blurRadius: unit,
      offset: Offset(0, unit * 0.3),
    );
    if (_glass) {
      _paintGlassBar(canvas, geometry, shadow);
    } else if (floatingBar) {
      _fill(canvas, geometry.bar, dock, AppShape.full, shadows: [shadow]);
    } else {
      canvas.drawRect(geometry.bar, Paint()..color = dock);
    }
    _paintDestinations(canvas, geometry.bar, unit);
  }

  void _paintPages(Canvas canvas, _MiniGeometry geometry, {MaskFilter? blur}) {
    final size = geometry.size;
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = SurfaceLevel.page.colorOf(colorScheme),
    );
    canvas.save();
    canvas.clipRect(Offset.zero & size, doAntiAlias: false);
    final previous = this.previous;
    if (previous == null) {
      _paintPage(canvas, geometry, selected, 0, blur: blur);
    } else if (tabAnimation == TabAnimationOption.fade) {
      _paintPage(
        canvas,
        geometry,
        previous,
        0,
        opacity: 1 - progress,
        blur: blur,
      );
      _paintPage(canvas, geometry, selected, 0, opacity: progress, blur: blur);
    } else {
      final direction = previous > selected ? -1 : 1;
      _paintPage(
        canvas,
        geometry,
        previous,
        -direction * size.width * progress,
        blur: blur,
      );
      _paintPage(
        canvas,
        geometry,
        selected,
        direction * size.width * (1 - progress),
        blur: blur,
      );
    }
    canvas.restore();
  }

  void _paintGlassBar(Canvas canvas, _MiniGeometry geometry, BoxShadow shadow) {
    final bar = geometry.bar;
    final unit = geometry.unit;
    final path = AppShape.full.getOuterPath(bar);
    final style = LiquidGlassStyle.pill(colorScheme);
    canvas
      ..save()
      ..clipPath(
        Path()
          ..fillType = PathFillType.evenOdd
          ..addRect(bar.inflate(unit * 3))
          ..addPath(path, Offset.zero),
      );
    AppShape.full.paintInterior(
      canvas,
      bar.shift(shadow.offset),
      shadow.toPaint(),
    );
    canvas
      ..restore()
      ..save()
      ..clipPath(path);
    _paintPages(
      canvas,
      geometry,
      blur: MaskFilter.blur(BlurStyle.normal, unit * 0.4),
    );
    final rimWidth = unit * 0.15;
    canvas
      ..drawPath(path, Paint()..color = style.tint)
      ..drawPath(
        AppShape.full.getOuterPath(bar.deflate(rimWidth / 2)),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = rimWidth
          ..shader = LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Colors.white.withValues(alpha: style.rim),
              Colors.white.withValues(alpha: style.rim * 0.15),
              Colors.white.withValues(alpha: style.rim * 0.5),
            ],
          ).createShader(bar),
      )
      ..restore();
  }

  void _paintPage(
    Canvas canvas,
    _MiniGeometry geometry,
    int index,
    double offset, {
    double opacity = 1,
    MaskFilter? blur,
  }) {
    final alpha = Color.getAlphaFromOpacity(opacity);
    if (alpha == 0) return;
    final size = geometry.size;
    final margin = geometry.margin;
    final content = Rect.fromLTRB(
      offset + margin,
      margin,
      offset + size.width - margin,
      size.height - geometry.pageBottom,
    );
    if (alpha < 255) {
      canvas.saveLayer(null, Paint()..color = Color.fromARGB(alpha, 0, 0, 0));
    } else {
      canvas.save();
    }
    canvas.clipRect(content, doAntiAlias: false);
    final unit = geometry.unit;
    final w = content.width / unit;
    final card = SurfaceLevel.card.colorOf(colorScheme);
    final inset = SurfaceLevel.inset.colorOf(colorScheme);
    final text = colorScheme.onSurface.withValues(alpha: 0.72);
    final line = colorScheme.onSurfaceVariant.withValues(alpha: 0.4);

    Rect r(double x, double y, double rw, double rh) => Rect.fromLTWH(
      content.left + x * unit,
      content.top + y * unit,
      rw * unit,
      rh * unit,
    );

    // Header
    _fill(canvas, r(0, 0.45, 7, 1.1), text, AppShape.full, blur: blur);
    _fill(
      canvas,
      r(w - 2, 0, 2, 2),
      card,
      AppShape.circle,
      blur: blur,
    );

    var y = 2.8;
    if (index % 2 == 0) {
      // Hero printer card
      _fill(
        canvas,
        r(0, y, w, 5.8),
        card,
        AppShape.all(AppCorner.fit(unit * 5)),
        blur: blur,
      );
      _fill(
        canvas,
        r(w - 4.2, y + 1.4, 3, 3),
        colorScheme.primary,
        AppShape.circle,
        blur: blur,
      );
      _fill(canvas, r(1, y + 1.1, 4.5, 0.8), text, AppShape.full, blur: blur);
      _fill(canvas, r(1, y + 2.5, 7.2, 0.7), line, AppShape.full, blur: blur);
      _fill(canvas, r(1, y + 4.0, 4.8, 0.7), inset, AppShape.full, blur: blur);
      y += 6.5;
    }
    // Grouped rows
    for (var i = 0; i < 4; i++) {
      _fill(
        canvas,
        r(0, y, w, 3.2),
        card,
        AppShape.all(AppCorner.fit(unit * 3.5)),
        blur: blur,
      );
      _fill(
        canvas,
        r(0.9, y + 0.85, 1.5, 1.5),
        i == 0 ? colorScheme.primary : inset,
        AppShape.all(AppCorner.fit(unit * 1.5)),
        blur: blur,
      );
      _fill(
        canvas,
        r(3.2, y + 1.2, 5.5 + (i % 2) * 2.5, 0.8),
        text,
        AppShape.full,
        blur: blur,
      );
      _fill(
        canvas,
        r(w - 3.2, y + 1.2, 2.2, 0.8),
        i == 1 ? colorScheme.primary : line,
        AppShape.full,
        blur: blur,
      );
      y += 3.8;
    }
    canvas.restore();
  }

  void _paintDestinations(Canvas canvas, Rect bar, double unit) {
    final cell = bar.width / _MiniScreen.destinationCount;
    final dark = colorScheme.brightness == Brightness.dark;
    final indicator = _glass
        ? colorScheme.onSurface.withValues(alpha: dark ? 0.14 : 0.08)
        : SurfaceLevel.floatingOf(colorScheme).next.colorOf(colorScheme);
    for (var i = 0; i < _MiniScreen.destinationCount; i++) {
      final center = Offset(bar.left + cell * i + cell / 2, bar.center.dy);
      final icon = center.translate(0, -unit * 0.4);
      final isSelected = i == selected;
      if (isSelected) {
        _fill(
          canvas,
          floatingBar
              ? Rect.fromCenter(
                  center: center,
                  width: cell - unit * 0.5,
                  height: bar.height - unit * 0.5,
                )
              : Rect.fromCenter(
                  center: icon,
                  width: unit * 2.8,
                  height: unit * 1.5,
                ),
          indicator,
          AppShape.full,
        );
      }
      final ink = isSelected
          ? colorScheme.primary
          : colorScheme.onSurfaceVariant;
      _fill(
        canvas,
        Rect.fromCircle(center: icon, radius: unit * 0.45),
        ink,
        AppShape.circle,
      );
      _fill(
        canvas,
        Rect.fromCenter(
          center: center.translate(0, unit * 0.8),
          width: unit * 1.7,
          height: unit * 0.35,
        ),
        isSelected ? ink : ink.withValues(alpha: 0.6),
        AppShape.full,
      );
    }
  }

  @override
  bool shouldRepaint(_MiniScreenPainter oldDelegate) {
    return oldDelegate.colorScheme != colorScheme ||
        oldDelegate.floatingBar != floatingBar ||
        oldDelegate.liquidGlass != liquidGlass ||
        oldDelegate.selected != selected ||
        oldDelegate.previous != previous ||
        oldDelegate.progress != progress ||
        oldDelegate.tabAnimation != tabAnimation;
  }
}
