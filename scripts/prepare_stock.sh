#!/usr/bin/env bash
# prepare_stock.sh <stock super.img, sparse or raw> <dir>
# Builds the directory repacksuper.sh can start from without unpacking again:
# super.raw (partition metadata only) and super/*.img (everything but system).
# The input is consumed.
set -euo pipefail
input=${1:?super.img} dir=${2:?dir}
tools="$(dirname "$0")/../tools/lpunpack_and_lpmake"

mkdir -p "$dir/super"
if file -b "$input" | grep -q "sparse image"; then
  simg2img "$input" "$dir/super.raw"
  rm -f "$input"
else
  mv "$input" "$dir/super.raw"
fi

"$tools/lpdump" "$dir/super.raw" -j | jq -r '.partitions[].name' | while read -r name; do
  [[ $name == system ]] && continue
  "$tools/lpunpack" -p "$name" "$dir/super.raw" "$dir/super"
done

truncate -s 4M "$dir/super.raw"   # lpdump only needs the metadata at the start
: > "$dir/super.img"              # marks a prepared directory for repacksuper.sh
