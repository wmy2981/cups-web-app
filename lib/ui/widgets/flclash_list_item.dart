import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:prism_ui/prism_ui.dart';

import '../../services/haptics.dart';
import '../app_glyphs.dart';

sealed class _FlListItemAction {
  const _FlListItemAction();
}

final class _DefaultAction extends _FlListItemAction {
  const _DefaultAction();
}

final class _ToggleAction extends _FlListItemAction {
  const _ToggleAction({required this.value, this.onChanged});

  final bool value;
  final ValueChanged<bool>? onChanged;
}

final class _CheckboxAction extends _FlListItemAction {
  const _CheckboxAction({required this.value, this.onChanged});

  final bool value;
  final ValueChanged<bool?>? onChanged;
}

final class _OpenAction extends _FlListItemAction {
  const _OpenAction({
    this.widget,
    this.builder,
    this.onChanged,
    required this.enabled,
  }) : assert((widget == null) != (builder == null));

  final Widget? widget;
  final WidgetBuilder? builder;
  final ValueChanged<dynamic>? onChanged;
  final bool enabled;

  Widget buildPage(BuildContext context) => widget ?? builder!(context);
}

final class _OptionsAction<T> extends _FlListItemAction {
  const _OptionsAction({
    required this.options,
    required this.textBuilder,
    this.valueTextBuilder,
    this.subtitleBuilder,
    required this.value,
    required this.onChanged,
    required this.sectionStarts,
    this.maxVisibleItems,
    required this.enabled,
  });

  final List<T> options;
  final T value;
  final String Function(T value) textBuilder;
  final String Function(T value)? valueTextBuilder;
  final String? Function(T value)? subtitleBuilder;
  final ValueChanged<T> onChanged;
  final Set<T> sectionStarts;
  final int? maxVisibleItems;
  final bool enabled;
}

final class _InputAction extends _FlListItemAction {
  const _InputAction({
    required this.title,
    required this.value,
    this.suffixText,
    this.hintText,
    required this.onChanged,
    this.resetValue,
    this.validator,
    this.maxLength,
    this.keyboardType,
  });

  final String title;
  final String value;
  final String? suffixText;
  final String? hintText;
  final ValueChanged<String?> onChanged;
  final FormFieldValidator<String>? validator;
  final int? maxLength;
  final TextInputType? keyboardType;
  final String? resetValue;
}

/// Direct pixel-level port of FlClash's `ListItem` (`lib/ui/list_item.dart`):
/// unified leading icon alignment, `ListItem.chevronInset`, `PopupAnchor`
/// inline option pickers with `Glyphs.picker`, row-wide toggle/checkbox taps,
/// and `OpenContainer` / sheet navigation.
class FlListItem<T> extends StatelessWidget {
  const FlListItem({
    super.key,
    required this.title,
    this.subtitle,
    this.leading,
    this.padding,
    this.trailing,
    this.horizontalTitleGap,
    this.onTap,
    this.minTileHeight,
    this.minVerticalPadding,
    this.alignment = ListRowAlignment.center,
    this.isSelected,
  }) : _action = const _DefaultAction();

  FlListItem.open({
    super.key,
    required this.title,
    this.subtitle,
    this.leading,
    this.padding,
    this.trailing,
    Widget? widget,
    WidgetBuilder? builder,
    ValueChanged<dynamic>? onChanged,
    bool enabled = true,
    this.horizontalTitleGap,
    this.minTileHeight,
    this.minVerticalPadding,
    this.alignment = ListRowAlignment.center,
    this.isSelected,
  }) : assert((widget == null) != (builder == null)),
       _action = _OpenAction(
         widget: widget,
         builder: builder,
         onChanged: onChanged,
         enabled: enabled,
       ),
       onTap = null;

  FlListItem.options({
    super.key,
    required this.title,
    this.subtitle,
    this.leading,
    this.padding,
    required List<T> options,
    required T value,
    required String Function(T value) textBuilder,
    String Function(T value)? valueTextBuilder,
    String? Function(T value)? subtitleBuilder,
    required ValueChanged<T> onChanged,
    Set<T> sectionStarts = const {},
    int? maxVisibleItems,
    bool enabled = true,
    this.horizontalTitleGap,
    this.minTileHeight,
    this.minVerticalPadding,
    this.alignment = ListRowAlignment.center,
    this.isSelected,
  }) : _action = _OptionsAction<T>(
         options: options,
         value: value,
         textBuilder: textBuilder,
         valueTextBuilder: valueTextBuilder,
         subtitleBuilder: subtitleBuilder,
         onChanged: onChanged,
         sectionStarts: sectionStarts,
         maxVisibleItems: maxVisibleItems,
         enabled: enabled,
       ),
       trailing = null,
       onTap = null;

  FlListItem.input({
    super.key,
    required this.title,
    this.subtitle,
    this.leading,
    this.padding,
    this.trailing,
    required String dialogTitle,
    required String value,
    String? suffixText,
    String? hintText,
    required ValueChanged<String?> onChanged,
    FormFieldValidator<String>? validator,
    int? maxLength,
    TextInputType? keyboardType,
    String? resetValue,
    this.horizontalTitleGap,
    this.minTileHeight,
    this.minVerticalPadding,
    this.alignment = ListRowAlignment.center,
    this.isSelected,
  }) : _action = _InputAction(
         title: dialogTitle,
         value: value,
         suffixText: suffixText,
         hintText: hintText,
         onChanged: onChanged,
         validator: validator,
         maxLength: maxLength,
         keyboardType: keyboardType,
         resetValue: resetValue,
       ),
       onTap = null;

  FlListItem.checkbox({
    super.key,
    required this.title,
    this.subtitle,
    this.leading,
    this.padding,
    bool value = false,
    ValueChanged<bool?>? onChanged,
    this.horizontalTitleGap,
    this.minTileHeight,
    this.minVerticalPadding,
    this.alignment = ListRowAlignment.center,
    this.isSelected,
  }) : _action = _CheckboxAction(value: value, onChanged: onChanged),
       trailing = null,
       onTap = null;

  FlListItem.toggle({
    super.key,
    required this.title,
    this.subtitle,
    this.leading,
    this.padding,
    required bool value,
    ValueChanged<bool>? onChanged,
    this.horizontalTitleGap,
    this.minTileHeight,
    this.minVerticalPadding,
    this.alignment = ListRowAlignment.center,
    this.isSelected,
  }) : _action = _ToggleAction(value: value, onChanged: onChanged),
       trailing = null,
       onTap = null;

  final Widget? leading;
  final Widget title;
  final Widget? subtitle;
  final EdgeInsetsGeometry? padding;
  final ListRowAlignment alignment;
  final Widget? trailing;
  final _FlListItemAction _action;
  final double? horizontalTitleGap;
  final double? minVerticalPadding;
  final double? minTileHeight;
  final void Function()? onTap;
  final bool? isSelected;

  static const chevronInset = 6.0;

  static EdgeInsetsDirectional chevronPaddingOf(BuildContext context) {
    final insets = context.listInsets;
    return EdgeInsetsDirectional.only(
      start: insets.leading,
      end: insets.trailing - chevronInset,
    );
  }

  Widget get _pageTrailing =>
      trailing ?? const AppIcon(AppIcons.chevronForward);

  Widget _buildRow(
    BuildContext context, {
    required ItemPosition? position,
    void Function()? onTap,
    Widget? trailing,
    double trailingInset = 0,
  }) {
    trailing ??= this.trailing;
    final insets = context.listInsets;
    final resolvedPadding =
        padding ??
        EdgeInsetsDirectional.only(
          start: insets.leading,
          end: trailing == null
              ? insets.leading
              : insets.trailing - trailingInset,
        );
    if (position != null) {
      return ItemPositionProvider(
        position: position,
        child: DecorationListItem(
          leading: leading,
          useItemIcon: true,
          title: title,
          subtitle: subtitle,
          trailing: trailing,
          isSelected: isSelected,
          contentPadding: resolvedPadding,
          horizontalTitleGap: horizontalTitleGap,
          minVerticalPadding: minVerticalPadding,
          alignment: alignment,
          minHeight: minTileHeight,
          onPressed: onTap,
        ),
      );
    }
    final row = ListRow(
      leading: leading,
      useItemIcon: true,
      title: title,
      subtitle: subtitle,
      trailing: trailing,
      padding: resolvedPadding,
      horizontalTitleGap: horizontalTitleGap,
      minVerticalPadding: minVerticalPadding,
      minHeight: minTileHeight,
      alignment: alignment,
    );
    if (onTap == null) {
      return row;
    }
    return PressSurface(
      fill: Colors.transparent,
      shape: AppShape.all(AppCorner.none),
      onPressed: onTap,
      child: row,
    );
  }

  Future<void> _editInput(BuildContext context, _InputAction input) async {
    final value = await showFloatingDialog<String>(
      context: Navigator.of(context, rootNavigator: true).context,
      child: InputDialog(
        title: input.title,
        value: input.value,
        suffixText: input.suffixText,
        hintText: input.hintText,
        resetValue: input.resetValue,
        inputFormatters: input.maxLength == null
            ? null
            : [LengthLimitingTextInputFormatter(input.maxLength)],
        keyboardType: input.keyboardType,
        validator: input.validator,
      ),
    );
    input.onChanged(value);
  }

  @override
  Widget build(BuildContext context) {
    final position = ItemPositionProvider.of(context)?.position;
    switch (_action) {
      case final _OpenAction openDelegate:
        final onChanged = openDelegate.onChanged;
        if (!openDelegate.enabled) {
          return _buildRow(
            context,
            position: position,
            trailingInset: chevronInset,
            trailing:
                trailing ??
                AppIcon(
                  AppIcons.chevronForward,
                  color: context.colorScheme.onSurface.withValues(alpha: 0.38),
                ),
          );
        }
        if (!ViewScope.isMobileOf(context)) {
          return _buildRow(
            context,
            position: position,
            trailing: _pageTrailing,
            trailingInset: chevronInset,
            onTap: () async {
              AppHaptics.light();
              final result = await showSheet<dynamic>(
                context: context,
                props: const SheetProps(detents: [0.85, 0.96]),
                builder: openDelegate.buildPage,
              );
              onChanged?.call(result);
            },
          );
        }
        return OpenContainer<dynamic>(
          clipBehavior: Clip.none,
          closedShape: position == null
              ? null
              : AppShape.of(listItemRadiusOf(position)),
          closedBuilder: (context, action) {
            return _buildRow(
              context,
              position: position,
              trailing: _pageTrailing,
              trailingInset: chevronInset,
              onTap: () {
                AppHaptics.light();
                action();
              },
            );
          },
          onClosed: onChanged,
          openBuilder: (context, action) {
            return openDelegate.buildPage(context);
          },
        );
      case final _OptionsAction options:
        final optionsDelegate = options as _OptionsAction<T>;
        final displayLabel =
            (optionsDelegate.valueTextBuilder ?? optionsDelegate.textBuilder)(
              optionsDelegate.value,
            );
        if (!optionsDelegate.enabled || optionsDelegate.options.isEmpty) {
          return _buildRow(
            context,
            position: position,
            trailingInset: OptionsValueButton.endInset,
            trailing: OptionsValueButton(
              label: displayLabel,
              onPressed: null,
            ),
          );
        }
        final hasSubtitles =
            optionsDelegate.subtitleBuilder != null &&
            optionsDelegate.options.any((o) {
              final s = optionsDelegate.subtitleBuilder!(o);
              return s != null && s.isNotEmpty;
            });
        final effectiveMaxVisible =
            optionsDelegate.maxVisibleItems ??
            (!hasSubtitles && optionsDelegate.options.length > 8 ? 8 : null);
        PopupOpen? openMenu;
        return _buildRow(
          context,
          position: position,
          onTap: () {
            AppHaptics.selection();
            openMenu?.call();
          },
          trailingInset: OptionsValueButton.endInset,
          trailing: PopupAnchor(
            bare: true,
            targetBuilder: (open) {
              openMenu = open;
              return OptionsValueButton(
                label: displayLabel,
                onPressed: () {
                  AppHaptics.selection();
                  open();
                },
              );
            },
            popupBuilder: (_) => PopupMenu(
              maxVisibleItems: effectiveMaxVisible,
              items: [
                for (final option in optionsDelegate.options)
                  PopupMenuItem(
                    label: optionsDelegate.textBuilder(option),
                    subtitle: optionsDelegate.subtitleBuilder?.call(option),
                    checked: option == optionsDelegate.value,
                    section: optionsDelegate.sectionStarts.contains(option)
                        ? const PopupMenuSection()
                        : null,
                    onPressed: () {
                      AppHaptics.selection();
                      optionsDelegate.onChanged(option);
                    },
                  ),
              ],
            ),
          ),
        );
      case final _InputAction inputDelegate:
        return _buildRow(
          context,
          position: position,
          onTap: () => _editInput(context, inputDelegate),
        );
      case final _CheckboxAction checkboxDelegate:
        return _buildRow(
          context,
          position: position,
          onTap: checkboxDelegate.onChanged == null
              ? null
              : () {
                  AppHaptics.selection();
                  checkboxDelegate.onChanged!(!checkboxDelegate.value);
                },
          trailingInset: Checkbox.edgeInset,
          trailing: Checkbox(
            value: checkboxDelegate.value,
            onChanged: checkboxDelegate.onChanged,
          ),
        );
      case final _ToggleAction toggleAction:
        return _buildRow(
          context,
          position: position,
          onTap: toggleAction.onChanged == null
              ? null
              : () {
                  AppHaptics.selection();
                  toggleAction.onChanged!(!toggleAction.value);
                },
          trailingInset: Switch.edgeInset,
          trailing: Switch(
            value: toggleAction.value,
            onChanged: toggleAction.onChanged,
          ),
        );
      case _DefaultAction():
        return _buildRow(context, position: position, onTap: onTap);
    }
  }
}

const _optionsValueMaxWidth = 160.0;

/// Native prism_ui inline dropdown trigger matching `FlListItem.options`
/// (Settings > Appearance > Color Style). Reusable inside dialogs and rows.
class OptionsValueButton extends StatelessWidget {
  const OptionsValueButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.maxWidth = _optionsValueMaxWidth,
  });

  static const _padding = 8.0;
  static const endInset = _padding + 5.7;

  final String label;
  final VoidCallback? onPressed;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    return TextButton(
      onPressed: onPressed,
      style: ButtonStyle.from(
        foregroundColor: context.colorScheme.onSurfaceVariant,
        textStyle: context.listTitleStyle,
        padding: const EdgeInsets.symmetric(horizontal: _padding),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 4,
        children: [
          Flexible(
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: maxWidth),
              child: PopupValueText(
                label,
                alignment: AlignmentDirectional.centerEnd,
              ),
            ),
          ),
          const AppIcon(AppIcons.picker),
        ],
      ),
    );
  }
}
