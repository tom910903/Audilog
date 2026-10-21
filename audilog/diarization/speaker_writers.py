"""Output writers for speaker-labeled WhisperX-style results."""
from __future__ import annotations

import json
from pathlib import Path
from typing import Any, Mapping

UNKNOWN_SPEAKER = "UNKNOWN"


def format_timestamp(seconds: float | int | None) -> str:
    """Format seconds as HH:MM:SS.mmm."""
    if seconds is None:
        seconds = 0.0
    total_ms = max(0, int(round(float(seconds) * 1000)))
    ms = total_ms % 1000
    total_seconds = total_ms // 1000
    s = total_seconds % 60
    total_minutes = total_seconds // 60
    m = total_minutes % 60
    h = total_minutes // 60
    return f"{h:02d}:{m:02d}:{s:02d}.{ms:03d}"


def write_speaker_json(result: Mapping[str, Any], path: str | Path) -> Path:
    """Write a speaker-labeled result as UTF-8 pretty JSON."""
    out_path = Path(path)
    out_path.parent.mkdir(parents=True, exist_ok=True)
    out_path.write_text(json.dumps(result, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    return out_path


def write_whisperx_json(result: Mapping[str, Any], path: str | Path) -> Path:
    """Alias for writing the normalized WhisperX result JSON."""
    return write_speaker_json(result, path)


def write_speaker_txt(
    result: Mapping[str, Any],
    path: str | Path,
    *,
    unknown_speaker: str = UNKNOWN_SPEAKER,
    skip_empty: bool = True,
) -> Path:
    """Write one speaker-prefixed transcript line per segment."""
    lines: list[str] = []
    for segment in result.get("segments", []) or []:
        text = str(segment.get("text") or "").strip()
        if skip_empty and not text:
            continue
        speaker = str(segment.get("speaker") or unknown_speaker)
        start = format_timestamp(segment.get("start"))
        end = format_timestamp(segment.get("end"))
        lines.append(f"[{start} --> {end}] {speaker}: {text}")

    out_path = Path(path)
    out_path.parent.mkdir(parents=True, exist_ok=True)
    out_path.write_text("\n".join(lines) + ("\n" if lines else ""), encoding="utf-8")
    return out_path
