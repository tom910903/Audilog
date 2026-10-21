import importlib

import pytest


def test_tui_module_imports_and_uses_shared_config() -> None:
    pytest.importorskip("textual")
    tui = importlib.import_module("audilog.tui")
    from audilog.core import app_config

    assert tui.Config is app_config.Config
