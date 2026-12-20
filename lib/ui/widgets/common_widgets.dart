import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';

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
  const AppScrollBehavior();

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
    final compact = context.isInCompactSheet;
    final top = context.contentTopPadding + (compact ? 6.0 : 12.0);
    final padding = context.listInsets.page(
      top: top,
      bottom: widget.bottom + context.bottomInset,
    );
    final isDesktop =
        !kIsWeb && (Platform.isWindows || Platform.isLinux || Platform.isMacOS);
    final enablePullRefresh = widget.onRefresh != null && !isDesktop;
    final list = ListView(
      controller: widget.controller,
      physics: enablePullRefresh
          ? const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics())
          : (isDesktop
                ? const ClampingScrollPhysics()
                : const BouncingScrollPhysics()),
      padding: padding,
      children: widget.children,
    );

    if (!enablePullRefresh) {
      return ScrollConfiguration(
        behavior: const AppScrollBehavior(),
        child: list,
      );
    }

    return ScrollConfiguration(
      behavior: const AppScrollBehavior(),
      child: PullRefresh(
        refreshing: _pullRefreshing,
        onRefresh: _handlePullRefresh,
        semanticLabel: '刷新',
        child: list,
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
              icon: GlyphIcon(
                _obscured ? Glyphs.eye : Glyphs.eyeOff,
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
    this.leading,
    this.loading = false,
    this.foot,
    this.footInset = 0,
    this.headerBuilder,
  });

  final String title;
  final Widget body;
  final List<Widget> actions;
  final Widget? leading;
  final bool loading;
  final Widget? foot;
  final double footInset;
  final Widget? Function(BuildContext context)? headerBuilder;

  @override
  State<AppPageScaffold> createState() => _AppPageScaffoldState();
}

class _AppPageScaffoldState extends State<AppPageScaffold> {
  static final _staticListenable = Listenable.merge(const []);
  late final ValueNotifier<bool> _loadingNotifier = ValueNotifier<bool>(
    widget.loading,
  );

  @override
  void didUpdateWidget(covariant AppPageScaffold oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.loading != widget.loading) {
      _loadingNotifier.value = widget.loading;
    }
  }

  @override
  void dispose() {
    _loadingNotifier.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final compact = context.isInCompactSheet;
    final titleStyle = compact
        ? AppTextStyle.title3
              .of(context, emphasized: true)
              .copyWith(color: context.colorScheme.onSurface)
        : AppTextStyle.pageTitle
              .of(context, emphasized: true)
              .copyWith(color: context.colorScheme.onSurface);
    final spacedActions = widget.actions.isEmpty
        ? const <Widget>[]
        : genActions(widget.actions, edge: AppBarActionEdge.icon);

    return PrismScaffold(
      bar: ScaffoldBar(
        isCompact: compact,
        listenable: _staticListenable,
        loading: _loadingNotifier,
        builder: (context) => AppBar(
          toolbarHeight: compact ? sheetToolbarHeight : pageToolbarHeight,
          titleSpacing: compact
              ? appBarActionInset(context, true)
              : ListInsets.of(context).margin,
          leading: widget.leading,
          title: Text(widget.title, style: titleStyle),
          actions: spacedActions,
        ),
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
          icon: const GlyphIcon(Glyphs.close),
          tooltip: '关闭',
        ),
      ],
      body: AppContentView(
        children: [
          generateSection(
            atTop: true,
            items: [
              for (final opt in options)
                DecorationListItem(
                  title: Text(opt.label),
                  subtitle: opt.subtitle != null && opt.subtitle!.isNotEmpty
                      ? Text(opt.subtitle!)
                      : null,
                  isSelected: opt.value == selected,
                  trailing: opt.value == selected
                      ? GlyphIcon(
                          Glyphs.check,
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

/// Previews raw images directly or PDFs page-by-page with Save / Share / Open / Queue actions.
Future<void> showFilePreviewSheet({
  required BuildContext context,
  required String filename,
  required Uint8List bytes,
  required String mimeType,
  CupsApiClient? apiClient,
  Future<void> Function()? onAddToQueue,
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
      onAddToQueue: onAddToQueue,
    ),
  );
}

class _FilePreviewSheet extends StatefulWidget {
  const _FilePreviewSheet({
    required this.filename,
    required this.bytes,
    required this.mimeType,
    this.apiClient,
    this.onAddToQueue,
  });

  final String filename;
  final Uint8List bytes;
  final String mimeType;
  final CupsApiClient? apiClient;
  final Future<void> Function()? onAddToQueue;

  @override
  State<_FilePreviewSheet> createState() => _FilePreviewSheetState();
}

class _FilePreviewSheetState extends State<_FilePreviewSheet> {
  int _page = 1;
  int? _totalPages;
  Uint8List? _renderedPage;
  bool _loadingPage = false;
  String? _error;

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
    if (_isPdf && widget.apiClient != null) {
      _loadPdfPage(1);
    }
  }

  Future<void> _loadPdfPage(int page) async {
    final client = widget.apiClient;
    if (client == null) return;
    setState(() {
      _loadingPage = true;
      _error = null;
    });
    try {
      final res = await client.previewPdfPage(
        pdfBytes: widget.bytes,
        filename: widget.filename,
        page: page,
      );
      if (!mounted) return;
      setState(() {
        _page = page;
        _renderedPage = res.pngBytes;
        _totalPages = res.pageCount ?? _totalPages;
        _loadingPage = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loadingPage = false;
      });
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
          icon: const GlyphIcon(Glyphs.close),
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
                TonalButton(
                  glyph: AppGlyphs.download,
                  label: '保存',
                  onPressed: () async {
                    AppHaptics.medium();
                    final saved = await NativeBridge.instance
                        .saveFileToDownloads(
                          filename: widget.filename,
                          bytes: widget.bytes,
                          mimeType: widget.mimeType,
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
                TonalButton(
                  glyph: AppGlyphs.share,
                  label: '分享',
                  onPressed: () async {
                    AppHaptics.selection();
                    await NativeBridge.instance.shareFile(
                      filename: widget.filename,
                      bytes: widget.bytes,
                      mimeType: widget.mimeType,
                    );
                  },
                ),
                TonalButton(
                  glyph: AppGlyphs.externalLink,
                  label: '打开',
                  onPressed: () async {
                    AppHaptics.selection();
                    await NativeBridge.instance.openFile(
                      filename: widget.filename,
                      bytes: widget.bytes,
                      mimeType: widget.mimeType,
                    );
                  },
                ),
                if (widget.onAddToQueue != null)
                  FilledButton.icon(
                    icon: const GlyphIcon(AppGlyphs.printer, size: 18),
                    label: const Text('加入队列'),
                    onPressed: () async {
                      await widget.onAddToQueue!();
                      if (context.mounted) Navigator.of(context).pop();
                    },
                  ),
              ],
            ),
          ),
          if (_isImage)
            ClipRSuperellipse(
              borderRadius: AppRadius.all(AppCorner.lg),
              child: Surface(
                color: cs.surfaceContainerHigh,
                child: Image.memory(widget.bytes, fit: BoxFit.contain),
              ),
            )
          else if (_isPdf) ...[
            if (_error != null)
              Card(
                isError: true,
                inert: true,
                padding: const EdgeInsets.all(16),
                child: Text('预览失败：$_error'),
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
                TonalButton(
                  label: '上一页',
                  onPressed: _page > 1 && !_loadingPage
                      ? () {
                          AppHaptics.selection();
                          _loadPdfPage(_page - 1);
                        }
                      : null,
                ),
                Text(
                  _totalPages != null ? '$_page / $_totalPages' : '第 $_page 页',
                  style: AppTextStyle.subheadline.of(context, emphasized: true),
                ),
                TonalButton(
                  label: '下一页',
                  onPressed:
                      (_totalPages == null || _page < _totalPages!) &&
                          !_loadingPage
                      ? () {
                          AppHaptics.selection();
                          _loadPdfPage(_page + 1);
                        }
                      : null,
                ),
              ],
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
