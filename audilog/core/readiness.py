"""Dependency and model readiness checks for user-facing Audilog surfaces."""
from __future__ import annotations

import importlib.util
import shutil
from dataclasses import dataclass
from typing import Callable, Literal

ReadinessSeverity = Literal["required", "optional"]


@dataclass(frozen=True)
class ReadinessCheck:
    key: str
    label: str
    ok: bool
    severity: ReadinessSeverity
    message: str
    hint: str = ""


Which = Callable[[str], str | None]
ModuleExists = Callable[[str], bool]


def default_module_exists(module_name: str) -> bool:
    return importlib.util.find_spec(module_name) is not None


def check_readiness(
    *,
    engine: str,
    diarize: bool = False,
    which: Which = shutil.which,
    module_exists: ModuleExists = default_module_exists,
) -> list[ReadinessCheck]:
    """Return structured readiness checks for the selected engine/settings."""
    checks: list[ReadinessCheck] = []

    ffmpeg_path = which("ffmpeg")
    checks.append(ReadinessCheck(
        key="ffmpeg",
        label="ffmpeg",
        ok=ffmpeg_path is not None,
        severity="required",
        message="ffmpeg 사용 가능" if ffmpeg_path else "ffmpeg가 PATH에 없습니다.",
        hint="Homebrew 등으로 ffmpeg를 설치하고 PATH를 확인하세요." if not ffmpeg_path else "",
    ))

    if engine == "whisper":
        whisper_path = which("whisper")
        has_whisper_module = module_exists("whisper")
        checks.append(ReadinessCheck(
            key="whisper",
            label="Whisper",
            ok=whisper_path is not None or has_whisper_module,
            severity="required",
            message=(
                "Whisper 사용 가능"
                if whisper_path is not None or has_whisper_module
                else "whisper 명령 또는 Python 모듈이 없습니다."
            ),
            hint="기본 requirements 설치 또는 openai-whisper 설치 상태를 확인하세요."
            if whisper_path is None and not has_whisper_module
            else "",
        ))
    elif engine == "whisperx":
        has_whisperx = module_exists("whisperx")
        checks.append(ReadinessCheck(
            key="whisperx",
            label="WhisperX",
            ok=has_whisperx,
            severity="required",
            message="WhisperX Python 모듈 사용 가능" if has_whisperx else "WhisperX Python 모듈이 없습니다.",
            hint="requirements-whisperx-sherpa.txt 설치 상태와 Python 버전을 확인하세요." if not has_whisperx else "",
        ))
    else:
        checks.append(ReadinessCheck(
            key="engine",
            label="Engine",
            ok=False,
            severity="required",
            message=f"지원하지 않는 엔진: {engine}",
            hint="engine은 whisper 또는 whisperx여야 합니다.",
        ))

    if diarize:
        has_sherpa = module_exists("sherpa_onnx")
        checks.append(ReadinessCheck(
            key="sherpa_onnx",
            label="sherpa-onnx",
            ok=has_sherpa,
            severity="required",
            message="sherpa-onnx 사용 가능" if has_sherpa else "sherpa-onnx Python 모듈이 없습니다.",
            hint="requirements-whisperx-sherpa.txt 설치 상태를 확인하세요." if not has_sherpa else "",
        ))

        try:
            from audilog.diarization.sherpa_diarizer import options_from_env, validate_options

            validate_options(options_from_env())
        except Exception as exc:  # noqa: BLE001 - readiness should report configuration failures.
            checks.append(ReadinessCheck(
                key="sherpa_models",
                label="sherpa models",
                ok=False,
                severity="required",
                message=str(exc),
                hint="SHERPA_ONNX_SEGMENTATION_MODEL 및 SHERPA_ONNX_EMBEDDING_MODEL 경로를 확인하세요.",
            ))
        else:
            checks.append(ReadinessCheck(
                key="sherpa_models",
                label="sherpa models",
                ok=True,
                severity="required",
                message="sherpa 모델 경로 사용 가능",
            ))

    return checks


def readiness_ok(checks: list[ReadinessCheck]) -> bool:
    return all(check.ok or check.severity == "optional" for check in checks)
