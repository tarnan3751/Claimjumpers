#!/usr/bin/env bash
# The beatability matrix (docs/plans/retune.md): tools/sim_battles.gd against the expedition
# fields for each Command Center level given, each band (its first field in each seed's sector) and each
# deploy strategy, with a full army of that level at its researched levels and no abilities.
# Prints sim_battles' summary line per run; the CSVs go to <out>. Run after an import
# (tools/gates.sh does one), from anywhere:
#   tools/sim_matrix.sh [--seeds=20] [--out=<dir>] [cc ...]     (cc defaults to 3 5 7 10)
# With --raids it runs tools/sim_raids.gd instead: simulated raids on the simulated bases of each level, with and
# without reinforcements to defend them, 100 seeds by default and no CSV:
#   tools/sim_matrix.sh --raids [--seeds=100] [cc ...]
# Set GODOT to the engine binary; it falls back to `godot` on PATH, then the macOS app.
set -uo pipefail

cd "$(dirname "$0")/.."
if [ -z "${GODOT:-}" ]; then
  if command -v godot >/dev/null 2>&1; then GODOT=godot
  else GODOT=/Applications/Godot.app/Contents/MacOS/Godot; fi
fi
if ! command -v "$GODOT" >/dev/null 2>&1 && [ ! -x "$GODOT" ]; then
  echo "Godot not found. Install Godot 4.7 and set GODOT=/path/to/godot" >&2
  exit 2
fi

seeds=
raids=
out=tools/harness/out/sim_matrix
levels=()
for arg in "$@"; do
  case "$arg" in
    --seeds=*) seeds="${arg#--seeds=}" ;;
    --raids) raids=1 ;;
    --out=*) out="${arg#--out=}" ;;
    *) levels+=("$arg") ;;
  esac
done
[ ${#levels[@]} -eq 0 ] && levels=(3 5 7 10)
if [ -n "$raids" ]; then
  "$GODOT" --headless --path . -s res://tools/sim_raids.gd -- --seeds="${seeds:-100}" "${levels[@]}" 2>&1 \
    | grep -E "^(CC|sim_raids:|SCRIPT ERROR)"
  exit "${PIPESTATUS[0]}"
fi
seeds="${seeds:-20}"
mkdir -p "$out"

# The army of a Command Center level: its Hangars' full housing (70, 88, 135, 150, 220, 230, 280).
army() {
  case "$1" in
    1) echo "ranger:20" ;;
    2) echo "ranger:20,breacher:2,brawler:3" ;;
    3) echo "ranger:30,breacher:4,brawler:12,dune_runner:4" ;;
    4) echo "siege_walker:1,jet_trooper:6,breacher:4,brawler:12,ranger:30,dune_runner:4" ;;
    5) echo "hover_tank:2,siege_walker:2,gunship:1,breacher:6,brawler:15,jet_trooper:10,ranger:35" ;;
    6) echo "hover_tank:3,siege_walker:2,gunship:1,bomber:1,breacher:6,brawler:18,jet_trooper:10,skimmer:3,ranger:24" ;;
    7) echo "titan:1,hover_tank:4,siege_walker:2,gunship:2,bomber:2,breacher:8,brawler:20,jet_trooper:10,skimmer:5,ranger:33" ;;
    8) echo "titan:1,hover_tank:4,siege_walker:2,gunship:2,bomber:2,breacher:8,brawler:20,jet_trooper:10,skimmer:5,ranger:43" ;;
    *) echo "titan:2,hover_tank:5,siege_walker:2,gunship:2,bomber:3,breacher:8,brawler:20,jet_trooper:10,skimmer:10,ranger:44" ;;
  esac
}

status=0
for cc in "${levels[@]}"; do
  for band in easy even hard; do
    for strategy in edge two_edges waves random; do
      csv="$out/cc${cc}_${band}_${strategy}.csv"
      line="$("$GODOT" --headless --path . -s res://tools/sim_battles.gd -- --seeds="$seeds" \
        --band="$band" --cc="$cc" --strategy="$strategy" --army="$(army "$cc")" \
        --out="$csv" 2>&1 >/dev/null | grep "^sim_battles:")"
      [ -z "$line" ] && status=1
      echo "CC $cc $band ${line#sim_battles: }"
    done
  done
done
exit $status
