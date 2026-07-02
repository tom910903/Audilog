import io
import json
import unittest
from pathlib import Path
from unittest import mock

from bridge_protocol import encode_event, parse_command_line
from bridge_worker import handle_command, run_worker
from job_queue import JobEvent, Job
from processing_pipeline import ProcessingResult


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
        with mock.patch("bridge_worker.check_readiness", return_value=[]):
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

        with mock.patch("bridge_worker.process_job_queue", side_effect=fake_process_job_queue):
            handle_command(command, out)

        events = self.read_events(out)
        self.assertEqual([event["event"] for event in events], ["job.started", "job.completed"])
        self.assertEqual(events[0]["payload"]["job"]["display_path"], "a.m4a")
        self.assertEqual(events[1]["payload"]["result"]["files"], ["/tmp/out/a/a.txt"])

    def test_run_worker_reports_protocol_errors_as_fatal(self):
        out = io.StringIO()
        run_worker(io.StringIO('{"command":"job.start","payload":{}}\n'), out)
        events = self.read_events(out)
        self.assertEqual(events[0]["event"], "fatal")
        self.assertIn("media_paths", events[0]["payload"]["error"])


if __name__ == "__main__":
    unittest.main()
