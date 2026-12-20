# Semantic Versioning & Release Guide

## Semantic Versioning Policy

This project strictly follows [Semantic Versioning 2.0.0](https://semver.org/):

- Format: `MAJOR.MINOR.PATCH` (e.g. `0.1.0`, `1.2.3`) and optional prerelease suffix (`0.2.0-beta.1`).
- Git tags use the `v` prefix: `vMAJOR.MINOR.PATCH` (e.g. `v0.1.0`).
- `pubspec.yaml` uses `version: MAJOR.MINOR.PATCH+BUILD_NUMBER` (increment `BUILD_NUMBER` monotonically for Android `versionCode`).

### Increment Rules

- **MAJOR (`X.0.0`)**: Breaking changes to stored local configuration format, minimum supported `hanxi/cups-web` API contract, or platform requirements.
- **MINOR (`0.Y.0`)**: Backward-compatible new features (new `cups-web` API support, new native bridge capability, new theme options). During `0.x.y`, minor releases may introduce larger iterations before `1.0.0` stabilization.
- **PATCH (`0.1.Z`)**: Backward-compatible bug fixes, UI polish, and dependency updates.

## Automated Release Process

1. Update version in `pubspec.yaml` (`version: X.Y.Z+N`) and display label in `lib/ui/pages/settings_page.dart`.
2. Update `CHANGELOG.md` moving entries from `[Unreleased]` to `[X.Y.Z] - YYYY-MM-DD`.
3. Run local checks:
   ```bash
   flutter analyze
   flutter test
   ```
4. Commit with `chore(release): prepare vX.Y.Z`, create an annotated tag, and push:
   ```bash
   git tag -a vX.Y.Z -m "Release vX.Y.Z"
   git push origin main --follow-tags
   ```
5. GitHub Actions (`.github/workflows/release.yml`) automatically:
   - Validates the SemVer tag against `pubspec.yaml`.
   - Runs `flutter analyze` and `flutter test`.
   - Builds release APKs for `arm64-v8a`, `armeabi-v7a`, `x86_64`, and `universal`.
   - Builds Windows portable archives (`*-portable.zip`) and Inno Setup installers (`*-setup.exe`) for `windows-x64` (`windows-latest`) and `windows-arm64` (`windows-11-arm`).
   - Generates `SHA256SUMS.txt`.
   - Creates the GitHub Release with Simplified Chinese notes from `CHANGELOG.md` and attaches all Android, Windows, and checksum assets.

## Optional Production Keystore Signing

By default, release builds fall back to debug signing so community forks and CI work without extra secrets. To enable production APK signing in GitHub Actions, configure these repository secrets:

- `ANDROID_KEYSTORE_BASE64`: Base64-encoded `.jks` / `.keystore` file
- `ANDROID_KEYSTORE_PASSWORD`
- `ANDROID_KEY_ALIAS`
- `ANDROID_KEY_PASSWORD`
