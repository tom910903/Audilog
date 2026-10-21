"""Path safety helpers shared by the TUI and processing pipeline."""
from __future__ import annotations

import re
from pathlib import Path


def safe_name(s: str) -> str:
    """Return a filesystem-safe single path component."""
    s = s.replace("..", "_")
    sanitized = re.sub(r"[^\w\-.]+", "_", s)
    sanitized = sanitized.lstrip(".")
    return sanitized or "unnamed"


def is_safe_path(base: Path, target: Path) -> bool:
    """Return True when target resolves inside base."""
    try:
        resolved_base = base.resolve()
        resolved_target = target.resolve()
        return resolved_target.is_relative_to(resolved_base)
    except (ValueError, OSError):
        return False
