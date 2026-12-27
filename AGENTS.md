# AGENTS.md

This file defines repository conventions, architecture boundaries, verification gates, and release rules for AI coding agents and contributors working on `cups-web-app`.

## Project Overview

`cups-web-app` is a native Flutter client for [hanxi/cups-web](https://github.com/hanxi/cups-web) using API Token authentication (`Authorization: Bearer <token>` or `X-API-Key: <token>`), built exclusively on [chen08209/prism_ui](https://github.com/chen08209/prism_ui) (no Material/Cupertino widget dependency) with custom Android (Kotlin) and iOS (Swift) native bridges.

## Directory Layout

- `lib/main.dart`: `PrismApp` root configuration, localization delegates, `ViewScope`, theme binding, logger initialization, and uncaught error capture.
- `lib/models/`:
  - `server_profile.dart`: `ServerProfile` (HTTP/HTTPS + API Token) and `ThemeSettings` (`LiquidGlassOption`, `ColorStyle`, `ThemeMode`, `useDynamicColor`, `pureBlackDark`, `hapticEnabled`).
  - `cups_models.dart`: Immutable models covering all `hanxi/cups-web` API endpoints and `QueuedFileItem`.
- `lib/services/`:
  - `app_logger.dart`: `AppLogger` leveled logger (`debug`/`info`/`warn`/`error`) with in-memory tail, rotating file logs under `<appStorage>/logs/`, export to Downloads, open directory, and clear.
  - `cups_api_client.dart`: Complete HTTP/HTTPS API client for `hanxi/cups-web` (all protected, public, scan, scheduled, preset, and admin endpoints).
  - `native_bridge.dart`: `MethodChannel` (`com.cupsweb.cups_web_app/bridge`) and `EventChannel` (`share_events`, `shortcut_events`) facade.
  - `haptics.dart`: Centralized `AppHaptics` helper gated by `ThemeSettings.hapticEnabled`.
  - `local_storage.dart`: Atomic JSON persistence in app storage directory for servers, theme, last print settings, and print candidate queue.
- `lib/state/app_controller.dart`: `ChangeNotifier` state coordinator (server profiles, printer state, candidate queue, batch/merged printing, jobs, scan, admin).
- `lib/ui/`:
  - `app_glyphs.dart`: Lucide icon font constants (`AppIcons`), `AppIcon`/`AppIconBadge`, official Lucide SVG `AppGlyphs` for `prism_ui` `Glyph` slots, and `AppBrandMark` vector painter.
  - `app_l10n.dart`: `AppUiLocalizations` implementing `UiLocalizations` (`zh` and `en`).
  - `widgets/common_widgets.dart`: Reusable `prism_ui` helpers (`AppPageScaffold`, `StatusPill`, dialogs, option picker sheet, PDF/image preview sheet).
  - `pages/`: `home_shell.dart`, `print_page.dart`, `jobs_page.dart`, `scan_page.dart`, `admin_page.dart`, `settings_page.dart`, `log_viewer_page.dart` (log viewer sheet with search, level filters, export, open directory, clear).
- `android/app/src/main/`:
  - `kotlin/com/cupsweb/cups_web_app/MainActivity.kt`: Native bridge implementation (share intake, file picker, camera capture, Monet dynamic color, MediaStore Downloads export, FileProvider share/open, notifications, wakelock, haptics, shortcuts).
  - `res/xml/`: `network_security_config.xml` (cleartext HTTP enabled), `file_paths.xml`, `shortcuts.xml`.
  - `res/drawable/` & `res/mipmap-anydpi-v26/`: Native vector Adaptive Icon (`ic_launcher_foreground.xml`, `ic_launcher_background.xml`, `ic_launcher_monochrome.xml`) and custom app shortcut icons (`ic_shortcut_pick_files.xml`, `ic_shortcut_camera.xml`, `ic_shortcut_scan.xml`).
- `ios/Runner/`: `AppDelegate.swift` and `Info.plist` (ATS cleartext HTTP + Document Types + Swift bridge).
- `assets/icon.svg`: Master vector icon source.

## Non-Negotiable Product Invariants

1. **UI Library (`prism_ui`)**:
   - Do **not** import `package:flutter/material.dart` or `package:flutter/cupertino.dart`. Use `package:flutter/widgets.dart` + `package:prism_ui/prism_ui.dart` + `package:prism_ui/icons/icons.dart`.
   - `prism_ui`'s `InputDecoration` uses `hintText` (not `labelText`).
   - Default `ThemeSettings` MUST remain: `liquidGlass: LiquidGlassOption.off`, `useDynamicColor: true`, `themeMode: ThemeMode.system`, `hapticEnabled: true`.
2. **HTTP Server Support**:
   - Never block `http://` server URLs in validation, Android `network_security_config.xml`, or iOS `Info.plist`.
3. **System Share Intake**:
   - Both cold-start (`getInitialSharedFiles`) and warm-start (`onNewIntent` -> `share_events`) must copy incoming `content://` URIs into app-private `print_queue/` so temporary URI read grants do not expire before the user prints.
4. **Haptic Feedback**:
   - Route all haptics through `AppHaptics.*` so the user's haptic toggle in Settings is always respected.
5. **Upstream `cups-web` API Parity**:
   - Keep `CupsApiClient` aligned with `hanxi/cups-web` `cmd/server/main.go`.
   - Preserve `422 MISSING_FONTS` detection (`MissingFontsException`) and font-fallback recovery flow.

## Versioning & Git Conventions

- **Semantic Versioning (SemVer 2.0.0)**: `MAJOR.MINOR.PATCH` (see `docs/RELEASE.md`).
  - Keep `pubspec.yaml` (`version: X.Y.Z+BUILD`), `lib/ui/pages/settings_page.dart` display version, `CHANGELOG.md`, and Git tag (`vX.Y.Z`) in sync.
- **Changelog & Release Notes Language**: `CHANGELOG.md` and GitHub Release notes MUST always be written in **Simplified Chinese (简体中文)**.
- **Commit Messages**: Conventional Commits (`type(scope): lowercase imperative description`), e.g. `feat(print): support custom duplex layout`, `fix(android): preserve filename on share intent`.
- **Releases**: Pushing a SemVer tag `vX.Y.Z` triggers `.github/workflows/release.yml`, which runs `flutter analyze`, `flutter test`, builds signed split-per-ABI + universal Android release APKs (using `ANDROID_KEYSTORE_*` secrets), builds Windows `x64` & `arm64` portable ZIPs and Inno Setup installers (`windows/installer/cups_web_app.iss`), generates `SHA256SUMS.txt`, and publishes a GitHub Release with Simplified Chinese notes from `CHANGELOG.md`.

## Verification Checklist

Before committing or tagging a release, run:

```bash
flutter analyze
flutter test
flutter build apk --debug
```

Note for `testWidgets`: avoid real async filesystem calls (`Directory.createTemp`, `File.writeAsString`) inside `FakeAsync` without `tester.runAsync`; use synchronous `createTempSync`/`deleteSync` in widget tests, and avoid unbounded `pumpAndSettle()` on views containing spring-driven `NavigationDock` transitions (use explicit `pump(Duration)`).
