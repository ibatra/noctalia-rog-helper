#!/usr/bin/env bash
# Silent must be quiet without pinning the CPU near its base clock: the fans
# and watt limits do the quieting, EPP is balance_power (performance when custom
# watt limits cap long work), and
# power-profiles-daemon is never left on power-saver, which it would restore
# at the next boot while asusd (and the panel) say Balanced.
# Dry run only. asusctl and powerprofilesctl are stubs; the platform-profile
# handlers are the real ones, so this skips on a machine without asus-wmi.
set -u
. "$(dirname "$0")/lib.sh"
ROGCTL=$HERE/../bin/rogctl
grep -qx asus-wmi /sys/class/platform-profile/*/name 2>/dev/null || { echo "skipped: no asus-wmi platform profile"; exit 0; }
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
mkdir -p "$T/bin" "$T/rog-helper"
printf '#!/bin/sh\n[ "$1" = get ] && echo power-saver\nexit 0\n' > "$T/bin/powerprofilesctl"
printf '#!/bin/sh\n[ "$2" = list ] && printf "%%b" "$ASUS_PROFILES"\nexit 0\n' > "$T/bin/asusctl"
chmod +x "$T/bin/"*
silent() {  # silent <profiles asusd offers>
  ASUS_PROFILES=$1 PATH=$T/bin:$PATH XDG_CONFIG_HOME=$T "$ROGCTL" --dry-run perf silent 2>&1
}

out=$(silent 'Balanced\nPerformance\n')
has   "quiet fan profile"              "echo quiet > "                      "$out"
has   "EPP allows bursts"              "echo balance_power > "              "$out"
lacks "EPP is not pinned to power"     "echo power > "                      "$out"
has   "ppd goes to balanced"           "powerprofilesctl set balanced"      "$out"
lacks "ppd is not left on power-saver" "powerprofilesctl set power-saver"   "$out"
# ppd's own write has to land before Quiet, or it would undo it
eq "ppd is set before the root step" "1" "$(printf '%s\n' "$out" | grep -n 'powerprofilesctl set balanced' | cut -d: -f1)"

echo pl_silent=15,25 > "$T/rog-helper/state"
out=$(silent 'Balanced\nPerformance\n')
has   "watt limits allow full bursts"  "echo performance > "                "$out"
lacks "and nothing slower after it"    "echo balance_power > "              "$out"
rm "$T/rog-helper/state"

out=$(silent 'Quiet\nBalanced\nPerformance\n')
has   "asusd's own Quiet is used"      "asusctl profile set"                "$out"
lacks "no power-saver there either"    "powerprofilesctl set power-saver"   "$out"
finish
