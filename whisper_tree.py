#!/usr/bin/env python3
import argparse
import logging
import os
import shutil
import subprocess
from dataclasses import dataclass
from pathlib import Path
from typing import Set, List, Optional

from direct_media_runner import process_media_file_direct
from media_utils import MEDIA_EXTS, expand_selection_to_media, is_media
from processing_config_utils import processing_config_from_app_config
from processing_pipeline import process_video

# 로깅 설정
logging.basicConfig(
    level=logging.INFO,
    format='%(asctime)s - %(levelname)s - %(message)s'
)
logger = logging.getLogger(__name__)

from rich.text import Text
from textual import on, work
from textual.app import App, ComposeResult
from textual.containers import Horizontal, Vertical
from textual.widgets import Header, Footer, Static, Tree, Select, Input, Switch, Label, ProgressBar
from textual.widgets.tree import TreeNode
from textual.worker import Worker, get_current_worker

# Whisper 옵션 상수
LANGUAGES = [
    ("Korean", "Korean"), ("English", "English"), ("Japanese", "Japanese"),
    ("Chinese", "Chinese"), ("Spanish", "Spanish"), ("French", "French"),
    ("German", "German"), ("Italian", "Italian"), ("Portuguese", "Portuguese"),
    ("Russian", "Russian"), ("Arabic", "Arabic"), ("Hindi", "Hindi"),
]

TASKS = [("transcribe", "transcribe"), ("translate", "translate")]

ENGINES = [("whisper", "whisper"), ("whisperx", "whisperx")]


FORMATS = [
    ("txt", "txt"), ("srt", "srt"), ("vtt", "vtt"),
    ("tsv", "tsv"), ("json", "json"), ("all", "all"),
]


def which_or_die(bin_name: str):
    if shutil.which(bin_name) is None:
        raise SystemExit(f"[ERROR] '{bin_name}' 가 PATH에 없습니다. 설치/경로를 확인하세요.")


def run(cmd: list[str]) -> str:
    """외부 명령어 실행 (보안: 민감 정보 노출 최소화)"""
    p = subprocess.run(cmd, stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True)
    if p.returncode != 0:
        # 보안: 전체 명령어 대신 실행 파일명만 표시
        raise RuntimeError(
            f"'{cmd[0]}' 실행 실패 (exit code: {p.returncode})"
        )
    return p.stdout



def _env_int(name: str) -> Optional[int]:
    value = os.environ.get(name, "").strip()
    if not value:
        return None
    try:
        parsed = int(value)
    except ValueError as exc:
        raise SystemExit(f"[ERROR] {name} must be an integer") from exc
    if parsed <= 0:
        raise SystemExit(f"[ERROR] {name} must be a positive integer")
    return parsed


def _env_choice(name: str, default: str, allowed: set[str]) -> str:
    value = os.environ.get(name, default).strip() or default
    if value not in allowed:
        raise SystemExit(f"[ERROR] {name} must be one of: {', '.join(sorted(allowed))}")
    return value




def _env_path(name: str, default: Path) -> Path:
    value = os.environ.get(name, "").strip()
    if not value:
        return default
    return Path(value).expanduser().resolve()


def _env_bool(name: str, default: bool = False) -> bool:
    value = os.environ.get(name, "").strip().lower()
    if not value:
        return default
    if value in {"1", "true", "yes", "on"}:
        return True
    if value in {"0", "false", "no", "off"}:
        return False
    raise SystemExit(f"[ERROR] {name} must be one of: 1/0, true/false, yes/no, on/off")


@dataclass
class Config:
    root: Path
    out_dir: Path = _env_path("WHISPER_TREE_OUT_DIR", Path("out").resolve())
    language: str = "Korean"
    task: str = "transcribe"
    output_format: str = "txt"
    keep_mp3: bool = False
    engine: str = _env_choice("WHISPER_TREE_ENGINE", "whisper", {"whisper", "whisperx"})
    diarize: bool = _env_bool("WHISPER_TREE_DIARIZE", False)
    speakers: str = os.environ.get("WHISPER_TREE_SPEAKERS", "")
    whisperx_model: str = os.environ.get("WHISPERX_MODEL", "large-v2")
    whisperx_device: str = os.environ.get("WHISPERX_DEVICE", "auto")
    whisperx_compute_type: str = os.environ.get("WHISPERX_COMPUTE_TYPE", "auto")
    whisperx_batch_size: Optional[int] = _env_int("WHISPERX_BATCH_SIZE")



class SelectTree(Tree[Path]):
    """Tree 기본 space/left/right 동작을 완전히 덮어써서 NERDTree처럼 동작시키는 Tree."""

    def action_toggle_node(self) -> None:
        """Space 키: 기본 펼치기/접기 대신 선택 토글만 수행"""
        app = self.app
        if hasattr(app, "action_toggle"):
            app.action_toggle()

    def action_select_cursor(self) -> None:
        """Enter 키: 기본 동작(폴더 토글) 대신 App의 action_run 호출"""
        app = self.app
        if hasattr(app, "action_run"):
            app.action_run()

    async def key_right(self) -> None:
        node = self.cursor_node
        if node is None:
            return

        # 파일(leaf)이면 아무 동작 안 함 - data로 명확히 체크
        if node.data is not None and node.data.is_file():
            return

        # 자식이 없으면 아무 동작 안 함
        if not node.children:
            return

        # 접혀있으면 펼치기
        if not node.is_expanded:
            node.expand()
            return

        # 이미 펼쳐져 있고 자식이 있으면 첫 자식으로 이동
        self.move_cursor(node.children[0])

    async def key_left(self) -> None:
        node = self.cursor_node
        if node is None:
            return

        # 펼쳐져 있으면 접기
        if node.children and node.is_expanded:
            node.collapse()
            return

        # 아니면 부모로 이동
        if node.parent is not None:
            self.move_cursor(node.parent)


class WhisperTreeApp(App):
    CSS = """
    Screen { layout: vertical; }
    #settings { height: auto; padding: 0 1; background: $surface; border-bottom: solid $primary; }
    #settings Horizontal { height: 3; align: left middle; }
    #settings Label { width: auto; padding: 0 1 0 0; }
    #settings Select { width: 18; margin: 0 2 0 0; }
    #settings Input { width: 1fr; }
    #settings Switch { width: auto; margin: 0 0 0 0; }
    #hint { height: 2; padding: 0 1; }
    #progress { height: 1; padding: 0 1; }
    #status { height: 3; padding: 0 1; }
    """

    BINDINGS = [
        ("q", "quit", "Quit"),
        ("enter", "run", "Run"),
    ]

    def __init__(self, cfg: Config):
        super().__init__()
        self.cfg = cfg
        self.selected: Set[Path] = set()

        self.tree_widget: Optional[SelectTree] = None
        self.status_widget: Optional[Static] = None
        self.hint_widget: Optional[Static] = None
        self.progress_widget: Optional[ProgressBar] = None

    def compose(self) -> ComposeResult:
        yield Header()
        with Vertical(id="settings"):
            with Horizontal():
                yield Label("Engine:")
                yield Select(ENGINES, value=self.cfg.engine, allow_blank=False, id="engine")
                yield Label("Language:")
                yield Select(LANGUAGES, value=self.cfg.language, allow_blank=False, id="language")
                yield Label("Task:")
                yield Select(TASKS, value=self.cfg.task, allow_blank=False, id="task")
                yield Label("Format:")
                yield Select(FORMATS, value=self.cfg.output_format, allow_blank=False, id="output_format")
            with Horizontal():
                yield Label("Out Dir:")
                yield Input(value=str(self.cfg.out_dir), id="out_dir")
                yield Label("Keep Audio:")
                yield Switch(value=self.cfg.keep_mp3, id="keep_mp3")
            with Horizontal():
                yield Label("Diarize:")
                yield Switch(value=self.cfg.diarize, id="diarize")
                yield Label("Speakers:")
                yield Input(value=self.cfg.speakers, placeholder="auto or 2", id="speakers")
        yield Static("", id="hint")
        yield ProgressBar(total=1, show_eta=False, id="progress")
        yield SelectTree(str(self.cfg.root))
        yield Static("", id="status")
        yield Footer()

    def on_mount(self) -> None:
        self.tree_widget = self.query_one(SelectTree)
        self.status_widget = self.query_one("#status", Static)
        self.hint_widget = self.query_one("#hint", Static)
        self.progress_widget = self.query_one("#progress", ProgressBar)
        self.progress_widget.update(total=1, progress=0)

        self.hint_widget.update("Tab 설정 전환, ↑↓ 이동, ←→ 접기/펼치기, Space 선택, Enter 실행, q 종료")

        root = self.cfg.root
        self.tree_widget.root.label = self._label_for(root)
        self.tree_widget.root.data = root
        self.tree_widget.show_root = True

        self._populate_dir(self.tree_widget.root, root, depth_limit=50)

        self.tree_widget.root.expand()
        self.tree_widget.focus()
        self._refresh_status()

    def _label_for(self, path: Path) -> Text:
        """경로에 대한 레이블 생성 (스타일 적용된 체크박스 포함)"""
        name = str(path) if path == self.cfg.root else path.name
        is_selected = path in self.selected

        text = Text()
        if is_selected:
            text.append("[✓]", style="bold green")
        else:
            text.append("[ ]", style="dim")
        text.append(f" {name}")
        return text

    def _set_leaf_node(self, node: TreeNode[Path]) -> None:
        # 버전별 API 차이를 고려해 “있으면 적용” 방식으로 leaf 고정
        for attr in ("allow_expand", "expandable"):
            if hasattr(node, attr):
                try:
                    setattr(node, attr, False)
                except Exception:
                    pass

    def _populate_dir(self, node: TreeNode[Path], dir_path: Path, depth_limit: int, depth: int = 0) -> None:
        if depth > depth_limit:
            return

        try:
            children = sorted(dir_path.iterdir(), key=lambda p: (not p.is_dir(), p.name.lower()))
        except PermissionError:
            return

        for p in children:
            if p.is_dir():
                child = node.add(self._label_for(p), data=p)
                self._populate_dir(child, p, depth_limit, depth + 1)
            else:
                if is_media(p):
                    file_node = node.add(self._label_for(p), data=p)
                    self._set_leaf_node(file_node)

    def _refresh_labels_recursive(self, node: TreeNode[Path]) -> None:
        if node.data is not None:
            node.set_label(self._label_for(node.data))
        for c in node.children:
            self._refresh_labels_recursive(c)

    def _refresh_status(self) -> None:
        if not self.status_widget:
            return
        media = expand_selection_to_media(self.selected)
        diarize = "ON" if self.cfg.diarize else "OFF"
        self.status_widget.update(
            f"선택된 항목: {len(self.selected)}개  |  처리될 미디어: {len(media)}개  |  "
            f"engine: {self.cfg.engine}  |  diarize: {diarize}  |  out: {self.cfg.out_dir}"
        )

    def _get_all_descendant_paths(self, node: TreeNode[Path]) -> Set[Path]:
        """노드와 모든 하위 노드의 Path를 반환"""
        paths: Set[Path] = set()
        if node.data is not None:
            paths.add(node.data)
        for child in node.children:
            paths.update(self._get_all_descendant_paths(child))
        return paths

    @on(Select.Changed)
    def on_select_changed(self, event: Select.Changed) -> None:
        """Select 위젯 변경 시 Config 반영"""
        widget_id = event.select.id
        value = str(event.value)
        if widget_id == "engine":
            self.cfg.engine = value
        elif widget_id == "language":
            self.cfg.language = value
        elif widget_id == "task":
            self.cfg.task = value
        elif widget_id == "output_format":
            self.cfg.output_format = value
        self._refresh_status()

    @on(Input.Changed, "#out_dir")
    def on_out_dir_changed(self, event: Input.Changed) -> None:
        """출력 디렉토리 변경 시 Config 반영"""
        self.cfg.out_dir = Path(event.value).expanduser().resolve()
        self._refresh_status()

    @on(Input.Changed, "#speakers")
    def on_speakers_changed(self, event: Input.Changed) -> None:
        """화자 수 힌트 변경 시 Config 반영"""
        self.cfg.speakers = event.value.strip()
        self._refresh_status()

    @on(Switch.Changed, "#keep_mp3")
    def on_keep_mp3_changed(self, event: Switch.Changed) -> None:
        """Keep Audio 스위치 변경 시 Config 반영"""
        self.cfg.keep_mp3 = event.value

    @on(Switch.Changed, "#diarize")
    def on_diarize_changed(self, event: Switch.Changed) -> None:
        """Diarize 스위치 변경 시 Config 반영"""
        self.cfg.diarize = event.value
        self._refresh_status()

    def action_toggle(self) -> None:
        assert self.tree_widget is not None
        node = self.tree_widget.cursor_node
        if node is None or node.data is None:
            return

        p: Path = node.data

        # 폴더인 경우 하위 모든 항목도 함께 선택/해제
        if p.is_dir():
            all_paths = self._get_all_descendant_paths(node)
            if p in self.selected:
                self.selected -= all_paths
            else:
                self.selected |= all_paths
        else:
            # 파일인 경우 단일 토글
            if p in self.selected:
                self.selected.remove(p)
            else:
                self.selected.add(p)

        self._refresh_labels_recursive(self.tree_widget.root)
        self._refresh_status()

    def action_run(self) -> None:
        """Enter 키: 선택된 파일 처리 시작"""
        if not self.selected:
            self.bell()
            return

        media = expand_selection_to_media(self.selected)
        if not media:
            self.bell()
            return

        assert self.hint_widget is not None
        self.hint_widget.update(f"실행 중... (ffmpeg/{self.cfg.engine} 수행)")
        if self.progress_widget is not None:
            self.progress_widget.update(total=len(media), progress=0)

        # 백그라운드 워커에서 처리 시작 (UI 블로킹 방지)
        self._run_processing(media)

    @work(thread=True, exclusive=True, exit_on_error=False)
    def _run_processing(self, media: List[Path]) -> None:
        """백그라운드 스레드에서 실제 처리 수행 (UI 블로킹 방지)"""
        worker = get_current_worker()
        
        pipeline_cfg = processing_config_from_app_config(self.cfg)

        total = len(media)
        for i, v in enumerate(media, 1):
            # 워커 취소 확인
            if worker.is_cancelled:
                self.call_from_thread(self.hint_widget.update, "취소됨")
                return

            self.call_from_thread(
                self.hint_widget.update,
                f"[{i}/{total}] {v.relative_to(self.cfg.root)} 처리 중..."
            )

            def status(message: str, index: int = i, total_count: int = total) -> None:
                self.call_from_thread(self.hint_widget.update, f"[{index}/{total_count}] {message}")

            try:
                process_video(v, pipeline_cfg, status=status, run_cmd=run)
            except Exception as e:
                logger.exception("처리 실패: %s", v)
                self.call_from_thread(
                    self.hint_widget.update,
                    f"[{i}/{total}] {v.name} 오류: {e}"
                )
                if self.progress_widget is not None:
                    self.call_from_thread(self.progress_widget.advance, 1)
                continue

            if self.progress_widget is not None:
                self.call_from_thread(self.progress_widget.advance, 1)

        self.call_from_thread(self.hint_widget.update, "완료! (q로 종료)")
        self.call_from_thread(self._refresh_status)



def main():
    parser = argparse.ArgumentParser(
        description="NERDTree-like TUI or direct media processing: ffmpeg -> whisper/whisperx"
    )
    parser.add_argument("root", help="미디어 파일 또는 루트 폴더 경로")
    args = parser.parse_args()

    which_or_die("ffmpeg")
    engine = _env_choice("WHISPER_TREE_ENGINE", "whisper", {"whisper", "whisperx"})
    if engine == "whisper":
        which_or_die("whisper")

    input_path = Path(args.root).expanduser().resolve()
    if input_path.is_file():
        if not is_media(input_path):
            supported = ", ".join(sorted(MEDIA_EXTS))
            raise SystemExit(f"[ERROR] 지원하지 않는 파일 형식입니다: {input_path} (지원: {supported})")
        cfg = Config(root=input_path.parent)
        process_media_file_direct(input_path, cfg, run)
        return

    if not input_path.is_dir():
        raise SystemExit(f"[ERROR] 파일/폴더가 아니거나 존재하지 않습니다: {input_path}")

    cfg = Config(root=input_path)
    WhisperTreeApp(cfg).run()


if __name__ == "__main__":
    main()
