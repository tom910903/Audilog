# Audilog Flutter GUI

Flutter/macOS front end for Audilog. The GUI is intentionally thin: it starts the repository-local Python JSONL worker (`bridge_worker.py`), sends readiness/job commands, and renders the worker's readiness and job events.

## Run locally

From the repository root:

```bash
cd apps/audilog_flutter
flutter run -d macos
```

If the app cannot infer the repository root, provide it explicitly:

```bash
AUDILOG_REPO_ROOT=/path/to/Audilog flutter run -d macos
```

You can also override the Python executable used for the worker:

```bash
PYTHON=/path/to/python3 AUDILOG_REPO_ROOT=/path/to/Audilog flutter run -d macos
```

## Current desktop behavior

- Checks Python worker readiness for `ffmpeg`, Whisper, WhisperX, and sherpa-related dependencies.
- Accepts media files from the macOS picker or direct path input.
- Supports the TUI-equivalent processing options: engine, language, transcribe/translate task, output format, keep audio, diarization, speakers, WhisperX model/device/compute type/batch size, and output directory.
- Starts transcription through the JSONL bridge worker.
- Displays readiness checks, job progress/completion events, and output file paths.
- Leaves the existing Python CLI/TUI entry points unchanged.

## Build, test, and release gate

From the repository root, run the release candidate gate:

```bash
scripts/build_macos_release.sh
```

The script runs Python/Flutter tests, analysis, format checks, `flutter build macos --release`, and creates `dist/macos/Audilog-macos-unsigned.zip`. The macOS app is unsandboxed so it can launch the repository-local Python worker and media tools. Developer ID signing and Apple notarization are credential-bound optional steps documented in `../../docs/release.md`.
