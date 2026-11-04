#!/usr/bin/env bash
set -euo pipefail

if [[ $# -ne 2 ]]; then
  echo "Usage: $0 /path/to/pharo /path/to/Pharo.image" >&2
  exit 2
fi

launcher=$(realpath "$1")
source_image=$(realpath "$2")
project_dir=$(cd "$(dirname "$0")/.." && pwd)
work_dir=$(mktemp -d)
server_pid=''
cleanup() {
  if [[ -n "$server_pid" ]]; then
    kill "$server_pid" 2>/dev/null || true
    wait "$server_pid" 2>/dev/null || true
  fi
  rm -rf "$work_dir"
}
trap cleanup EXIT

cp "$source_image" "$work_dir/server.image"
source_changes="${source_image%.image}.changes"
if [[ -f "$source_changes" ]]; then
  cp "$source_changes" "$work_dir/server.changes"
fi
for source_file in "$(dirname "$source_image")"/*.sources; do
  if [[ -f "$source_file" ]]; then ln -s "$source_file" "$work_dir/$(basename "$source_file")"; fi
done
ln -s "$project_dir/src" "$work_dir/src"
cd "$work_dir"
"$launcher" "$work_dir/server.image" st --save --quit "$project_dir/scripts/load.st" >load.log 2>&1
cp server.image client.image
if [[ -f server.changes ]]; then cp server.changes client.changes; fi

"$launcher" "$work_dir/server.image" st --quit "$project_dir/scripts/two-image-server.st" >server.log 2>&1 &
server_pid=$!
for _ in {1..100}; do
  [[ -f ready.txt ]] && break
  if ! kill -0 "$server_pid" 2>/dev/null; then cat server.log >&2; exit 1; fi
  sleep 0.1
done
if [[ ! -f ready.txt ]]; then cat server.log >&2; exit 1; fi

"$launcher" "$work_dir/client.image" st --quit "$project_dir/scripts/two-image-abrupt-client.st" >abrupt.log 2>&1 || { cat abrupt.log >&2; cat server.log >&2; exit 1; }
"$launcher" "$work_dir/client.image" st --quit "$project_dir/scripts/two-image-objects-client.st" >objects.log 2>&1 || { cat objects.log >&2; cat server.log >&2; exit 1; }
"$launcher" "$work_dir/client.image" st --quit "$project_dir/scripts/two-image-client.st" >client.log 2>&1 || { cat client.log >&2; cat server.log >&2; exit 1; }
wait "$server_pid"
server_pid=''
cat client.log
cat objects.log
echo 'Two separate Pharo images completed the RPC smoke test.'
