#!/usr/bin/env python3
"""JSONL worker process used by the future Flutter Audilog app."""
from __future__ import annotations

import contextlib
import os
import sys
from pathlib import Path
from typing import TextIO

from audilog.core.app_config import run
from audilog.bridge.protocol import BridgeCommand, BridgeProtocolError, encode_event, job_event_payload, parse_command_line, readiness_payload
from audilog.pipeline.job_queue import Job, process_job_queue
from audilog.pipeline.processing_pipeline import ProcessingConfig
from audilog.core.readiness import check_readiness


def _bool_payload(payload: dict, key: str, default: bool = False) -> bool:
    value = payload.get(key, default)
    return bool(value)


def _default_output_root() -> Path:
    home = Path(os.environ.get("HOME") or str(Path.home())).expanduser()
    return home / "Documents" / "Audilog"


def _resolve_output_dir(raw_value: object) -> Path:
    raw = str(raw_value or "out").strip() or "out"
    path = Path(raw).expanduser()
    if path.is_absolute():
        return path.resolve()
    return (_default_output_root() / path).resolve()


def _processing_config_from_payload(payload: dict) -> ProcessingConfig:
    root = Path(payload.get("root") or ".").expanduser().resolve()
    out_dir = _resolve_output_dir(payload.get("out_dir"))
    return ProcessingConfig(
        root=root,
        out_dir=out_dir,
        language=str(payload.get("language") or "Korean"),
        task=str(payload.get("task") or "transcribe"),
        output_format=str(payload.get("output_format") or "txt"),
        keep_audio=_bool_payload(payload, "keep_audio", False),
        engine=str(payload.get("engine") or "whisper"),
        diarize=_bool_payload(payload, "diarize", False),
        speakers=str(payload.get("speakers") or ""),
        whisperx_model=str(payload.get("whisperx_model") or "large-v2"),
        whisperx_device=str(payload.get("whisperx_device") or "auto"),
        whisperx_compute_type=str(payload.get("whisperx_compute_type") or "auto"),
        whisperx_batch_size=payload.get("whisperx_batch_size"),
    )


def handle_command(command: BridgeCommand, output: TextIO) -> None:
    def emit(event: str, payload: dict | None = None) -> None:
        output.write(encode_event(event, payload, command_id=command.command_id) + "\n")
        output.flush()

    if command.command == "readiness.check":
        engine = str(command.payload.get("engine") or "whisper")
        diarize = _bool_payload(command.payload, "diarize", False)
        emit("readiness.result", readiness_payload(check_readiness(engine=engine, diarize=diarize)))
        return

    if command.command == "job.start":
        media_paths = command.payload.get("media_paths")
        if not isinstance(media_paths, list) or not media_paths:
            raise BridgeProtocolError("job.start payload.media_paths must be a non-empty list")
        cfg = _processing_config_from_payload(command.payload)
        root_value = command.payload.get("root")
        root = Path(root_value).expanduser().resolve() if root_value else None
        jobs = [Job.from_media_path(Path(str(path)), root=root) for path in media_paths]
        with contextlib.redirect_stdout(sys.stderr):
            process_job_queue(
                jobs,
                cfg,
                run_cmd=run,
                on_event=lambda event: emit(f"job.{event.kind}", job_event_payload(event)),
            )
        return

    if command.command == "shutdown":
        emit("shutdown.ok")
        raise EOFError

    raise BridgeProtocolError(f"unknown command: {command.command}")


def run_worker(input_stream: TextIO = sys.stdin, output_stream: TextIO = sys.stdout) -> int:
    for line in input_stream:
        if not line.strip():
            continue
        try:
            command = parse_command_line(line)
            handle_command(command, output_stream)
        except EOFError:
            return 0
        except Exception as exc:  # noqa: BLE001 - bridge boundary must report structured fatal errors.
            output_stream.write(encode_event("fatal", {"error": str(exc)}) + "\n")
            output_stream.flush()
    return 0


if __name__ == "__main__":
    raise SystemExit(run_worker())
