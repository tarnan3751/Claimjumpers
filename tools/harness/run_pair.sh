#!/usr/bin/env bash
# Runs harness scenarios on the loopback server (tools/online_server.gd; docs/reference/online.md,
# **The loopback server**), a process of its own beside theirs.
#   tools/harness/run_pair.sh <scenario>                 one game on it
#   tools/harness/run_pair.sh <scenario_a> <scenario_b>  two games, which meet there
#     --bots                    fill the server's world with simulated players, as the fake's is
#     --backend-faults <plan>   break the games' connections by a plan (FaultPlan.parse)
#     --timeout <s>             fail a game still going after <s> seconds (default: the driver's)
#     --rendered                open the games' windows (run.sh --rendered)
#     --out <dir>               output directory (default tools/harness/out/<scenario>+server, or
#                               <scenario_a>+<scenario_b>+server)
# The output directory is emptied first. It gets a/ and b/, each game's own (run.sh --out: its log, save
# and device), and server/: the server's store.json and its log of each start, and what the runner and
# the drivers tell each other (HarnessServer). The port is one the system finds free.
#
# Exits non-zero when a game fails, which ends the other one and the server at once, or when the server
# ends by itself, does not end when told to, or logs an error. A scenario may kill the server
# (HarnessServer.kill); it is started again on its file and port.
# However this script ends, the server ends with it: stopped on any exit, and by its own --lifetime if
# this script is killed outright.
set -uo pipefail

cd "$(dirname "$0")/../.."
if [ -z "${GODOT:-}" ]; then
  if command -v godot >/dev/null 2>&1; then GODOT=godot
  else GODOT=/Applications/Godot.app/Contents/MacOS/Godot; fi
fi
export GODOT
if ! command -v "$GODOT" >/dev/null 2>&1 && [ ! -x "$GODOT" ]; then
  echo "Godot not found. Install Godot 4.7 and set GODOT=/path/to/godot" >&2
  exit 2
fi

# The longest the server lives, past any run's timeout, and how long it may take to listen or to stop.
SERVER_LIFETIME=3600
SERVER_WAIT=30

scenarios=()
passed_on=()
bots=()
out=""
while [ $# -gt 0 ]; do
  case "$1" in
    --bots) bots=(--bots) ;;
    --backend-faults) passed_on+=("$1" "$2"); shift ;;
    --timeout) passed_on+=("$1" "$2"); shift ;;
    --rendered) passed_on+=("$1") ;;
    --out) out="$2"; shift ;;
    -*) echo "unknown option $1" >&2; exit 2 ;;
    *) scenarios+=("$1") ;;
  esac
  shift
done
if [ ${#scenarios[@]} -lt 1 ] || [ ${#scenarios[@]} -gt 2 ]; then
  echo "usage: tools/harness/run_pair.sh <scenario_a> [<scenario_b>] [--bots] [--backend-faults <plan>]" >&2
  echo "       [--timeout <s>] [--rendered] [--out <dir>]" >&2
  exit 2
fi
if [ -z "$out" ]; then out="tools/harness/out/$(IFS=+; echo "${scenarios[*]}")+server"; fi
rm -rf "$out"
mkdir -p "$out/server/meet"
out="$(cd "$out" && pwd)"
server="$out/server"
od -An -N16 -tx1 /dev/urandom | tr -d ' \n' >"$server/secret"

# The server needs the project's class_name scripts registered.
"$GODOT" --headless --path . --import >/dev/null 2>&1

server_pid=""
games=()
starts=0

# On any exit: the games' runners are told to stop, and the server is killed if it is still there.
clean_up() {
  local pid
  for pid in ${games[@]+"${games[@]}"}; do kill "$pid" 2>/dev/null; done
  if [ -n "$server_pid" ]; then kill -9 "$server_pid" 2>/dev/null; fi
}
trap clean_up EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

# start_server <port> [<clock>]: starts it and waits until it listens.
start_server() {
  local log clock=() waited=0
  starts=$((starts + 1))
  log="$server/log-$starts.txt"
  : >"$log"
  if [ $# -gt 1 ]; then clock=("--clock=$2"); fi
  "$GODOT" --headless --audio-driver Dummy --log-file "$server/engine.log" --path . \
    -s res://tools/online_server.gd -- "--store=$server/store.json" "--port=$1" "--lifetime=$SERVER_LIFETIME" \
    --harness "--secret=$(cat "$server/secret")" ${clock[@]+"${clock[@]}"} ${bots[@]+"${bots[@]}"} >"$log" 2>&1 &
  server_pid=$!
  echo "$server_pid" >"$server/pid"
  while ! grep -q "^online_server: listening on " "$log"; do
    if ! kill -0 "$server_pid" 2>/dev/null || [ $waited -ge $((SERVER_WAIT * 10)) ]; then
      echo "FAILED: the server did not start:" >&2
      cat "$log" >&2
      exit 1
    fi
    sleep 0.1
    waited=$((waited + 1))
  done
  port="$(sed -n 's/^online_server: listening on .*:\([0-9]*\)$/\1/p' "$log")"
  echo "ws://127.0.0.1:$port" >"$server/url"
}

port=0
start_server 0
echo "run_pair: the server listens on port $port, pid $server_pid"

roles=(a b)
for i in "${!scenarios[@]}"; do
  role=()
  if [ ${#scenarios[@]} -eq 2 ]; then role=(--role "${roles[$i]}"); fi
  tools/harness/run.sh "${scenarios[$i]}" --out "$out/${roles[$i]}" --server "$server" ${role[@]+"${role[@]}"} \
    ${passed_on[@]+"${passed_on[@]}"} >"$out/${roles[$i]}.txt" 2>&1 &
  games+=($!)
done

# Until every game is over. One that fails ends the run: the other would wait for it to its timeout.
failed=0
statuses=()
while [ ${#statuses[@]} -lt ${#games[@]} ] && [ $failed -eq 0 ]; do
  for i in "${!games[@]}"; do
    if [ -z "${statuses[$i]:-}" ] && ! kill -0 "${games[$i]}" 2>/dev/null; then
      wait "${games[$i]}"
      statuses[$i]=$?
      if [ "${statuses[$i]}" -ne 0 ]; then failed=1; fi
    fi
  done
  if ! kill -0 "$server_pid" 2>/dev/null; then
    wait "$server_pid" 2>/dev/null
    status=$?
    server_pid=""
    if [ ! -f "$server/restart" ]; then
      echo "FAILED: the server ended in the middle of the run (exit $status)" >&2
      failed=1
      break
    fi
    clock="$(cat "$server/restart")"
    rm "$server/restart"
    start_server "$port" "$clock"
    echo "run_pair: the server was killed and is back, pid $server_pid"
  fi
  sleep 0.1
done

for i in "${!games[@]}"; do
  if [ -z "${statuses[$i]:-}" ]; then
    kill "${games[$i]}" 2>/dev/null
    wait "${games[$i]}" 2>/dev/null
    statuses[$i]="stopped"
  fi
  echo "== ${roles[$i]}: ${scenarios[$i]} (exit ${statuses[$i]})"
  cat "$out/${roles[$i]}.txt"
done
games=()

if [ -n "$server_pid" ]; then
  kill -TERM "$server_pid" 2>/dev/null
  waited=0
  while kill -0 "$server_pid" 2>/dev/null && [ $waited -lt $((SERVER_WAIT * 10)) ]; do
    sleep 0.1
    waited=$((waited + 1))
  done
  if kill -0 "$server_pid" 2>/dev/null; then
    echo "FAILED: the server did not stop when told to" >&2
    failed=1
  else
    server_pid=""
  fi
fi
if grep -nE "ERROR|Parse Error|Failed to load script" "$server"/log-*.txt >&2; then
  echo "FAILED: the server logged errors (see above)." >&2
  failed=1
fi
if [ $failed -eq 0 ]; then echo "PAIR PASS: ${scenarios[*]}"; else echo "PAIR FAIL: ${scenarios[*]}"; fi
echo "output in $out"
exit $failed
