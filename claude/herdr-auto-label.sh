#!/bin/sh
# Claude Code가 정한 터미널 제목(작업 요약)을 herdr 탭 이름으로 붙인다.
# - 탭에 pane 이 하나일 때만, 그리고 탭 이름이 숫자(자동 생성)이거나
#   이전에 이 스크립트가 붙인 이름일 때만 바꾼다.
#   사용자가 직접 바꾼 이름은 건드리지 않는다.
# - UserPromptSubmit / Stop hook에서 호출된다.

cat >/dev/null 2>&1   # hook stdin 비우기
[ "${HERDR_ENV:-}" = 1 ] || exit 0
[ -n "${HERDR_PANE_ID:-}" ] || exit 0
command -v herdr >/dev/null 2>&1 && command -v jq >/dev/null 2>&1 || exit 0

title="$(herdr pane get "$HERDR_PANE_ID" 2>/dev/null | jq -r '.result.pane.terminal_title_stripped // empty')"
case "$title" in ""|"Claude Code"|claude) exit 0 ;; esac
# herdr 는 긴 탭 이름을 말없이 잘라내므로 화면 폭 기준으로 미리 줄인다(… 는 붙이지 않음).
# 한글·CJK·전각은 2칸으로 센다. MAX_COLS 로 조절.
MAX_COLS=${HERDR_TAB_MAX_COLS:-22}
title="$(printf '%s' "$title" | jq -Rr --argjson max "$MAX_COLS" '
  def cw: if (. >= 4352 and . <= 4447) or (. >= 11904 and . <= 42191)
            or (. >= 44032 and . <= 55203) or (. >= 63744 and . <= 64255)
            or (. >= 65280 and . <= 65376) then 2 else 1 end;
  explode as $c
  | if ($c | map(cw) | add) <= $max then $c | implode
    else reduce $c[] as $x ({w: 0, out: [], done: false};
           if .done then . elif .w + ($x | cw) <= $max then .w += ($x | cw) | .out += [$x] else .done = true end)
         | (.out | implode | sub(" +$"; ""))
    end')"

tab_id="$(herdr pane get "$HERDR_PANE_ID" 2>/dev/null | jq -r '.result.pane.tab_id // empty')"
[ -n "$tab_id" ] || exit 0
tab_json="$(herdr tab get "$tab_id" 2>/dev/null)"
# 한 탭에 pane 이 여럿이면 각 pane 의 hook 이 서로 이름을 뒤집으므로 pane 이 하나일 때만 바꾼다
[ "$(printf '%s\n' "$tab_json" | jq -r '.result.tab.pane_count // 0')" = 1 ] || exit 0
label="$(printf '%s\n' "$tab_json" | jq -r '.result.tab.label // empty')"
[ "$label" = "$title" ] && exit 0

state_dir="$HOME/.cache/herdr-auto-label"
state="$state_dir/$(printf '%s' "$tab_id" | tr ':' '_')"
prev="$(cat "$state" 2>/dev/null)"

if printf '%s' "$label" | grep -qE '^[0-9]+$' || [ "$label" = "$prev" ]; then
  herdr tab rename "$tab_id" "$title" >/dev/null 2>&1 || exit 0
  mkdir -p "$state_dir" && printf '%s' "$title" > "$state"
fi
exit 0
