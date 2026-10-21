import tempfile
import unittest
from pathlib import Path
from unittest import mock

from audilog.pipeline.job_queue import Job, process_job_queue
from audilog.pipeline.processing_pipeline import ProcessingConfig, ProcessingResult


class JobQueueTests(unittest.TestCase):
    def make_cfg(self, root: Path) -> ProcessingConfig:
        return ProcessingConfig(root=root, out_dir=root / "out")

    def test_process_job_queue_emits_ordered_success_events(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            media = root / "voice.m4a"
            media.write_bytes(b"audio")
            events = []

            def fake_process(video, cfg, *, status, run_cmd):
                status("오디오 추출 중...")
                return ProcessingResult(output_dir=cfg.out_dir / "voice", files=(cfg.out_dir / "voice" / "voice.txt",))

            with mock.patch("audilog.pipeline.job_queue.process_video", side_effect=fake_process):
                process_job_queue(
                    [Job.from_media_path(media, root=root)],
                    self.make_cfg(root),
                    run_cmd=lambda _cmd: "",
                    on_event=events.append,
                )

            self.assertEqual([event.kind for event in events], ["queued", "started", "status", "completed"])
            self.assertEqual(events[0].job.display_path, "voice.m4a")
            self.assertEqual(events[2].message, "오디오 추출 중...")
            self.assertIsNotNone(events[-1].result)

    def test_process_job_queue_continues_after_per_file_failure(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            first = root / "bad.m4a"
            second = root / "good.m4a"
            first.write_bytes(b"bad")
            second.write_bytes(b"good")
            events = []

            def fake_process(video, cfg, *, status, run_cmd):
                if video.name == "bad.m4a":
                    raise RuntimeError("boom")
                return ProcessingResult(output_dir=cfg.out_dir / video.stem, files=())

            with mock.patch("audilog.pipeline.job_queue.process_video", side_effect=fake_process):
                process_job_queue(
                    [Job.from_media_path(first, root=root), Job.from_media_path(second, root=root)],
                    self.make_cfg(root),
                    run_cmd=lambda _cmd: "",
                    on_event=events.append,
                )

            self.assertIn("failed", [event.kind for event in events])
            self.assertEqual(events[-1].kind, "completed")
            self.assertEqual(events[-1].job.media_path, second.resolve())

    def test_process_job_queue_cancellation_is_between_files(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            media = root / "voice.m4a"
            media.write_bytes(b"audio")
            events = []

            process_job_queue(
                [Job.from_media_path(media, root=root)],
                self.make_cfg(root),
                run_cmd=lambda _cmd: "",
                on_event=events.append,
                should_cancel=lambda: True,
            )

            self.assertEqual([event.kind for event in events], ["queued", "cancelled"])
