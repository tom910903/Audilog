"""Engine orchestration for Whisper Tree processing.

The TUI owns selection and rendering; this module owns per-file backend routing.
"""
from __future__ import annotations

from dataclasses import dataclass, replace
import importlib.util
import sys
from pathlib import Path
from typing import Callable

from audilog.core.path_utils import is_safe_path, safe_name

LANGUAGE_CODES = {
    "Korean": "ko", "English": "en", "Japanese": "ja", "Chinese": "zh",
    "Spanish": "es", "French": "fr", "German": "de", "Italian": "it",
    "Portuguese": "pt", "Russian": "ru", "Arabic": "ar", "Hindi": "hi",
}

StatusCallback = Callable[[str], None]
CommandRunner = Callable[[list[str]], str]


@dataclass(frozen=True)
class ProcessingConfig:
    root: Path
    out_dir: Path
    language: str = "Korean"
    task: str = "transcribe"
    output_format: str = "txt"
    keep_audio: bool = False
    engine: str = "whisper"
    diarize: bool = False
    speakers: str = ""
    whisperx_model: str = "large-v2"
    whisperx_device: str = "auto"
    whisperx_compute_type: str = "auto"
    whisperx_batch_size: int | None = None


@dataclass(frozen=True)
class ProcessingResult:
    output_dir: Path
    files: tuple[Path, ...]


class ProcessingPipelineError(RuntimeError):
    """Raised for user-facing processing pipeline failures."""


def extract_mp3(video: Path, mp3_path: Path, run_cmd: CommandRunner) -> None:
    run_cmd(["ffmpeg", "-y", "-i", str(video), "-vn", "-q:a", "2", str(mp3_path)])


def extract_wav(video: Path, wav_path: Path, run_cmd: CommandRunner) -> None:
    run_cmd([
        "ffmpeg", "-y", "-i", str(video),
        "-vn", "-ac", "1", "-ar", "16000", "-sample_fmt", "s16",
        str(wav_path),
    ])


def whisper_command_prefix() -> list[str]:
    """Return the most reliable Whisper command for the current Python runtime."""
    if importlib.util.find_spec("whisper") is not None:
        return [sys.executable, "-m", "whisper"]
    return ["whisper"]


def whisper_transcribe(mp3_path: Path, out_dir: Path, language: str, task: str, output_format: str, run_cmd: CommandRunner) -> None:
    run_cmd([
        *whisper_command_prefix(), str(mp3_path),
        "--language", language,
        "--task", task,
        "--output_format", output_format,
        "--output_dir", str(out_dir),
    ])


def _resolved_video_inside_root(video: Path, root: Path) -> Path:
    if not is_safe_path(root, video):
        raise ProcessingPipelineError("보안: 경로 검증 실패")
    resolved = video.resolve()
    if not is_safe_path(root, resolved):
        raise ProcessingPipelineError("보안: 경로 검증 실패")
    return resolved


def _per_file_dir(video: Path, root: Path, out_root: Path) -> Path:
    rel_parent = video.parent.relative_to(root.resolve())
    return out_root / rel_parent / safe_name(video.stem)


def process_video(
    video: Path,
    cfg: ProcessingConfig,
    *,
    status: StatusCallback = lambda _message: None,
    run_cmd: CommandRunner,
) -> ProcessingResult:
    """Process one video according to the selected engine."""
    resolved_video = _resolved_video_inside_root(video, cfg.root)
    out_root = cfg.out_dir
    out_root.mkdir(parents=True, exist_ok=True)
    per_file_dir = _per_file_dir(resolved_video, cfg.root, out_root)
    per_file_dir.mkdir(parents=True, exist_ok=True)
    stem = safe_name(resolved_video.stem)
    created: list[Path] = []

    if cfg.engine == "whisper":
        mp3_path = per_file_dir / f"{stem}.mp3"
        status("오디오 추출 중...")
        extract_mp3(resolved_video, mp3_path, run_cmd)
        status("Whisper 전사 중...")
        whisper_transcribe(mp3_path, per_file_dir, cfg.language, cfg.task, cfg.output_format, run_cmd)
        if cfg.keep_audio:
            created.append(mp3_path)
        else:
            mp3_path.unlink(missing_ok=True)
        return ProcessingResult(output_dir=per_file_dir, files=tuple(created))

    if cfg.engine != "whisperx":
        raise ProcessingPipelineError(f"지원하지 않는 엔진: {cfg.engine}")

    from audilog.diarization.sherpa_diarizer import options_from_env, run_sherpa_diarization
    from audilog.diarization.speaker_merge import assign_speakers
    from audilog.diarization.speaker_writers import write_speaker_json, write_speaker_txt, write_whisperx_json
    from audilog.diarization.whisperx_runner import WhisperXOptions, run_whisperx_transcribe_align, validate_whisperx_task

    validate_whisperx_task(cfg.task)
    wav_path = per_file_dir / f"{stem}.wav"
    try:
        status("WAV 추출 중...")
        extract_wav(resolved_video, wav_path, run_cmd)

        options = WhisperXOptions(
            model_name=cfg.whisperx_model,
            language=LANGUAGE_CODES.get(cfg.language),
            task=cfg.task,
            device=cfg.whisperx_device,
            compute_type=cfg.whisperx_compute_type,
            batch_size=cfg.whisperx_batch_size,
        )
        status("WhisperX 전사/정렬 중...")
        result = run_whisperx_transcribe_align(wav_path, options)
        created.append(write_whisperx_json(result, per_file_dir / f"{stem}.whisperx.json"))

        if cfg.diarize:
            status("sherpa-onnx 화자 구분 중...")
            sherpa_options = replace(options_from_env(), speakers=cfg.speakers)
            turns = run_sherpa_diarization(wav_path, sherpa_options)
            status("화자 라벨 병합 중...")
            result = assign_speakers(result, turns)
            created.append(write_speaker_json(result, per_file_dir / f"{stem}.speaker.json"))
            created.append(write_speaker_txt(result, per_file_dir / f"{stem}.speaker.txt"))

        if cfg.keep_audio:
            created.append(wav_path)
        return ProcessingResult(output_dir=per_file_dir, files=tuple(created))
    finally:
        if not cfg.keep_audio:
            wav_path.unlink(missing_ok=True)
