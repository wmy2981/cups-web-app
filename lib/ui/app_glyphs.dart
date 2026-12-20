import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';

/// Custom stroke-based vector glyphs matching prism_ui's 24×24 glyph engine.
abstract final class AppGlyphs {
  static const printer = Glyph([
    GlyphBox(6.5, 3.5, 17.5, 8.5, 1.5, role: GlyphRole.detail),
    GlyphBox(3.5, 8.5, 20.5, 16.5, 2.5),
    GlyphBox(6.5, 13.5, 17.5, 20.5, 1.5, role: GlyphRole.detail),
    GlyphCircle(17.2, 11.2, 0.9, role: GlyphRole.line, solid: true),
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
    GlyphCircle(12, 12, 8.5, role: GlyphRole.line),
    GlyphPolyline([
      GlyphVertex(12, 7.5),
      GlyphVertex(12, 12, 0.4),
      GlyphVertex(15.5, 14),
    ], role: GlyphRole.line),
  ]);

  static const scan = Glyph([
    GlyphPolyline([
      GlyphVertex(4, 8),
      GlyphVertex(4, 4.5, 2),
      GlyphVertex(8, 4.5),
    ], role: GlyphRole.line),
    GlyphPolyline([
      GlyphVertex(16, 4.5),
      GlyphVertex(20, 4.5, 2),
      GlyphVertex(20, 8),
    ], role: GlyphRole.line),
    GlyphPolyline([
      GlyphVertex(20, 16),
      GlyphVertex(20, 19.5, 2),
      GlyphVertex(16, 19.5),
    ], role: GlyphRole.line),
    GlyphPolyline([
      GlyphVertex(8, 19.5),
      GlyphVertex(4, 19.5, 2),
      GlyphVertex(4, 16),
    ], role: GlyphRole.line),
    GlyphPolyline([
      GlyphVertex(3.5, 12),
      GlyphVertex(20.5, 12),
    ], role: GlyphRole.line),
  ]);

  static const admin = Glyph([
    GlyphPath(
      'M12 3.2L19.2 6.2V11.8C19.2 16.4 16.1 19.8 12 21C7.9 19.8 4.8 16.4 4.8 11.8V6.2L12 3.2Z',
    ),
    GlyphPolyline([
      GlyphVertex(9.2, 12.2),
      GlyphVertex(11.1, 14.1, 0.3),
      GlyphVertex(15.0, 9.8),
    ], role: GlyphRole.detail),
  ]);

  static const settings = Glyph([
    GlyphCircle(12, 12, 3.0, role: GlyphRole.detail),
    GlyphCircle(12, 12, 6.4, role: GlyphRole.line),
    GlyphPolyline([
      GlyphVertex(12, 3.1),
      GlyphVertex(12, 5.5),
    ], role: GlyphRole.line),
    GlyphPolyline([
      GlyphVertex(12, 18.5),
      GlyphVertex(12, 20.9),
    ], role: GlyphRole.line),
    GlyphPolyline([
      GlyphVertex(3.1, 12),
      GlyphVertex(5.5, 12),
    ], role: GlyphRole.line),
    GlyphPolyline([
      GlyphVertex(18.5, 12),
      GlyphVertex(20.9, 12),
    ], role: GlyphRole.line),
    GlyphPolyline([
      GlyphVertex(5.7, 5.7),
      GlyphVertex(7.4, 7.4),
    ], role: GlyphRole.line),
    GlyphPolyline([
      GlyphVertex(16.6, 16.6),
      GlyphVertex(18.3, 18.3),
    ], role: GlyphRole.line),
    GlyphPolyline([
      GlyphVertex(18.3, 5.7),
      GlyphVertex(16.6, 7.4),
    ], role: GlyphRole.line),
    GlyphPolyline([
      GlyphVertex(7.4, 16.6),
      GlyphVertex(5.7, 18.3),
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
    GlyphArc(12, 12, 7.2, math.pi * 0.14, math.pi * 1.61, role: GlyphRole.line),
    GlyphPolyline([
      GlyphVertex(17.09, 3.6),
      GlyphVertex(17.09, 6.91, 0.35),
      GlyphVertex(13.78, 6.91),
    ], role: GlyphRole.line),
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

  static const rotate = Glyph([
    GlyphArc(12, 12, 6.8, math.pi * 0.25, math.pi * 1.5, role: GlyphRole.line),
    GlyphPolyline([
      GlyphVertex(16.81, 4.0),
      GlyphVertex(16.81, 7.19, 0.35),
      GlyphVertex(13.62, 7.19),
    ], role: GlyphRole.line),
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

  static const externalLink = Glyph([
    GlyphPath(
      'M13.5 5.5H7C5.6 5.5 4.5 6.6 4.5 8V17C4.5 18.4 5.6 19.5 7 19.5H16C17.4 19.5 18.5 18.4 18.5 17V10.5',
      role: GlyphRole.line,
    ),
    GlyphPolyline([
      GlyphVertex(11.5, 12.5),
      GlyphVertex(19.2, 4.8),
    ], role: GlyphRole.line),
    GlyphPolyline([
      GlyphVertex(14.5, 4.8),
      GlyphVertex(19.2, 4.8, 0.35),
      GlyphVertex(19.2, 9.5),
    ], role: GlyphRole.line),
  ]);
}

/// Native vector brand icon painted identically to the Android Adaptive Vector Icon.
class AppBrandMark extends StatelessWidget {
  const AppBrandMark({super.key, this.size = 56});

  final double size;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colorScheme;
    return SizedBox.square(
      dimension: size,
      child: CustomPaint(
        painter: _BrandMarkPainter(
          primary: scheme.primary,
          onPrimary: scheme.onPrimary,
          container: scheme.primaryContainer,
        ),
      ),
    );
  }
}

class _BrandMarkPainter extends CustomPainter {
  const _BrandMarkPainter({
    required this.primary,
    required this.onPrimary,
    required this.container,
  });

  final Color primary;
  final Color onPrimary;
  final Color container;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width;
    final bgRect = Offset.zero & size;
    final rrect = RSuperellipse.fromRectAndRadius(
      bgRect,
      Radius.circular(s * 0.24),
    );
    final bgPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [primary, Color.lerp(primary, const Color(0xFF0A2463), 0.32)!],
      ).createShader(bgRect);
    canvas.drawRSuperellipse(rrect, bgPaint);

    // Subtle wireless arcs above printer
    final arcPaint = Paint()
      ..color = onPrimary.withValues(alpha: 0.72)
      ..style = PaintingStyle.stroke
      ..strokeWidth = s * 0.045
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(
      Rect.fromCircle(center: Offset(s * 0.5, s * 0.30), radius: s * 0.13),
      -math.pi * 0.76,
      math.pi * 0.52,
      false,
      arcPaint,
    );
    canvas.drawArc(
      Rect.fromCircle(center: Offset(s * 0.5, s * 0.30), radius: s * 0.21),
      -math.pi * 0.72,
      math.pi * 0.44,
      false,
      arcPaint..color = onPrimary.withValues(alpha: 0.42),
    );

    // Printer body
    final bodyPaint = Paint()..color = onPrimary;
    canvas.drawRRect(
      RRect.fromLTRBR(
        s * 0.20,
        s * 0.36,
        s * 0.80,
        s * 0.66,
        Radius.circular(s * 0.085),
      ),
      bodyPaint,
    );

    // Top paper tray slot
    canvas.drawRRect(
      RRect.fromLTRBR(
        s * 0.32,
        s * 0.24,
        s * 0.68,
        s * 0.38,
        Radius.circular(s * 0.04),
      ),
      Paint()..color = onPrimary.withValues(alpha: 0.88),
    );

    // Status LED dot
    canvas.drawCircle(
      Offset(s * 0.69, s * 0.46),
      s * 0.032,
      Paint()..color = primary,
    );

    // Emerging printed sheet
    canvas.drawRRect(
      RRect.fromLTRBR(
        s * 0.30,
        s * 0.54,
        s * 0.70,
        s * 0.82,
        Radius.circular(s * 0.045),
      ),
      Paint()..color = container,
    );

    // Printed lines on sheet
    final linePaint = Paint()
      ..color = primary.withValues(alpha: 0.78)
      ..strokeWidth = s * 0.036
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(
      Offset(s * 0.38, s * 0.64),
      Offset(s * 0.62, s * 0.64),
      linePaint,
    );
    canvas.drawLine(
      Offset(s * 0.38, s * 0.73),
      Offset(s * 0.55, s * 0.73),
      linePaint,
    );
  }

  @override
  bool shouldRepaint(_BrandMarkPainter oldDelegate) =>
      oldDelegate.primary != primary ||
      oldDelegate.onPrimary != onPrimary ||
      oldDelegate.container != container;
}
