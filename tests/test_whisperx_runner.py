import tempfile
import types
import unittest
from pathlib import Path
from unittest import mock

from audilog.diarization.whisperx_runner import (
    WhisperXOptions,
    WhisperXRunnerError,
    normalize_result,
    resolve_runtime,
    run_whisperx_transcribe_align,
    validate_whisperx_task,
    _force_tqdm_thread_lock,
)


class WhisperXRunnerTests(unittest.TestCase):
    def test_validate_translate_rejected(self):
        with self.assertRaises(WhisperXRunnerError):
            validate_whisperx_task("translate")

    def test_validate_transcribe_allowed(self):
        validate_whisperx_task("transcribe")

    def test_resolve_runtime_cuda(self):
        torch = types.SimpleNamespace(cuda=types.SimpleNamespace(is_available=lambda: True))
        runtime = resolve_runtime(WhisperXOptions(), torch)
        self.assertEqual(runtime.device, "cuda")
        self.assertEqual(runtime.compute_type, "float16")
        self.assertEqual(runtime.batch_size, 16)

    def test_resolve_runtime_cpu(self):
        torch = types.SimpleNamespace(cuda=types.SimpleNamespace(is_available=lambda: False))
        runtime = resolve_runtime(WhisperXOptions(), torch)
        self.assertEqual(runtime.device, "cpu")
        self.assertEqual(runtime.compute_type, "int8")
        self.assertEqual(runtime.batch_size, 4)

    def test_normalize_result_copies_segments_and_words(self):
        result = {"language": "ko", "segments": [{"text": "hi", "words": [{"word": "hi"}]}]}
        normalized = normalize_result(result)
        self.assertEqual(normalized["language"], "ko")
        self.assertEqual(normalized["segments"][0]["words"][0]["word"], "hi")
        self.assertIsNot(normalized["segments"], result["segments"])


    def test_force_tqdm_thread_lock_uses_threading_lock(self):
        _force_tqdm_thread_lock()
        from tqdm import tqdm

        lock = tqdm.get_lock()
        self.assertIn(type(lock).__module__, {"_thread", "threading"})

    def test_missing_dependency_actionable(self):
        with tempfile.TemporaryDirectory() as tmp:
            audio = Path(tmp) / "audio.wav"
            audio.write_bytes(b"dummy")
            with mock.patch("audilog.diarization.whisperx_runner._import_whisperx", side_effect=WhisperXRunnerError("whisperx is not installed; install optional diarization dependencies from requirements-whisperx-sherpa.txt")):
                with self.assertRaises(WhisperXRunnerError) as ctx:
                    run_whisperx_transcribe_align(audio, WhisperXOptions())
        self.assertIn("requirements-whisperx-sherpa.txt", str(ctx.exception))

    def test_run_transcribe_align_with_mocked_whisperx(self):
        class FakeModel:
            def transcribe(self, audio, batch_size):
                return {"language": "ko", "segments": [{"start": 0.0, "end": 1.0, "text": "안녕"}]}

        fake_whisperx = types.SimpleNamespace(
            load_audio=lambda path: [0.0],
            load_model=lambda model_name, device, compute_type, language=None: FakeModel(),
            load_align_model=lambda language_code, device: (object(), {"language": language_code}),
            align=lambda segments, model_a, metadata, audio, device, return_char_alignments=False: {
                "language": metadata["language"],
                "segments": [{**segments[0], "words": [{"word": "안녕", "start": 0.0, "end": 1.0}]}],
            },
        )
        fake_torch = types.SimpleNamespace(cuda=types.SimpleNamespace(is_available=lambda: False, empty_cache=lambda: None))
        with tempfile.TemporaryDirectory() as tmp:
            audio = Path(tmp) / "audio.wav"
            audio.write_bytes(b"dummy")
            with mock.patch("audilog.diarization.whisperx_runner._import_whisperx", return_value=fake_whisperx), mock.patch(
                "audilog.diarization.whisperx_runner._import_torch", return_value=fake_torch
            ):
                result = run_whisperx_transcribe_align(audio, WhisperXOptions(language="Korean"))
        self.assertEqual(result["language"], "ko")
        self.assertEqual(result["segments"][0]["words"][0]["word"], "안녕")


if __name__ == "__main__":
    unittest.main()
