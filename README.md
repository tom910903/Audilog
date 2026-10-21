# Audilog / Whisper Tree

Audilog는 Flutter GUI, Textual TUI, 직접 CLI, JSONL worker를 함께 제공하는 로컬 우선 전사 앱입니다. 기존 Whisper Tree TUI도 계속 유지됩니다.

NERDTree 스타일의 TUI(Terminal User Interface)로 영상 파일을 탐색하고, 선택한 파일을 **ffmpeg**로 오디오 변환 후 **OpenAI Whisper** 또는 선택 기능인 **WhisperX + sherpa-onnx**로 자동 전사(transcription)와 화자 구분을 수행하는 도구입니다.

## 주요 기능

- **트리 기반 파일 탐색** — NERDTree처럼 폴더/파일을 트리 형태로 탐색
- **다중 선택** — Space 키로 파일/폴더를 개별 또는 일괄 선택
- **영상 → 오디오 변환** — ffmpeg를 이용한 MP3/WAV 오디오 추출
- **Whisper 전사** — OpenAI Whisper CLI로 음성을 텍스트로 변환
- **선택 화자 구분** — WhisperX 전사/정렬 + sherpa-onnx 로컬 화자 구분
- **다국어 지원** — 한국어, 영어, 일본어, 중국어 등 12개 언어
- **다양한 출력 형식** — txt, srt, vtt, tsv, json, all
- **백그라운드 처리** — UI가 멈추지 않는 비동기 워커 처리
- **보안 기능** — 경로 순회 방지, symlink 공격 방지, 안전한 파일명 변환

## 스크린샷

```
┌─ Whisper Tree ──────────────────────────────────────────────┐
│ Engine: [whisper ▼] Language: [Korean ▼] Task: [transcribe ▼] │
│ Format: [txt ▼] Out Dir: [/path/to/out] Keep Audio: [OFF]    │
│ Diarize: [OFF] Speakers: [auto or 2]                         │
├─────────────────────────────────────────────────────────────┤
│ Tab 설정 전환, ↑↓ 이동, ←→ 접기/펼치기, Space 선택, ...     │
│ [✓] 📁 lectures/                                            │
│ [✓]   📁 chapter1/                                          │
│ [✓]     📄 lesson_01.mp4                                    │
│ [✓]     📄 lesson_02.mp4                                    │
│ [ ]   📁 chapter2/                                          │
│ [ ]     📄 lesson_03.mkv                                    │
├─────────────────────────────────────────────────────────────┤
│ 선택된 항목: 3개 | 처리될 영상: 2개 | engine: whisper | out... │
└─────────────────────────────────────────────────────────────┘
```

## 사전 요구 사항

- **Python** 3.10+
- **ffmpeg** — [설치 가이드](https://ffmpeg.org/download.html)
- **OpenAI Whisper** — `pip install openai-whisper`로 설치 시 `whisper` CLI가 함께 설치됩니다

```bash
# macOS (Homebrew)
brew install ffmpeg

# Ubuntu/Debian
sudo apt install ffmpeg
```

> `ffmpeg`와 `whisper` 모두 시스템 PATH에 있어야 합니다.

## 설치

```bash
# 저장소 클론
git clone <repository-url>
cd whisper_tree

# 가상환경 생성 및 활성화
python -m venv .venv
source .venv/bin/activate  # Windows: .venv\Scripts\activate

# 의존성 설치
pip install -r requirements.txt
```


## Audilog Flutter GUI

비터미널 사용자는 Flutter 기반 macOS 앱으로 readiness 확인, 미디어 선택, 전사 실행, 결과 파일 확인을 진행할 수 있습니다.

```bash
cd apps/audilog_flutter
flutter run -d macos
```

앱이 Python worker를 찾지 못하는 환경에서는 저장소 루트를 명시합니다.

```bash
AUDILOG_REPO_ROOT=/path/to/Audilog flutter run -d macos
```

GUI에서 제공하는 현재 데스크톱 기능:

- `ffmpeg`, Whisper, WhisperX, sherpa 모델 readiness 확인
- macOS 파일 선택 대화상자로 지원 미디어 파일 선택
- 직접 파일 경로 입력 및 출력 폴더 지정
- TUI와 동일한 처리 옵션: 엔진, 언어, transcribe/translate, 출력 형식, 오디오 보관, 화자 분리
- WhisperX 고급 옵션: 화자 수, 모델, 장치, compute type, batch size
- Python JSONL worker를 통한 작업 시작 및 진행/완료 이벤트 표시
- 생성된 output file 경로 표시

릴리즈 후보 빌드와 로컬 배포 zip 생성:

```bash
scripts/build_macos_release.sh
open apps/audilog_flutter/build/macos/Build/Products/Release/Audilog.app
```

성공하면 Python worker가 `Audilog.app/Contents/Resources/audilog_worker`에 포함되고 `dist/macos/Audilog-macos-unsigned.zip`가 생성됩니다. Apple Developer ID 서명/공증은 `docs/release.md`의 `CODESIGN_IDENTITY`, `APPLE_ID`, `APPLE_TEAM_ID`, `APPLE_APP_SPECIFIC_PASSWORD` 게이트를 사용합니다. 현재 macOS 앱은 로컬 Python worker와 `ffmpeg`/Whisper 계열 도구 실행을 위해 unsandboxed 릴리즈 트랙을 사용합니다.

## 네 가지 실행 트랙

| 트랙 | 대상 | 명령/진입점 |
|---|---|---|
| Flutter GUI | 비터미널 사용자 | `cd apps/audilog_flutter && flutter run -d macos` |
| Textual TUI | 터미널에서 여러 파일 선택 | `python whisper_tree.py <폴더>` |
| Direct CLI | 스크립트/단일 파일 처리 | `python whisper_tree.py <미디어_파일>` |
| JSONL worker | Flutter/테스트/자동화 브리지 | `python bridge_worker.py` |

JSONL worker 예시:

```bash
printf '%s\n' '{"id":"r1","command":"readiness.check","payload":{"engine":"whisper","diarize":false}}' | python bridge_worker.py
```

## 사용법

### 1. 실행 전 확인

가상환경이 활성화되어 있고 `ffmpeg`, `whisper` 명령을 찾을 수 있어야 합니다.

```bash
source .venv/bin/activate
ffmpeg -version
whisper --help
```

### 2. 실행

```bash
# 폴더를 넘기면 TUI로 선택 처리
python whisper_tree.py <루트_폴더_경로>

# 미디어 파일을 직접 넘기면 TUI 없이 바로 처리
python whisper_tree.py <미디어_파일_경로>
```

`<루트_폴더_경로>`에는 탐색할 폴더를 지정합니다. 이 경로 아래에 있는 지원 영상/음성 파일만 트리에 표시됩니다. `<미디어_파일_경로>`가 지원 확장자이면 명령어 모드로 즉시 처리되며 진행률이 표시됩니다.

### 예시

```bash
# 강의 영상/음성이 들어있는 폴더를 트리로 열기
python whisper_tree.py ~/Videos/lectures

# 현재 폴더를 루트로 열기
python whisper_tree.py .

# 단일 영상/음성 파일을 바로 처리
python whisper_tree.py ~/Movies/lecture.m4a
```

### 기본 작업 흐름

1. `python whisper_tree.py <루트_폴더_경로>`로 TUI 앱을 실행합니다.
2. `↑` / `↓`로 파일 또는 폴더를 이동합니다.
3. `←` / `→`로 폴더를 접거나 펼칩니다.
4. `Space`로 전사할 파일 또는 폴더를 선택합니다.
5. 필요하면 `Tab`으로 설정 영역으로 이동해 Engine, 언어, 작업, 출력 형식, 출력 경로, 오디오 보관 여부, Diarize, Speakers를 바꿉니다.
6. `Enter`를 눌러 선택한 미디어 처리를 시작합니다.
7. 처리가 끝나면 출력 파일은 `Out Dir` 아래에 생성됩니다.

폴더를 선택하면 그 폴더 아래의 지원 영상/음성 파일이 함께 처리됩니다. `Keep Audio`가 꺼져 있으면 `whisper` 경로의 중간 MP3 또는 `whisperx` 경로의 중간 WAV 파일은 자동 삭제됩니다.

### 키 바인딩

| 키 | 동작 |
|---|---|
| `↑` / `↓` | 트리 항목 이동 |
| `←` | 폴더 접기 / 부모로 이동 |
| `→` | 폴더 펼치기 / 첫 자식으로 이동 |
| `Space` | 선택 토글 (폴더 선택 시 하위 항목 일괄 선택) |
| `Enter` | 선택한 파일 처리 시작 |
| `Tab` | 설정 패널과 트리 간 전환 |
| `q` | 종료 |

### 설정 옵션

| 옵션 | 설명 | 기본값 |
|---|---|---|
| **Engine** | whisper CLI / WhisperX 처리 경로 | whisper |
| **Language** | 전사 언어 | Korean |
| **Task** | transcribe (전사) / translate (번역, whisper 엔진) | transcribe |
| **Format** | whisper 엔진 출력 형식 (txt, srt, vtt, tsv, json, all) | txt |
| **Out Dir** | 출력 디렉토리 경로 | `./out` |
| **Keep Audio** | 변환된 중간 오디오 파일 유지 여부 | OFF |
| **Diarize** | whisperx 엔진에서 sherpa-onnx 화자 구분 실행 | OFF |
| **Speakers** | 빈 값/auto 또는 고정 화자 수 예: `2` | 빈 값 |

`Out Dir`에는 절대 경로 또는 상대 경로를 입력할 수 있습니다. 상대 경로는 현재 작업 디렉토리 기준으로 해석됩니다.

### 지원 미디어 형식

- 영상: mp4, mkv, mov, avi, wmv, flv, webm, m4v, mts, ts
- 음성: mp3, wav, m4a, aac, flac, ogg, opus, wma, aiff, aif, caf

### 문제 해결

| 증상 | 확인할 항목 |
|---|---|
| `[ERROR] 'ffmpeg' 가 PATH에 없습니다` | `ffmpeg` 설치 후 터미널에서 `ffmpeg -version`이 실행되는지 확인 |
| `[ERROR] 'whisper' 가 PATH에 없습니다` | 가상환경을 활성화했는지 확인하고 `pip install -r requirements.txt` 재실행 |
| 미디어 파일이 트리에 보이지 않음 | 확장자가 지원 목록에 있는지, 지정한 루트 폴더 아래에 있는지 확인 |
| 전사 결과가 생성되지 않음 | 터미널 로그, 출력 디렉토리 권한, 디스크 여유 공간 확인 |
| 처리가 오래 걸림 | Whisper 모델 실행은 CPU/GPU 성능과 미디어 길이에 따라 시간이 오래 걸릴 수 있음 |

## 출력 구조

```
out/
└── <상대경로>/
    └── <파일명>/
        ├── <파일명>.mp3      # Keep MP3가 ON일 때만 유지
        └── <파일명>.txt      # 선택한 형식에 따라 다름
```

## 프로젝트 구조

```
whisper_tree.py          # CLI/TUI 진입점
bridge_worker.py         # Flutter 앱이 실행하는 JSONL worker 진입점
audilog/
  core/                  # 설정(app_config), 경로/미디어 유틸, readiness 점검
  pipeline/              # ffmpeg → whisper 처리 파이프라인, 작업 큐
  diarization/           # WhisperX 실행, sherpa-onnx 화자 구분, 화자 병합/출력
  bridge/                # JSONL 프로토콜과 worker 로직
  tui.py                 # Textual TUI
apps/audilog_flutter/    # Flutter macOS GUI
packaging/macos/         # .pkg 설치 스크립트(postinstall)
scripts/                 # 릴리스 빌드 스크립트
tests/                   # Python 테스트
```

## 기술 스택

| 구성 요소 | 기술 |
|---|---|
| GUI 프레임워크 | Flutter desktop/macOS |
| TUI 프레임워크 | [Textual](https://github.com/Textualize/textual) |
| 텍스트 스타일링 | [Rich](https://github.com/Textualize/rich) |
| 음성 인식 | [OpenAI Whisper](https://github.com/openai/whisper) |
| 오디오 변환 | [ffmpeg](https://ffmpeg.org/) |
| 딥러닝 프레임워크 | [PyTorch](https://pytorch.org/) |

## 라이선스

MIT License

## WhisperX + sherpa-onnx 화자 구분 (선택 기능)

기본 설치(`requirements.txt`)는 기존 `whisper` CLI 경로를 유지합니다. 화자 구분 기능은 의존성이 무겁기 때문에 별도 선택 설치로 분리되어 있습니다.

### 선택 설치

WhisperX 경로는 Python 3.10~3.13 가상환경을 권장합니다. 현재 WhisperX/ctranslate2 의존성은 Python 3.14에서 설치가 실패할 수 있습니다.

```bash
# 예: Python 3.12/3.13이 설치된 환경에서 새 가상환경 생성
python3.12 -m venv .venv-whisperx
source .venv-whisperx/bin/activate
pip install -r requirements.txt
pip install -r requirements-whisperx-sherpa.txt
```

> 플랫폼에 따라 `torch`, `onnxruntime` 계열 호환성이 달라질 수 있습니다. 설치 오류가 나면 PyTorch 공식 안내에 맞는 `torch`를 먼저 설치한 뒤 위 파일을 다시 설치하세요.

### sherpa-onnx 모델 준비

`Diarize`를 켜려면 sherpa-onnx speaker diarization용 ONNX 모델 두 개가 필요합니다.

- speaker segmentation model
- speaker embedding model

모델 경로는 환경변수로 지정합니다.

```bash
export SHERPA_ONNX_SEGMENTATION_MODEL=/path/to/segmentation.onnx
export SHERPA_ONNX_EMBEDDING_MODEL=/path/to/embedding.onnx
# 선택: 자동 clustering threshold 조정
export SHERPA_ONNX_CLUSTER_THRESHOLD=0.5
```

이 앱은 1차 구현에서 모델을 자동 다운로드하지 않습니다. 모델 파일을 명시적으로 준비한 뒤 경로를 지정하세요.


### 한 번 명령으로 large-v2 + sherpa 실행

설치와 모델 준비가 끝난 뒤에는 아래 명령 하나만 쓰면 됩니다.

```bash
./whisperx-large.sh /path/to/video-folder
```

이 스크립트는 자동으로 다음을 처리합니다.

- `.venv-whisperx` 활성화
- `WHISPERX_MODEL=large-v2`
- `WHISPERX_DEVICE=auto`
- `WHISPERX_COMPUTE_TYPE=auto`
- `Engine=whisperx`
- `Diarize=ON`
- sherpa 모델 경로 설정

처음 실행해서 sherpa 모델이 없으면 스크립트가 공식 k2-fsa/sherpa-onnx 릴리스에서 아래 모델을 다운로드합니다. 다운로드 전에는 `[MODEL DOWNLOAD]` 메시지로 어떤 모델을 받는지 표시하고, `curl --progress-bar` 진행률을 보여줍니다.

- `models/sherpa-onnx/segmentation.onnx`
- `models/sherpa-onnx/embedding.onnx`

TUI가 `Engine=whisperx`, `Diarize=ON`, `large-v2` 기본값으로 열립니다. 파일을 선택하고 `Enter`만 누르면 됩니다.

### 빠른 로컬 테스트용 WhisperX 환경변수

TUI에는 아직 WhisperX 모델 크기 선택 UI가 없으므로, 빠른 테스트가 필요하면 실행 전에 환경변수로 모델/런타임을 조정할 수 있습니다.

```bash
export WHISPERX_MODEL=tiny
export WHISPERX_DEVICE=cpu
export WHISPERX_COMPUTE_TYPE=int8
export WHISPERX_BATCH_SIZE=4
```

품질 우선 실행은 기본값인 `large-v2`를 그대로 사용하세요.

### TUI 옵션

| 옵션 | 설명 | 기본값 |
|---|---|---|
| **Engine** | `whisper` 또는 `whisperx` | whisper |
| **Diarize** | WhisperX 경로에서 sherpa-onnx 화자 구분 실행 | OFF |
| **Speakers** | 빈 값/auto 또는 고정 숫자 예: `2` | 빈 값 |
| **Keep Audio** | 중간 오디오 파일 보관. `whisper` 경로는 MP3, `whisperx` 경로는 WAV | OFF |

### 출력 파일

`Engine=whisperx`일 때 각 파일 출력 폴더에 다음 파일이 생성됩니다.

```text
<파일명>.whisperx.json       # WhisperX 전사/정렬 결과
<파일명>.speaker.json        # 화자 라벨이 포함된 JSON (Diarize ON)
<파일명>.speaker.txt         # 화자 라벨 텍스트 (Diarize ON)
```

`Diarize=OFF`이면 sherpa-onnx 모델 경로가 없어도 `.whisperx.json`만 생성됩니다.

### v1 제한 사항

- `Engine=whisperx`는 v1에서 `transcribe`만 지원합니다.
- `Task=translate`가 필요하면 `Engine=whisper`를 사용하세요.
- `Speakers`는 빈 값/auto 또는 고정 숫자만 지원합니다.
- `2-5` 같은 범위 입력은 v1에서 지원하지 않으며 명확한 오류로 처리됩니다.
- 겹쳐 말하기나 매우 짧은 발화는 dominant speaker 기준으로 라벨링됩니다.
- speaker 이름 매핑(`SPEAKER_00=홍길동`)과 speaker-prefixed SRT/VTT는 후속 개선 항목입니다.

### 문제 해결

| 증상 | 확인할 항목 |
|---|---|
| `whisperx is not installed` | `pip install -r requirements-whisperx-sherpa.txt` 실행 여부 |
| `sherpa-onnx is not installed` | 선택 의존성 설치 여부 |
| `SHERPA_ONNX_SEGMENTATION_MODEL is required` | segmentation 모델 환경변수 설정 여부 |
| `SHERPA_ONNX_EMBEDDING_MODEL is required` | embedding 모델 환경변수 설정 여부 |
| `speaker range hints ... not supported` | `Speakers`를 빈 값/auto 또는 `2` 같은 고정 숫자로 변경 |
| CPU에서 너무 느림 | WhisperX 모델 크기, batch size, compute type 조정 필요. 기본 구현은 CPU에서 보수적으로 동작합니다. |
| `Task=translate` 오류 | v1에서는 `Engine=whisperx`가 번역을 지원하지 않으므로 `Engine=whisper` 사용 |
