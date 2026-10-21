"""Lazy WhisperX transcription/alignment wrapper.

This module keeps WhisperX and torch imports out of module import time so the
base app and unit tests can run without optional heavy dependencies installed.
"""
from __future__ import annotations

import gc
import logging
import threading
import warnings
from dataclasses import dataclass
from pathlib import Path
from typing import Any


def _quiet_known_ml_startup_noise() -> None:
    """Hide known non-fatal startup noise from optional ML dependencies.

    pyannote imports torchcodec opportunistically. On Homebrew systems with a
    newer FFmpeg than torchcodec's bundled dylibs expect, pyannote prints a very
    large warning even though Whisper Tree pre-decodes media with ffmpeg and the
    WhisperX path can continue normally. Keep real warnings/errors visible while
    suppressing that specific noisy startup diagnostic and Lightning's checkpoint
    auto-upgrade INFO line.
    """
    warnings.filterwarnings(
        "ignore",
        message=r"(?s).*torchcodec is not installed correctly.*",
        category=UserWarning,
    )
    for logger_name in (
        "lightning",
        "lightning.pytorch",
        "lightning.pytorch.utilities.migration.utils",
        "pytorch_lightning",
        "pytorch_lightning.utilities.migration.utils",
    ):
        logging.getLogger(logger_name).setLevel(logging.WARNING)


def _force_tqdm_thread_lock() -> None:
    """Avoid tqdm multiprocessing locks inside Textual worker threads.

    Some ML libraries imported by WhisperX use tqdm. tqdm's default global lock can
    be a multiprocessing RLock, which may fail under Textual's redirected stdio on
    macOS/Python 3.13 with ``bad value(s) in fds_to_keep``. A threading lock is
    sufficient here because Whisper Tree runs the WhisperX path in a background
    thread, not in multiple Python processes.
    """
    try:
        from tqdm import tqdm  # type: ignore
    except ImportError:
        return
    set_lock = getattr(tqdm, "set_lock", None)
    if callable(set_lock):
        set_lock(threading.RLock())


class WhisperXRunnerError(RuntimeError):
    """Raised when WhisperX cannot be configured or executed."""


@dataclass(frozen=True)
class WhisperXOptions:
    model_name: str = "large-v2"
    language: str | None = None
    task: str = "transcribe"
    device: str = "auto"
    compute_type: str = "auto"
    batch_size: int | None = None


@dataclass(frozen=True)
class WhisperXRuntime:
    device: str
    compute_type: str
    batch_size: int


def validate_whisperx_task(task: str) -> None:
    """Validate v1 task support for the WhisperX engine."""
    if task == "translate":
        raise WhisperXRunnerError(
            "Engine=whisperx supports transcribe only in v1; use Engine=whisper for translate"
        )
    if task != "transcribe":
        raise WhisperXRunnerError(f"unsupported WhisperX task: {task}")


def _import_whisperx() -> Any:
    try:
        import whisperx  # type: ignore
    except ImportError as exc:
        raise WhisperXRunnerError(
            "whisperx is not installed; install optional diarization dependencies from requirements-whisperx-sherpa.txt"
        ) from exc
    return whisperx


def _import_torch() -> Any | None:
    try:
        import torch  # type: ignore
    except ImportError:
        return None
    return torch


def resolve_runtime(options: WhisperXOptions, torch_module: Any | None = None) -> WhisperXRuntime:
    """Resolve device, compute type, and batch size deterministically."""
    torch = torch_module if torch_module is not None else _import_torch()

    if options.device == "auto":
        cuda_available = bool(torch and getattr(getattr(torch, "cuda", None), "is_available", lambda: False)())
        device = "cuda" if cuda_available else "cpu"
    else:
        device = options.device

    if options.compute_type == "auto":
        compute_type = "float16" if device == "cuda" else "int8"
    else:
        compute_type = options.compute_type

    if options.batch_size is None:
        batch_size = 16 if device == "cuda" else 4
    else:
        batch_size = int(options.batch_size)
    if batch_size < 1:
        raise WhisperXRunnerError("batch_size must be positive")

    return WhisperXRuntime(device=device, compute_type=compute_type, batch_size=batch_size)


def normalize_result(result: dict[str, Any]) -> dict[str, Any]:
    """Return a writer-friendly WhisperX result shape."""
    normalized = dict(result)
    normalized.setdefault("language", result.get("language"))
    segments = []
    for segment in result.get("segments", []) or []:
        segment_copy = dict(segment)
        if "words" in segment_copy and segment_copy["words"] is not None:
            segment_copy["words"] = [dict(word) for word in segment_copy.get("words", [])]
        segments.append(segment_copy)
    normalized["segments"] = segments
    return normalized


def _cleanup_cuda(torch_module: Any | None) -> None:
    gc.collect()
    cuda = getattr(torch_module, "cuda", None) if torch_module is not None else None
    empty_cache = getattr(cuda, "empty_cache", None)
    if callable(empty_cache):
        empty_cache()


def run_whisperx_transcribe_align(audio_path: str | Path, options: WhisperXOptions) -> dict[str, Any]:
    """Run WhisperX transcribe + alignment and return normalized result."""
    validate_whisperx_task(options.task)
    path = Path(audio_path)
    if not path.is_file():
        raise WhisperXRunnerError(f"audio file not found: {path}")

    _quiet_known_ml_startup_noise()
    _force_tqdm_thread_lock()
    whisperx = _import_whisperx()
    torch = _import_torch()
    runtime = resolve_runtime(options, torch)

    audio = whisperx.load_audio(str(path))
    model = whisperx.load_model(
        options.model_name,
        runtime.device,
        compute_type=runtime.compute_type,
        language=options.language,
    )
    try:
        result = model.transcribe(audio, batch_size=runtime.batch_size)
    finally:
        del model
        _cleanup_cuda(torch)

    language = result.get("language") or options.language
    if not language:
        raise WhisperXRunnerError("WhisperX did not return a language code; cannot load alignment model")

    model_a, metadata = whisperx.load_align_model(language_code=language, device=runtime.device)
    try:
        aligned = whisperx.align(
            result.get("segments", []),
            model_a,
            metadata,
            audio,
            runtime.device,
            return_char_alignments=False,
        )
    finally:
        del model_a
        _cleanup_cuda(torch)

    aligned.setdefault("language", language)
    return normalize_result(aligned)
