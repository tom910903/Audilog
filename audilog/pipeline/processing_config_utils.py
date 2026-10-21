"""Shared conversion helpers for app-level processing configuration."""
from __future__ import annotations

from typing import Any

from audilog.pipeline.processing_pipeline import ProcessingConfig


def processing_config_from_app_config(cfg: Any) -> ProcessingConfig:
    return ProcessingConfig(
        root=cfg.root,
        out_dir=cfg.out_dir,
        language=cfg.language,
        task=cfg.task,
        output_format=cfg.output_format,
        keep_audio=cfg.keep_mp3,
        engine=cfg.engine,
        diarize=cfg.diarize,
        speakers=cfg.speakers,
        whisperx_model=cfg.whisperx_model,
        whisperx_device=cfg.whisperx_device,
        whisperx_compute_type=cfg.whisperx_compute_type,
        whisperx_batch_size=cfg.whisperx_batch_size,
    )
