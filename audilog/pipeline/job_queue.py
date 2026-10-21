"""UI-free job queue events shared by TUI, CLI workers, and future Flutter bridge."""
from __future__ import annotations

from dataclasses import dataclass, replace
from pathlib import Path
from typing import Callable, Literal

from audilog.pipeline.processing_pipeline import CommandRunner, ProcessingConfig, ProcessingResult, process_video

JobEventKind = Literal["queued", "started", "status", "completed", "failed", "cancelled"]
EventSink = Callable[["JobEvent"], None]
CancelCheck = Callable[[], bool]


@dataclass(frozen=True)
class Job:
    media_path: Path
    root: Path
    display_path: str

    @classmethod
    def from_media_path(cls, media_path: Path, *, root: Path | None = None) -> "Job":
        resolved_media = media_path.expanduser().resolve()
        resolved_root = (root or resolved_media.parent).expanduser().resolve()
        try:
            display_path = str(resolved_media.relative_to(resolved_root))
        except ValueError:
            display_path = resolved_media.name
        return cls(media_path=resolved_media, root=resolved_root, display_path=display_path)


@dataclass(frozen=True)
class JobEvent:
    kind: JobEventKind
    job: Job | None = None
    index: int = 0
    total: int = 0
    message: str = ""
    result: ProcessingResult | None = None
    error: str = ""


def process_job_queue(
    jobs: list[Job],
    cfg: ProcessingConfig,
    *,
    run_cmd: CommandRunner,
    on_event: EventSink,
    should_cancel: CancelCheck = lambda: False,
) -> None:
    """Process jobs sequentially and emit typed events.

    Cancellation is cooperative between files for now. A running Whisper/WhisperX
    process is not interrupted until lower-level cancellation support exists.
    """
    total = len(jobs)
    for index, job in enumerate(jobs, 1):
        on_event(JobEvent("queued", job=job, index=index, total=total, message="대기 중"))

    for index, job in enumerate(jobs, 1):
        if should_cancel():
            on_event(JobEvent("cancelled", job=job, index=index, total=total, message="취소됨"))
            return

        on_event(JobEvent("started", job=job, index=index, total=total, message="처리 시작"))
        job_cfg = replace(cfg, root=job.root)

        def status(message: str) -> None:
            on_event(JobEvent("status", job=job, index=index, total=total, message=message))

        try:
            result = process_video(job.media_path, job_cfg, status=status, run_cmd=run_cmd)
        except Exception as exc:  # noqa: BLE001 - boundary emits user-facing failure event and continues batch.
            on_event(JobEvent("failed", job=job, index=index, total=total, error=str(exc)))
            continue

        on_event(JobEvent("completed", job=job, index=index, total=total, message="완료", result=result))
