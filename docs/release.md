# Audilog macOS Release Gate

Audilog keeps the CLI/TUI entry points and ships the desktop app as a Flutter macOS shell over the same Python JSONL worker.

## Local release candidate build

Run the full local release gate from the repository root:

```bash
scripts/build_macos_release.sh
```

The script runs:

1. Python regression tests and compile checks.
2. Flutter static analysis, widget/unit tests, and format check.
3. `flutter build macos --release`.
4. The Python worker copied into `Audilog.app/Contents/Resources/audilog_worker`.
5. A distributable local zip at `dist/macos/Audilog-macos-unsigned.zip`.

## Signing and notarization

A fully public macOS distribution requires Apple Developer credentials. The release script supports credential-bound steps without making local development depend on them.

Optional environment variables:

```bash
export CODESIGN_IDENTITY="Developer ID Application: ..."
export APPLE_ID="you@example.com"
export APPLE_TEAM_ID="TEAMID1234"
export APPLE_APP_SPECIFIC_PASSWORD="app-specific-password"
```

When `CODESIGN_IDENTITY` is present, the app is signed with hardened runtime options. When the Apple variables are present, the script submits `Audilog-macos-unsigned.zip` with `xcrun notarytool`.

## Entitlement posture

The current desktop app launches the repository-local Python worker plus media tools such as `ffmpeg`, Whisper, WhisperX, and sherpa. For this release track the macOS app is intentionally unsandboxed. If App Store sandboxing becomes a requirement, the worker/tool execution strategy must be redesigned and re-tested as a separate release gate.
