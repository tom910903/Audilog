# Whisper Tree

NERDTree 스타일의 TUI(Terminal User Interface)로 영상 파일을 탐색하고, 선택한 파일을 **ffmpeg**로 MP3 변환 후 **OpenAI Whisper**로 자동 전사(transcription)하는 도구입니다.

## 주요 기능

- **트리 기반 파일 탐색** — NERDTree처럼 폴더/파일을 트리 형태로 탐색
- **다중 선택** — Space 키로 파일/폴더를 개별 또는 일괄 선택
- **영상 → MP3 변환** — ffmpeg를 이용한 오디오 추출
- **Whisper 전사** — OpenAI Whisper CLI로 음성을 텍스트로 변환
- **다국어 지원** — 한국어, 영어, 일본어, 중국어 등 12개 언어
- **다양한 출력 형식** — txt, srt, vtt, tsv, json, all
- **백그라운드 처리** — UI가 멈추지 않는 비동기 워커 처리
- **보안 기능** — 경로 순회 방지, symlink 공격 방지, 안전한 파일명 변환

## 스크린샷

```
┌─ Whisper Tree ──────────────────────────────────────────────┐
│ Language: [Korean ▼]  Task: [transcribe ▼]  Format: [txt ▼] │
│ Out Dir: [/path/to/out]                    Keep MP3: [OFF]  │
├─────────────────────────────────────────────────────────────┤
│ Tab 설정 전환, ↑↓ 이동, ←→ 접기/펼치기, Space 선택, ...     │
│ [✓] 📁 lectures/                                            │
│ [✓]   📁 chapter1/                                          │
│ [✓]     📄 lesson_01.mp4                                    │
│ [✓]     📄 lesson_02.mp4                                    │
│ [ ]   📁 chapter2/                                          │
│ [ ]     📄 lesson_03.mkv                                    │
├─────────────────────────────────────────────────────────────┤
│ 선택된 항목: 3개  |  처리될 영상: 2개  |  out: /path/to/out  │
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

## 사용법

### 1. 실행 전 확인

가상환경이 활성화되어 있고 `ffmpeg`, `whisper` 명령을 찾을 수 있어야 합니다.

```bash
source .venv/bin/activate
ffmpeg -version
whisper --help
```

### 2. TUI 실행

```bash
python whisper_tree.py <루트_폴더_경로>
```

`<루트_폴더_경로>`에는 탐색할 영상 폴더를 지정합니다. 이 경로 아래에 있는 지원 영상 파일만 트리에 표시됩니다.

### 예시

```bash
# 강의 영상이 들어있는 폴더를 트리로 열기
python whisper_tree.py ~/Videos/lectures

# 현재 폴더를 루트로 열기
python whisper_tree.py .
```

### 기본 작업 흐름

1. `python whisper_tree.py <루트_폴더_경로>`로 앱을 실행합니다.
2. `↑` / `↓`로 파일 또는 폴더를 이동합니다.
3. `←` / `→`로 폴더를 접거나 펼칩니다.
4. `Space`로 전사할 파일 또는 폴더를 선택합니다.
5. 필요하면 `Tab`으로 설정 영역으로 이동해 언어, 작업, 출력 형식, 출력 경로, MP3 보관 여부를 바꿉니다.
6. `Enter`를 눌러 선택한 영상 처리를 시작합니다.
7. 처리가 끝나면 출력 파일은 `Out Dir` 아래에 생성됩니다.

폴더를 선택하면 그 폴더 아래의 지원 영상 파일이 함께 처리됩니다. `Keep MP3`가 꺼져 있으면 Whisper 전사 후 중간 MP3 파일은 자동 삭제됩니다.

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
| **Language** | Whisper 전사 언어 | Korean |
| **Task** | transcribe (전사) / translate (번역) | transcribe |
| **Format** | 출력 형식 (txt, srt, vtt, tsv, json, all) | txt |
| **Out Dir** | 출력 디렉토리 경로 | `./out` |
| **Keep MP3** | 변환된 MP3 파일 유지 여부 | OFF |

`Out Dir`에는 절대 경로 또는 상대 경로를 입력할 수 있습니다. 상대 경로는 현재 작업 디렉토리 기준으로 해석됩니다.

### 지원 영상 형식

mp4, mkv, mov, avi, wmv, flv, webm, m4v, mts, ts

### 문제 해결

| 증상 | 확인할 항목 |
|---|---|
| `[ERROR] 'ffmpeg' 가 PATH에 없습니다` | `ffmpeg` 설치 후 터미널에서 `ffmpeg -version`이 실행되는지 확인 |
| `[ERROR] 'whisper' 가 PATH에 없습니다` | 가상환경을 활성화했는지 확인하고 `pip install -r requirements.txt` 재실행 |
| 영상 파일이 트리에 보이지 않음 | 확장자가 지원 목록에 있는지, 지정한 루트 폴더 아래에 있는지 확인 |
| 전사 결과가 생성되지 않음 | 터미널 로그, 출력 디렉토리 권한, 디스크 여유 공간 확인 |
| 처리가 오래 걸림 | Whisper 모델 실행은 CPU/GPU 성능과 영상 길이에 따라 시간이 오래 걸릴 수 있음 |

## 출력 구조

```
out/
└── <상대경로>/
    └── <파일명>/
        ├── <파일명>.mp3      # Keep MP3가 ON일 때만 유지
        └── <파일명>.txt      # 선택한 형식에 따라 다름
```

## 기술 스택

| 구성 요소 | 기술 |
|---|---|
| TUI 프레임워크 | [Textual](https://github.com/Textualize/textual) |
| 텍스트 스타일링 | [Rich](https://github.com/Textualize/rich) |
| 음성 인식 | [OpenAI Whisper](https://github.com/openai/whisper) |
| 오디오 변환 | [ffmpeg](https://ffmpeg.org/) |
| 딥러닝 프레임워크 | [PyTorch](https://pytorch.org/) |

## 라이선스

MIT License
