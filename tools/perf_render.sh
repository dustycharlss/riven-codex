#!/usr/bin/env bash
# Render perf report: full / mobile / low tiers for the official day walk and the stress scenario.
# Each scenario is a 5-run median (the host is noisy). Frame times and the mobile-over-low overhead are
# informational; the run fails only if a tier produces no result or a scenario fails to set up.
# A passing run replaces the committed record the smoke test reads; a failing run goes to docs/perf/*_last_fail.json.
# NOTE: this box renders with llvmpipe (software GL) under xvfb, so absolute numbers are a relative guide, not a phone.
cd "$(dirname "$0")/.." || exit 1
# The virtual screen follows the project's viewport (no fixed 1280x720 ceiling).
VW=$(sed -n 's/^window\/size\/viewport_width=//p' project.godot); VH=$(sed -n 's/^window\/size\/viewport_height=//p' project.godot)
SCREEN="${VW:-1280}x${VH:-720}x24"
RUNS=${RUNS:-5}
SCENARIOS=${SCENARIOS:-walk,stress}
mkdir -p docs/perf
STATUS=0

run_scenario() {
  local scenario="$1"
  local tmp
  tmp=$(mktemp -d)
  local t r
  # batch 7: interleave the tiers run by run, so a busy stretch on the shared host hits every tier alike
  for r in $(seq 1 "$RUNS"); do
    for t in full mobile low; do
      xvfb-run -a -s "-screen 0 $SCREEN" timeout 240 godot --path . res://scenes/main.tscn --rendering-driver opengl3 \
        -- --seed=4242 --perf="$t" --perf-scenario="$scenario" --out="$tmp/$t-$r.json" >/dev/null 2>&1
      if [ ! -s "$tmp/$t-$r.json" ]; then
        echo "perf $scenario run $t #$r produced no result"
        rm -rf "$tmp"
        return 1
      fi
    done
  done
  python3 - "$tmp" "$RUNS" "$scenario" <<'PY'
import json, sys, statistics as st
tmp, runs, scenario = sys.argv[1], int(sys.argv[2]), sys.argv[3]
out = {"scenario": scenario}
for t in ["full", "mobile", "low"]:
    rs = [json.load(open(f"{tmp}/{t}-{r}.json")) for r in range(1, runs + 1)]
    avgs = [x["avg_ms"] for x in rs]
    mid = st.median(avgs)   # median of N: the host is noisy, so don't pair a lucky low with a slow mobile
    pick = min(rs, key=lambda x: abs(x["avg_ms"] - mid))
    pick = dict(pick)
    pick["runs_avg_ms"] = avgs
    pick["avg_ms"] = round(mid, 2)
    out[t] = pick
over = out["mobile"]["avg_ms"] / max(out["low"]["avg_ms"], 0.01) - 1.0
out["mobile_overhead_vs_low"] = round(over, 3)
out["budget_ms"] = 16.7
out["note"] = "llvmpipe software GL under xvfb on the box; relative guide only, not a phone measurement"
if scenario == "stress":
    m = out["mobile"]
    out["housed"] = int(m.get("housed", 0))
    out["blight_cells"] = int(m.get("blight_cells", 0))
    out["enemies"] = int(m.get("enemies", 0))
    out["wake"] = bool(m.get("wake", False))
    out["veinlight"] = bool(m.get("veinlight", False))
    out["gloamsee"] = bool(m.get("gloamsee", False))
    out["minions"] = int(m.get("minions", 0))
for t in ["full", "mobile", "low"]:
    o = out[t]
    print(f"{scenario:6s} {t:6s} avg {o['avg_ms']:6.2f} ms  p95 {o['p95_ms']:6.2f} ms  max {o['max_ms']:6.2f} ms  halos {o['halos']}  graded {o['graded']}  ({o['frames']} frames, runs {o['runs_avg_ms']})")
extra = ""
if scenario == "stress":
    extra = f"  housed {out['housed']}  blight {out['blight_cells']}  enemies {out['enemies']}  wake {out['wake']}  veinlight {out['veinlight']}  gloamsee {out['gloamsee']}  minions {out.get('minions', 0)}"
print(f"{scenario} mobile overhead vs low: {over*100:.1f} %  (informational)  renderer {out['mobile']['renderer']}{extra}")
# Overhead and frame time are reported only; the checks below confirm the scenario itself was built.
ok = True
if scenario == "stress":
    ok = ok and out["housed"] >= 4 and out["wake"] and out["veinlight"] and out["gloamsee"] and out["blight_cells"] > 0 and out.get("minions", 0) >= 1
name = "render_perf" if scenario == "walk" else ("torch_perf" if scenario == "torches" else "stress_perf")
if scenario == "torches":
    m = out["mobile"]
    out["torches"] = int(m.get("torches", 0)); out["lights_on"] = int(m.get("lights_on", 0))
    ok = ok and out["torches"] >= 60
    print(f"torches placed {out['torches']}  lights on {out['lights_on']}")
# Only a passing run replaces the committed record the smoke test reads.
json.dump(out, open(f"docs/perf/{name}.json" if ok else f"docs/perf/{name}_last_fail.json", "w"), indent=1)
print(("PERF OK" if ok else "PERF FAIL") + f" ({scenario}; record kept" + (")" if ok else f"; this run in docs/perf/{name}_last_fail.json)"))
sys.exit(0 if ok else 1)
PY
  local rc=$?
  rm -rf "$tmp"
  return $rc
}

IFS=',' read -ra LIST <<< "$SCENARIOS"
for s in "${LIST[@]}"; do
  s=$(echo "$s" | tr -d ' ')
  [ -n "$s" ] || continue
  if ! run_scenario "$s"; then
    STATUS=1
  fi
done
exit $STATUS
