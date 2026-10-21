"""Headless direct media-file processing entrypoint."""
from __future__ import annotations

from pathlib import Path
from typing import Any, Callable

from audilog.pipeline.processing_config_utils import processing_config_from_app_config
from audilog.pipeline.processing_pipeline import process_video

CommandRunner = Callable[[list[str]], str]


def process_media_file_direct(media_path: Path, cfg: Any, run_cmd: CommandRunner) -> None:
    """Process one media file outside the Textual TUI with Rich progress."""
    from rich.progress import BarColumn, Progress, TaskProgressColumn, TextColumn, TimeElapsedColumn

    pipeline_cfg = processing_config_from_app_config(cfg)
    with Progress(
        TextColumn("[progress.description]{task.description}"),
        BarColumn(),
        TaskProgressColumn(),
        TimeElapsedColumn(),
        transient=False,
    ) as progress:
        task_id = progress.add_task(f"처리 준비: {media_path.name}", total=4)

        def status(message: str) -> None:
            task = progress.tasks[task_id]
            completed = min(task.completed + 1, 3)
            progress.update(task_id, description=message, completed=completed)

        process_video(media_path, pipeline_cfg, status=status, run_cmd=run_cmd)
        progress.update(task_id, description="완료", completed=4)
