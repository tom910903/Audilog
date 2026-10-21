import tempfile
import unittest
from pathlib import Path

from audilog.diarization.sherpa_diarizer import (
    SherpaDiarizationError,
    SherpaDiarizationOptions,
    parse_speaker_hint,
    validate_options,
)


class SherpaDiarizerTests(unittest.TestCase):
    def test_parse_empty_and_auto(self):
        self.assertIsNone(parse_speaker_hint("").num_speakers)
        self.assertIsNone(parse_speaker_hint("auto").num_speakers)
        self.assertIsNone(parse_speaker_hint(None).num_speakers)

    def test_parse_fixed_integer(self):
        self.assertEqual(parse_speaker_hint("2").num_speakers, 2)

    def test_parse_invalid_hints(self):
        for value in ["0", "abc", "5-2", "2-5"]:
            with self.subTest(value=value):
                with self.assertRaises(ValueError):
                    parse_speaker_hint(value)

    def test_validate_missing_paths(self):
        options = SherpaDiarizationOptions(segmentation_model=Path(""), embedding_model=Path(""))
        with self.assertRaises(SherpaDiarizationError) as ctx:
            validate_options(options)
        self.assertIn("SEGMENTATION_MODEL", str(ctx.exception))
    def test_run_wraps_config_validate_false(self):
        import sys
        import types
        import wave

        with tempfile.TemporaryDirectory() as tmp:
            seg = Path(tmp) / "segmentation.onnx"
            emb = Path(tmp) / "embedding.onnx"
            wav_path = Path(tmp) / "audio.wav"
            seg.write_bytes(b"dummy")
            emb.write_bytes(b"dummy")
            with wave.open(str(wav_path), "wb") as wf:
                wf.setnchannels(1)
                wf.setsampwidth(2)
                wf.setframerate(16000)
                wf.writeframes(b"\0\0" * 10)

            class FalseConfig:
                def __init__(self, **kwargs):
                    pass
                def validate(self):
                    return False

            fake = types.SimpleNamespace(
                OfflineSpeakerDiarizationConfig=FalseConfig,
                OfflineSpeakerSegmentationModelConfig=lambda **kwargs: object(),
                OfflineSpeakerSegmentationPyannoteModelConfig=lambda **kwargs: object(),
                SpeakerEmbeddingExtractorConfig=lambda **kwargs: object(),
                FastClusteringConfig=lambda **kwargs: object(),
                OfflineSpeakerDiarization=lambda config: object(),
            )
            old = sys.modules.get("sherpa_onnx")
            sys.modules["sherpa_onnx"] = fake
            try:
                from audilog.diarization.sherpa_diarizer import run_sherpa_diarization
                options = SherpaDiarizationOptions(segmentation_model=seg, embedding_model=emb)
                with self.assertRaises(SherpaDiarizationError) as ctx:
                    run_sherpa_diarization(wav_path, options)
                self.assertIn("invalid sherpa-onnx", str(ctx.exception))
            finally:
                if old is None:
                    sys.modules.pop("sherpa_onnx", None)
                else:
                    sys.modules["sherpa_onnx"] = old


    def test_validate_existing_paths_and_fixed_count(self):
        with tempfile.TemporaryDirectory() as tmp:
            seg = Path(tmp) / "segmentation.onnx"
            emb = Path(tmp) / "embedding.onnx"
            seg.write_bytes(b"dummy")
            emb.write_bytes(b"dummy")
            options = SherpaDiarizationOptions(segmentation_model=seg, embedding_model=emb, speakers="2")
            hint = validate_options(options)
            self.assertEqual(hint.num_speakers, 2)

    def test_validate_rejects_range(self):
        with tempfile.TemporaryDirectory() as tmp:
            seg = Path(tmp) / "segmentation.onnx"
            emb = Path(tmp) / "embedding.onnx"
            seg.write_bytes(b"dummy")
            emb.write_bytes(b"dummy")
            options = SherpaDiarizationOptions(segmentation_model=seg, embedding_model=emb, speakers="2-5")
            with self.assertRaises(SherpaDiarizationError):
                validate_options(options)

    def test_run_wraps_config_validate_errors(self):
        import sys
        import types
        import wave

        with tempfile.TemporaryDirectory() as tmp:
            seg = Path(tmp) / "segmentation.onnx"
            emb = Path(tmp) / "embedding.onnx"
            wav_path = Path(tmp) / "audio.wav"
            seg.write_bytes(b"dummy")
            emb.write_bytes(b"dummy")
            with wave.open(str(wav_path), "wb") as wf:
                wf.setnchannels(1)
                wf.setsampwidth(2)
                wf.setframerate(16000)
                wf.writeframes(b"\0\0" * 10)

            class BadConfig:
                def __init__(self, **kwargs):
                    pass
                def validate(self):
                    raise RuntimeError("bad config")

            fake = types.SimpleNamespace(
                OfflineSpeakerDiarizationConfig=BadConfig,
                OfflineSpeakerSegmentationModelConfig=lambda **kwargs: object(),
                OfflineSpeakerSegmentationPyannoteModelConfig=lambda **kwargs: object(),
                SpeakerEmbeddingExtractorConfig=lambda **kwargs: object(),
                FastClusteringConfig=lambda **kwargs: object(),
                OfflineSpeakerDiarization=lambda config: object(),
            )
            old = sys.modules.get("sherpa_onnx")
            sys.modules["sherpa_onnx"] = fake
            try:
                from audilog.diarization.sherpa_diarizer import run_sherpa_diarization
                options = SherpaDiarizationOptions(segmentation_model=seg, embedding_model=emb)
                with self.assertRaises(SherpaDiarizationError) as ctx:
                    run_sherpa_diarization(wav_path, options)
                self.assertIn("invalid sherpa-onnx", str(ctx.exception))
            finally:
                if old is None:
                    sys.modules.pop("sherpa_onnx", None)
                else:
                    sys.modules["sherpa_onnx"] = old


if __name__ == "__main__":
    unittest.main()
