#!/bin/bash
# Run from any directory on a Mac with Flutter, Xcode and an iOS runtime.
set -euo pipefail
cd "$(dirname "$0")/.."
fail() { printf '%s\n' "$1" >&2; exit 1; }

[[ "$(uname -s)" == Darwin ]] || fail 'El simulador de iOS necesita macOS y Xcode.'
command -v flutter >/dev/null || fail 'Instala Flutter y agrega flutter al PATH.'
xcrun --find simctl >/dev/null || fail 'Selecciona Xcode en lugar de Command Line Tools.'
env_file="${MABS_ENV_FILE:-.env}"
[[ -r "$env_file" ]] || fail 'Copia tu archivo de configuración a app/.env o indica MABS_ENV_FILE.'
grep -Eq "^[[:space:]]*API_BASE_URL(_FLUTTER)?[[:space:]]*=[[:space:]]*[\"']?https://[^[:space:]]+" "$env_file" ||
  fail 'Configura API_BASE_URL_FLUTTER con el origen HTTPS del backend.'

# Use only available iPhone simulators, never a connected physical device.
devices="$(xcrun simctl list devices available | awk -F '[()]' '
  /^-- / { ios = ($0 ~ /^-- iOS /); next }
  ios && /iPhone/ {
    for (i=2; i<=NF; i++) {
      if (length($i)==36 && $i ~ /^[0-9A-Fa-f-]+$/) {
        print $i, ($0 ~ /[(]Booted[)]/ ? "booted" : "available")
      }
    }
  }')"
[[ -n "$devices" ]] || fail 'Instala un runtime de iOS en Xcode y crea un simulador de iPhone.'
id="${1:-}"
if [[ -z "$id" ]]; then
  id="$(awk 'NR==1 {first=$1} $2=="booted" {first=$1; exit} END {print first}' <<< "$devices")"
fi
awk -v id="$id" '$1==id {found=1} END {exit !found}' <<< "$devices" ||
  fail 'El UDID indicado no corresponde a un simulador de iPhone disponible.'

flutter pub get
xcrun simctl bootstatus "$id" -b
open -a Simulator --args -CurrentDeviceUDID "$id"
exec flutter run --debug --no-pub -d "$id" --dart-define-from-file="$env_file"
