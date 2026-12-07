#!/bin/sh
# Claude Code status line (3줄)
#   1: Horang 🐯 · pane 색 태그 · 세션 제목 · herdr 위치(workspace/tab)
#   2: cwd(긴 경로는 ~/…/마지막 3단계) · git branch · PR
#   3: 모델·effort · ctx 사용 % · 5h/7d 한도 남은 % + 리셋까지 시간

input=$(cat)
# 오케스트레이터(herdr-dispatch 등)가 한도를 읽을 수 있게 rate_limits를 파일로 남긴다.
# 여러 세션이 동시에 쓰므로 임시 파일에 쓴 뒤 mv 로 바꿔치기하고, 값이 없으면 건드리지 않는다.
rl_tmp="$HOME/.claude/rate-limits.json.$$"
if printf '%s\n' "$input" | jq -ce 'select(.rate_limits != null) | {at: (now|floor), rate_limits: .rate_limits}' 2>/dev/null > "$rl_tmp"; then
  mv -f "$rl_tmp" "$HOME/.claude/rate-limits.json"
else
  rm -f "$rl_tmp"
fi

cwd="$(printf '%s\n' "$input" | jq -r '.workspace.current_dir // .cwd // empty')"
[ -z "$cwd" ] && cwd="$(pwd)"
# ~ 축약 후, 4단계 이상이면 ~/…/마지막 3단계만 남김
case $cwd in
  "$HOME"|"$HOME"/*) short="~${cwd#"$HOME"}" ;;
  *) short=$cwd ;;
esac
dir="$(printf '%s\n' "$short" | awk -F/ '{
  if (NF > 4) { print $1 "/…/" $(NF-2) "/" $(NF-1) "/" $NF } else { print }
}')"

branch="$(git -C "$cwd" --no-optional-locks branch --show-current 2>/dev/null)"

model="$(printf '%s\n' "$input" | jq -r '
  [.model.display_name // empty, .effort.level // empty] | map(select(. != "")) | join("·")')"

title="$(printf '%s\n' "$input" | jq -r '.session_name // empty')"

# 남은 %가 20 이하면 노랑, 10 이하면 빨강, 그 외는 기본 색($2)
# 리셋 시각(epoch)이 있으면 (남은시간) 을 붙임
now=$(date +%s)
fmt_pct() { # label remaining default_color resets_at
  label=$1; left=$2; color=$3; reset=$4
  if [ "$left" -le 10 ]; then color="31"; elif [ "$left" -le 20 ]; then color="33"; fi
  rem=""
  if [ -n "$reset" ] && [ "$reset" -gt "$now" ]; then
    s=$((reset - now)); d=$((s / 86400)); h=$((s % 86400 / 3600)); m=$((s % 3600 / 60))
    if [ "$d" -gt 0 ]; then rem="(${d}d${h}h)"; elif [ "$h" -gt 0 ]; then rem="(${h}h${m}m)"; else rem="(${m}m)"; fi
  fi
  printf "  \033[2;%sm%s %s%%%s\033[0m" "$color" "$label" "$left" "$rem"
}

# 컨텍스트는 사용한 %로 표시 (used_percentage 가 없으면 100 - remaining_percentage)
ctx_used="$(printf '%s\n' "$input" | jq -r '.context_window | if .current_usage == null then empty
  else (.used_percentage // (if .remaining_percentage == null then null else 100 - .remaining_percentage end)
        | if . == null then empty else round end) end')"
read -r h5_left h5_reset d7_left d7_reset <<EOF
$(printf '%s\n' "$input" | jq -r '.rate_limits as $r | [
  ($r.five_hour.used_percentage // null | if . == null then "-" else (100 - . | round) end),
  ($r.five_hour.resets_at // "-"),
  ($r.seven_day.used_percentage // null | if . == null then "-" else (100 - . | round) end),
  ($r.seven_day.resets_at // "-")] | map(tostring) | join(" ")')
EOF

pr="$(printf '%s\n' "$input" | jq -r 'if .pr.number then "#\(.pr.number)" + (if .pr.review_state then " \(.pr.review_state)" else "" end) else empty end')"

# herdr pane이면 pane ID로 색을 고정하고, workspace/tab 이름을 조회
loc=""
chip_color=""
if [ "${HERDR_ENV:-}" = 1 ] && [ -n "${HERDR_PANE_ID:-}" ]; then
  palette="203 208 220 114 80 75 141 211 179 109"
  idx=$(( $(printf '%s' "$HERDR_PANE_ID" | cksum | cut -d' ' -f1) % 10 + 1 ))
  chip_color=$(echo $palette | cut -d' ' -f$idx)
  # HERDR_TAB_ID 등은 pane 을 옮기면 낡으므로 현재 위치를 pane 에서 다시 읽는다
  read -r ws_id tab_id <<EOF2
$(herdr pane get "$HERDR_PANE_ID" 2>/dev/null | jq -r '.result.pane | "\(.workspace_id // "") \(.tab_id // "")"')
EOF2
  ws="$(herdr workspace get "$ws_id" 2>/dev/null | jq -r '.result.workspace.label // empty')"
  tab="$(herdr tab get "$tab_id" 2>/dev/null | jq -r '.result.tab.label // empty')"
  loc="$(printf '%s/%s' "$ws" "$tab")"
fi

# 1줄: 이름 · 색 태그 · 제목 · 위치
printf "\033[2;33mHorang \xf0\x9f\x90\xaf\033[0m"
[ -n "$chip_color" ] && printf "  \033[38;5;%sm●\033[0m" "$chip_color"
[ -n "$title" ] && printf " \033[1m%s\033[0m" "$title"
[ -n "$loc" ] && printf "  \033[2m%s\033[0m" "$loc"
echo ""

# 2줄: 경로 · 브랜치 · PR
printf "\033[2;34m%s\033[0m" "$dir"
[ -n "$branch" ] && printf "  \033[2;35m%s\033[0m" "$branch"
[ -n "$pr" ] && printf "  \033[2;33m%s\033[0m" "$pr"
echo ""

# 3줄: 모델 · 컨텍스트 · 한도
[ -n "$model" ] && printf "\033[2;32m%s\033[0m" "$model"
# ctx: 사용 80% 이상이면 노랑, 90% 이상이면 빨강
if [ -n "$ctx_used" ]; then
  c=36; if [ "$ctx_used" -ge 90 ]; then c=31; elif [ "$ctx_used" -ge 80 ]; then c=33; fi
  printf "  \033[2;%sm%s %s%%\033[0m" "$c" "ctx" "$ctx_used"
fi
[ "$h5_left" != "-" ] && fmt_pct "5h" "$h5_left" "35" "$([ "$h5_reset" != "-" ] && echo "$h5_reset")"
[ "$d7_left" != "-" ] && fmt_pct "7d" "$d7_left" "35" "$([ "$d7_reset" != "-" ] && echo "$d7_reset")"
echo ""
