#!/usr/bin/env bash
#
# herdr + Ghostty 개발 환경 셋업.
#
# 다섯 단계로 나뉘어 있고 각각 독립적으로 끌 수 있다. 바로 아래 토글에서
# 필요 없는 단계를 0으로 바꾸거나 그 줄을 통째로 주석 처리하면 건너뛴다.
#
#   [1] 설치           herdr(formula), Ghostty(cask)
#   [2] 키 바인딩      ~/.config/herdr/config.toml
#   [3] Ghostty 설정   ~/.config/ghostty/config.ghostty
#   [4] 셸             ~/.zshrc 의 alias hd 와 스킬 동기화
#   [5] 에이전트 스킬  ~/.agents/skills/herdr
#   [6] Claude Code    상태줄 3줄 · 탭 이름 자동 붙이기 (~/.claude)
#   [7] Codex          Claude 정보를 2줄로 압축한 상태줄 (~/.codex)
#
# 여러 번 실행해도 안전하다. 기존 파일은 내용이 다를 때만 백업 후 교체한다.
#
# 예) 이미 설치된 머신에서 키 바인딩만 다시 적용:
#       STEP_INSTALL=0 STEP_GHOSTTY=0 STEP_SHELL=0 ./herdr-setup.sh

set -euo pipefail

# ============================================================== 단계 토글
# 끄려면 0으로 바꾸거나 해당 줄을 주석 처리할 것 (주석 처리해도 꺼진다).

STEP_INSTALL=${STEP_INSTALL:-1}   # [1] Homebrew로 herdr, Ghostty 설치
STEP_KEYS=${STEP_KEYS:-1}         # [2] herdr 키 바인딩
STEP_GHOSTTY=${STEP_GHOSTTY:-1}   # [3] Ghostty 설정
STEP_SHELL=${STEP_SHELL:-1}       # [4] zsh alias
STEP_SKILL=${STEP_SKILL:-1}       # [5] herdr 에이전트 스킬
STEP_CLAUDE=${STEP_CLAUDE:-1}     # [6] Claude Code 상태줄 · 탭 이름 hook
STEP_CODEX=${STEP_CODEX:-1}       # [7] Codex 커스텀 상태줄

# ============================================================== 공용 함수

info() { printf '\033[1;34m==>\033[0m %s\n' "$1"; }
skip() { printf '    %s\n' "$1"; }
off()  { printf '\033[2m--- %s (건너뜀)\033[0m\n' "$1"; }

# 위 토글은 주석 처리될 수 있으므로 항상 기본값 0으로 읽는다.
enabled() { [[ ${!1:-0} == 1 ]]; }

# 대상 경로에 원하는 내용을 배치한다. 이미 같은 내용이면 아무것도 하지 않고,
# 다른 내용이면 <파일>.bak.<타임스탬프> 로 백업한 뒤 교체한다.
install_file() {
  local dest=$1 content=$2

  mkdir -p "$(dirname "$dest")"

  if [[ -f $dest ]] && [[ $(cat "$dest") == "$content" ]]; then
    skip "이미 최신: $dest"
    return
  fi

  if [[ -f $dest ]]; then
    local backup="$dest.bak.$(date +%Y%m%d%H%M%S)"
    cp "$dest" "$backup"
    skip "백업: $backup"
  fi

  printf '%s\n' "$content" > "$dest"
  skip "작성: $dest"
}

# 검증에 실패한 단계를 기록해 마지막에 한 번에 알린다. 중간에 죽으면 뒤 단계가
# 통째로 건너뛰어지므로, 실패해도 끝까지 간 뒤 종료 코드로 알린다.
FAILED=""

# .zshrc 에 절대경로를 써넣어야 하므로 레포를 어디에 클론했든 맞게 잡는다.
HERE=$(cd "$(dirname "$0")" && pwd)

# ============================================================== [1] 설치

if enabled STEP_INSTALL; then
  info "[1] 설치"

  if ! command -v brew >/dev/null 2>&1; then
    echo "Homebrew가 필요하다. 먼저 설치할 것:" >&2
    echo '  /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"' >&2
    exit 1
  fi

  if brew list --formula herdr >/dev/null 2>&1; then
    skip "herdr: 이미 설치됨 ($(herdr --version))"
  else
    brew install herdr
  fi

  if brew list --cask ghostty >/dev/null 2>&1; then
    skip "Ghostty: 이미 설치됨"
  else
    brew install --cask ghostty
  fi
else
  off "[1] 설치"
fi

# ============================================================== [2] 키 바인딩
#
# prefix = cmd+p
#
#            생성            제거
#   pane     prefix+p        prefix+shift+p
#   tab      prefix+t        prefix+shift+t
#   space    prefix+s        prefix+shift+s
#   worktree prefix+w        prefix+shift+w
#
# 위 8개에 자리를 뺏긴 기본 바인딩은 빈 문자열로 비워야 한다. 비우지 않으면
# 충돌로 config 파싱이 실패하고 herdr가 조용히 기본값(ctrl+b)으로 돌아간다.

if enabled STEP_KEYS; then
  info "[2] herdr 키 바인딩"
  install_file "$HOME/.config/herdr/config.toml" 'onboarding = false

# Ghostty 테마(Catppuccin Mocha)와 같은 계열로 맞춘다. 기본값과 같지만
# 기본값이 바뀌어도 pane 배경과 사이드바·탭 색이 따로 놀지 않게 적어둔다.
[theme]
name = "catppuccin"

# 사진(herdr.dev 히어로) 처럼: 배경은 푸른 기 없는 짙은 회색, 강조색은 라벤더(mauve)
[theme.custom]
accent        = "#cba6f7"
mauve         = "#cba6f7"
panel_bg      = "#141418"
sidebar_bg    = "#17171c"
active_row_bg = "#1e1e24"
selection_bg  = "#2a2a32"
surface0      = "#26262d"
surface1      = "#33333b"
surface_dim   = "#1a1a1f"
overlay0      = "#5c5c66"
overlay1      = "#76767f"
text          = "#d4d4dc"
subtext0      = "#9a9aa4"
green         = "#a6e3a1"
teal          = "#94e2d5"
yellow        = "#f9e2af"
red           = "#f38ba8"

[ui]
agent_panel_sort = "spaces"

[keys]
# Ghostty가 cmd+a(select_all), cmd+d(new_split)를 이미 잡고 있어서 그쪽으로는
# 키가 내려오지 않는다. cmd+p는 Ghostty에 바인딩이 없어 그대로 통과한다.
prefix = "cmd+p"

# 생성/제거를 같은 글자로 묶는다: 생성은 prefix+<키>, 제거는 prefix+shift+<키>.
#   p = pane, t = tab, s = space(workspace), w = worktree
split_vertical  = "prefix+p"
close_pane      = "prefix+shift+p"
new_tab         = "prefix+t"
close_tab       = "prefix+shift+t"
new_workspace   = "prefix+s"
close_workspace = "prefix+shift+s"
new_worktree    = "prefix+w"
remove_worktree = "prefix+shift+w"

# prefix+s를 new_workspace에 내주고 macOS 앱 설정 관례인 쉼표로 옮긴다.
settings = "prefix+comma"

# 위 바인딩에 키를 뺏긴 나머지. 비워두지 않으면 충돌한다.
previous_tab     = ""  # 원래 prefix+p
workspace_picker = ""  # 원래 prefix+w
rename_pane      = ""  # 원래 prefix+shift+p
rename_tab       = ""  # 원래 prefix+shift+t
rename_workspace = ""  # 원래 prefix+shift+w

# goto는 prefix+g 기본값 그대로 살아있다 (worktree가 w로 옮겨가면서 g가 비었다).'
  if ! herdr config check; then
    FAILED="$FAILED [2]"
    skip "경고: config check 실패 — 위 출력을 확인할 것"
  fi
else
  off "[2] herdr 키 바인딩"
fi

# ============================================================== [3] Ghostty 설정
#
# 파일명이 config가 아니라 config.ghostty인 점에 주의. Ghostty 1.3.1에서는
# 이 이름도 로드되는 것을 ghostty +show-config 로 확인했다. 업그레이드 후
# 설정이 안 먹으면 파일명을 config로 바꿔볼 것.

if enabled STEP_GHOSTTY; then
  info "[3] Ghostty 설정"
  install_file "$HOME/.config/ghostty/config.ghostty" '# Opaque background
background-opacity = 1
font-size = 18
theme = Catppuccin Mocha
background = #141418
split-divider-color = #3A3F4B

# Cursor: keep a static block cursor even with shell integration enabled
cursor-style = block
cursor-style-blink = false
shell-integration-features = no-cursor

# Notify only for long commands that finish while Ghostty is unfocused
notify-on-command-finish = unfocused
notify-on-command-finish-action = no-bell,notify
notify-on-command-finish-after = 30s

# Keep stable updates visible without silently changing the brew-installed app
auto-update = check
auto-update-channel = stable

# Splits
keybind = super+d=new_split:right
keybind = super+alt+arrow_left=goto_split:left
keybind = super+alt+arrow_right=goto_split:right
keybind = super+alt+arrow_up=goto_split:up
keybind = super+alt+arrow_down=goto_split:down
keybind = super+shift+==equalize_splits

# Tabs
keybind = super+arrow_left=previous_tab
keybind = super+arrow_right=next_tab'
else
  off "[3] Ghostty 설정"
fi

# ============================================================== [4] 셸

if enabled STEP_SHELL; then
  info "[4] 셸"

  if grep -q '^alias hd=' "$HOME/.zshrc" 2>/dev/null; then
    skip "이미 있음: alias hd"
  else
    printf '\n# Launch herdr with hd\nalias hd="herdr"\n' >> "$HOME/.zshrc"
    skip '추가: alias hd="herdr" -> ~/.zshrc'
  fi

  # 새 셸(= 새 herdr 페인)이 열릴 때마다 스킬을 바이너리와 맞춘다. 13ms 쯤 걸리고
  # 바뀐 게 없으면 아무것도 출력하지 않는다. 에이전트 종류를 가리지 않는다는 게
  # 각 에이전트의 세션 훅에 따로 넣는 것보다 나은 점이다.
  #
  # 레포 경로를 절대경로로 박으므로 레포를 옮기면 이 줄이 헛주소를 가리킨다.
  # 그때 조용히 건너뛰면 동기화가 멈춘 걸 눈치챌 방법이 없다. herdr 는 스킬이
  # 낡아도 조용히 틀리므로, 여기서만큼은 없을 때 시끄럽게 알린다.
  if grep -q 'sync-skill.sh' "$HOME/.zshrc" 2>/dev/null; then
    skip "이미 있음: 스킬 동기화"
  else
    printf '\n# Keep the herdr agent skill in sync with the installed binary\nif [ -x "%s/sync-skill.sh" ]; then\n  "%s/sync-skill.sh"\nelse\n  echo "herdr-setup 이 %s 에 없다. herdr 스킬 동기화가 꺼져 있음 (옮긴 위치에서 herdr-setup.sh 를 다시 실행할 것)." >&2\nfi\n' \
      "$HERE" "$HERE" "$HERE" >> "$HOME/.zshrc"
    skip "추가: 스킬 동기화 -> ~/.zshrc"
  fi
else
  off "[4] 셸"
fi

# ============================================================== [5] 에이전트 스킬
#
# 코딩 에이전트가 herdr CLI로 페인/탭/워크스페이스를 다루게 해주는 스킬.
# 정본은 설치된 바이너리다 (`herdr --skill`). GitHub 에서 받아오면 brew 로 깐
# 버전과 어긋나므로 쓰지 않는다. 실제 작업은 sync-skill.sh 가 한다.
#
# 스킬은 HERDR_ENV=1 일 때만 동작하므로 herdr 페인 안에서 에이전트를 띄울 것.

if enabled STEP_SKILL; then
  info "[5] herdr 에이전트 스킬"

  if ! command -v herdr >/dev/null 2>&1; then
    skip "건너뜀: herdr 가 없다 ([1] 단계를 켜고 다시 실행할 것)"
  else
    out=$("$HERE/sync-skill.sh")
    skip "${out:-이미 최신: ~/.agents/skills/herdr}"
  fi
else
  off "[5] herdr 에이전트 스킬"
fi

# ============================================================== [6] Claude Code
#
# herdr 에서 Claude Code 를 여러 개 돌릴 때 pane 을 구분하기 쉽게 한다.
#
#   상태줄 (claude/statusline-command.sh -> ~/.claude/statusline-command.sh)
#     1: Horang 🐯 · pane 색 점(HERDR_PANE_ID 로 고정) · 세션 제목 · workspace/tab
#     2: 경로(~/…/마지막 3단계) · 브랜치 · PR
#     3: 모델·effort · ctx 사용 % · 5h/7d 한도 남은 % + 리셋까지 시간
#
#   탭 이름 (claude/herdr-auto-label.sh -> ~/.claude/hooks/)
#     UserPromptSubmit · Stop 때 Claude 가 정한 터미널 제목을 탭 이름으로 붙인다.
#     탭 이름이 숫자(자동 생성)이거나 전에 이 hook 이 붙인 이름일 때만 바꾼다.
#
# settings.json 은 통째로 덮지 않고 statusLine 과 hook 두 개만 jq 로 합친다.
# 다른 statusLine 이 이미 있으면 덮지 않는다.

if enabled STEP_CLAUDE; then
  info "[6] Claude Code 상태줄 · 탭 이름"

  if ! command -v jq >/dev/null 2>&1 && command -v brew >/dev/null 2>&1; then
    brew install jq
  fi

  if ! command -v jq >/dev/null 2>&1; then
    FAILED="$FAILED [6]"
    skip "경고: jq 가 없다 — 상태줄과 hook 이 jq 를 쓴다"
  else
    install_file "$HOME/.claude/statusline-command.sh" "$(cat "$HERE/claude/statusline-command.sh")"
    install_file "$HOME/.claude/hooks/herdr-auto-label.sh" "$(cat "$HERE/claude/herdr-auto-label.sh")"
    chmod +x "$HOME/.claude/hooks/herdr-auto-label.sh"

    settings="$HOME/.claude/settings.json"
    [[ -s $settings ]] || echo '{}' > "$settings"
    # statusLine 은 비어 있거나 이미 이 레포 것일 때만 넣는다. 다른 상태줄이 있으면 둔다.
    other=$(jq -r '.statusLine.command // "" | select(. != "" and (contains("statusline-command.sh") | not))' "$settings" 2>/dev/null || true)
    [[ -n $other ]] && skip "다른 statusLine 이 있어 그대로 둔다: $other"
    merged=$(jq \
      --arg sl "sh \"$HOME/.claude/statusline-command.sh\"" \
      --arg hk "sh \"$HOME/.claude/hooks/herdr-auto-label.sh\"" '
      (if ((.statusLine.command // "") | . == "" or contains("statusline-command.sh"))
       then .statusLine = {type: "command", command: $sl} else . end)
      | reduce ("UserPromptSubmit", "Stop") as $e (.;
          .hooks[$e] = ((.hooks[$e] // [])
            | if any(.[]?.hooks[]?; (.command // "") | contains("herdr-auto-label")) then .
              else . + [{matcher: "*", hooks: [{type: "command", command: $hk, timeout: 5}]}] end))
      ' "$settings") || merged=""
    if [[ -n $merged ]]; then
      install_file "$settings" "$merged"
    else
      FAILED="$FAILED [6]"
      skip "경고: settings.json 을 합치지 못했다 — JSON 이 맞는지 확인할 것"
    fi
  fi
else
  off "[6] Claude Code 상태줄 · 탭 이름"
fi

# ============================================================== [7] Codex
#
# Codex 의 실험 기능 Custom status line 에 MCP 제공자를 연결한다.
# 좁은 pane 의 footer 높이 제한에 맞춰 Claude 상태줄 정보를 두 줄로 압축한다.

if enabled STEP_CODEX; then
  info "[7] Codex 상태줄"
  codex_config="$HOME/.codex/config.toml"
  mkdir -p "$(dirname "$codex_config")"
  [[ -f $codex_config ]] || : > "$codex_config"

  # macOS 기본 python3(3.9)는 tomllib가 없다. 없거나 낮으면 Homebrew Python을 설치한다
  py=python3
  if ! "$py" -c 'import tomllib' >/dev/null 2>&1 && command -v brew >/dev/null 2>&1; then
    # PATH 순서와 무관하게 방금 설치한 python3를 쓴다
    brew install python && py="$(brew --prefix)/bin/python3"
  fi
  if ! command -v "$py" >/dev/null 2>&1 || ! "$py" -c 'import tomllib' >/dev/null 2>&1; then
    FAILED="$FAILED [7]"
    skip "경고: Python 3.11 이상이 필요하다"
  elif command -v codex >/dev/null 2>&1 && ! codex features list 2>/dev/null | grep '^tui_extensions_statusline ' >/dev/null; then
    FAILED="$FAILED [7]"
    skip "경고: Custom status line 을 지원하는 Codex 버전이 필요하다"
  else
    install_file "$HOME/.codex/herdr-statusline.py" "$(cat "$HERE/codex/herdr-statusline.py")"
    if codex_merged=$("$py" "$HERE/codex/merge-config.py" "$codex_config" "$HOME/.codex/herdr-statusline.py"); then
      install_file "$codex_config" "$codex_merged"
      if command -v codex >/dev/null 2>&1 && ! codex --strict-config --version >/dev/null 2>&1; then
        FAILED="$FAILED [7]"
        skip "경고: Codex 설정 검증 실패 — config.toml 을 확인할 것"
      fi
    else
      FAILED="$FAILED [7]"
      skip "경고: Codex 설정을 합치지 못했다"
    fi
  fi
else
  off "[7] Codex 상태줄"
fi

# ============================================================== 마무리

info "완료"
cat <<'EOF'

    적용하려면:
      source ~/.zshrc                 # [4] alias · 스킬 동기화
      herdr server reload-config      # [2] herdr 서버가 이미 실행 중일 때만
      Ghostty 재시작 또는 cmd+shift+, # [3] Ghostty 설정 reload
      에이전트를 herdr 페인에서 실행   # [5] 스킬은 HERDR_ENV=1 에서만 동작
      Claude Code 새로 띄우기          # [6] 상태줄 · hook
      codex --no-daemon 새 스레드       # [7] Custom status line 확인

    herdr prefix 는 cmd+p. 도움말은 cmd+p 다음 ? 를 누를 것.
EOF

if [[ -n $FAILED ]]; then
  printf '\n\033[1;31m실패한 단계:%s\033[0m 위 출력을 확인할 것.\n' "$FAILED" >&2
  exit 1
fi
