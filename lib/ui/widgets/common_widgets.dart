import 'package:flutter/foundation.dart';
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

class AppPageScaffold extends StatelessWidget {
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

  static final _staticListenable = Listenable.merge(const []);

  @override
  Widget build(BuildContext context) {
    final compact = context.isInCompactSheet;
    return PrismScaffold(
      bar: ScaffoldBar(
        isCompact: compact,
        listenable: _staticListenable,
        loading: ValueNotifier<bool>(loading),
        builder: (context) => AppBar(
          leading: leading,
          title: Text(
            title,
            style: AppTextStyle.pageTitle
                .of(context, emphasized: true)
                .copyWith(color: context.colorScheme.onSurface),
          ),
          actions: actions,
        ),
      ),
      headerBuilder: headerBuilder,
      foot: foot,
      footInset: footInset,
      body: body,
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
      body: SectionsView(
        children: [
          generateSection(
            atTop: true,
            items: [
              for (final opt in options)
                DecorationListItem(
                  title: Text(opt.label),
                  subtitle: opt.subtitle != null ? Text(opt.subtitle!) : null,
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
      title: '文档缺少系统字体',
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
          child: const Text('使用回退字体继续'),
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        spacing: 8,
        children: [
          const Text('服务端未安装以下字体，直接打印可能导致排版差异：'),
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

/// Previews either raw image bytes directly or PDF bytes page-by-page using
/// the server's `POST /api/preview-page` endpoint, with native Save / Share / Open / Queue actions.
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
    final banner = BannerHost.maybeOf(context);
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
      body: SectionsView(
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                TonalButton(
                  glyph: AppGlyphs.download,
                  label: '保存到下载',
                  onPressed: () async {
                    AppHaptics.medium();
                    final saved = await NativeBridge.instance
                        .saveFileToDownloads(
                          filename: widget.filename,
                          bytes: widget.bytes,
                          mimeType: widget.mimeType,
                        );
                    banner?.show(
                      saved != null ? '已保存：$saved' : '保存失败',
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
                  glyph: AppGlyphs.document,
                  label: '外部打开',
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
                    label: const Text('加入打印队列'),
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
                child: Text('PDF 渲染失败：$_error'),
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
            const SizedBox(height: 12),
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
                  _totalPages != null ? '第 $_page / $_totalPages 页' : '第 $_page 页',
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
                spacing: 8,
                children: [
                  Text(
                    widget.filename,
                    style: AppTextStyle.headline.of(context),
                  ),
                  Text(
                    '大小：${formatBytes(widget.bytes.length)} · 类型：${widget.mimeType}',
                    style: context.listSubtitleStyle,
                  ),
                  Text(
                    '此格式不支持直接图片预览，可使用上方「外部打开」或「保存到下载」。',
                    style: context.listCaptionStyle,
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
