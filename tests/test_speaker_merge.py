import unittest

from audilog.diarization.speaker_merge import (
    SpeakerTurn,
    assign_speakers,
    assign_speakers_to_segments,
    assign_speakers_to_words,
    overlap_seconds,
)


class SpeakerMergeTests(unittest.TestCase):
    def test_overlap_seconds(self):
        self.assertEqual(overlap_seconds(0, 2, 1, 3), 1)
        self.assertEqual(overlap_seconds(0, 1, 1, 2), 0)
        self.assertEqual(overlap_seconds(0, 5, 1, 2), 1)

    def test_assign_speaker_to_word_by_largest_overlap(self):
        result = {"segments": [{"words": [{"word": "hello", "start": 1.0, "end": 3.0}]}]}
        turns = [SpeakerTurn(0, 1.5, "SPEAKER_00"), SpeakerTurn(1.5, 3.0, "SPEAKER_01")]
        labeled = assign_speakers_to_words(result, turns)
        self.assertEqual(labeled["segments"][0]["words"][0]["speaker"], "SPEAKER_01")

    def test_assign_word_no_overlap_unknown(self):
        result = {"segments": [{"words": [{"word": "hello", "start": 5.0, "end": 6.0}]}]}
        turns = [SpeakerTurn(0, 1, "SPEAKER_00")]
        labeled = assign_speakers_to_words(result, turns)
        self.assertEqual(labeled["segments"][0]["words"][0]["speaker"], "UNKNOWN")

    def test_assign_segment_speaker_by_dominant_word_duration(self):
        result = {
            "segments": [
                {
                    "start": 0,
                    "end": 3,
                    "words": [
                        {"word": "a", "start": 0, "end": 0.5, "speaker": "SPEAKER_00"},
                        {"word": "b", "start": 0.5, "end": 2.0, "speaker": "SPEAKER_01"},
                    ],
                }
            ]
        }
        labeled = assign_speakers_to_segments(result)
        self.assertEqual(labeled["segments"][0]["speaker"], "SPEAKER_01")

    def test_segment_fallback_uses_segment_overlap_when_words_missing(self):
        result = {"segments": [{"start": 10, "end": 12, "text": "fallback"}]}
        turns = [{"start": 9, "end": 13, "speaker": "SPEAKER_02"}]
        labeled = assign_speakers_to_segments(result, turns)
        self.assertEqual(labeled["segments"][0]["speaker"], "SPEAKER_02")

    def test_assign_speakers_words_then_segments(self):
        result = {
            "segments": [
                {
                    "start": 0,
                    "end": 2,
                    "text": "hi there",
                    "words": [
                        {"word": "hi", "start": 0, "end": 0.8},
                        {"word": "there", "start": 0.8, "end": 2.0},
                    ],
                }
            ]
        }
        turns = [SpeakerTurn(0, 2, "SPEAKER_00")]
        labeled = assign_speakers(result, turns)
        self.assertEqual(labeled["segments"][0]["speaker"], "SPEAKER_00")
        self.assertEqual({w["speaker"] for w in labeled["segments"][0]["words"]}, {"SPEAKER_00"})


if __name__ == "__main__":
    unittest.main()
