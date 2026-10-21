"""Lazy sherpa-onnx speaker diarization wrapper.

The public parsing/validation helpers are dependency-free and unit-testable. The
actual sherpa_onnx import occurs only inside ``run_sherpa_diarization``.
"""
from __future__ import annotations

import os
import wave
from dataclasses import dataclass
from pathlib import Path
from typing import Any, Callable

from audilog.diarization.speaker_merge import SpeakerTurn

DEFAULT_CLUSTER_THRESHOLD = 0.5
EXPECTED_SAMPLE_RATE = 16000


class SherpaDiarizationError(RuntimeError):
    """Raised when sherpa-onnx diarization cannot be configured or executed."""


@dataclass(frozen=True)
class SpeakerHint:
    """Parsed v1 speaker hint.

    ``num_speakers`` is None for automatic threshold-based clustering.
    """

    num_speakers: int | None = None


@dataclass(frozen=True)
class SherpaDiarizationOptions:
    segmentation_model: Path
    embedding_model: Path
    speakers: str = ""
    cluster_threshold: float = DEFAULT_CLUSTER_THRESHOLD
    min_duration_on: float = 0.3
    min_duration_off: float = 0.5


def parse_speaker_hint(value: str | None) -> SpeakerHint:
    """Parse v1 speaker hint syntax.

    Supported:
    - empty/None/"auto": automatic threshold clustering
    - positive integer >= 1: fixed speaker count

    Explicitly unsupported in v1:
    - ranges such as "2-5"
    """
    raw = (value or "").strip().lower()
    if raw in {"", "auto", "automatic"}:
        return SpeakerHint(num_speakers=None)
    if "-" in raw:
        raise ValueError("speaker range hints such as '2-5' are not supported in v1; use auto or a fixed integer")
    if not raw.isdigit():
        raise ValueError("speaker hint must be empty/auto or a positive integer")
    count = int(raw)
    if count < 1:
        raise ValueError("speaker hint must be a positive integer")
    return SpeakerHint(num_speakers=count)


def options_from_env(prefix: str = "SHERPA_ONNX") -> SherpaDiarizationOptions:
    """Build options from documented environment variables."""
    segmentation = os.environ.get(f"{prefix}_SEGMENTATION_MODEL", "")
    embedding = os.environ.get(f"{prefix}_EMBEDDING_MODEL", "")
    speakers = os.environ.get(f"{prefix}_SPEAKERS", "")
    threshold_raw = os.environ.get(f"{prefix}_CLUSTER_THRESHOLD", str(DEFAULT_CLUSTER_THRESHOLD))
    try:
        threshold = float(threshold_raw)
    except ValueError as exc:
        raise ValueError(f"{prefix}_CLUSTER_THRESHOLD must be a float") from exc
    return SherpaDiarizationOptions(
        segmentation_model=Path(segmentation),
        embedding_model=Path(embedding),
        speakers=speakers,
        cluster_threshold=threshold,
    )


def validate_options(options: SherpaDiarizationOptions) -> SpeakerHint:
    """Validate model paths and speaker hint, returning parsed speaker hint."""
    if options.segmentation_model in {Path(""), Path(".")}:
        raise SherpaDiarizationError("SHERPA_ONNX_SEGMENTATION_MODEL is required for sherpa-onnx diarization")
    if options.embedding_model in {Path(""), Path(".")}:
        raise SherpaDiarizationError("SHERPA_ONNX_EMBEDDING_MODEL is required for sherpa-onnx diarization")
    if not options.segmentation_model.is_file():
        raise SherpaDiarizationError(f"sherpa-onnx segmentation model not found: {options.segmentation_model}")
    if not options.embedding_model.is_file():
        raise SherpaDiarizationError(f"sherpa-onnx embedding model not found: {options.embedding_model}")
    if options.cluster_threshold <= 0:
        raise SherpaDiarizationError("cluster_threshold must be positive")
    try:
        return parse_speaker_hint(options.speakers)
    except ValueError as exc:
        raise SherpaDiarizationError(str(exc)) from exc


def _read_wav_mono_16k(wav_path: Path) -> list[float]:
    """Read a 16-bit PCM mono 16k WAV as normalized floats.

    The TUI integration creates 16kHz mono WAV via ffmpeg. Keeping this reader
    small avoids adding soundfile/numpy to the base install just for tests.
    """
    with wave.open(str(wav_path), "rb") as wf:
        channels = wf.getnchannels()
        sample_rate = wf.getframerate()
        sample_width = wf.getsampwidth()
        if channels != 1 or sample_rate != EXPECTED_SAMPLE_RATE or sample_width != 2:
            raise SherpaDiarizationError(
                "sherpa-onnx input WAV must be 16kHz mono 16-bit PCM; use extract_wav() first"
            )
        frames = wf.readframes(wf.getnframes())
    # signed little-endian 16-bit PCM
    samples = []
    for i in range(0, len(frames), 2):
        value = int.from_bytes(frames[i : i + 2], byteorder="little", signed=True)
        samples.append(value / 32768.0)
    return samples


def _segment_to_turn(segment: Any) -> SpeakerTurn:
    start = getattr(segment, "start", None)
    end = getattr(segment, "end", None)
    speaker = getattr(segment, "speaker", None)
    if start is None and isinstance(segment, dict):
        start = segment.get("start")
        end = segment.get("end")
        speaker = segment.get("speaker")
    try:
        speaker_id = int(speaker)
        speaker_label = f"SPEAKER_{speaker_id:02d}"
    except (TypeError, ValueError):
        speaker_label = str(speaker or "UNKNOWN")
    return SpeakerTurn(start=float(start), end=float(end), speaker=speaker_label)


def run_sherpa_diarization(
    wav_path: str | Path,
    options: SherpaDiarizationOptions,
    *,
    progress_callback: Callable[[float], int | None] | None = None,
) -> list[SpeakerTurn]:
    """Run sherpa-onnx offline diarization and return normalized turns."""
    parsed_hint = validate_options(options)
    try:
        import sherpa_onnx  # type: ignore
    except ImportError as exc:
        raise SherpaDiarizationError(
            "sherpa-onnx is not installed; install optional diarization dependencies from requirements-whisperx-sherpa.txt"
        ) from exc

    wav = Path(wav_path)
    if not wav.is_file():
        raise SherpaDiarizationError(f"input WAV not found: {wav}")
    audio = _read_wav_mono_16k(wav)

    config = sherpa_onnx.OfflineSpeakerDiarizationConfig(
        segmentation=sherpa_onnx.OfflineSpeakerSegmentationModelConfig(
            pyannote=sherpa_onnx.OfflineSpeakerSegmentationPyannoteModelConfig(
                model=str(options.segmentation_model)
            ),
        ),
        embedding=sherpa_onnx.SpeakerEmbeddingExtractorConfig(model=str(options.embedding_model)),
        clustering=sherpa_onnx.FastClusteringConfig(
            num_clusters=parsed_hint.num_speakers or -1,
            threshold=options.cluster_threshold,
        ),
        min_duration_on=options.min_duration_on,
        min_duration_off=options.min_duration_off,
    )
    validate = getattr(config, "validate", None)
    if callable(validate):
        try:
            valid = validate()
        except Exception as exc:
            raise SherpaDiarizationError(f"invalid sherpa-onnx diarization configuration: {exc}") from exc
        if valid is False:
            raise SherpaDiarizationError("invalid sherpa-onnx diarization configuration")
    try:
        diarizer = sherpa_onnx.OfflineSpeakerDiarization(config)
        result = diarizer.process(audio, callback=progress_callback).sort_by_start_time()
    except SherpaDiarizationError:
        raise
    except Exception as exc:
        raise SherpaDiarizationError(f"sherpa-onnx diarization failed: {exc}") from exc
    return [_segment_to_turn(segment) for segment in result]
