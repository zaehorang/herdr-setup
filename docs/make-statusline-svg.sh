#!/bin/sh
# README 용 상태줄 예시 이미지(docs/statusline.svg)를 만든다.
#   ./docs/make-statusline-svg.sh
# 예시 값을 claude/statusline-command.sh 에 그대로 넣고, 나온 색 출력(ANSI)을 SVG 로 바꾼다.
# 실제 홈·herdr·한도 값은 쓰지 않는다: 임시 HOME 과 가짜 herdr 명령으로 돌린다.
# 필요: sh, jq, git
set -eu

repo="$(cd "$(dirname "$0")/.." && pwd)"
out="$repo/docs/statusline.svg"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

# 임시 HOME 안에 브랜치가 main 인 git 저장소를 만들어 경로·브랜치 줄을 채운다
work="$tmp/home/work/Career/_source/Resume"
mkdir -p "$work" "$tmp/home/.claude" "$tmp/bin"
git -C "$work" init -q -b main

# 상태줄이 부르는 herdr 명령을 흉내 내 workspace/tab 이름을 돌려준다
cat > "$tmp/bin/herdr" <<'EOF'
#!/bin/sh
case "$1 $2" in
  "pane get")      echo '{"result":{"pane":{"workspace_id":"w1","tab_id":"t1"}}}' ;;
  "workspace get") echo '{"result":{"workspace":{"label":"Career"}}}' ;;
  "tab get")       echo '{"result":{"tab":{"label":"이력서·포트폴리오"}}}' ;;
esac
EOF
chmod +x "$tmp/bin/herdr"

now=$(date +%s)
input="$(jq -n --arg cwd "$work" --argjson now "$now" '{
  session_name: "이력서·포트폴리오",
  cwd: $cwd,
  model: {display_name: "Opus 5.5"},
  effort: {level: "medium"},
  context_window: {current_usage: {}, used_percentage: 23},
  rate_limits: {
    five_hour: {used_percentage: 8,  resets_at: ($now + 4*3600 + 48*60 + 30)},
    seven_day: {used_percentage: 59, resets_at: ($now + 3*86400 + 11*3600 + 30)}
  },
  pr: {number: 12, review_state: "approved"}
}')"

# HERDR_PANE_ID 는 pane 색 점을 고르는 값일 뿐이다
ansi="$(printf '%s\n' "$input" | HOME="$tmp/home" PATH="$tmp/bin:$PATH" \
  HERDR_ENV=1 HERDR_PANE_ID=example sh "$repo/claude/statusline-command.sh")"

# ANSI 색 코드를 SVG <tspan> 으로 바꾼다. 쓰는 코드: 0 1 2 31-37 38;5;N
printf '%s\n' "$ansi" | jq -Rrs '
  # 연속 공백이 한 칸으로 줄지 않도록 공백은 NBSP 로 쓴다
  def esc: gsub("&"; "&amp;") | gsub("<"; "&lt;") | gsub(">"; "&gt;") | gsub(" "; "&#160;");
  def base: {"31":"#f38ba8","32":"#a6e3a1","33":"#f9e2af","34":"#89b4fa",
             "35":"#cba6f7","36":"#94e2d5","37":"#cdd6f4"};
  def xterm($n):
    if $n < 16 then "#cdd6f4"
    elif $n < 232 then
      [(($n - 16) / 36 | floor), (($n - 16) / 6 | floor) % 6, ($n - 16) % 6]
      | map(if . == 0 then 0 else 55 + 40 * . end)
      | "#" + (map(. as $v | "0123456789abcdef" | .[($v/16|floor):($v/16|floor)+1] + .[($v%16):($v%16)+1]) | join(""))
    else ($n - 232) * 10 + 8 | . as $v
      | "#" + ("0123456789abcdef" | (.[($v/16|floor):($v/16|floor)+1] + .[($v%16):($v%16)+1]) * 3)
    end;
  def line:
    reduce (match("\u001b\\[([0-9;]*)m|([^\u001b]+)"; "g")) as $m
      ({fg: null, dim: false, bold: false, out: ""};
       if $m.captures[0].string != null then
         ($m.captures[0].string | split(";") | map(select(. != ""))) as $codes
         | if ($codes | length) == 0 or $codes == ["0"] then .fg = null | .dim = false | .bold = false
           else reduce range(0; $codes | length) as $i (.;
             $codes[$i] as $c
             | if $c == "0" then .fg = null | .dim = false | .bold = false
               elif $c == "1" then .bold = true
               elif $c == "2" then .dim = true
               elif $c == "38" then .fg = xterm($codes[$i + 2] | tonumber)
               elif $i >= 2 and $codes[$i - 2] == "38" then .
               elif base[$c] then .fg = base[$c]
               else . end)
           end
       else
         .out += "<tspan fill=\"\(.fg // "#cdd6f4")\""
           + (if .dim then " fill-opacity=\"0.7\"" else "" end)
           + (if .bold then " font-weight=\"bold\"" else "" end)
           + ">\($m.captures[1].string | esc)</tspan>"
       end)
    | .out;
  split("\n") | map(select(. != "")) as $lines
  | ($lines | length) as $n
  | "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"640\" height=\"\(24 + $n * 24)\" viewBox=\"0 0 640 \(24 + $n * 24)\">",
    "<rect width=\"100%\" height=\"100%\" rx=\"8\" fill=\"#141418\"/>",
    "<g font-family=\"ui-monospace, SFMono-Regular, Menlo, Consolas, monospace\" font-size=\"14\" xml:space=\"preserve\">",
    ($lines | to_entries[] | "<text x=\"18\" y=\"\(30 + .key * 24)\">\(.value | line)</text>"),
    "</g>",
    "</svg>"
' > "$out"

echo "만듦: $out"
