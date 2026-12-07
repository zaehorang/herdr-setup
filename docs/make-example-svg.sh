#!/bin/sh
# README 용 예시 그림 두 장을 만든다.
#   docs/statusline.svg  상태줄 3줄
#   docs/screen.svg      herdr 전체 화면 (사이드바 · 탭 · 대화 · 상태줄)
#   ./docs/make-example-svg.sh
# 상태줄은 예시 값을 claude/statusline-command.sh 에 그대로 넣고, 나온 색 출력(ANSI)을 SVG 로 바꾼다.
# 전체 화면의 사이드바·탭·대화는 herdr-setup.sh 의 테마 색으로 그린 예시 그림이다.
# 실제 홈·herdr·한도 값은 쓰지 않는다: 임시 HOME 과 가짜 herdr 명령으로 돌린다.
# 필요: sh, jq, git
set -eu

repo="$(cd "$(dirname "$0")/.." && pwd)"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

# 임시 HOME 안에 브랜치가 main 인 git 저장소를 만들어 경로·브랜치 줄을 채운다
work="$tmp/home/work/blog/web/src"
mkdir -p "$work" "$tmp/home/.claude" "$tmp/bin"
git -C "$work" init -q -b main

# 상태줄이 부르는 herdr 명령을 흉내 내 workspace/tab 이름을 돌려준다
cat > "$tmp/bin/herdr" <<'EOF'
#!/bin/sh
case "$1 $2" in
  "pane get")      echo '{"result":{"pane":{"workspace_id":"w1","tab_id":"t1"}}}' ;;
  "workspace get") echo '{"result":{"workspace":{"label":"blog"}}}' ;;
  "tab get")       echo '{"result":{"tab":{"label":"검색 자동완성"}}}' ;;
esac
EOF
chmod +x "$tmp/bin/herdr"

now=$(date +%s)
input="$(jq -n --arg cwd "$work" --argjson now "$now" '{
  session_name: "검색 자동완성",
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

# ANSI 색 코드를 SVG <tspan> 으로 바꾸는 jq 함수. 쓰는 코드: 0 1 2 31-37 38;5;N
# esc 와 line 을 두 그림이 같이 쓴다.
defs='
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
  def font: "font-family=\"ui-monospace, SFMono-Regular, Menlo, Consolas, monospace\" font-size=\"14\" xml:space=\"preserve\"";
'
status_lines="$(printf '%s\n' "$ansi" | jq -Rs "$defs"' split("\n") | map(select(. != "") | line)')"

# 상태줄 그림
jq -nr --argjson lines "$status_lines" "$defs"'
  ($lines | length) as $n
  | "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"640\" height=\"\(24 + $n * 24)\" viewBox=\"0 0 640 \(24 + $n * 24)\">",
    "<rect width=\"100%\" height=\"100%\" rx=\"8\" fill=\"#141418\"/>",
    "<g \(font)>",
    ($lines | to_entries[] | "<text x=\"18\" y=\"\(30 + .key * 24)\">\(.value)</text>"),
    "</g>",
    "</svg>"
' > "$repo/docs/statusline.svg"

# 전체 화면 그림. 색은 herdr-setup.sh 의 [theme.custom] 값
jq -nr --argjson lines "$status_lines" "$defs"'
  def t($x; $y; $fill; $s): "<text x=\"\($x)\" y=\"\($y)\" fill=\"\($fill)\">\($s | esc)</text>";
  def tb($x; $y; $fill; $s): "<text x=\"\($x)\" y=\"\($y)\" fill=\"\($fill)\" font-weight=\"bold\">\($s | esc)</text>";
  def tr($x; $y; $fill; $s): "<text x=\"\($x)\" y=\"\($y)\" fill=\"\($fill)\" text-anchor=\"end\">\($s | esc)</text>";
  def rect($x; $y; $w; $h; $fill): "<rect x=\"\($x)\" y=\"\($y)\" width=\"\($w)\" height=\"\($h)\" fill=\"\($fill)\"/>";
  {text: "#d4d4dc", sub: "#9a9aa4", ov0: "#5c5c66", ov1: "#76767f", accent: "#cba6f7",
   yellow: "#f9e2af", panel: "#141418", side: "#17171c", row: "#1e1e24", surf0: "#26262d", surf1: "#33333b"} as $c
  | 1000 as $W | 600 as $H | 232 as $X
  | "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"\($W)\" height=\"\($H)\" viewBox=\"0 0 \($W) \($H)\">",
    "<rect width=\"100%\" height=\"100%\" rx=\"8\" fill=\"\($c.panel)\"/>",
    "<path d=\"M8 0 H220 V\($H) H8 A8 8 0 0 1 0 \($H - 8) V8 A8 8 0 0 1 8 0 Z\" fill=\"\($c.side)\"/>",
    "<g \(font)>",
    # 사이드바: spaces
    t(10; 28; $c.ov0; "spaces"),
    rect(0; 44; 220; 26; $c.row),
    t(10; 62; $c.ov1; "○"), tb(30; 62; $c.text; "blog"),
    t(10; 86; $c.ov1; "○"), t(30; 86; $c.sub; "api-server"),
    t(30; 110; $c.ov0; "feature/login"),
    t(10; 134; $c.yellow; "●"), t(30; 134; $c.sub; "notes"),
    t(10; 318; $c.ov0; "new"), tr(210; 318; $c.ov0; "menu"),
    # 사이드바: agents
    t(10; 362; $c.ov0; "agents"), tr(210; 362; $c.ov0; "grouped"),
    rect(0; 380; 220; 50; $c.row),
    t(10; 398; $c.ov1; "○"), tb(30; 398; $c.text; "blog"), t(72; 398; $c.ov0; "· 검색 자동완성"),
    t(30; 422; $c.ov0; "claude"),
    t(10; 454; $c.ov1; "○"), t(30; 454; $c.sub; "api-server"), t(124; 454; $c.ov0; "· 로그인 …"),
    t(30; 478; $c.ov0; "codex"),
    t(10; 510; $c.yellow; "●"), t(30; 510; $c.sub; "notes"), t(80; 510; $c.ov0; "· 회의록 정리"),
    t(30; 534; $c.ov0; "claude"),
    tr(210; 588; $c.ov0; "«"),
    # 탭 줄
    rect($X; 2; 80; 22; $c.surf0), t($X + 36; 18; $c.ov1; "1"),
    rect($X + 88; 2; 130; 22; $c.accent), tb($X + 100; 18; $c.panel; "검색 자동완성"),
    t($X + 232; 18; $c.ov0; "+"),
    # 대화
    rect($X; 60; $W - $X; 26; $c.row),
    t($X + 8; 78; $c.ov1; "›"), t($X + 26; 78; $c.text; "검색창에 자동완성 붙여줘"),
    t($X + 26; 118; $c.sub; "Read 2 files, edited 2 files, ran 1 shell command"),
    t($X + 8; 154; $c.text; "●"), t($X + 26; 154; $c.text; "검색창에 자동완성을 붙였어요. 입력이 멈추고 0.2초 뒤에 요청해요."),
    t($X + 26; 178; $c.text; "- SearchBox.tsx 에 디바운스와 추천 목록 추가"),
    t($X + 26; 202; $c.text; "- 테스트 2개 추가, 모두 통과"),
    t($X + 8; 238; $c.ov1; "*"), t($X + 26; 238; $c.ov1; "Worked for 18s · done 10:11 AM"),
    rect($X; 270; $W - $X; 26; $c.row),
    t($X + 8; 288; $c.ov1; "›"), t($X + 26; 288; $c.text; "결과가 없을 때 문구도 넣어줘"),
    t($X + 8; 328; $c.text; "●"), t($X + 26; 328; $c.text; "결과가 없으면 \"검색 결과가 없어요\" 문구가 나오게 했어요."),
    t($X + 8; 364; $c.ov1; "*"), t($X + 26; 364; $c.ov1; "Churned for 6s · done 10:12 AM"),
    # 입력 칸
    "<line x1=\"\($X)\" y1=\"420\" x2=\"\($W)\" y2=\"420\" stroke=\"\($c.surf1)\"/>",
    t($X + 8; 446; $c.text; "›"), rect($X + 26; 432; 9; 18; $c.text),
    "<line x1=\"\($X)\" y1=\"464\" x2=\"\($W)\" y2=\"464\" stroke=\"\($c.surf1)\"/>",
    # 상태줄 (실제 스크립트 출력)
    ($lines | to_entries[] | "<text x=\"\($X + 26)\" y=\"\(492 + .key * 24)\">\(.value)</text>"),
    t($X + 26; 492 + ($lines | length) * 24; $c.yellow; "▸▸ auto mode on"),
    "</g>",
    "</svg>"
' > "$repo/docs/screen.svg"
echo "만듦: $repo/docs/statusline.svg, $repo/docs/screen.svg"
