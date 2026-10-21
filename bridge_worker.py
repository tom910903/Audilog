#!/usr/bin/env python3
"""JSONL bridge worker entry point launched by the Flutter app."""
import sys

from audilog.bridge.worker import run_worker

if __name__ == "__main__":
    sys.exit(run_worker())
