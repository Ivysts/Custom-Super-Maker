#!/usr/bin/env bash
# Unwrap any supported archive/compression (nested too) down to one image.
#   extract_image.sh rom      <input> <output>   custom system image
#   extract_image.sh firmware <input> <output>   stock super.img
# Formats: zip, 7z, rar, tar, xz, gzip, bzip2, zstd, lz4 and raw/sparse .img.
# The input file is consumed to save disk space.
set -euo pipefail

die() { echo "::error title=Extraction failed::$*"; exit 1; }

mode=${1:?mode} input=${2:?input} output=${3:?output}
[[ $mode == rom || $mode == firmware ]] || die "Unknown mode '$mode'."
[[ -s $input ]] || die "'$input' is missing or empty."

tmp=$(mktemp -d "$(dirname "$output")/extract.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
current=$input

# Largest file under $1 whose name matches the pattern $2.
largest() {
  find "$1" -type f -iname "$2" ! -iname 'system_ext*' -printf '%s\t%p\n' |
    sort -rn | head -n 1 | cut -f2-
}

pick() {
  local dir=$1 found="" pattern
  local -a patterns
  if [[ $mode == rom ]]; then
    patterns=('system*.img*' '*.img*' '*')
  else
    patterns=('super.img*' 'AP_*.tar*' '*.zip' '*.7z' '*.rar' '*.tar*')
  fi
  for pattern in "${patterns[@]}"; do
    found=$(largest "$dir" "$pattern")
    [[ -n $found ]] && break
  done
  printf '%s' "$found"
}

for depth in 1 2 3 4 5 6 7 8; do
  type=$(file -b "$current")
  echo "Layer $depth: $(basename "$current"): $type"
  next="$tmp/layer$depth"
  case $type in
    *"HTML document"*|*"SGML document"*) die "The host returned a web page instead of a file." ;;
    "XZ compressed"*)        xz -T0 -dc "$current" > "$next" ;;
    "gzip compressed"*)      gzip -dc "$current" > "$next" ;;
    "bzip2 compressed"*)     bzip2 -dc "$current" > "$next" ;;
    "Zstandard compressed"*) zstd -q -dc "$current" > "$next" ;;
    "LZ4 compressed"*)       lz4 -q -dc "$current" > "$next" ;;
    "Zip archive"*|"7-zip archive"*|"RAR archive"*|*"tar archive"*)
      mkdir "$next"
      if [[ $type == *"tar archive"* ]]; then
        if [[ $mode == firmware ]]; then
          tar -xf "$current" -C "$next" --wildcards '*super.img*' || die "No super.img in the tar archive."
        else
          tar -xf "$current" -C "$next"
        fi
      elif [[ $mode == firmware && $type == "Zip archive"* ]]; then
        # Stream only the AP tar so it is never written to disk.
        ap=$(unzip -Z1 "$current" | grep -iE '(^|/)AP_[^/]*\.tar(\.md5)?$' | head -n 1 || true)
        if [[ -n $ap ]]; then
          # cat drains the .md5 trailer so unzip does not hit a broken pipe.
          unzip -p "$current" "$ap" | { tar -x -C "$next" --wildcards '*super.img*' && cat > /dev/null; } ||
            die "No super.img in $ap."
        else
          unzip -q "$current" -d "$next"
        fi
      elif [[ $type == "Zip archive"* ]]; then
        unzip -q "$current" -d "$next"
      elif [[ $type == "RAR archive"* ]]; then
        command -v unar > /dev/null || sudo apt-get install -y -qq unar > /dev/null ||
          { sudo apt-get update -qq && sudo apt-get install -y -qq unar > /dev/null; }
        unar -quiet -no-directory -output-directory "$next" "$current"
      else
        7z x -y -bd -o"$next" "$current" > /dev/null
      fi
      found=$(pick "$next")
      [[ -n $found ]] || die "Nothing usable inside the archive."
      mv "$found" "$tmp/picked$depth"
      rm -rf "$next"
      next="$tmp/picked$depth"
      ;;
    *)
      mv "$current" "$output"
      echo "Image ready: $output ($type)"
      exit 0
      ;;
  esac
  rm -f "$current"
  current=$next
done
die "Too many nested archive layers."
