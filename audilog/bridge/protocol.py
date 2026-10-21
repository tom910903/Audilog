"""JSON Lines protocol helpers for the future Flutter <-> Python bridge."""
from __future__ import annotations

import json
from dataclasses import asdict, dataclass, is_dataclass
from pathlib import Path
from typing import Any

from audilog.pipeline.job_queue import JobEvent
from audilog.core.readiness import ReadinessCheck

PROTOCOL_VERSION = 1


class BridgeProtocolError(ValueError):
    """Raised when a bridge command cannot be decoded or validated."""


@dataclass(frozen=True)
class BridgeCommand:
    command: str
    payload: dict[str, Any]
    command_id: str | None = None


def _json_default(value: Any) -> Any:
    if isinstance(value, Path):
        return str(value)
    if is_dataclass(value):
        return asdict(value)
    raise TypeError(f"Object of type {type(value).__name__} is not JSON serializable")


def parse_command_line(line: str) -> BridgeCommand:
    try:
        raw = json.loads(line)
    except json.JSONDecodeError as exc:
        raise BridgeProtocolError(f"invalid JSON: {exc.msg}") from exc
    if not isinstance(raw, dict):
        raise BridgeProtocolError("command line must be a JSON object")
    command = raw.get("command")
    if not isinstance(command, str) or not command:
        raise BridgeProtocolError("command must be a non-empty string")
    payload = raw.get("payload", {})
    if not isinstance(payload, dict):
        raise BridgeProtocolError("payload must be an object")
    command_id = raw.get("id")
    if command_id is not None and not isinstance(command_id, str):
        raise BridgeProtocolError("id must be a string when provided")
    return BridgeCommand(command=command, payload=payload, command_id=command_id)


def encode_event(event: str, payload: dict[str, Any] | None = None, *, command_id: str | None = None) -> str:
    envelope = {
        "version": PROTOCOL_VERSION,
        "event": event,
        "payload": payload or {},
    }
    if command_id is not None:
        envelope["id"] = command_id
    return json.dumps(envelope, ensure_ascii=False, default=_json_default, sort_keys=True)


def readiness_payload(checks: list[ReadinessCheck]) -> dict[str, Any]:
    return {
        "ok": all(check.ok or check.severity == "optional" for check in checks),
        "checks": [asdict(check) for check in checks],
    }


def job_event_payload(event: JobEvent) -> dict[str, Any]:
    payload: dict[str, Any] = {
        "kind": event.kind,
        "index": event.index,
        "total": event.total,
        "message": event.message,
        "error": event.error,
    }
    if event.job is not None:
        payload["job"] = {
            "media_path": str(event.job.media_path),
            "root": str(event.job.root),
            "display_path": event.job.display_path,
        }
    if event.result is not None:
        payload["result"] = {
            "output_dir": str(event.result.output_dir),
            "files": [str(path) for path in event.result.files],
        }
    return payload
