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

## Current MVP behavior

- Checks Python worker readiness for `ffmpeg`, Whisper, WhisperX, and sherpa-related dependencies.
- Accepts media files from the macOS picker or direct path input.
- Starts transcription through the JSONL bridge worker.
- Displays readiness checks, job progress/completion events, and output file paths.
- Leaves the existing Python CLI/TUI entry points unchanged.

## Build and test

```bash
flutter analyze
flutter test
flutter build macos
```

The macOS build is currently intended for local/development use. Signing, notarization, and packaged distribution are separate release steps.
