"""Application-level configuration and command helpers for Audilog surfaces."""
from __future__ import annotations

import importlib.util
import os
import shutil
import subprocess
from dataclasses import dataclass
from pathlib import Path
from typing import Optional

# Whisper option constants shared by TUI/CLI/GUI adapters.
LANGUAGES = [
    ("Korean", "Korean"), ("English", "English"), ("Japanese", "Japanese"),
    ("Chinese", "Chinese"), ("Spanish", "Spanish"), ("French", "French"),
    ("German", "German"), ("Italian", "Italian"), ("Portuguese", "Portuguese"),
    ("Russian", "Russian"), ("Arabic", "Arabic"), ("Hindi", "Hindi"),
]

TASKS = [("transcribe", "transcribe"), ("translate", "translate")]

ENGINES = [("whisper", "whisper"), ("whisperx", "whisperx")]

FORMATS = [
    ("txt", "txt"), ("srt", "srt"), ("vtt", "vtt"),
    ("tsv", "tsv"), ("json", "json"), ("all", "all"),
]


def which_or_die(bin_name: str) -> None:
    if shutil.which(bin_name) is not None:
        return
    if bin_name == "whisper" and importlib.util.find_spec("whisper") is not None:
        return
    raise SystemExit(f"[ERROR] '{bin_name}' 가 PATH에 없습니다. 설치/경로를 확인하세요.")


def run(cmd: list[str]) -> str:
    """Run an external command while keeping failure details safe for UI surfaces."""
    p = subprocess.run(cmd, stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True)
    if p.returncode != 0:
        # 보안: 전체 명령어 대신 실행 파일명만 표시
        raise RuntimeError(
            f"'{cmd[0]}' 실행 실패 (exit code: {p.returncode})"
        )
    return p.stdout


def env_int(name: str) -> Optional[int]:
    value = os.environ.get(name, "").strip()
    if not value:
        return None
    try:
        parsed = int(value)
    except ValueError as exc:
        raise SystemExit(f"[ERROR] {name} must be an integer") from exc
    if parsed <= 0:
        raise SystemExit(f"[ERROR] {name} must be a positive integer")
    return parsed


def env_choice(name: str, default: str, allowed: set[str]) -> str:
    value = os.environ.get(name, default).strip() or default
    if value not in allowed:
        raise SystemExit(f"[ERROR] {name} must be one of: {', '.join(sorted(allowed))}")
    return value


def env_path(name: str, default: Path) -> Path:
    value = os.environ.get(name, "").strip()
    if not value:
        return default
    return Path(value).expanduser().resolve()


def env_bool(name: str, default: bool = False) -> bool:
    value = os.environ.get(name, "").strip().lower()
    if not value:
        return default
    if value in {"1", "true", "yes", "on"}:
        return True
    if value in {"0", "false", "no", "off"}:
        return False
    raise SystemExit(f"[ERROR] {name} must be one of: 1/0, true/false, yes/no, on/off")


@dataclass
class Config:
    root: Path
    out_dir: Path = env_path("WHISPER_TREE_OUT_DIR", Path("out").resolve())
    language: str = "Korean"
    task: str = "transcribe"
    output_format: str = "txt"
    keep_mp3: bool = False
    engine: str = env_choice("WHISPER_TREE_ENGINE", "whisper", {"whisper", "whisperx"})
    diarize: bool = env_bool("WHISPER_TREE_DIARIZE", False)
    speakers: str = os.environ.get("WHISPER_TREE_SPEAKERS", "")
    whisperx_model: str = os.environ.get("WHISPERX_MODEL", "large-v2")
    whisperx_device: str = os.environ.get("WHISPERX_DEVICE", "auto")
    whisperx_compute_type: str = os.environ.get("WHISPERX_COMPUTE_TYPE", "auto")
    whisperx_batch_size: Optional[int] = env_int("WHISPERX_BATCH_SIZE")

# Backward-compatible aliases for older imports/tests.
_env_int = env_int
_env_choice = env_choice
_env_path = env_path
_env_bool = env_bool
