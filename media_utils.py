"""Media file detection utilities for Audilog."""
from __future__ import annotations

from pathlib import Path
from typing import Iterable

VIDEO_EXTS = {".mp4", ".mkv", ".mov", ".avi", ".wmv", ".flv", ".webm", ".m4v", ".mts", ".ts"}
AUDIO_EXTS = {".mp3", ".wav", ".m4a", ".aac", ".flac", ".ogg", ".opus", ".wma", ".aiff", ".aif", ".caf"}
MEDIA_EXTS = VIDEO_EXTS | AUDIO_EXTS


def is_media(path: Path) -> bool:
    return path.is_file() and path.suffix.lower() in MEDIA_EXTS


def is_video(path: Path) -> bool:
    return path.is_file() and path.suffix.lower() in VIDEO_EXTS


def expand_selection_to_media(selected_paths: Iterable[Path]) -> list[Path]:
    media: set[Path] = set()
    for path in selected_paths:
        if path.is_file() and is_media(path):
            media.add(path)
        elif path.is_dir():
            for candidate in path.rglob("*"):
                if is_media(candidate):
                    media.add(candidate)
    return sorted(media, key=lambda item: str(item).lower())


def expand_selection_to_videos(selected_paths: Iterable[Path]) -> list[Path]:
    """Backward-compatible video-only expansion for older callers."""
    return [path for path in expand_selection_to_media(selected_paths) if is_video(path)]
