"""Utilities for assigning speaker labels to WhisperX-style transcript results.

This module is intentionally dependency-free so speaker assignment behavior can be
unit-tested without WhisperX, sherpa-onnx, or ONNX models installed.
"""
from __future__ import annotations

from dataclasses import dataclass
from typing import Any, Mapping, Sequence

UNKNOWN_SPEAKER = "UNKNOWN"


@dataclass(frozen=True)
class SpeakerTurn:
    """A normalized diarization turn."""

    start: float
    end: float
    speaker: str

    @classmethod
    def from_mapping(cls, value: Mapping[str, Any]) -> "SpeakerTurn":
        return cls(
            start=float(value["start"]),
            end=float(value["end"]),
            speaker=str(value["speaker"]),
        )


def overlap_seconds(a_start: float, a_end: float, b_start: float, b_end: float) -> float:
    """Return the positive overlap duration between two half-open intervals."""
    start = max(float(a_start), float(b_start))
    end = min(float(a_end), float(b_end))
    return max(0.0, end - start)


def _normalize_turns(turns: Sequence[SpeakerTurn | Mapping[str, Any]]) -> list[SpeakerTurn]:
    normalized: list[SpeakerTurn] = []
    for turn in turns:
        if isinstance(turn, SpeakerTurn):
            normalized.append(turn)
        else:
            normalized.append(SpeakerTurn.from_mapping(turn))
    return normalized


def _best_speaker_for_interval(
    start: float | None,
    end: float | None,
    turns: Sequence[SpeakerTurn],
    *,
    default: str = UNKNOWN_SPEAKER,
) -> str:
    if start is None or end is None:
        return default
    try:
        interval_start = float(start)
        interval_end = float(end)
    except (TypeError, ValueError):
        return default
    if interval_end <= interval_start:
        return default

    best_speaker = default
    best_overlap = 0.0
    for turn in turns:
        overlap = overlap_seconds(interval_start, interval_end, turn.start, turn.end)
        # Strictly greater keeps ties deterministic: earlier turn wins.
        if overlap > best_overlap:
            best_overlap = overlap
            best_speaker = turn.speaker
    return best_speaker if best_overlap > 0 else default


def assign_speakers_to_words(
    result: Mapping[str, Any],
    turns: Sequence[SpeakerTurn | Mapping[str, Any]],
    *,
    unknown_speaker: str = UNKNOWN_SPEAKER,
) -> dict[str, Any]:
    """Return a copy of a WhisperX-style result with speaker labels on words.

    Each word gets the speaker turn with the largest timestamp overlap. Words
    without usable timestamps are assigned ``unknown_speaker`` and can later use
    segment-level fallback if needed by downstream code.
    """
    normalized_turns = _normalize_turns(turns)
    output = dict(result)
    output_segments: list[dict[str, Any]] = []

    for segment in result.get("segments", []) or []:
        segment_copy = dict(segment)
        word_copies: list[dict[str, Any]] = []
        for word in segment.get("words", []) or []:
            word_copy = dict(word)
            word_copy["speaker"] = _best_speaker_for_interval(
                word_copy.get("start"),
                word_copy.get("end"),
                normalized_turns,
                default=unknown_speaker,
            )
            word_copies.append(word_copy)
        if "words" in segment_copy or word_copies:
            segment_copy["words"] = word_copies
        output_segments.append(segment_copy)

    output["segments"] = output_segments
    return output


def assign_speakers_to_segments(
    result: Mapping[str, Any],
    turns: Sequence[SpeakerTurn | Mapping[str, Any]] | None = None,
    *,
    unknown_speaker: str = UNKNOWN_SPEAKER,
) -> dict[str, Any]:
    """Return a copy of a result with speaker labels on transcript segments.

    Segment labels are selected by total word duration per speaker when word
    speakers are available. If no labeled/timestamped words exist, segment-level
    timestamp overlap with ``turns`` is used as fallback.
    """
    normalized_turns = _normalize_turns(turns or [])
    output = dict(result)
    output_segments: list[dict[str, Any]] = []

    for segment in result.get("segments", []) or []:
        segment_copy = dict(segment)
        durations: dict[str, float] = {}
        counts: dict[str, int] = {}
        for word in segment.get("words", []) or []:
            speaker = str(word.get("speaker") or unknown_speaker)
            if speaker == unknown_speaker:
                continue
            try:
                duration = max(0.0, float(word.get("end")) - float(word.get("start")))
            except (TypeError, ValueError):
                duration = 0.0
            durations[speaker] = durations.get(speaker, 0.0) + duration
            counts[speaker] = counts.get(speaker, 0) + 1

        if durations:
            # Deterministic tie-break: duration desc, count desc, speaker asc.
            speaker = sorted(durations, key=lambda s: (-durations[s], -counts[s], s))[0]
        else:
            speaker = _best_speaker_for_interval(
                segment_copy.get("start"),
                segment_copy.get("end"),
                normalized_turns,
                default=unknown_speaker,
            )
        segment_copy["speaker"] = speaker
        output_segments.append(segment_copy)

    output["segments"] = output_segments
    return output


def assign_speakers(
    result: Mapping[str, Any],
    turns: Sequence[SpeakerTurn | Mapping[str, Any]],
    *,
    unknown_speaker: str = UNKNOWN_SPEAKER,
) -> dict[str, Any]:
    """Assign speaker labels to words, then derive segment labels."""
    with_words = assign_speakers_to_words(result, turns, unknown_speaker=unknown_speaker)
    return assign_speakers_to_segments(with_words, turns, unknown_speaker=unknown_speaker)
