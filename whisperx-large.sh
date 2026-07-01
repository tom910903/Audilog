#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
VENV_DIR="$ROOT_DIR/.venv-whisperx"
MODEL_DIR="$ROOT_DIR/models/sherpa-onnx"
SEGMENTATION_MODEL="$MODEL_DIR/segmentation.onnx"
EMBEDDING_MODEL="$MODEL_DIR/embedding.onnx"
SEGMENTATION_ARCHIVE="$MODEL_DIR/sherpa-onnx-pyannote-segmentation-3-0.tar.bz2"
SEGMENTATION_EXTRACTED_DIR="$MODEL_DIR/sherpa-onnx-pyannote-segmentation-3-0"

SEGMENTATION_URL="https://github.com/k2-fsa/sherpa-onnx/releases/download/speaker-segmentation-models/sherpa-onnx-pyannote-segmentation-3-0.tar.bz2"
EMBEDDING_URL="https://github.com/k2-fsa/sherpa-onnx/releases/download/speaker-recongition-models/3dspeaker_speech_eres2net_base_sv_zh-cn_3dspeaker_16k.onnx"

usage() {
  echo "Usage: $0 /path/to/media-file-or-folder" >&2
}

require_tool() {
  local tool="$1"
  if ! command -v "$tool" >/dev/null 2>&1; then
    echo "[ERROR] Required tool not found: $tool" >&2
    exit 1
  fi
}

download_with_progress() {
  local label="$1"
  local url="$2"
  local output="$3"
  local tmp="${output}.download"

  rm -f "$tmp"
  echo "[MODEL DOWNLOAD] $label"
  echo "  URL: $url"
  echo "  To : $output"
  echo "  Progress:"
  curl --fail --location --progress-bar --output "$tmp" "$url"
  mv "$tmp" "$output"
  echo "[MODEL DOWNLOAD] Done: $label"
}

ensure_sherpa_models() {
  mkdir -p "$MODEL_DIR"
  require_tool curl
  require_tool tar

  if [[ ! -f "$SEGMENTATION_MODEL" ]]; then
    echo "[SETUP] sherpa speaker segmentation model is missing."
    echo "[SETUP] It will be downloaded now. This is required for Diarize=ON."
    download_with_progress \
      "sherpa speaker segmentation model (pyannote 3.0, archive)" \
      "$SEGMENTATION_URL" \
      "$SEGMENTATION_ARCHIVE"

    echo "[SETUP] Extracting segmentation model..."
    rm -rf "$SEGMENTATION_EXTRACTED_DIR"
    tar xjf "$SEGMENTATION_ARCHIVE" -C "$MODEL_DIR"
    cp "$SEGMENTATION_EXTRACTED_DIR/model.onnx" "$SEGMENTATION_MODEL"
    echo "[SETUP] Ready: $SEGMENTATION_MODEL"
  else
    echo "[SETUP] Found sherpa segmentation model: $SEGMENTATION_MODEL"
  fi

  if [[ ! -f "$EMBEDDING_MODEL" ]]; then
    echo "[SETUP] sherpa speaker embedding model is missing."
    echo "[SETUP] It will be downloaded now. This is required for Diarize=ON."
    download_with_progress \
      "sherpa speaker embedding model (3D-Speaker ERes2Net)" \
      "$EMBEDDING_URL" \
      "$EMBEDDING_MODEL"
    echo "[SETUP] Ready: $EMBEDDING_MODEL"
  else
    echo "[SETUP] Found sherpa embedding model: $EMBEDDING_MODEL"
  fi
}

if [[ $# -ne 1 ]]; then
  usage
  exit 2
fi

if [[ ! -d "$VENV_DIR" ]]; then
  echo "[ERROR] Missing venv: $VENV_DIR" >&2
  echo "Run: /opt/homebrew/bin/python3.13 -m venv .venv-whisperx && source .venv-whisperx/bin/activate && pip install -r requirements.txt -r requirements-whisperx-sherpa.txt" >&2
  exit 1
fi

ensure_sherpa_models

source "$VENV_DIR/bin/activate"
export PATH="$VENV_DIR/bin:$PATH"

export SHERPA_ONNX_SEGMENTATION_MODEL="$SEGMENTATION_MODEL"
export SHERPA_ONNX_EMBEDDING_MODEL="$EMBEDDING_MODEL"
export WHISPERX_MODEL="${WHISPERX_MODEL:-large-v2}"
export WHISPERX_DEVICE="${WHISPERX_DEVICE:-auto}"
export WHISPERX_COMPUTE_TYPE="${WHISPERX_COMPUTE_TYPE:-auto}"
export WHISPER_TREE_ENGINE="${WHISPER_TREE_ENGINE:-whisperx}"
export WHISPER_TREE_DIARIZE="${WHISPER_TREE_DIARIZE:-on}"
unset WHISPERX_BATCH_SIZE

echo "[RUN] Starting Whisper Tree with engine=${WHISPER_TREE_ENGINE}, model=${WHISPERX_MODEL}, diarize=${WHISPER_TREE_DIARIZE}."
echo "[RUN] Media path: $1"

exec "$VENV_DIR/bin/python" "$ROOT_DIR/whisper_tree.py" "$1"
