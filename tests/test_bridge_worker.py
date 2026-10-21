import contextlib
import io
import json
import unittest
from pathlib import Path
from unittest import mock

from audilog.bridge.protocol import encode_event, parse_command_line
from audilog.bridge.worker import handle_command, run_worker
from audilog.pipeline.job_queue import JobEvent, Job
from audilog.pipeline.processing_pipeline import ProcessingResult


class BridgeWorkerTests(unittest.TestCase):
    def read_events(self, stream: io.StringIO):
        return [json.loads(line) for line in stream.getvalue().splitlines()]

    def test_parse_and_encode_round_trip_shape(self):
        command = parse_command_line('{"id":"1","command":"readiness.check","payload":{"engine":"whisper"}}')
        self.assertEqual(command.command, "readiness.check")
        event = json.loads(encode_event("ready", {"ok": True}, command_id=command.command_id))
        self.assertEqual(event["version"], 1)
        self.assertEqual(event["id"], "1")
        self.assertEqual(event["event"], "ready")

    def test_readiness_check_outputs_structured_event(self):
        out = io.StringIO()
        command = parse_command_line('{"id":"r1","command":"readiness.check","payload":{"engine":"whisper"}}')
        with mock.patch("audilog.bridge.worker.check_readiness", return_value=[]):
            handle_command(command, out)

        events = self.read_events(out)
        self.assertEqual(events[0]["id"], "r1")
        self.assertEqual(events[0]["event"], "readiness.result")
        self.assertTrue(events[0]["payload"]["ok"])

    def test_job_start_streams_job_events(self):
        out = io.StringIO()
        command = parse_command_line(
            json.dumps({
                "id": "j1",
                "command": "job.start",
                "payload": {"media_paths": ["/tmp/a.m4a"], "root": "/tmp", "out_dir": "/tmp/out"},
            })
        )

        def fake_process_job_queue(jobs, cfg, *, run_cmd, on_event):
            job = jobs[0]
            on_event(JobEvent("started", job=job, index=1, total=1, message="처리 시작"))
            on_event(JobEvent(
                "completed",
                job=job,
                index=1,
                total=1,
                message="완료",
                result=ProcessingResult(output_dir=Path("/tmp/out/a"), files=(Path("/tmp/out/a/a.txt"),)),
            ))

        with mock.patch("audilog.bridge.worker.process_job_queue", side_effect=fake_process_job_queue):
            handle_command(command, out)

        events = self.read_events(out)
        self.assertEqual([event["event"] for event in events], ["job.started", "job.completed"])
        self.assertEqual(events[0]["payload"]["job"]["display_path"], "a.m4a")
        self.assertEqual(events[1]["payload"]["result"]["files"], ["/tmp/out/a/a.txt"])


    def test_job_start_redirects_library_stdout_away_from_jsonl_protocol(self):
        out = io.StringIO()
        command = parse_command_line(
            json.dumps({
                "id": "j2",
                "command": "job.start",
                "payload": {"media_paths": ["/tmp/a.m4a"], "root": "/tmp", "out_dir": "/tmp/out"},
            })
        )

        def fake_process_job_queue(jobs, cfg, *, run_cmd, on_event):
            print("2026-07-06 21:55:03 - whisperx.vads.pyannote - INFO - noisy log")
            on_event(JobEvent("completed", job=jobs[0], index=1, total=1, message="완료"))

        with mock.patch("audilog.bridge.worker.process_job_queue", side_effect=fake_process_job_queue), contextlib.redirect_stdout(out):
            handle_command(command, out)

        raw_lines = out.getvalue().splitlines()
        self.assertEqual(len(raw_lines), 1)
        event = json.loads(raw_lines[0])
        self.assertEqual(event["event"], "job.completed")


    def test_relative_out_dir_is_resolved_outside_worker_bundle(self):
        out = io.StringIO()
        command = parse_command_line(
            json.dumps({
                "id": "j3",
                "command": "job.start",
                "payload": {"media_paths": ["/tmp/a.m4a"], "root": "/tmp", "out_dir": "out"},
            })
        )
        captured = {}

        def fake_process_job_queue(jobs, cfg, *, run_cmd, on_event):
            captured["out_dir"] = cfg.out_dir
            on_event(JobEvent("completed", job=jobs[0], index=1, total=1, message="완료"))

        with mock.patch.dict("audilog.bridge.worker.os.environ", {"HOME": "/Users/tester"}, clear=True), mock.patch(
            "audilog.bridge.worker.process_job_queue", side_effect=fake_process_job_queue
        ):
            handle_command(command, out)

        self.assertEqual(captured["out_dir"], Path("/Users/tester/Documents/Audilog/out"))

    def test_run_worker_reports_protocol_errors_as_fatal(self):
        out = io.StringIO()
        run_worker(io.StringIO('{"command":"job.start","payload":{}}\n'), out)
        events = self.read_events(out)
        self.assertEqual(events[0]["event"], "fatal")
        self.assertIn("media_paths", events[0]["payload"]["error"])


if __name__ == "__main__":
    unittest.main()
