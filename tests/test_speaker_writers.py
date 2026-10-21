import json
import tempfile
import unittest
from pathlib import Path

from audilog.diarization.speaker_writers import format_timestamp, write_speaker_json, write_speaker_txt, write_whisperx_json


class SpeakerWriterTests(unittest.TestCase):
    def test_format_timestamp(self):
        self.assertEqual(format_timestamp(0), "00:00:00.000")
        self.assertEqual(format_timestamp(65.4321), "00:01:05.432")
        self.assertEqual(format_timestamp(3661.2), "01:01:01.200")

    def test_write_speaker_txt(self):
        result = {
            "segments": [
                {"start": 1.2, "end": 4.8, "speaker": "SPEAKER_00", "text": "안녕하세요."},
                {"start": 5.0, "end": 7.5, "text": "반갑습니다."},
                {"start": 8.0, "end": 9.0, "speaker": "SPEAKER_01", "text": ""},
            ]
        }
        with tempfile.TemporaryDirectory() as tmp:
            out = write_speaker_txt(result, Path(tmp) / "out" / "sample.speaker.txt")
            self.assertEqual(
                out.read_text(encoding="utf-8"),
                "[00:00:01.200 --> 00:00:04.800] SPEAKER_00: 안녕하세요.\n"
                "[00:00:05.000 --> 00:00:07.500] UNKNOWN: 반갑습니다.\n",
            )

    def test_write_speaker_json(self):
        result = {"segments": [{"speaker": "SPEAKER_00", "text": "hello"}]}
        with tempfile.TemporaryDirectory() as tmp:
            out = write_speaker_json(result, Path(tmp) / "sample.speaker.json")
            self.assertEqual(json.loads(out.read_text(encoding="utf-8")), result)

    def test_write_whisperx_json_alias(self):
        result = {"language": "ko", "segments": []}
        with tempfile.TemporaryDirectory() as tmp:
            out = write_whisperx_json(result, Path(tmp) / "sample.whisperx.json")
            self.assertEqual(json.loads(out.read_text(encoding="utf-8")), result)


if __name__ == "__main__":
    unittest.main()
