from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
APP_INFO = ROOT / "apps/audilog_flutter/macos/Runner/Configs/AppInfo.xcconfig"
RELEASE_SCRIPT = ROOT / "scripts/build_macos_release.sh"
RELEASE_DOC = ROOT / "docs/release.md"


def test_macos_release_identity_is_not_flutter_template() -> None:
    contents = APP_INFO.read_text()

    assert "PRODUCT_NAME = Audilog" in contents
    assert "PRODUCT_BUNDLE_IDENTIFIER = com.tom910903.audilog" in contents
    assert "com.example" not in contents
    assert "audilog_flutter" not in contents


def test_release_gate_script_runs_required_checks_and_creates_zip() -> None:
    contents = RELEASE_SCRIPT.read_text()

    required = [
        "python3 -m pytest -q",
        "python3 -m py_compile",
        "flutter analyze",
        "flutter test",
        "dart format --set-exit-if-changed lib test",
        "flutter build macos --release",
        "ditto -c -k --sequesterRsrc --keepParent",
        "Audilog-macos-unsigned.zip",
        "Contents/Resources/audilog_worker",
        "bridge_worker.py",
    ]
    for command in required:
        assert command in contents


def test_release_document_names_credential_bound_distribution_steps() -> None:
    contents = RELEASE_DOC.read_text()

    assert "scripts/build_macos_release.sh" in contents
    assert "Audilog-macos-unsigned.zip" in contents
    assert "CODESIGN_IDENTITY" in contents
    assert "notarytool" in contents
    assert "Apple" in contents


def test_release_script_bundles_python_worker_dependencies() -> None:
    contents = RELEASE_SCRIPT.read_text()

    for filename in [
        "bridge_worker.py",
        "app_config.py",
        "bridge_protocol.py",
        "job_queue.py",
        "processing_pipeline.py",
        "readiness.py",
        "path_utils.py",
        "whisperx_runner.py",
        "sherpa_diarizer.py",
        "speaker_merge.py",
        "speaker_writers.py",
    ]:
        assert filename in contents
    assert "audilog_worker" in contents
