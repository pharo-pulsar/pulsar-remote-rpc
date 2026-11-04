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
trap 'rm -rf "$work_dir"' EXIT
cp "$source_image" "$work_dir/Pharo.image"
source_changes="${source_image%.image}.changes"
if [[ -f "$source_changes" ]]; then cp "$source_changes" "$work_dir/Pharo.changes"; fi
for source_file in "$(dirname "$source_image")"/*.sources; do
  if [[ -f "$source_file" ]]; then ln -s "$source_file" "$work_dir/$(basename "$source_file")"; fi
done
ln -s "$project_dir/src" "$work_dir/src"
cd "$work_dir"
"$launcher" "$work_dir/Pharo.image" st --save --quit "$project_dir/scripts/load.st"
"$launcher" "$work_dir/Pharo.image" st --quit "$project_dir/scripts/run-tests.st"
