#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
VENV_DIR="$ROOT_DIR/.venv-whisperx"
SEGMENTATION_MODEL="$ROOT_DIR/models/sherpa-onnx/segmentation.onnx"
EMBEDDING_MODEL="$ROOT_DIR/models/sherpa-onnx/embedding.onnx"

if [[ $# -ne 1 ]]; then
  echo "Usage: $0 /path/to/video-folder" >&2
  exit 2
fi

if [[ ! -d "$VENV_DIR" ]]; then
  echo "[ERROR] Missing venv: $VENV_DIR" >&2
  echo "Run: /opt/homebrew/bin/python3.13 -m venv .venv-whisperx && source .venv-whisperx/bin/activate && pip install -r requirements.txt -r requirements-whisperx-sherpa.txt" >&2
  exit 1
fi

if [[ ! -f "$SEGMENTATION_MODEL" ]]; then
  echo "[ERROR] Missing sherpa segmentation model: $SEGMENTATION_MODEL" >&2
  exit 1
fi

if [[ ! -f "$EMBEDDING_MODEL" ]]; then
  echo "[ERROR] Missing sherpa embedding model: $EMBEDDING_MODEL" >&2
  exit 1
fi

source "$VENV_DIR/bin/activate"

export SHERPA_ONNX_SEGMENTATION_MODEL="$SEGMENTATION_MODEL"
export SHERPA_ONNX_EMBEDDING_MODEL="$EMBEDDING_MODEL"
export WHISPERX_MODEL="large-v2"
export WHISPERX_DEVICE="auto"
export WHISPERX_COMPUTE_TYPE="auto"
export WHISPER_TREE_ENGINE="whisperx"
export WHISPER_TREE_DIARIZE="on"
unset WHISPERX_BATCH_SIZE

exec python "$ROOT_DIR/whisper_tree.py" "$1"
