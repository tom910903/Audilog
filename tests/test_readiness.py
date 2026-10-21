import unittest
from unittest import mock

from audilog.core.readiness import check_readiness, readiness_ok


class ReadinessTests(unittest.TestCase):
    def test_whisper_readiness_reports_missing_commands(self):
        checks = check_readiness(engine="whisper", which=lambda _name: None)
        by_key = {check.key: check for check in checks}

        self.assertFalse(by_key["ffmpeg"].ok)
        self.assertFalse(by_key["whisper"].ok)
        self.assertFalse(readiness_ok(checks))


    def test_whisper_readiness_accepts_python_module_without_cli_wrapper(self):
        checks = check_readiness(
            engine="whisper",
            which=lambda name: "/bin/ffmpeg" if name == "ffmpeg" else None,
            module_exists=lambda name: name == "whisper",
        )
        by_key = {check.key: check for check in checks}

        self.assertTrue(by_key["ffmpeg"].ok)
        self.assertTrue(by_key["whisper"].ok)
        self.assertTrue(readiness_ok(checks))

    def test_whisperx_readiness_uses_python_module_check(self):
        checks = check_readiness(
            engine="whisperx",
            which=lambda name: f"/bin/{name}",
            module_exists=lambda name: name == "whisperx",
        )
        by_key = {check.key: check for check in checks}

        self.assertTrue(by_key["ffmpeg"].ok)
        self.assertTrue(by_key["whisperx"].ok)
        self.assertTrue(readiness_ok(checks))

    def test_unknown_engine_is_not_ready(self):
        checks = check_readiness(engine="bogus", which=lambda name: f"/bin/{name}")
        self.assertIn("engine", {check.key for check in checks})
        self.assertFalse(readiness_ok(checks))

    def test_diarize_reports_sherpa_model_configuration(self):
        with mock.patch("audilog.diarization.sherpa_diarizer.options_from_env") as options, mock.patch(
            "audilog.diarization.sherpa_diarizer.validate_options", side_effect=RuntimeError("missing models")
        ):
            options.return_value = object()
            checks = check_readiness(
                engine="whisperx",
                diarize=True,
                which=lambda name: f"/bin/{name}",
                module_exists=lambda name: name in {"whisperx", "sherpa_onnx"},
            )

        by_key = {check.key: check for check in checks}
        self.assertTrue(by_key["sherpa_onnx"].ok)
        self.assertFalse(by_key["sherpa_models"].ok)
        self.assertIn("missing models", by_key["sherpa_models"].message)


if __name__ == "__main__":
    unittest.main()
