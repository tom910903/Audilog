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
4. The Python worker (`bridge_worker.py` plus the `audilog/` package) copied into `Audilog.app/Contents/Resources/audilog_worker`.
5. A distributable local zip at `dist/macos/Audilog-macos-unsigned.zip`.
6. An installer at `dist/macos/Audilog-macos.pkg` that installs the app to `/Applications` and runs `packaging/macos/postinstall`.

## Installer pkg and bundled dependencies

`Audilog-macos.pkg` installs the worker runtime during installation, so users do not need to set up Python packages by hand. The postinstall script:

- picks Python 3.10-3.13 from Homebrew (`/opt/homebrew`, `/usr/local`) or python.org (`/Library/Frameworks`); install fails with a clear message if none exists (`brew install python@3.13`).
- creates `/Library/Application Support/Audilog/.venv-whisperx` and installs `requirements-whisperx-sherpa.txt`, `openai-whisper`, and `imageio-ffmpeg`.
- links the static `imageio-ffmpeg` binary as `.venv-whisperx/bin/ffmpeg`, so Homebrew ffmpeg is not required.
- downloads the sherpa-onnx models into `/Library/Application Support/Audilog/models/sherpa-onnx`.

Installation needs internet access and takes several minutes (torch is large). The log is at `/Library/Logs/Audilog-install.log`. The app finds this runtime through `installedRuntimeDirectory` in `worker_locator.dart`. Whisper model weights are still downloaded into the user cache on the first transcription.

A DMG cannot run install scripts, so the pkg is the installer to ship. To hand out a DMG, wrap the pkg: `hdiutil create -srcfolder dist/macos/Audilog-macos.pkg -volname Audilog dist/macos/Audilog.dmg`.

To test the postinstall without sudo: `AUDILOG_RUNTIME_ROOT=/tmp/audilog-runtime AUDILOG_INSTALL_LOG=/tmp/audilog-install.log packaging/macos/postinstall` (copy `requirements-whisperx-sherpa.txt` next to the script first).

## Signing and notarization

A fully public macOS distribution requires Apple Developer credentials. The release script supports credential-bound steps without making local development depend on them.

Optional environment variables:

```bash
export CODESIGN_IDENTITY="Developer ID Application: ..."
export APPLE_ID="you@example.com"
export APPLE_TEAM_ID="TEAMID1234"
export APPLE_APP_SPECIFIC_PASSWORD="app-specific-password"
export INSTALLER_IDENTITY="Developer ID Installer: ..."
```

When `INSTALLER_IDENTITY` is present, the pkg is signed with `productsign`; an unsigned pkg is blocked by Gatekeeper on other machines. When `CODESIGN_IDENTITY` is present, the app is signed with hardened runtime options. When the Apple variables are present, the script submits `Audilog-macos-unsigned.zip` with `xcrun notarytool`.

## Entitlement posture

The current desktop app launches the repository-local Python worker plus media tools such as `ffmpeg`, Whisper, WhisperX, and sherpa. For this release track the macOS app is intentionally unsandboxed. If App Store sandboxing becomes a requirement, the worker/tool execution strategy must be redesigned and re-tested as a separate release gate.
