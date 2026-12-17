#!/bin/bash
# usage: run_all.sh <project>
cd "$(dirname "$0")"
PROJ=${1:-$(cd ../.. && pwd)}
for h in h_game h_ally h_hench h_events h_save h_turf h_client; do
  python3 bundle.py "$PROJ" $h.luau out_$h.luau >/dev/null || { echo "$h: bundle failed"; continue; }
  out=$(timeout 900 ${LUAU:-luau} out_$h.luau 2>&1 | grep -v "MOCK\] note")
  fails=$(echo "$out" | grep -c "FAIL")
  summary=$(echo "$out" | grep -E "^(fails|errors)" | tail -1)
  echo "$h: FAIL-lines=$fails  $summary"
  echo "$out" | grep -E "FAIL|\[ERROR\]|stacktrace" | head -5
done
# Luau は1つの関数（スクリプトの一番外側も）で使えるローカル変数が200個まで。
# 超えるとスクリプトが丸ごと読み込まれないので、各スクリプトにあと15個入る余裕があるか確かめる
COMPILE=${LUAU_COMPILE:-$(dirname "${LUAU:-luau}")/luau-compile}
for f in "$PROJ"/src/*/*.lua; do
  tmp=$(mktemp)
  python3 - "$f" "$tmp" <<'PY'
import sys
src = open(sys.argv[1]).read()
n = 15
extra = "\n".join("local __room%d = math.random()" % i for i in range(n))
use = "print(" + ",".join("__room%d" % i for i in range(n)) + ")"
lines = src.rstrip().split("\n")
# モジュールは最後の return の前に入れる
cut = len(lines) - 1 if lines[-1].startswith("return") else len(lines)
out = lines[:cut] + [extra, use] + lines[cut:]
open(sys.argv[2], "w").write("\n".join(out) + "\n")
PY
  if "$COMPILE" "$tmp" >/dev/null 2>&1; then echo "locals ok: $(basename "$f")"; else echo "FAIL locals: $(basename "$f") has under 15 spare top-level locals"; fi
  rm -f "$tmp"
done
# 音のタイミング（効果音シートの範囲・BGM のループ）が assets/audio の JSON と同じか
python3 - "$PROJ" <<'PY'
import json, re, sys
proj = sys.argv[1]
cfg = open(proj + "/src/ReplicatedStorage/MafiaConfig.lua").read()
def table(name):
    body = re.search(r"^Config\.%s = \{\n(.*?)^\}" % name, cfg, re.S | re.M).group(1)
    return {k: [float(a), float(b)] for k, a, b in re.findall(r"(\w+) = \{ ([\d.]+), ([\d.]+) \}", body)}
sheet = json.load(open(proj + "/assets/audio/sfx_sheet.json"))
loops = {k: [v["loopStart"], v["loopEnd"]] for k, v in json.load(open(proj + "/assets/audio/music_loops.json")).items()}
ok = table("SfxSheet") == sheet and table("MusicLoops") == loops
print("audio timings ok" if ok else "FAIL audio timings: Config.SfxSheet / Config.MusicLoops differ from assets/audio/*.json")
PY
