import tempfile
import unittest
from pathlib import Path
import sys
from unittest import mock

from audilog.pipeline.processing_pipeline import ProcessingConfig, ProcessingPipelineError, process_video


class ProcessingPipelineTests(unittest.TestCase):
    def test_whisper_engine_uses_mp3_and_whisper_cli(self):
        commands = []
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp) / "root"
            root.mkdir()
            video = root / "sample.mp4"
            video.write_bytes(b"video")
            out_dir = Path(tmp) / "out"

            def run_cmd(cmd):
                commands.append(cmd)
                if cmd[0] == "ffmpeg":
                    Path(cmd[-1]).write_bytes(b"mp3")
                return ""

            cfg = ProcessingConfig(root=root, out_dir=out_dir, engine="whisper", keep_audio=True)
            with mock.patch("audilog.pipeline.processing_pipeline.whisper_command_prefix", return_value=[sys.executable, "-m", "whisper"]):
                result = process_video(video, cfg, run_cmd=run_cmd)

        self.assertEqual(commands[0][0], "ffmpeg")
        self.assertEqual(commands[1][:3], [sys.executable, "-m", "whisper"])
        self.assertTrue(any(path.name == "sample.mp3" for path in result.files))

    def test_whisperx_no_diarization_does_not_read_sherpa_env(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp) / "root"
            root.mkdir()
            video = root / "sample.mp4"
            video.write_bytes(b"video")
            out_dir = Path(tmp) / "out"

            def run_cmd(cmd):
                if cmd[0] == "ffmpeg":
                    Path(cmd[-1]).write_bytes(b"wav")
                return ""

            fake_result = {"language": "ko", "segments": [{"start": 0, "end": 1, "text": "hi", "words": []}]}
            cfg = ProcessingConfig(root=root, out_dir=out_dir, engine="whisperx", diarize=False)
            with mock.patch("audilog.diarization.whisperx_runner.run_whisperx_transcribe_align", return_value=fake_result), mock.patch(
                "audilog.diarization.sherpa_diarizer.options_from_env", side_effect=AssertionError("sherpa env should not be read")
            ):
                result = process_video(video, cfg, run_cmd=run_cmd)

            self.assertTrue((result.output_dir / "sample.whisperx.json").is_file())
            self.assertFalse((result.output_dir / "sample.speaker.json").exists())


    def test_whisperx_audio_input_uses_wav_extraction_and_runner(self):
        commands = []
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp) / "root"
            root.mkdir()
            audio = root / "voice.m4a"
            audio.write_bytes(b"audio")
            out_dir = Path(tmp) / "out"

            def run_cmd(cmd):
                commands.append(cmd)
                if cmd[0] == "ffmpeg":
                    Path(cmd[-1]).write_bytes(b"wav")
                return ""

            fake_result = {"language": "ko", "segments": [{"start": 0, "end": 1, "text": "hi", "words": []}]}
            cfg = ProcessingConfig(root=root, out_dir=out_dir, engine="whisperx", diarize=False)
            with mock.patch("audilog.diarization.whisperx_runner.run_whisperx_transcribe_align", return_value=fake_result):
                result = process_video(audio, cfg, run_cmd=run_cmd)

            self.assertEqual(commands[0][0], "ffmpeg")
            self.assertEqual(Path(commands[0][-1]).suffix, ".wav")
            self.assertTrue((result.output_dir / "voice.whisperx.json").is_file())

    def test_whisperx_translate_rejected_before_wav_extraction(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp) / "root"
            root.mkdir()
            video = root / "sample.mp4"
            video.write_bytes(b"video")
            cfg = ProcessingConfig(root=root, out_dir=Path(tmp) / "out", engine="whisperx", task="translate")
            with self.assertRaises(Exception) as ctx:
                process_video(video, cfg, run_cmd=lambda cmd: (_ for _ in ()).throw(AssertionError("ffmpeg should not run")))
        self.assertIn("transcribe only", str(ctx.exception))

    def test_resolved_video_inside_root_is_used_for_ffmpeg(self):
        commands = []
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp) / "root"
            root.mkdir()
            target = root / "target.mp4"
            target.write_bytes(b"video")
            link = root / "link.mp4"
            link.symlink_to(target)

            def run_cmd(cmd):
                commands.append(cmd)
                if cmd[0] == "ffmpeg":
                    Path(cmd[-1]).write_bytes(b"mp3")
                return ""

            cfg = ProcessingConfig(root=root, out_dir=Path(tmp) / "out", engine="whisper", keep_audio=True)
            process_video(link, cfg, run_cmd=run_cmd)

        self.assertEqual(Path(commands[0][3]), target.resolve())

    def test_rejects_path_outside_root(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp) / "root"
            root.mkdir()
            outside = Path(tmp) / "outside.mp4"
            outside.write_bytes(b"video")
            cfg = ProcessingConfig(root=root, out_dir=Path(tmp) / "out")
            with self.assertRaises(ProcessingPipelineError):
                process_video(outside, cfg, run_cmd=lambda cmd: "")


if __name__ == "__main__":
    unittest.main()
