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

/// Apple SF Symbols-inspired vector glyphs built on prism_ui's 24×24 grid.
///
/// Every glyph shares the same 3..21 optical frame, continuous superellipse
/// corners ([GlyphBox]), rounded line joints, and [GlyphRole.body] +
/// [GlyphRole.detail] cutout hierarchy so both outlined and filled states read
/// as one cohesive icon family alongside prism_ui's built-in [Glyphs].
abstract final class AppGlyphs {
  static const printer = Glyph([
    GlyphPolyline([
      GlyphVertex(6.8, 8.2),
      GlyphVertex(6.8, 3.8, 1.5),
      GlyphVertex(17.2, 3.8, 1.5),
      GlyphVertex(17.2, 8.2),
    ], role: GlyphRole.line),
    GlyphBox(3.2, 8.2, 20.8, 16.4, 2.6),
    GlyphBox(6.8, 13.6, 17.2, 20.4, 1.6),
    GlyphPolyline([
      GlyphVertex(9.6, 17),
      GlyphVertex(14.4, 17),
    ], role: GlyphRole.detail),
    GlyphCircle(17.4, 11, 1, role: GlyphRole.detail, solid: true),
  ]);

  static const queue = Glyph([
    GlyphBox(3.5, 4, 20.5, 10, 2.4),
    GlyphBox(3.5, 13, 20.5, 19, 2.4),
    GlyphPolyline([
      GlyphVertex(7.5, 7),
      GlyphVertex(13.5, 7),
    ], role: GlyphRole.detail),
    GlyphPolyline([
      GlyphVertex(7.5, 16),
      GlyphVertex(16.5, 16),
    ], role: GlyphRole.detail),
  ]);

  static const history = Glyph([
    GlyphCircle(12, 12, 8.8),
    GlyphPolyline([
      GlyphVertex(12, 7.2),
      GlyphVertex(12, 12, 0.6),
      GlyphVertex(15.2, 14),
    ], role: GlyphRole.detail),
  ]);

  static const scan = Glyph([
    GlyphPolyline([
      GlyphVertex(3.6, 8.6),
      GlyphVertex(3.6, 3.6, 2.6),
      GlyphVertex(8.6, 3.6),
    ], role: GlyphRole.line),
    GlyphPolyline([
      GlyphVertex(15.4, 3.6),
      GlyphVertex(20.4, 3.6, 2.6),
      GlyphVertex(20.4, 8.6),
    ], role: GlyphRole.line),
    GlyphPolyline([
      GlyphVertex(20.4, 15.4),
      GlyphVertex(20.4, 20.4, 2.6),
      GlyphVertex(15.4, 20.4),
    ], role: GlyphRole.line),
    GlyphPolyline([
      GlyphVertex(8.6, 20.4),
      GlyphVertex(3.6, 20.4, 2.6),
      GlyphVertex(3.6, 15.4),
    ], role: GlyphRole.line),
    GlyphPolyline([
      GlyphVertex(4.8, 12),
      GlyphVertex(19.2, 12),
    ], role: GlyphRole.line),
  ]);

  static const admin = Glyph([
    GlyphPath(
      'M12 3.2L19.4 6.1V11.6C19.4 16.2 16.2 19.6 12 20.8'
      'C7.8 19.6 4.6 16.2 4.6 11.6V6.1L12 3.2Z',
    ),
    GlyphPolyline([
      GlyphVertex(8.8, 12.2),
      GlyphVertex(11, 14.4, 0.4),
      GlyphVertex(15.4, 9.6),
    ], role: GlyphRole.detail),
  ]);

  static const settings = Glyph([
    GlyphPolyline([
      GlyphVertex(9.87, 5.44, 0.6),
      GlyphVertex(10.09, 3, 0.9),
      GlyphVertex(13.91, 3, 0.9),
      GlyphVertex(14.13, 5.44, 0.6),
      GlyphVertex(16.62, 6.87, 0.6),
      GlyphVertex(18.84, 5.84, 0.9),
      GlyphVertex(20.75, 9.16, 0.9),
      GlyphVertex(18.75, 10.57, 0.6),
      GlyphVertex(18.75, 13.43, 0.6),
      GlyphVertex(20.75, 14.84, 0.9),
      GlyphVertex(18.84, 18.16, 0.9),
      GlyphVertex(16.62, 17.13, 0.6),
      GlyphVertex(14.13, 18.56, 0.6),
      GlyphVertex(13.91, 21, 0.9),
      GlyphVertex(10.09, 21, 0.9),
      GlyphVertex(9.87, 18.56, 0.6),
      GlyphVertex(7.38, 17.13, 0.6),
      GlyphVertex(5.16, 18.16, 0.9),
      GlyphVertex(3.25, 14.84, 0.9),
      GlyphVertex(5.25, 13.43, 0.6),
      GlyphVertex(5.25, 10.57, 0.6),
      GlyphVertex(3.25, 9.16, 0.9),
      GlyphVertex(5.16, 5.84, 0.9),
      GlyphVertex(7.38, 6.87, 0.6),
    ], closed: true),
    GlyphCircle(12, 12, 3, role: GlyphRole.detail),
  ]);

  static const server = Glyph([
    GlyphBox(3.5, 3.5, 20.5, 10.5, 2.5),
    GlyphBox(3.5, 13.5, 20.5, 20.5, 2.5),
    GlyphCircle(7.2, 7, 1.1, role: GlyphRole.detail, solid: true),
    GlyphCircle(7.2, 17, 1.1, role: GlyphRole.detail, solid: true),
    GlyphPolyline([
      GlyphVertex(11.2, 7),
      GlyphVertex(16.8, 7),
    ], role: GlyphRole.detail),
    GlyphPolyline([
      GlyphVertex(11.2, 17),
      GlyphVertex(16.8, 17),
    ], role: GlyphRole.detail),
  ]);

  static const key = Glyph([
    GlyphCircle(9.27, 7.99, 5),
    GlyphCircle(9.27, 7.99, 1.4, role: GlyphRole.detail, solid: true),
    GlyphPolyline([
      GlyphVertex(12.8, 11.53),
      GlyphVertex(19.73, 18.46, 0.8),
      GlyphVertex(17.19, 21.01),
    ], role: GlyphRole.line),
    GlyphPolyline([
      GlyphVertex(17.19, 15.91),
      GlyphVertex(15.07, 18.04),
    ], role: GlyphRole.line),
  ]);

  static const add = Glyph([
    GlyphPolyline([
      GlyphVertex(12, 5),
      GlyphVertex(12, 19),
    ], role: GlyphRole.line),
    GlyphPolyline([
      GlyphVertex(5, 12),
      GlyphVertex(19, 12),
    ], role: GlyphRole.line),
  ]);

  static const folder = Glyph([
    GlyphPolyline([
      GlyphVertex(3, 6.2, 2.4),
      GlyphVertex(9.6, 6.2, 1.2),
      GlyphVertex(11.6, 8.6, 1.2),
      GlyphVertex(21, 8.6, 2.4),
      GlyphVertex(21, 19.2, 2.8),
      GlyphVertex(3, 19.2, 2.8),
    ], closed: true),
  ]);

  static const camera = Glyph([
    GlyphPolyline([
      GlyphVertex(3, 7.5, 2.6),
      GlyphVertex(8.2, 7.5, 0.6),
      GlyphVertex(9.6, 5, 0.8),
      GlyphVertex(14.4, 5, 0.8),
      GlyphVertex(15.8, 7.5, 0.6),
      GlyphVertex(21, 7.5, 2.6),
      GlyphVertex(21, 19.5, 2.6),
      GlyphVertex(3, 19.5, 2.6),
    ], closed: true),
    GlyphCircle(12, 13.4, 3.4, role: GlyphRole.detail),
  ]);

  static const document = Glyph([
    GlyphPolyline([
      GlyphVertex(5, 3, 2.5),
      GlyphVertex(13.5, 3, 1),
      GlyphVertex(19, 8.5, 1),
      GlyphVertex(19, 21, 2.5),
      GlyphVertex(5, 21, 2.5),
    ], closed: true),
    GlyphPolyline([
      GlyphVertex(13.5, 3.2),
      GlyphVertex(13.5, 8.5, 1.5),
      GlyphVertex(18.8, 8.5),
    ], role: GlyphRole.detail),
    GlyphPolyline([
      GlyphVertex(8.5, 12.5),
      GlyphVertex(15.5, 12.5),
    ], role: GlyphRole.detail),
    GlyphPolyline([
      GlyphVertex(8.5, 16),
      GlyphVertex(13, 16),
    ], role: GlyphRole.detail),
  ]);

  static const image = Glyph([
    GlyphBox(3, 6.4, 17.6, 21, 2.6),
    GlyphPolyline([
      GlyphVertex(6.4, 3),
      GlyphVertex(21, 3, 2.6),
      GlyphVertex(21, 17.6),
    ], role: GlyphRole.line),
    GlyphPolyline([
      GlyphVertex(3, 17.2),
      GlyphVertex(7.8, 12.4, 0.8),
      GlyphVertex(12.2, 16.8, 0.8),
      GlyphVertex(14, 15, 0.8),
      GlyphVertex(17.6, 18.6),
    ], role: GlyphRole.detail),
    GlyphCircle(13.4, 10.6, 1.4, role: GlyphRole.detail, solid: true),
  ]);

  static const refresh = Glyph([
    GlyphArc(
      12,
      12,
      7.78,
      math.pi * 0.19,
      math.pi * 1.666,
      role: GlyphRole.line,
    ),
    GlyphPolyline([
      GlyphVertex(19, 5),
      GlyphVertex(19, 8.6, 0.4),
      GlyphVertex(15.4, 8.6),
    ], role: GlyphRole.line),
  ]);

  /// Clockwise rotation arrow (same single-arrow shape as [refresh]).
  static const rotateRight = refresh;

  /// Counter-clockwise rotation arrow (mirrored [refresh]).
  static const rotateLeft = Glyph([
    GlyphArc(
      12,
      12,
      7.78,
      math.pi * 0.81,
      -math.pi * 1.666,
      role: GlyphRole.line,
    ),
    GlyphPolyline([
      GlyphVertex(5, 5),
      GlyphVertex(5, 8.6, 0.4),
      GlyphVertex(8.6, 8.6),
    ], role: GlyphRole.line),
  ]);

  static const trash = Glyph([
    GlyphPolyline([
      GlyphVertex(5.8, 6.8),
      GlyphVertex(18.2, 6.8),
      GlyphVertex(17.2, 21, 2.5),
      GlyphVertex(6.8, 21, 2.5),
    ], closed: true),
    GlyphPolyline([
      GlyphVertex(10, 10.5),
      GlyphVertex(10, 17.5),
    ], role: GlyphRole.detail),
    GlyphPolyline([
      GlyphVertex(14, 10.5),
      GlyphVertex(14, 17.5),
    ], role: GlyphRole.detail),
    GlyphPolyline([
      GlyphVertex(3.8, 6.8),
      GlyphVertex(20.2, 6.8),
    ], role: GlyphRole.line),
    GlyphPolyline([
      GlyphVertex(9, 6.8),
      GlyphVertex(9, 3.2, 1.4),
      GlyphVertex(15, 3.2, 1.4),
      GlyphVertex(15, 6.8),
    ], role: GlyphRole.line),
  ]);

  static const share = Glyph([
    GlyphPolyline([
      GlyphVertex(8.4, 10.5),
      GlyphVertex(5, 10.5, 1.5),
      GlyphVertex(5, 21, 2.8),
      GlyphVertex(19, 21, 2.8),
      GlyphVertex(19, 10.5, 1.5),
      GlyphVertex(15.6, 10.5),
    ], role: GlyphRole.line),
    GlyphPolyline([
      GlyphVertex(12, 15.6),
      GlyphVertex(12, 3),
    ], role: GlyphRole.line),
    GlyphPolyline([
      GlyphVertex(8.2, 6.8),
      GlyphVertex(12, 3, 0.4),
      GlyphVertex(15.8, 6.8),
    ], role: GlyphRole.line),
  ]);

  static const download = Glyph([
    GlyphPolyline([
      GlyphVertex(4.5, 16.4),
      GlyphVertex(4.5, 20, 2.2),
      GlyphVertex(19.5, 20, 2.2),
      GlyphVertex(19.5, 16.4),
    ], role: GlyphRole.line),
    GlyphPolyline([
      GlyphVertex(12, 3.5),
      GlyphVertex(12, 15.4),
    ], role: GlyphRole.line),
    GlyphPolyline([
      GlyphVertex(8.2, 11.6),
      GlyphVertex(12, 15.4, 0.4),
      GlyphVertex(15.8, 11.6),
    ], role: GlyphRole.line),
  ]);

  static const sliders = Glyph([
    GlyphPolyline([
      GlyphVertex(3.2, 5.5),
      GlyphVertex(10.4, 5.5),
    ], role: GlyphRole.line),
    GlyphPolyline([
      GlyphVertex(18.6, 5.5),
      GlyphVertex(20.8, 5.5),
    ], role: GlyphRole.line),
    GlyphCircle(14.5, 5.5, 2.5),
    GlyphPolyline([
      GlyphVertex(3.2, 12),
      GlyphVertex(4.4, 12),
    ], role: GlyphRole.line),
    GlyphPolyline([
      GlyphVertex(12.6, 12),
      GlyphVertex(20.8, 12),
    ], role: GlyphRole.line),
    GlyphCircle(8.5, 12, 2.5),
    GlyphPolyline([
      GlyphVertex(3.2, 18.5),
      GlyphVertex(11.4, 18.5),
    ], role: GlyphRole.line),
    GlyphPolyline([
      GlyphVertex(19.6, 18.5),
      GlyphVertex(20.8, 18.5),
    ], role: GlyphRole.line),
    GlyphCircle(15.5, 18.5, 2.5),
  ]);

  static const palette = Glyph([
    GlyphPath(
      'M20.59 13.9A8.8 8.8 0 1 0 13.9 20.59A1.2 1.2 0 0 0 14.83 19.28A4 4 0 0 1 19.28 14.83A1.2 1.2 0 0 0 20.59 13.9Z',
    ),
    GlyphCircle(7.54, 13.89, 1.4, role: GlyphRole.detail, solid: true),
    GlyphCircle(7.96, 9.32, 1.4, role: GlyphRole.detail, solid: true),
    GlyphCircle(12, 7.15, 1.4, role: GlyphRole.detail, solid: true),
    GlyphCircle(16.04, 9.32, 1.4, role: GlyphRole.detail, solid: true),
  ]);

  static const play = Glyph([
    GlyphPolyline([
      GlyphVertex(6.6, 4.4, 1.8),
      GlyphVertex(19.4, 12, 1.8),
      GlyphVertex(6.6, 19.6, 1.8),
    ], closed: true),
  ]);

  static const bookmark = Glyph([
    GlyphPolyline([
      GlyphVertex(5.8, 3.4, 2.2),
      GlyphVertex(18.2, 3.4, 2.2),
      GlyphVertex(18.2, 20.6, 1),
      GlyphVertex(12, 16.4, 0.8),
      GlyphVertex(5.8, 20.6, 1),
    ], closed: true),
  ]);

  static const calendar = Glyph([
    GlyphBox(3.5, 5.2, 20.5, 20.5, 3),
    GlyphPolyline([
      GlyphVertex(8.2, 3),
      GlyphVertex(8.2, 6.2),
    ], role: GlyphRole.line),
    GlyphPolyline([
      GlyphVertex(15.8, 3),
      GlyphVertex(15.8, 6.2),
    ], role: GlyphRole.line),
    GlyphPolyline([
      GlyphVertex(4, 10.2),
      GlyphVertex(20, 10.2),
    ], role: GlyphRole.detail),
  ]);

  static const compose = Glyph([
    GlyphBox(3.5, 3.5, 10.5, 11.5, 2),
    GlyphBox(13.5, 3.5, 20.5, 9.5, 2),
    GlyphBox(3.5, 14.5, 10.5, 20.5, 2),
    GlyphBox(13.5, 12.5, 20.5, 20.5, 2),
  ]);

  static const layers = Glyph([
    GlyphPolyline(
      [
        GlyphVertex(12, 5, 1),
        GlyphVertex(20, 9, 1),
        GlyphVertex(12, 13, 1),
        GlyphVertex(4, 9, 1),
      ],
      closed: true,
      role: GlyphRole.line,
    ),
    GlyphPolyline([
      GlyphVertex(4, 15),
      GlyphVertex(12, 19, 1),
      GlyphVertex(20, 15),
    ], role: GlyphRole.line),
  ]);

  static const font = Glyph([
    GlyphPolyline([
      GlyphVertex(5.2, 19.6),
      GlyphVertex(12, 4.4, 0.6),
      GlyphVertex(18.8, 19.6),
    ], role: GlyphRole.line),
    GlyphPolyline([
      GlyphVertex(7.7, 14),
      GlyphVertex(16.3, 14),
    ], role: GlyphRole.line),
  ]);

  static const users = Glyph([
    GlyphCircle(12, 7.6, 3.8),
    GlyphPath(
      'M4.8 19.4C5.4 15.8 8.3 13.8 12 13.8C15.7 13.8 18.6 15.8 19.2 19.4'
      'A1.2 1.2 0 0 1 18 20.8H6A1.2 1.2 0 0 1 4.8 19.4Z',
    ),
  ]);

  static const sparkles = Glyph([
    GlyphPolyline([
      GlyphVertex(10, 6.4, 0.9),
      GlyphVertex(11.48, 12.32, 3),
      GlyphVertex(17.4, 13.8, 0.9),
      GlyphVertex(11.48, 15.28, 3),
      GlyphVertex(10, 21.2, 0.9),
      GlyphVertex(8.52, 15.28, 3),
      GlyphVertex(2.6, 13.8, 0.9),
      GlyphVertex(8.52, 12.32, 3),
    ], closed: true),
    GlyphPolyline([
      GlyphVertex(17.8, 2.9, 0.6),
      GlyphVertex(18.58, 5.42, 1.2),
      GlyphVertex(21.1, 6.2, 0.6),
      GlyphVertex(18.58, 6.98, 1.2),
      GlyphVertex(17.8, 9.5, 0.6),
      GlyphVertex(17.02, 6.98, 1.2),
      GlyphVertex(14.5, 6.2, 0.6),
      GlyphVertex(17.02, 5.42, 1.2),
    ], closed: true),
  ]);

  /// Apple-style vibrating phone glyph for the haptic feedback toggle.
  static const haptics = Glyph([
    GlyphBox(8.2, 3.6, 15.8, 20.4, 2.2),
    GlyphPolyline([
      GlyphVertex(10.8, 17.6),
      GlyphVertex(13.2, 17.6),
    ], role: GlyphRole.detail),
    GlyphArc(
      8.2,
      12,
      4.4,
      math.pi * 0.72,
      math.pi * 0.56,
      role: GlyphRole.line,
    ),
    GlyphArc(
      15.8,
      12,
      4.4,
      -math.pi * 0.28,
      math.pi * 0.56,
      role: GlyphRole.line,
    ),
  ]);

  static const info = Glyph([
    GlyphCircle(12, 12, 8.8),
    GlyphCircle(12, 7.5, 1.4, role: GlyphRole.detail, solid: true),
    GlyphPolyline([
      GlyphVertex(12, 11.8),
      GlyphVertex(12, 16.7),
    ], role: GlyphRole.detail),
  ]);

  /// Unified geometric git-branch glyph for the upstream project link.
  static const repo = Glyph([
    GlyphCircle(7.2, 6.2, 2.2),
    GlyphCircle(7.2, 17.8, 2.2),
    GlyphCircle(16.8, 9.2, 2.2),
    GlyphPolyline([
      GlyphVertex(7.2, 8.4),
      GlyphVertex(7.2, 15.6),
    ], role: GlyphRole.line),
    GlyphPath('M16.8 11.4C16.8 14.4 14.4 15.8 7.2 15.8', role: GlyphRole.line),
  ]);

  /// Apple-style geometric code glyph matching FlClash's repository links.
  static const github = Glyph([
    GlyphPolyline([
      GlyphVertex(7.5, 7.5),
      GlyphVertex(3, 12, 0.5),
      GlyphVertex(7.5, 16.5),
    ], role: GlyphRole.line),
    GlyphPolyline([
      GlyphVertex(16.5, 7.5),
      GlyphVertex(21, 12, 0.5),
      GlyphVertex(16.5, 16.5),
    ], role: GlyphRole.line),
    GlyphPolyline([
      GlyphVertex(13.8, 5),
      GlyphVertex(10.2, 19),
    ], role: GlyphRole.line),
  ]);

  static const externalLink = Glyph([
    GlyphBox(3, 3, 21, 21, 3),
    GlyphPolyline([
      GlyphVertex(7.6, 16.4),
      GlyphVertex(16.4, 7.6),
    ], role: GlyphRole.detail),
    GlyphPolyline([
      GlyphVertex(11, 7.6),
      GlyphVertex(16.4, 7.6, 0.4),
      GlyphVertex(16.4, 13),
    ], role: GlyphRole.detail),
  ]);

  static const bell = Glyph([
    GlyphPath(
      'M6.2 15.2V10.4A5.8 5.8 0 0 1 17.8 10.4V15.2L19.6 17.2'
      'A0.8 0.8 0 0 1 19 18.5H5A0.8 0.8 0 0 1 4.4 17.2L6.2 15.2Z',
    ),
    GlyphArc(
      12,
      18.5,
      2.3,
      math.pi * 0.12,
      math.pi * 0.76,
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
  AppGlyphs.layers: GlyphTone.settings,
  AppGlyphs.repo: GlyphTone.data,
  AppGlyphs.bookmark: GlyphTone.data,
  AppGlyphs.calendar: GlyphTone.data,
  AppGlyphs.sliders: GlyphTone.settings,
  AppGlyphs.palette: GlyphTone.settings,
  AppGlyphs.settings: GlyphTone.settings,
  AppGlyphs.bell: GlyphTone.settings,
  AppGlyphs.sparkles: GlyphTone.settings,
  AppGlyphs.haptics: GlyphTone.settings,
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
