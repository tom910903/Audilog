import tempfile
import unittest
from pathlib import Path

from audilog.core.media_utils import expand_selection_to_media, expand_selection_to_videos, is_media, is_video


class MediaUtilsTests(unittest.TestCase):
    def test_detects_video_and_audio_media(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            video = root / "clip.MOV"
            audio = root / "voice.m4a"
            text = root / "notes.txt"
            for path in (video, audio, text):
                path.write_text("x")

            self.assertTrue(is_media(video))
            self.assertTrue(is_video(video))
            self.assertTrue(is_media(audio))
            self.assertFalse(is_video(audio))
            self.assertFalse(is_media(text))

    def test_expand_selection_to_media_includes_audio_and_video(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            nested = root / "nested"
            nested.mkdir()
            video = nested / "clip.mp4"
            audio = nested / "voice.wav"
            ignored = nested / "notes.txt"
            for path in (video, audio, ignored):
                path.write_text("x")

            media = expand_selection_to_media([root])
            self.assertEqual(media, [video, audio])
            self.assertEqual(expand_selection_to_videos([root]), [video])


if __name__ == "__main__":
    unittest.main()
