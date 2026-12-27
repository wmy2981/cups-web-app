import 'package:flutter/widgets.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';

/// The rendered side length every inline icon in the app shares.
const double appIconSize = 20;

/// Lucide icon font constants used across all standard UI icon slots.
abstract final class AppIcons {
  static const IconData printer = LucideIcons.printer;
  static const IconData queue = LucideIcons.layers;
  static const IconData history = LucideIcons.clock;
  static const IconData scan = LucideIcons.scanLine;
  static const IconData admin = LucideIcons.shieldCheck;
  static const IconData settings = LucideIcons.settings;
  static const IconData server = LucideIcons.server;
  static const IconData key = LucideIcons.keyRound;
  static const IconData add = LucideIcons.plus;
  static const IconData folder = LucideIcons.folder;
  static const IconData camera = LucideIcons.camera;
  static const IconData document = LucideIcons.fileText;
  static const IconData image = LucideIcons.image;
  static const IconData refresh = LucideIcons.rotateCw;
  static const IconData rotateRight = LucideIcons.rotateCw;
  static const IconData rotateLeft = LucideIcons.rotateCcw;
  static const IconData trash = LucideIcons.trash;
  static const IconData share = LucideIcons.share;
  static const IconData download = LucideIcons.download;
  static const IconData sliders = LucideIcons.slidersHorizontal;
  static const IconData palette = LucideIcons.palette;
  static const IconData play = LucideIcons.play;
  static const IconData bookmark = LucideIcons.bookmark;
  static const IconData calendar = LucideIcons.calendar;
  static const IconData compose = LucideIcons.layoutGrid;
  static const IconData layers = LucideIcons.layers;
  static const IconData haptics = LucideIcons.vibrate;
  static const IconData font = LucideIcons.type;
  static const IconData users = LucideIcons.users;
  static const IconData sparkles = LucideIcons.sparkles;
  static const IconData info = LucideIcons.info;
  static const IconData repo = LucideIcons.gitBranch;
  static const IconData github = LucideIcons.folderGit2;
  static const IconData externalLink = LucideIcons.externalLink;
  static const IconData donate = LucideIcons.heart;
  static const IconData bell = LucideIcons.bell;

  // Common UI chrome controls aligned with Lucide.
  static const IconData close = LucideIcons.x;
  static const IconData check = LucideIcons.check;
  static const IconData chevronForward = LucideIcons.chevronRight;
  static const IconData chevronBack = LucideIcons.chevronLeft;
  static const IconData more = LucideIcons.ellipsis;
  static const IconData eye = LucideIcons.eye;
  static const IconData eyeOff = LucideIcons.eyeOff;
  static const IconData picker = LucideIcons.chevronsUpDown;
}

/// Official Lucide 24×24 SVG paths wrapped as `prism_ui` [Glyph]s exclusively
/// for prism_ui APIs that strictly require [Glyph] (`NavigationDockDestination`,
/// `SidebarDestination`, `PopupMenuItem`, `IconButtonData`, and `Info`).
abstract final class AppGlyphs {
  static const printer = Glyph([
    GlyphPath('M6 9V3a1 1 0 0 1 1-1h10a1 1 0 0 1 1 1v6', role: GlyphRole.line),
    GlyphPath(
      'M6 18H4a2 2 0 0 1-2-2v-5a2 2 0 0 1 2-2h16a2 2 0 0 1 2 2v5a2 2 0 0 1-2 2h-2v-4H6z',
    ),
    GlyphCircle(18, 12, 0.85, role: GlyphRole.detail, solid: true),
    GlyphBox(6, 14, 18, 22, 1, role: GlyphRole.line),
  ]);

  static const history = Glyph([
    GlyphCircle(12, 12, 10),
    GlyphPath('M12 6v6l4 2', role: GlyphRole.detail),
  ]);

  static const scan = Glyph([
    GlyphPath('M3 7V5a2 2 0 0 1 2-2h2', role: GlyphRole.line),
    GlyphPath('M17 3h2a2 2 0 0 1 2 2v2', role: GlyphRole.line),
    GlyphPath('M21 17v2a2 2 0 0 1-2 2h-2', role: GlyphRole.line),
    GlyphPath('M7 21H5a2 2 0 0 1-2-2v-2', role: GlyphRole.line),
    GlyphBox(6.5, 6.5, 17.5, 17.5, 1.8),
    GlyphPath('M8.5 12h7', role: GlyphRole.detail),
  ]);

  static const admin = Glyph([
    GlyphPath(
      'M20 13c0 5-3.5 7.5-7.66 8.95a1 1 0 0 1-.67-.01C7.5 20.5 4 18 4 13V6'
      'a1 1 0 0 1 1-1c2 0 4.5-1.2 6.24-2.72a1.17 1.17 0 0 1 1.52 0'
      'C14.51 3.81 17 5 19 5a1 1 0 0 1 1 1z',
    ),
    GlyphPath('m9 12 2 2 4-4', role: GlyphRole.detail),
  ]);

  static const settings = Glyph([
    GlyphPath(
      'M9.671 4.136a2.34 2.34 0 0 1 4.659 0 2.34 2.34 0 0 0 3.319 1.915'
      ' 2.34 2.34 0 0 1 2.33 4.033 2.34 2.34 0 0 0 0 3.831'
      ' 2.34 2.34 0 0 1-2.33 4.033 2.34 2.34 0 0 0-3.319 1.915'
      ' 2.34 2.34 0 0 1-4.659 0 2.34 2.34 0 0 0-3.32-1.915'
      ' 2.34 2.34 0 0 1-2.33-4.033 2.34 2.34 0 0 0 0-3.831'
      'A2.34 2.34 0 0 1 6.35 6.051a2.34 2.34 0 0 0 3.319-1.915Z',
    ),
    GlyphCircle(12, 12, 3, role: GlyphRole.detail),
  ]);

  static const add = Glyph([
    GlyphPath('M5 12h14', role: GlyphRole.line),
    GlyphPath('M12 5v14', role: GlyphRole.line),
  ]);

  static const folder = Glyph([
    GlyphPath(
      'M20 20a2 2 0 0 0 2-2V8a2 2 0 0 0-2-2h-7.9a2 2 0 0 1-1.69-.9'
      'L9.6 3.9A2 2 0 0 0 7.93 3H4a2 2 0 0 0-2 2v13a2 2 0 0 0 2 2Z',
    ),
  ]);

  static const document = Glyph([
    GlyphPath(
      'M6 22a2 2 0 0 1-2-2V4a2 2 0 0 1 2-2h8a2.4 2.4 0 0 1 1.704.706'
      'l3.588 3.588A2.4 2.4 0 0 1 20 8v12a2 2 0 0 1-2 2z',
    ),
    GlyphPath('M14 2v5a1 1 0 0 0 1 1h5', role: GlyphRole.detail),
    GlyphPath('M10 9H8', role: GlyphRole.detail),
    GlyphPath('M16 13H8', role: GlyphRole.detail),
    GlyphPath('M16 17H8', role: GlyphRole.detail),
  ]);

  static const refresh = Glyph([
    GlyphPath(
      'M21 12a9 9 0 1 1-9-9c2.52 0 4.93 1 6.74 2.74L21 8',
      role: GlyphRole.line,
    ),
    GlyphPath('M21 3v5h-5', role: GlyphRole.line),
  ]);

  static const rotateRight = refresh;

  static const rotateLeft = Glyph([
    GlyphPath(
      'M3 12a9 9 0 1 0 9-9 9.75 9.75 0 0 0-6.74 2.74L3 8',
      role: GlyphRole.line,
    ),
    GlyphPath('M3 3v5h5', role: GlyphRole.line),
  ]);

  static const trash = Glyph([
    GlyphPath('M3 6h18', role: GlyphRole.line),
    GlyphPath('M8 6V4a2 2 0 0 1 2-2h4a2 2 0 0 1 2 2v2', role: GlyphRole.line),
    GlyphPath('M19 6v14a2 2 0 0 1-2 2H7a2 2 0 0 1-2-2V6', role: GlyphRole.line),
    GlyphPath('M10 11v6', role: GlyphRole.line),
    GlyphPath('M14 11v6', role: GlyphRole.line),
  ]);

  static const share = Glyph([
    GlyphPath('M12 2v13', role: GlyphRole.line),
    GlyphPath('m16 6-4-4-4 4', role: GlyphRole.line),
    GlyphPath('M4 12v8a2 2 0 0 0 2 2h12a2 2 0 0 0 2-2v-8', role: GlyphRole.line),
  ]);

  static const download = Glyph([
    GlyphPath('M12 15V3', role: GlyphRole.line),
    GlyphPath('M21 15v4a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2v-4', role: GlyphRole.line),
    GlyphPath('m7 10 5 5 5-5', role: GlyphRole.line),
  ]);

  static const sliders = Glyph([
    GlyphPath('M10 5H3', role: GlyphRole.line),
    GlyphPath('M12 19H3', role: GlyphRole.line),
    GlyphPath('M14 3v4', role: GlyphRole.line),
    GlyphPath('M16 17v4', role: GlyphRole.line),
    GlyphPath('M21 12h-9', role: GlyphRole.line),
    GlyphPath('M21 19h-5', role: GlyphRole.line),
    GlyphPath('M21 5h-7', role: GlyphRole.line),
    GlyphPath('M8 10v4', role: GlyphRole.line),
    GlyphPath('M8 12H3', role: GlyphRole.line),
  ]);

  static const palette = Glyph([
    GlyphPath(
      'M12 22a1 1 0 0 1 0-20 10 9 0 0 1 10 9 5 5 0 0 1-5 5'
      'h-2.25a1.75 1.75 0 0 0-1.4 2.8l.3.4a1.75 1.75 0 0 1-1.4 2.8z',
    ),
    GlyphCircle(13.5, 6.5, 0.9, role: GlyphRole.detail, solid: true),
    GlyphCircle(17.5, 10.5, 0.9, role: GlyphRole.detail, solid: true),
    GlyphCircle(6.5, 12.5, 0.9, role: GlyphRole.detail, solid: true),
    GlyphCircle(8.5, 7.5, 0.9, role: GlyphRole.detail, solid: true),
  ]);

  static const compose = Glyph([
    GlyphBox(3, 3, 10, 10, 1),
    GlyphBox(14, 3, 21, 10, 1),
    GlyphBox(14, 14, 21, 21, 1),
    GlyphBox(3, 14, 10, 21, 1),
  ]);

  static const sparkles = Glyph([
    GlyphPath(
      'M11.017 2.814a1 1 0 0 1 1.966 0l1.051 5.558a2 2 0 0 0 1.594 1.594'
      'l5.558 1.051a1 1 0 0 1 0 1.966l-5.558 1.051a2 2 0 0 0-1.594 1.594'
      'l-1.051 5.558a1 1 0 0 1-1.966 0l-1.051-5.558a2 2 0 0 0-1.594-1.594'
      'l-5.558-1.051a1 1 0 0 1 0-1.966l5.558-1.051a2 2 0 0 0 1.594-1.594z',
    ),
    GlyphPath('M20 2v4', role: GlyphRole.line),
    GlyphPath('M22 4h-4', role: GlyphRole.line),
    GlyphCircle(4, 20, 2, role: GlyphRole.line),
  ]);

  static const info = Glyph([
    GlyphCircle(12, 12, 10),
    GlyphPath('M12 16v-4', role: GlyphRole.detail),
    GlyphCircle(12, 8, 0.9, role: GlyphRole.detail, solid: true),
  ]);

  static final Map<Glyph, IconData> _iconDataByGlyph = {
    printer: AppIcons.printer,
    history: AppIcons.history,
    scan: AppIcons.scan,
    admin: AppIcons.admin,
    settings: AppIcons.settings,
    add: AppIcons.add,
    folder: AppIcons.folder,
    document: AppIcons.document,
    refresh: AppIcons.refresh,
    rotateLeft: AppIcons.rotateLeft,
    trash: AppIcons.trash,
    share: AppIcons.share,
    download: AppIcons.download,
    sliders: AppIcons.sliders,
    palette: AppIcons.palette,
    compose: AppIcons.compose,
    sparkles: AppIcons.sparkles,
    info: AppIcons.info,
    Glyphs.close: AppIcons.close,
    Glyphs.check: AppIcons.check,
    Glyphs.chevronForward: AppIcons.chevronForward,
    Glyphs.chevronBack: AppIcons.chevronBack,
    Glyphs.more: AppIcons.more,
    Glyphs.eye: AppIcons.eye,
    Glyphs.eyeOff: AppIcons.eyeOff,
    Glyphs.picker: AppIcons.picker,
  };

  /// Returns the matching Lucide font [IconData] for a [Glyph], if mapped.
  static IconData? iconDataFor(Glyph glyph) => _iconDataByGlyph[glyph];

  static final Map<Glyph, Glyph> _outlinedCache = {};

  /// Returns a line-only variant of [glyph] so surfaces that always paint with
  /// `fill: 1` (such as prism_ui's [NavigationDock]) can render unselected
  /// destinations in their outlined state while selected destinations fill.
  static Glyph outlinedOf(Glyph glyph) {
    return _outlinedCache.putIfAbsent(glyph, () {
      return Glyph(
        [
          for (final shape in glyph.shapes) _asLineShape(shape),
        ],
        matchTextDirection: glyph.matchTextDirection,
      );
    });
  }

  static GlyphShape _asLineShape(GlyphShape shape) {
    if (shape.role == GlyphRole.line) return shape;
    return switch (shape) {
      GlyphBox(:final left, :final top, :final right, :final bottom, :final radius) =>
        GlyphBox(left, top, right, bottom, radius, role: GlyphRole.line),
      GlyphCircle(:final x, :final y, :final radius, :final solid) =>
        GlyphCircle(x, y, radius, role: GlyphRole.line, solid: solid),
      GlyphOval(:final left, :final top, :final right, :final bottom) =>
        GlyphOval(left, top, right, bottom, role: GlyphRole.line),
      GlyphArc(:final x, :final y, :final radius, :final start, :final sweep) =>
        GlyphArc(x, y, radius, start, sweep, role: GlyphRole.line),
      GlyphPath(:final data, :final solid) =>
        GlyphPath(data, role: GlyphRole.line, solid: solid),
      GlyphPolyline(:final vertices, :final closed) =>
        GlyphPolyline(vertices, closed: closed, role: GlyphRole.line),
      GlyphLink() => shape,
    };
  }
}

/// Renders a Lucide font [IconData] at the app's unified icon size while
/// conforming to `prism_ui`'s [ListLeadingSpace] alignment contract.
class AppIcon extends StatelessWidget implements ListLeadingSpace {
  const AppIcon(this.icon, {super.key, this.size, this.color});

  final IconData icon;
  final double? size;
  final Color? color;

  @override
  ListLeadingFit leadingFitIn(BuildContext context) => ListLeadingFit.ink(
    listLeadingGlyphInkInset * (size ?? appIconSize) / Glyph.size,
  );

  @override
  Widget build(BuildContext context) {
    final iconTheme = IconTheme.of(context);
    final resolvedColor = color ?? iconTheme.color;
    final opacity = iconTheme.opacity ?? 1;
    final side = size ?? appIconSize;
    return SizedBox.square(
      dimension: side,
      child: Center(
        child: Icon(
          icon,
          size: side,
          color: resolvedColor?.withValues(alpha: resolvedColor.a * opacity),
        ),
      ),
    );
  }
}

/// Maps each [AppGlyphs] entry to FlClash's four semantic [GlyphTone] buckets
/// so [ListLeadingStyle] keeps badge tinting consistent.
final _appGlyphTones = <Glyph, GlyphTone>{
  AppGlyphs.folder: GlyphTone.data,
  AppGlyphs.document: GlyphTone.data,
  AppGlyphs.download: GlyphTone.data,
  AppGlyphs.compose: GlyphTone.data,
  AppGlyphs.sliders: GlyphTone.settings,
  AppGlyphs.palette: GlyphTone.settings,
  AppGlyphs.settings: GlyphTone.settings,
  AppGlyphs.sparkles: GlyphTone.settings,
  AppGlyphs.info: GlyphTone.system,
  AppGlyphs.trash: GlyphTone.system,
  AppGlyphs.admin: GlyphTone.system,
  AppGlyphs.history: GlyphTone.system,
};

GlyphTone appGlyphToneOf(Glyph glyph) =>
    _appGlyphTones[glyph] ?? GlyphTone.connection;

/// Colored rounded badge plate matching `prism_ui`'s `GlyphBadge`, powered by
/// Lucide font icons. When filled list icons are disabled in Theme settings,
/// it cleanly degrades to a plain monochrome [AppIcon].
class AppIconBadge extends StatelessWidget implements ListLeadingSpace {
  const AppIconBadge({
    super.key,
    required this.icon,
    required this.tone,
    this.color,
    this.inkColor,
  });

  final IconData icon;
  final GlyphTone tone;
  /// Overrides the theme-derived plate color while still following the
  /// active color scheme (pass e.g. `colorScheme.error`).
  final Color? color;
  final Color? inkColor;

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
      return AppIcon(
        icon,
        size: appIconSize,
        color: context.colorScheme.onSurfaceVariant,
      );
    }
    final (tonePlate, toneInk) = context.colorScheme.glyphFills.of(tone);
    final plate = color ?? tonePlate;
    final ink = inkColor ?? toneInk;
    return DecoratedBox(
      decoration: ShapeDecoration(color: plate, shape: AppShape.sm),
      child: SizedBox.square(
        dimension: listBadgeSize,
        child: Center(
          child: AppIcon(icon, size: appIconSize, color: ink),
        ),
      ),
    );
  }
}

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

  static const _gradient = LinearGradient(
    begin: Alignment.bottomLeft,
    end: Alignment.topRight,
    colors: [Color(0xFF3E5BF8), Color(0xFF1F96FF), Color(0xFF5DE2FF)],
    stops: [0.0, 0.52, 1.0],
  );

  @override
  void paint(Canvas canvas, Size size) {
    final u = size.width / 108.0;
    final paint = Paint()
      ..shader = _gradient.createShader(
        Rect.fromLTRB(10.0 * u, 8.0 * u, 98.0 * u, 100.0 * u),
      );

    // Top input paper sheet (x=27.5..80.5, y=6..27)
    canvas.drawRRect(
      RRect.fromLTRBAndCorners(
        27.5 * u,
        6.0 * u,
        80.5 * u,
        27.0 * u,
        topLeft: Radius.circular(10.0 * u),
        topRight: Radius.circular(10.0 * u),
        bottomLeft: Radius.circular(3.5 * u),
        bottomRight: Radius.circular(3.5 * u),
      ),
      paint,
    );

    // Printer body with arched output bay and circular status cutout
    final bodyPath = Path()
      ..fillType = PathFillType.evenOdd
      ..moveTo(21.0 * u, 33.0 * u)
      ..lineTo(87.0 * u, 33.0 * u)
      ..arcToPoint(
        Offset(103.0 * u, 49.0 * u),
        radius: Radius.circular(16.0 * u),
      )
      ..lineTo(103.0 * u, 58.0 * u)
      ..arcToPoint(
        Offset(89.0 * u, 72.0 * u),
        radius: Radius.circular(14.0 * u),
      )
      ..arcToPoint(
        Offset(86.0 * u, 69.0 * u),
        radius: Radius.circular(3.0 * u),
      )
      ..lineTo(86.0 * u, 60.0 * u)
      ..arcToPoint(
        Offset(80.0 * u, 54.0 * u),
        radius: Radius.circular(6.0 * u),
        clockwise: false,
      )
      ..lineTo(28.0 * u, 54.0 * u)
      ..arcToPoint(
        Offset(22.0 * u, 60.0 * u),
        radius: Radius.circular(6.0 * u),
        clockwise: false,
      )
      ..lineTo(22.0 * u, 69.0 * u)
      ..arcToPoint(
        Offset(19.0 * u, 72.0 * u),
        radius: Radius.circular(3.0 * u),
      )
      ..arcToPoint(
        Offset(5.0 * u, 58.0 * u),
        radius: Radius.circular(14.0 * u),
      )
      ..lineTo(5.0 * u, 49.0 * u)
      ..arcToPoint(
        Offset(21.0 * u, 33.0 * u),
        radius: Radius.circular(16.0 * u),
      )
      ..close()
      ..addOval(
        Rect.fromCircle(center: Offset(85.5 * u, 45.5 * u), radius: 4.3 * u),
      );
    canvas.drawPath(bodyPath, paint);

    // Emerging output sheet with two pill text cutouts
    final outputPath = Path()
      ..fillType = PathFillType.evenOdd
      ..addRRect(
        RRect.fromLTRBAndCorners(
          27.5 * u,
          60.0 * u,
          80.5 * u,
          102.0 * u,
          topLeft: Radius.circular(4.5 * u),
          topRight: Radius.circular(4.5 * u),
          bottomLeft: Radius.circular(11.0 * u),
          bottomRight: Radius.circular(11.0 * u),
        ),
      )
      ..addRRect(
        RRect.fromLTRBR(
          38.5 * u,
          72.0 * u,
          69.5 * u,
          78.5 * u,
          Radius.circular(3.25 * u),
        ),
      )
      ..addRRect(
        RRect.fromLTRBR(
          38.5 * u,
          84.5 * u,
          60.5 * u,
          91.0 * u,
          Radius.circular(3.25 * u),
        ),
      );
    canvas.drawPath(outputPath, paint);
  }

  @override
  bool shouldRepaint(_BrandMarkPainter oldDelegate) => false;
}
