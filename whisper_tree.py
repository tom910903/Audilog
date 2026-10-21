#!/usr/bin/env python3
"""Audilog launcher preserving CLI/TUI contracts with lazy UI imports."""
from __future__ import annotations

import argparse
import logging
from pathlib import Path

from audilog.core.app_config import Config, _env_choice, run, which_or_die
from audilog.pipeline.direct_media_runner import process_media_file_direct
from audilog.core.media_utils import MEDIA_EXTS, is_media

# 로깅 설정
logging.basicConfig(
    level=logging.INFO,
    format='%(asctime)s - %(levelname)s - %(message)s'
)
logger = logging.getLogger(__name__)


def launch_tui(cfg: Config) -> None:
    """Launch the Textual TUI lazily so direct CLI use has no TUI dependency."""
    from audilog.tui import WhisperTreeApp

    WhisperTreeApp(cfg).run()


def main() -> None:
    parser = argparse.ArgumentParser(
        description="NERDTree-like TUI or direct media processing: ffmpeg -> whisper/whisperx"
    )
    parser.add_argument("root", help="미디어 파일 또는 루트 폴더 경로")
    args = parser.parse_args()

    which_or_die("ffmpeg")
    engine = _env_choice("WHISPER_TREE_ENGINE", "whisper", {"whisper", "whisperx"})
    if engine == "whisper":
        which_or_die("whisper")

    input_path = Path(args.root).expanduser().resolve()
    if input_path.is_file():
        if not is_media(input_path):
            supported = ", ".join(sorted(MEDIA_EXTS))
            raise SystemExit(f"[ERROR] 지원하지 않는 파일 형식입니다: {input_path} (지원: {supported})")
        cfg = Config(root=input_path.parent)
        process_media_file_direct(input_path, cfg, run)
        return

    if not input_path.is_dir():
        raise SystemExit(f"[ERROR] 파일/폴더가 아니거나 존재하지 않습니다: {input_path}")

    cfg = Config(root=input_path)
    launch_tui(cfg)


if __name__ == "__main__":
    main()
