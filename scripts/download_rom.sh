#!/usr/bin/env bash
# download_rom.sh <url> <output>
set -euo pipefail
ROM_URL=${1:?url} out=${2:?output}
report_error() { echo "::error title=$1::$2"; exit 1; }

# Several connections first; plain curl if the host refuses that.
download() {
  local url=$1 agent=${2:-Mozilla/5.0}
  if command -v aria2c > /dev/null &&
    aria2c -x8 -s8 -k4M --file-allocation=none --allow-overwrite=true \
      --console-log-level=warn --summary-interval=0 --max-tries=3 \
      --lowest-speed-limit=200K -U "$agent" \
      -d "$(dirname "$out")" -o "$(basename "$out")" "$url"; then
    return 0
  fi
  rm -f "$out" "$out.aria2"
  curl -fL -sS --retry 3 --retry-delay 5 -A "$agent" "$url" -o "$out"
}

if [[ "$ROM_URL" =~ (drive|docs)\.google\.com ]]; then
  gdown --fuzzy --output "$out" "$ROM_URL" \
    || report_error "Google Drive ROM download failed" "Could not download from Google Drive."
elif [[ "$ROM_URL" == *"mega.nz"* ]]; then
  megadl -o "$out" "$ROM_URL" \
    || report_error "MEGA ROM download failed" "Could not download from MEGA."
elif [[ "$ROM_URL" == *"sourceforge.net"* ]]; then
  SF_URL="${ROM_URL%%\?*}"
  SF_URL="${SF_URL%/}"
  [[ "$SF_URL" == *"/projects/"*"/files/"* && "$SF_URL" != */download ]] && SF_URL="${SF_URL}/download"
  download "$SF_URL" "Wget/1.21.2" || report_error "SourceForge ROM download failed" "Check URL."
elif [[ "$ROM_URL" == *"mediafire.com"* ]]; then
  MF_DIRECT=$(curl -fsSL -A "Mozilla/5.0" "$ROM_URL" \
    | grep -oE "https://download[0-9]*\.mediafire\.com/[^\"' <>]+" | head -n 1 || true)
  [ -n "$MF_DIRECT" ] || report_error "MediaFire resolution failed" "Could not extract direct link."
  download "$MF_DIRECT" || report_error "MediaFire ROM download failed" "Check link."
elif [[ "$ROM_URL" == *"dropbox.com"* ]]; then
  DB_URL="$ROM_URL"
  if [[ "$DB_URL" == *"dl=0"* ]]; then
    DB_URL="${DB_URL//dl=0/dl=1}"
  elif [[ "$DB_URL" != *"dl=1"* ]]; then
    [[ "$DB_URL" == *"?"* ]] && DB_URL="${DB_URL}&dl=1" || DB_URL="${DB_URL}?dl=1"
  fi
  download "$DB_URL" || report_error "Dropbox ROM download failed" "Check link."
else
  download "$ROM_URL" || report_error "ROM download failed" "Could not download custom ROM URL."
fi
