# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

## [0.2.0] - 2026-12-20

### Added

- Windows desktop support (`windows-x64` and `windows-arm64`) with native file picker, Windows DWM accent color dynamic theming, Downloads export, file/URL open, command-line file intake, custom vector `.ico`, and automated multi-arch GitHub Actions CI & Release packaging.
- Smooth directional cross-fade/slide tab transitions in `HomeShell` and `FadeThroughTransition` in `JobsPage`.
- Sliding `SegmentedControl` for light/dark/system theme switching in Settings.
- Clickable repository cards in About linking to `wmy2981/cups-web-app` and `hanxi/cups-web`.
- Bouncing pull-to-refresh across Print, Jobs, Scan, and Admin pages on Android, iOS, and Windows.

### Fixed

- Fixed bottom sheet title overlapping first list item by aligning `AppBar` compact `toolbarHeight` (`sheetToolbarHeight`) and unifying `AppContentView` top clearance.
- Fixed top bar spacing to first section header across all pages.
- Fixed grouped card corner mismatches and unnatural junctions between text inputs and list items with seamless `AppInputListItem` inline rows.
- Redrew `refresh`, `rotate`, and `settings` vector glyphs with exact geometry.
- Removed prefilled text in the Add Server sheet and switched server connection test feedback to floating toast notifications.
- Refined copy across all pages to a clean, minimalist production style.

## [0.1.0] - 2026-12-20

### Added

- Multi-server management supporting both cleartext `http://` and `https://` `hanxi/cups-web` instances with API Token (`Authorization: Bearer` and `X-API-Key`).
- Full `hanxi/cups-web` API coverage:
  - Printers list, live IPP printer status, ink/toner markers, and PPD/IPP driver options.
  - Single-file and multi-photo merged printing with complete options (color, duplex long/short edge, copies, orientation, paper size/type, quality, tray, scaling including custom percentage, page range, odd/even/even-reverse manual duplex, N-up layout & borders, mirror, watermark, photo date watermark, invert, image compression, missing-font 422 fallback prompt, server preprocess).
  - Server-side PDF conversion (including Ghostscript normalization), invoice 2-up & ID card composition, page count estimation, and server-rendered PDF page-by-page preview.
  - Print presets CRUD and global default preset management.
  - Active CUPS job queue viewing and job cancellation.
  - Print history records (including admin all-user view), original/rendered file downloads, and one-tap reprint.
  - Scheduled prints (single file, multi-photo queue loop, and Bing daily wallpaper preview/scheduling).
  - Remote SANE scanning (device discovery, health probe, options, live scan progress/logs, cancel, history, and one-tap send to print queue).
  - Admin console (version update check, user management, system settings, cleanup, printer detection & driver setup/install/remove, PPD/DEB upload, custom font upload/delete/refresh, API keys viewer).
- Persistent print candidate queue with OS share intake (single/multiple files, plain text, and Open-With), file picker, camera capture, native save to Downloads, share/open export, screen wakelock, job notifications, and Android App Shortcuts.
- `prism_ui` interface with configurable theme styles (default: no liquid glass, dynamic color enabled via Android 12+ Monet bridge, dark/light following system, vivid/tinted/soft/monochrome color styles, OLED pure black dark mode, custom seed color swatches) and haptic feedback.
- Custom native vector app icons (Android Adaptive Icon foreground/background/monochrome drawables, SVG master, and in-app vector glyphs).
- GitHub Actions CI (`analyze`, `test`, debug APK build) and automated multi-ABI GitHub Release workflow.

[Unreleased]: https://github.com/wmy2981/cups-web-app/compare/v0.2.0...HEAD
[0.2.0]: https://github.com/wmy2981/cups-web-app/compare/v0.1.0...v0.2.0
[0.1.0]: https://github.com/wmy2981/cups-web-app/releases/tag/v0.1.0
