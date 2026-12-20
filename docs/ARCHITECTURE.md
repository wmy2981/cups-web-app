# Architecture & Native Bridge Reference

## 1. Layered Flutter Architecture

```text
UI Pages (prism_ui)
  ├── PrintPage     (Candidate Queue, Printer Status/Ink, Options, Presets, Compose, Preview)
  ├── JobsPage      (Active CUPS Jobs, Print Records & Reprint, Scheduled Prints & Bing)
  ├── ScanPage      (SANE Devices, Health Probe, Live Scan Jobs & Logs, Scan-to-Queue)
  ├── AdminPage     (Version Check, Users, Settings, Cleanup, Drivers & Setup, Fonts, API Keys)
  └── SettingsPage  (Multi-Server HTTP/HTTPS, prism_ui Theme Styles, Haptics, Bridge Status)
          │
          ▼
AppController (ChangeNotifier)
  ├── LocalStorageService  (Atomic JSON persistence + staged print_queue files)
  ├── CupsApiClient        (HTTP/HTTPS client covering all hanxi/cups-web routes)
  ├── NativeBridge         (MethodChannel + EventChannel facade)
  └── AppHaptics           (Haptic feedback gated by ThemeSettings.hapticEnabled)
```

## 2. Native Bridge Protocol

### Channels

- MethodChannel: `com.cupsweb.cups_web_app/bridge`
- EventChannel (share intake): `com.cupsweb.cups_web_app/share_events`
- EventChannel (launcher shortcuts): `com.cupsweb.cups_web_app/shortcut_events`

### Methods

| Method | Platform | Purpose |
| :--- | :--- | :--- |
| `getInitialSharedFiles` | Android / iOS | Drains files received via cold-start `ACTION_SEND` / `ACTION_SEND_MULTIPLE` / `ACTION_VIEW` / Open-In |
| `getInitialShortcutAction` | Android | Drains cold-start launcher shortcut action (`pick_files`, `camera`, `scan`, `print_queue`) |
| `pickFiles` | Android | Launches `ACTION_OPEN_DOCUMENT` with multi-select and stages files into `print_queue/` |
| `capturePhoto` | Android | Captures a JPEG via `MediaStore.ACTION_IMAGE_CAPTURE` + `FileProvider` into `print_queue/` |
| `getDynamicSeedColor` | Android 12+ | Reads `android.R.color.system_accent1_500` (Monet dynamic seed color) |
| `getAppStorageDir` | Android / iOS | Returns app-private persistent directory path |
| `saveFileToDownloads` | Android | Exports bytes to `Downloads/CUPS-Web/` via `MediaStore.Downloads` (API 29+) or external Downloads |
| `shareFile` / `openFile` | Android | Stages bytes in `cache/shared_export/` and invokes `ACTION_SEND` chooser or `ACTION_VIEW` via `FileProvider` |
| `openUrl` | Android / iOS | Opens an HTTP/HTTPS URL in the system browser |
| `setKeepScreenOn` | Android / iOS | Keeps screen awake during long upload/print/scan operations |
| `showNotification` | Android | Posts job completion notification on channel `cups_web_jobs` |
| `performHaptic` | Android / iOS | Triggers native tactile feedback (`HapticFeedbackConstants` / UIKit feedback generators) |
| `getDeviceBridgeInfo` | Android / iOS | Reports platform capabilities (SDK level, Monet support, cleartext HTTP, shortcuts) |
