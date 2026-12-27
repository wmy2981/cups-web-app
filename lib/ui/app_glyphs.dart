import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/widgets.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';

/// The rendered side length every inline icon in the app shares.
const double appIconSize = 20;

/// Optical ink box, in the glyphs' 24-unit grid, that every icon is normalized
/// into so glyphs with different native footprints read as the same size.
const double _normalizedGlyphInk = 18;

/// Custom stroke-based vector glyphs matching prism_ui's 24×24 glyph engine.
abstract final class AppGlyphs {
  static const printer = Glyph([
    GlyphBox(7.73, 5.4, 16.27, 9.28, 1.16, role: GlyphRole.detail),
    GlyphBox(5.4, 9.28, 18.6, 15.49, 1.94),
    GlyphBox(7.73, 13.16, 16.27, 18.6, 1.16, role: GlyphRole.detail),
    GlyphCircle(16.04, 11.38, 0.7, role: GlyphRole.line, solid: true),
  ]);

  static const queue = Glyph([
    GlyphBox(4, 4, 20, 8.5, 2),
    GlyphBox(4, 11, 20, 15.5, 2, role: GlyphRole.detail),
    GlyphPolyline([
      GlyphVertex(6.5, 19.5),
      GlyphVertex(17.5, 19.5),
    ], role: GlyphRole.line),
  ]);

  static const history = Glyph([
    GlyphCircle(12, 12, 6.6, role: GlyphRole.line),
    GlyphPolyline([
      GlyphVertex(12, 8.5),
      GlyphVertex(12, 12, 0.4),
      GlyphVertex(14.72, 13.55),
    ], role: GlyphRole.line),
  ]);

  static const scan = Glyph([
    GlyphPolyline([
      GlyphVertex(5.79, 8.89),
      GlyphVertex(5.79, 6.18, 1.55),
      GlyphVertex(8.89, 6.18),
    ], role: GlyphRole.line),
    GlyphPolyline([
      GlyphVertex(15.11, 6.18),
      GlyphVertex(18.21, 6.18, 1.55),
      GlyphVertex(18.21, 8.89),
    ], role: GlyphRole.line),
    GlyphPolyline([
      GlyphVertex(18.21, 15.11),
      GlyphVertex(18.21, 17.82, 1.55),
      GlyphVertex(15.11, 17.82),
    ], role: GlyphRole.line),
    GlyphPolyline([
      GlyphVertex(8.89, 17.82),
      GlyphVertex(5.79, 17.82, 1.55),
      GlyphVertex(5.79, 15.11),
    ], role: GlyphRole.line),
    GlyphPolyline([
      GlyphVertex(5.4, 12),
      GlyphVertex(18.6, 12),
    ], role: GlyphRole.line),
  ]);

  static const admin = Glyph([
    GlyphPath(
      'M12 5.4L17.34 7.7V11.85C17.34 15.26 15.04 17.78 12 18.6'
      'C8.96 17.78 6.66 15.26 6.66 11.85V7.7L12 5.4Z',
    ),
    GlyphPolyline([
      GlyphVertex(9.92, 12.15),
      GlyphVertex(11.33, 13.56, 0.22),
      GlyphVertex(14.22, 10.37),
    ], role: GlyphRole.detail),
  ]);

  static const settings = Glyph([
    GlyphCircle(12, 12, 2.22, role: GlyphRole.detail),
    GlyphCircle(12, 12, 4.75, role: GlyphRole.line),
    GlyphPolyline([
      GlyphVertex(12, 5.4),
      GlyphVertex(12, 7.18),
    ], role: GlyphRole.line),
    GlyphPolyline([
      GlyphVertex(12, 16.82),
      GlyphVertex(12, 18.6),
    ], role: GlyphRole.line),
    GlyphPolyline([
      GlyphVertex(5.4, 12),
      GlyphVertex(7.18, 12),
    ], role: GlyphRole.line),
    GlyphPolyline([
      GlyphVertex(16.82, 12),
      GlyphVertex(18.6, 12),
    ], role: GlyphRole.line),
    GlyphPolyline([
      GlyphVertex(7.33, 7.33),
      GlyphVertex(8.59, 8.59),
    ], role: GlyphRole.line),
    GlyphPolyline([
      GlyphVertex(15.41, 15.41),
      GlyphVertex(16.67, 16.67),
    ], role: GlyphRole.line),
    GlyphPolyline([
      GlyphVertex(16.67, 7.33),
      GlyphVertex(15.41, 8.59),
    ], role: GlyphRole.line),
    GlyphPolyline([
      GlyphVertex(8.59, 15.41),
      GlyphVertex(7.33, 16.67),
    ], role: GlyphRole.line),
  ]);

  static const server = Glyph([
    GlyphBox(4, 4, 20, 10.5, 2.2),
    GlyphBox(4, 13.5, 20, 20, 2.2),
    GlyphCircle(8, 7.25, 0.9, role: GlyphRole.detail, solid: true),
    GlyphCircle(8, 16.75, 0.9, role: GlyphRole.detail, solid: true),
    GlyphPolyline([
      GlyphVertex(11.5, 7.25),
      GlyphVertex(16.5, 7.25),
    ], role: GlyphRole.detail),
    GlyphPolyline([
      GlyphVertex(11.5, 16.75),
      GlyphVertex(16.5, 16.75),
    ], role: GlyphRole.detail),
  ]);

  static const key = Glyph([
    GlyphCircle(8.5, 12, 4, role: GlyphRole.line),
    GlyphPolyline([
      GlyphVertex(12.5, 12),
      GlyphVertex(20.5, 12),
    ], role: GlyphRole.line),
    GlyphPolyline([
      GlyphVertex(17.5, 12),
      GlyphVertex(17.5, 15.2),
    ], role: GlyphRole.line),
    GlyphPolyline([
      GlyphVertex(20.2, 12),
      GlyphVertex(20.2, 14.5),
    ], role: GlyphRole.line),
  ]);

  static const add = Glyph([
    GlyphPolyline([
      GlyphVertex(12, 5.5),
      GlyphVertex(12, 18.5),
    ], role: GlyphRole.line),
    GlyphPolyline([
      GlyphVertex(5.5, 12),
      GlyphVertex(18.5, 12),
    ], role: GlyphRole.line),
  ]);

  static const folder = Glyph([
    GlyphPolyline([
      GlyphVertex(3.5, 6.5, 2),
      GlyphVertex(9.8, 6.5, 1),
      GlyphVertex(11.8, 8.8, 1),
      GlyphVertex(20.5, 8.8, 2),
      GlyphVertex(20.5, 18.8, 2.5),
      GlyphVertex(3.5, 18.8, 2.5),
    ], closed: true),
  ]);

  static const camera = Glyph([
    GlyphBox(3.5, 7, 20.5, 19, 2.8),
    GlyphPolyline([
      GlyphVertex(8.5, 7),
      GlyphVertex(9.8, 4.8, 1),
      GlyphVertex(14.2, 4.8, 1),
      GlyphVertex(15.5, 7),
    ], role: GlyphRole.line),
    GlyphCircle(12, 13, 3.2, role: GlyphRole.detail),
  ]);

  static const document = Glyph([
    GlyphPolyline([
      GlyphVertex(6, 3.5, 2),
      GlyphVertex(14.5, 3.5, 1),
      GlyphVertex(18.5, 7.5, 1),
      GlyphVertex(18.5, 20.5, 2),
      GlyphVertex(6, 20.5, 2),
    ], closed: true),
    GlyphPolyline([
      GlyphVertex(9, 12),
      GlyphVertex(15.5, 12),
    ], role: GlyphRole.detail),
    GlyphPolyline([
      GlyphVertex(9, 15.5),
      GlyphVertex(14, 15.5),
    ], role: GlyphRole.detail),
  ]);

  static const image = Glyph([
    GlyphBox(4, 4.5, 20, 19.5, 2.8),
    GlyphCircle(9, 9.2, 1.5, role: GlyphRole.detail, solid: true),
    GlyphPolyline([
      GlyphVertex(5.2, 17.5),
      GlyphVertex(10.5, 12.2, 0.8),
      GlyphVertex(14.2, 15.6, 0.8),
      GlyphVertex(16.5, 13.5, 0.8),
      GlyphVertex(19.2, 17.5),
    ], role: GlyphRole.detail),
  ]);

  static const refresh = Glyph([
    GlyphPath(
      'M21 12a9 9 0 1 1-9-9c2.52 0 4.93 1 6.74 2.74L21 8',
      role: GlyphRole.line,
    ),
    GlyphPath('M21 3v5h-5', role: GlyphRole.line),
  ]);

  /// Clockwise rotation arrow (same single-arrow shape as [refresh]).
  static const rotateRight = refresh;

  /// Counter-clockwise rotation arrow (mirrored [refresh]).
  static const rotateLeft = Glyph([
    GlyphPath(
      'M3 12a9 9 0 1 0 9-9c-2.52 0-4.93 1-6.74 2.74L3 8',
      role: GlyphRole.line,
    ),
    GlyphPath('M3 3v5h5', role: GlyphRole.line),
  ]);

  static const trash = Glyph([
    GlyphPolyline([
      GlyphVertex(4.5, 6.5),
      GlyphVertex(19.5, 6.5),
    ], role: GlyphRole.line),
    GlyphPolyline([
      GlyphVertex(9.2, 6.5),
      GlyphVertex(9.8, 4, 0.8),
      GlyphVertex(14.2, 4, 0.8),
      GlyphVertex(14.8, 6.5),
    ], role: GlyphRole.line),
    GlyphBox(6.5, 6.5, 17.5, 20, 2),
    GlyphPolyline([
      GlyphVertex(10.2, 10.2),
      GlyphVertex(10.2, 16.5),
    ], role: GlyphRole.detail),
    GlyphPolyline([
      GlyphVertex(13.8, 10.2),
      GlyphVertex(13.8, 16.5),
    ], role: GlyphRole.detail),
  ]);

  static const share = Glyph([
    GlyphPolyline([
      GlyphVertex(12, 15),
      GlyphVertex(12, 4.2),
    ], role: GlyphRole.line),
    GlyphPolyline([
      GlyphVertex(8.2, 8),
      GlyphVertex(12, 4.2, 0.4),
      GlyphVertex(15.8, 8),
    ], role: GlyphRole.line),
    GlyphPolyline([
      GlyphVertex(5.5, 11.5),
      GlyphVertex(5.5, 19.5, 2.2),
      GlyphVertex(18.5, 19.5, 2.2),
      GlyphVertex(18.5, 11.5),
    ], role: GlyphRole.line),
  ]);

  static const download = Glyph([
    GlyphPolyline([
      GlyphVertex(12, 4.5),
      GlyphVertex(12, 15.2),
    ], role: GlyphRole.line),
    GlyphPolyline([
      GlyphVertex(8.2, 11.5),
      GlyphVertex(12, 15.3, 0.4),
      GlyphVertex(15.8, 11.5),
    ], role: GlyphRole.line),
    GlyphPolyline([
      GlyphVertex(5, 19.2),
      GlyphVertex(19, 19.2),
    ], role: GlyphRole.line),
  ]);

  static const sliders = Glyph([
    GlyphPolyline([
      GlyphVertex(4, 7),
      GlyphVertex(20, 7),
    ], role: GlyphRole.line),
    GlyphCircle(9, 7, 2, role: GlyphRole.body, solid: true),
    GlyphPolyline([
      GlyphVertex(4, 12),
      GlyphVertex(20, 12),
    ], role: GlyphRole.line),
    GlyphCircle(15.5, 12, 2, role: GlyphRole.body, solid: true),
    GlyphPolyline([
      GlyphVertex(4, 17),
      GlyphVertex(20, 17),
    ], role: GlyphRole.line),
    GlyphCircle(10.5, 17, 2, role: GlyphRole.body, solid: true),
  ]);

  static const palette = Glyph([
    GlyphCircle(12, 12, 8.2, role: GlyphRole.line),
    GlyphCircle(9, 9.5, 1.3, role: GlyphRole.line, solid: true),
    GlyphCircle(14.5, 8.8, 1.3, role: GlyphRole.line, solid: true),
    GlyphCircle(16.2, 13.8, 1.3, role: GlyphRole.line, solid: true),
    GlyphCircle(9.8, 15, 1.3, role: GlyphRole.line, solid: true),
  ]);

  static const play = Glyph([
    GlyphPolyline([
      GlyphVertex(7.5, 5.2, 1.2),
      GlyphVertex(18.5, 12, 1.2),
      GlyphVertex(7.5, 18.8, 1.2),
    ], closed: true),
  ]);

  static const bookmark = Glyph([
    GlyphPolyline([
      GlyphVertex(6.5, 4, 1.8),
      GlyphVertex(17.5, 4, 1.8),
      GlyphVertex(17.5, 20, 0.8),
      GlyphVertex(12, 16, 0.8),
      GlyphVertex(6.5, 20, 0.8),
    ], closed: true),
  ]);

  static const calendar = Glyph([
    GlyphBox(4, 5.5, 20, 19.5, 2.5),
    GlyphPolyline([
      GlyphVertex(8.5, 3.2),
      GlyphVertex(8.5, 6.5),
    ], role: GlyphRole.line),
    GlyphPolyline([
      GlyphVertex(15.5, 3.2),
      GlyphVertex(15.5, 6.5),
    ], role: GlyphRole.line),
    GlyphPolyline([
      GlyphVertex(4.5, 10),
      GlyphVertex(19.5, 10),
    ], role: GlyphRole.detail),
  ]);

  static const compose = Glyph([
    GlyphBox(4, 4, 11, 11, 2),
    GlyphBox(13, 4, 20, 11, 2, role: GlyphRole.detail),
    GlyphBox(4, 13, 11, 20, 2, role: GlyphRole.detail),
    GlyphBox(13, 13, 20, 20, 2),
  ]);

  static const font = Glyph([
    GlyphPolyline([
      GlyphVertex(6, 19),
      GlyphVertex(12, 5),
      GlyphVertex(18, 19),
    ], role: GlyphRole.line),
    GlyphPolyline([
      GlyphVertex(8.2, 14.5),
      GlyphVertex(15.8, 14.5),
    ], role: GlyphRole.line),
  ]);

  static const users = Glyph([
    GlyphCircle(12, 8.2, 3.4, role: GlyphRole.line),
    GlyphPath('M5 19.5C5.6 15.8 8.4 13.8 12 13.8C15.6 13.8 18.4 15.8 19 19.5', role: GlyphRole.line),
  ]);

  static const sparkles = Glyph([
    GlyphPath(
      'M12 3.5L13.9 9.1L19.5 11L13.9 12.9L12 18.5L10.1 12.9L4.5 11L10.1 9.1L12 3.5Z',
    ),
  ]);

  static const info = Glyph([
    GlyphCircle(12, 12, 8.5, role: GlyphRole.line),
    GlyphCircle(12, 8.2, 0.9, role: GlyphRole.line, solid: true),
    GlyphPolyline([
      GlyphVertex(12, 11.2),
      GlyphVertex(12, 16.4),
    ], role: GlyphRole.line),
  ]);

  /// Legacy git-branch mark used for the upstream project link.
  static const repo = Glyph([
    GlyphCircle(7.5, 6.5, 2.1, role: GlyphRole.line),
    GlyphCircle(7.5, 17.5, 2.1, role: GlyphRole.line),
    GlyphCircle(16.5, 9.5, 2.1, role: GlyphRole.line),
    GlyphPolyline([
      GlyphVertex(7.5, 8.6),
      GlyphVertex(7.5, 15.4),
    ], role: GlyphRole.line),
    GlyphPath('M16.5 11.6C16.5 14.5 14.2 15.8 7.5 15.8', role: GlyphRole.line),
  ]);

  /// GitHub mark used for this repository's link.
  static const github = Glyph([
    GlyphPath(
      'M12 1.935c-5.702 0-10.32 4.621-10.32 10.32 0 4.561 2.957 8.428 7.056 9.791.516.097.705-.222.705-.496 0-.245-.009-.894-.013-1.754-2.871.623-3.476-1.385-3.476-1.385C5.483 17.22 4.804 16.902 4.804 16.902c-.935-.64.072-.627.072-.627 1.036.072 1.581 1.063 1.581 1.063.92 1.578 2.416 1.122 3.006.858.093-.667.359-1.122.654-1.38-2.292-.258-4.701-1.146-4.701-5.1 0-1.127.4-2.047 1.062-2.769-.116-.261-.464-1.31.09-2.731 0 0 .864-.277 2.838 1.058.826-.23 1.703-.343 2.58-.348.877.005 1.754.119 2.58.348 1.961-1.335 2.825-1.058 2.825-1.058.555 1.422.206 2.471.103 2.731.658.722 1.058 1.643 1.058 2.769 0 3.965-2.412 4.838-4.708 5.091.361.31.697.943.697 1.909 0 1.381-.013 2.491-.013 2.826 0 .271.181.593.709.49C19.366 20.679 22.32 16.809 22.32 12.255c0-5.699-4.621-10.32-10.32-10.32',
      role: GlyphRole.body,
      solid: true,
    ),
  ]);

  static const externalLink = Glyph([
    GlyphPath('M15 3h6v6', role: GlyphRole.line),
    GlyphPath('M10 14 21 3', role: GlyphRole.line),
    GlyphPath(
      'M18 13v6a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2V8a2 2 0 0 1 2-2h6',
      role: GlyphRole.line,
    ),
  ]);

  static const bell = Glyph([
    GlyphPath(
      'M6.2 15.8V10.5C6.2 7.3 8.8 4.8 12 4.8C15.2 4.8 17.8 7.3 17.8 10.5V15.8L19.6 17.6H4.4L6.2 15.8Z',
      role: GlyphRole.line,
    ),
    GlyphPath(
      'M9.8 19.2C10.3 20.2 11.1 20.7 12 20.7C12.9 20.7 13.7 20.2 14.2 19.2',
      role: GlyphRole.line,
    ),
  ]);
}

/// A [Glyph] drawn at the app's single icon size, with its ink normalized to
/// the same optical box as every other icon.
class AppGlyphIcon extends StatelessWidget implements ListLeadingSpace {
  const AppGlyphIcon(this.glyph, {super.key, this.fill, this.size, this.color});

  final Glyph glyph;
  final double? fill;
  final double? size;
  final Color? color;

  @override
  ListLeadingFit leadingFitIn(BuildContext context) => ListLeadingFit.ink(
    listLeadingGlyphInkInset * (size ?? appIconSize) / Glyph.size,
  );

  @override
  Widget build(BuildContext context) {
    final iconTheme = IconTheme.of(context);
    final color = this.color ?? iconTheme.color!;
    final opacity = iconTheme.opacity ?? 1;
    final side = size ?? appIconSize;
    final icon = SizedBox.square(
      dimension: side,
      child: Center(
        child: CustomPaint(
          size: Size.square(side),
          painter: _AppGlyphPainter(
            glyph: glyph,
            fill: fill ?? iconTheme.fill ?? 0,
            color: color.withValues(alpha: color.a * opacity),
          ),
        ),
      ),
    );
    if (glyph.matchTextDirection &&
        Directionality.of(context) == TextDirection.rtl) {
      return Transform.flip(flipX: true, child: icon);
    }
    return icon;
  }
}

/// Maps each glyph to FlClash's four semantic [GlyphTone] buckets so
/// [ListLeadingStyle] automatically tints icon tiles identically to FlClash.
final _appGlyphTones = <Glyph, GlyphTone>{
  AppGlyphs.queue: GlyphTone.data,
  AppGlyphs.folder: GlyphTone.data,
  AppGlyphs.document: GlyphTone.data,
  AppGlyphs.image: GlyphTone.data,
  AppGlyphs.download: GlyphTone.data,
  AppGlyphs.compose: GlyphTone.data,
  AppGlyphs.repo: GlyphTone.data,
  AppGlyphs.bookmark: GlyphTone.data,
  AppGlyphs.calendar: GlyphTone.data,
  AppGlyphs.sliders: GlyphTone.settings,
  AppGlyphs.palette: GlyphTone.settings,
  AppGlyphs.settings: GlyphTone.settings,
  AppGlyphs.bell: GlyphTone.settings,
  AppGlyphs.sparkles: GlyphTone.settings,
  AppGlyphs.key: GlyphTone.settings,
  AppGlyphs.font: GlyphTone.system,
  AppGlyphs.info: GlyphTone.system,
  AppGlyphs.trash: GlyphTone.system,
  AppGlyphs.admin: GlyphTone.system,
  AppGlyphs.history: GlyphTone.system,
};

GlyphTone appGlyphToneOf(Glyph glyph) =>
    _appGlyphTones[glyph] ?? GlyphTone.connection;

/// The same filled plate as prism_ui's `GlyphBadge`, drawing the normalized
/// [AppGlyphIcon] so badge glyphs share the app's icon size. When the user
/// disables filled list icons in Theme settings ([ListLeadingStyle.toneOf] is
/// null), it cleanly degrades to a plain monochrome icon just like FlClash.
class AppGlyphBadge extends StatelessWidget implements ListLeadingSpace {
  const AppGlyphBadge({super.key, required this.glyph, required this.tone});

  final Glyph glyph;
  final GlyphTone tone;

  @override
  ListLeadingFit leadingFitIn(BuildContext context) {
    final filled = ListLeadingStyle.maybeOf(context)?.toneOf != null;
    if (!filled) {
      return ListLeadingFit.ink(
        listLeadingGlyphInkInset * appIconSize / Glyph.size,
      );
    }
    return const ListLeadingFit.badge();
  }

  @override
  Widget build(BuildContext context) {
    final filled = ListLeadingStyle.maybeOf(context)?.toneOf != null;
    if (!filled) {
      return AppGlyphIcon(
        glyph,
        size: appIconSize,
        color: context.colorScheme.onSurfaceVariant,
      );
    }
    final (plate, color) = context.colorScheme.glyphFills.of(tone);
    return DecoratedBox(
      decoration: ShapeDecoration(color: plate, shape: AppShape.sm),
      child: SizedBox.square(
        dimension: listBadgeSize,
        child: Center(
          child: AppGlyphIcon(glyph, size: appIconSize, color: color, fill: 1),
        ),
      ),
    );
  }
}

const _glyphGrid = Rect.fromLTWH(0, 0, Glyph.size, Glyph.size);
const _glyphCenter = Offset(Glyph.size / 2, Glyph.size / 2);
const _fillStart = Glyph.strokeWidth / 2;
const _detailSwap = 0.5;
const _filledLineWidth = 2.2;

/// Draws a [Glyph] like prism_ui's glyph painter, but scales its geometry so
/// the ink spans [_normalizedGlyphInk] on the longest side. Stroke widths are
/// compensated so they keep their original rendered weight.
class _AppGlyphPainter extends CustomPainter {
  const _AppGlyphPainter({
    required this.glyph,
    required this.fill,
    required this.color,
  });

  final Glyph glyph;
  final double fill;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final opaque = color.withValues(alpha: 1);
    final (center, scale) = _fitGeometry();
    final stroke = _stroke(opaque, Glyph.strokeWidth / scale);
    final lineWidth = lerpDouble(
      Glyph.strokeWidth,
      _filledLineWidth,
      fill.clamp(0, 1),
    )!;
    final line = _stroke(opaque, lineWidth / scale);
    final area = Paint()..color = opaque;
    Paint paintFor(GlyphShape shape) => shape.solid
        ? area
        : shape.role == GlyphRole.line
        ? line
        : stroke;

    final cut = fill > _detailSwap;
    final detailScale = cut
        ? (fill - _detailSwap) / (1 - _detailSwap)
        : 1 - fill / _detailSwap;
    canvas.save();
    canvas.scale(size.shortestSide / Glyph.size);
    final cutsDetails =
        cut &&
        detailScale > 0 &&
        glyph.shapes.any((shape) => shape.role == GlyphRole.detail);
    if (color.a < 1 || cutsDetails) {
      canvas.saveLayer(
        _glyphGrid,
        Paint()..color = Color.fromRGBO(0, 0, 0, color.a),
      );
    } else {
      canvas.save();
    }
    canvas
      ..translate(_glyphCenter.dx, _glyphCenter.dy)
      ..scale(scale)
      ..translate(-center.dx, -center.dy);
    for (final shape in glyph.shapes) {
      if (shape.role == GlyphRole.body) {
        _paintFill(canvas, shape.path, opaque);
      }
    }
    if (detailScale > 0) {
      for (final shape in glyph.shapes) {
        if (shape.role == GlyphRole.detail) {
          _paintDetail(canvas, shape, opaque, detailScale, scale, cut: cut);
        }
      }
    }
    for (final shape in glyph.shapes) {
      if (shape.role == GlyphRole.line && shape.solid) {
        _drawScaled(canvas, shape.path, area, lineWidth / Glyph.strokeWidth);
      } else if (shape.role != GlyphRole.detail) {
        canvas.drawPath(shape.path, paintFor(shape));
      }
    }
    canvas.restore();
    canvas.restore();
  }

  (Offset, double) _fitGeometry() {
    final lineWidth = lerpDouble(
      Glyph.strokeWidth,
      _filledLineWidth,
      fill.clamp(0, 1),
    )!;
    Rect? ink;
    for (final shape in glyph.shapes) {
      if (fill > _detailSwap && shape.role == GlyphRole.detail) {
        continue;
      }
      var bounds = shape.path.getBounds();
      if (!shape.solid) {
        final width = shape.role == GlyphRole.line
            ? lineWidth
            : Glyph.strokeWidth;
        bounds = bounds.inflate(width / 2);
      }
      ink = ink == null ? bounds : ink.expandToInclude(bounds);
    }
    if (ink == null || ink.isEmpty) {
      return (_glyphCenter, 1);
    }
    final longest = math.max(ink.width, ink.height);
    if (longest <= 0) {
      return (ink.center, 1);
    }
    return (ink.center, _normalizedGlyphInk / longest);
  }

  void _paintFill(Canvas canvas, Path body, Color color) {
    if (fill <= 0) {
      return;
    }
    if (fill >= 1) {
      canvas.drawPath(body, Paint()..color = color);
      return;
    }
    final depth = body.getBounds().shortestSide / 2;
    final reach = _fillStart + (depth - _fillStart) * fill;
    canvas.save();
    canvas.clipPath(body);
    canvas.drawPath(body, _stroke(color, reach * 2));
    canvas.restore();
  }

  void _paintDetail(
    Canvas canvas,
    GlyphShape detail,
    Color color,
    double scale,
    double geometryScale, {
    required bool cut,
  }) {
    final blendMode = cut ? BlendMode.clear : BlendMode.srcOver;
    if (!detail.solid) {
      canvas.drawPath(
        detail.path,
        _stroke(color, Glyph.strokeWidth * scale / geometryScale)
          ..blendMode = blendMode,
      );
      return;
    }
    _drawScaled(
      canvas,
      detail.path,
      Paint()
        ..color = color
        ..blendMode = blendMode,
      scale,
    );
  }

  void _drawScaled(Canvas canvas, Path path, Paint paint, double scale) {
    final center = path.getBounds().center;
    canvas.save();
    canvas
      ..translate(center.dx, center.dy)
      ..scale(scale)
      ..translate(-center.dx, -center.dy);
    canvas.drawPath(path, paint);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_AppGlyphPainter oldDelegate) =>
      glyph != oldDelegate.glyph ||
      fill != oldDelegate.fill ||
      color != oldDelegate.color;
}

Paint _stroke(Color color, double width) => Paint()
  ..color = color
  ..style = PaintingStyle.stroke
  ..strokeWidth = width
  ..strokeCap = StrokeCap.round
  ..strokeJoin = StrokeJoin.round;

/// Native vector brand icon painted identically to assets/icon.svg and the launcher icon.
class AppBrandMark extends StatelessWidget {
  const AppBrandMark({super.key, this.size = 56});

  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: size,
      child: const CustomPaint(painter: _BrandMarkPainter()),
    );
  }
}

class _BrandMarkPainter extends CustomPainter {
  const _BrandMarkPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final u = size.width / 108.0;
    final bgRect = Offset.zero & size;

    // Rounded background matching assets/icon.svg (viewBox 108x108, rx=24)
    final rrect = RSuperellipse.fromRectAndRadius(
      bgRect,
      Radius.circular(24.0 * u),
    );
    final bgPaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment(-0.76, -0.84),
        end: Alignment(0.80, 0.88),
        stops: [0.0, 0.58, 1.0],
        colors: [Color(0xFF0A84FF), Color(0xFF0059D6), Color(0xFF122C6F)],
      ).createShader(bgRect);
    canvas.drawRSuperellipse(rrect, bgPaint);

    // Subtle soft highlight circle (cx=54, cy=54, r=40, white 10%)
    canvas.drawCircle(
      Offset(54.0 * u, 54.0 * u),
      40.0 * u,
      Paint()..color = const Color(0x1AFFFFFF),
    );

    // Wireless signal arcs (exact cubic beziers from assets/icon.svg)
    final outerArc = Path()
      ..moveTo(41.5 * u, 31.5 * u)
      ..cubicTo(48.2 * u, 25.2 * u, 59.8 * u, 25.2 * u, 66.5 * u, 31.5 * u);
    canvas.drawPath(
      outerArc,
      Paint()
        ..color = const Color(0x80FFFFFF)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.8 * u
        ..strokeCap = StrokeCap.round,
    );

    final innerArc = Path()
      ..moveTo(46.2 * u, 36.2 * u)
      ..cubicTo(50.5 * u, 32.2 * u, 57.5 * u, 32.2 * u, 61.8 * u, 36.2 * u);
    canvas.drawPath(
      innerArc,
      Paint()
        ..color = const Color(0xCCFFFFFF)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.8 * u
        ..strokeCap = StrokeCap.round,
    );

    // Top paper tray (x=37..71, y=39..47, top corners r=3)
    canvas.drawRRect(
      RRect.fromLTRBAndCorners(
        37.0 * u,
        39.0 * u,
        71.0 * u,
        47.0 * u,
        topLeft: Radius.circular(3.0 * u),
        topRight: Radius.circular(3.0 * u),
      ),
      Paint()..color = const Color(0xE6FFFFFF),
    );

    // Printer main body (x=28..80, y=45..71, rx=6)
    canvas.drawRRect(
      RRect.fromLTRBR(
        28.0 * u,
        45.0 * u,
        80.0 * u,
        71.0 * u,
        Radius.circular(6.0 * u),
      ),
      Paint()..color = const Color(0xFFFFFFFF),
    );

    // Status LED dot (cx=70, cy=53.6, r=2.6)
    canvas.drawCircle(
      Offset(70.0 * u, 53.6 * u),
      2.6 * u,
      Paint()..color = const Color(0xFF0A84FF),
    );

    // Paper exit slot shadow (x=34.5..73.5, y=60..63.5, top corners r=1.5)
    canvas.drawRRect(
      RRect.fromLTRBAndCorners(
        34.5 * u,
        60.0 * u,
        73.5 * u,
        63.5 * u,
        topLeft: Radius.circular(1.5 * u),
        topRight: Radius.circular(1.5 * u),
      ),
      Paint()..color = const Color(0x260A2463),
    );

    // Emerging icy-blue printed sheet (x=38..70, y=61..83, bottom corners r=4)
    canvas.drawRRect(
      RRect.fromLTRBAndCorners(
        38.0 * u,
        61.0 * u,
        70.0 * u,
        83.0 * u,
        bottomLeft: Radius.circular(4.0 * u),
        bottomRight: Radius.circular(4.0 * u),
      ),
      Paint()..color = const Color(0xFFDCEEFF),
    );

    // Printed lines on sheet
    canvas.drawLine(
      Offset(45.0 * u, 69.5 * u),
      Offset(63.0 * u, 69.5 * u),
      Paint()
        ..color = const Color(0xFF0A66E0)
        ..strokeWidth = 2.8 * u
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawLine(
      Offset(45.0 * u, 75.8 * u),
      Offset(58.0 * u, 75.8 * u),
      Paint()
        ..color = const Color(0xB30A66E0)
        ..strokeWidth = 2.8 * u
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(_BrandMarkPainter oldDelegate) => false;
}
