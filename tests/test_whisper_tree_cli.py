import sys
import tempfile
import unittest
from pathlib import Path
from unittest import mock

import whisper_tree


class WhisperTreeCliTests(unittest.TestCase):
    def run_main_with_arg(self, path: Path):
        with mock.patch.object(sys, "argv", ["whisper_tree.py", str(path)]), mock.patch(
            "whisper_tree.which_or_die"
        ):
            whisper_tree.main()

    def test_media_file_argument_processes_directly_without_tui(self):
        with tempfile.TemporaryDirectory() as tmp:
            media = Path(tmp) / "voice.m4a"
            media.write_bytes(b"audio")
            with mock.patch("whisper_tree.process_media_file_direct") as direct, mock.patch(
                "whisper_tree.launch_tui", side_effect=AssertionError("TUI should not run")
            ):
                self.run_main_with_arg(media)

            direct.assert_called_once()
            called_path, called_cfg, called_run = direct.call_args.args
            self.assertEqual(called_path, media.resolve())
            self.assertEqual(called_cfg.root, media.resolve().parent)
            self.assertIs(called_run, whisper_tree.run)

    def test_directory_argument_launches_tui(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            with mock.patch(
                "whisper_tree.process_media_file_direct", side_effect=AssertionError("direct should not run")
            ), mock.patch("whisper_tree.launch_tui") as run_tui:
                self.run_main_with_arg(root)

            run_tui.assert_called_once()
            called_cfg = run_tui.call_args.args[0]
            self.assertEqual(called_cfg.root, root.resolve())

    def test_unsupported_file_argument_exits_before_processing_or_tui(self):
        with tempfile.TemporaryDirectory() as tmp:
            text_file = Path(tmp) / "notes.txt"
            text_file.write_text("not media")
            with mock.patch(
                "whisper_tree.process_media_file_direct", side_effect=AssertionError("direct should not run")
            ), mock.patch("whisper_tree.launch_tui", side_effect=AssertionError("TUI should not run")):
                with self.assertRaises(SystemExit) as ctx:
                    self.run_main_with_arg(text_file)

            self.assertIn("지원하지 않는 파일 형식", str(ctx.exception))

    def test_importing_launcher_does_not_require_textual_modules(self):
        self.assertFalse(hasattr(whisper_tree, "WhisperTreeApp"))
        self.assertNotIn("textual", sys.modules)


if __name__ == "__main__":
    unittest.main()
