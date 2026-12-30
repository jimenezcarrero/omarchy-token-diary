#!/bin/bash
# Runs page.qml, or other steps, in a hidden session. Usage: page.sh <out-dir> [steps.qml]
# CASE=dates runs the part of page.qml that chooses dates in the calendar.
# STATE=<dir> uses that history and keeps what the page saves in it. THEME=<name> is one of Omarchy's themes.
set -eu
steps=$(realpath "${2:-$(dirname -- "${BASH_SOURCE[0]}")/page.qml}")
here=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd); out=$(realpath -m "$1")
work=$(mktemp -d "${TMPDIR:-/tmp}/usage-page.XXXX"); home=$work/home; mkdir -p "$out" "$work/config"; trap 'rm -rf -- "$work"' EXIT
for i in /usr/share/omarchy/shell/*; do [[ ${i##*/} == shell.qml ]] || ln -s "$i" "$work/config/"; done
cp "$steps" "$work/config/shell.qml"; cp "${PLUGIN:-$here}"/*.js "$work/config/"; state=${STATE:-$work/state}; [[ -e $state/claude.json ]] || python3 "$here/tests/sample.py" "$state"
mkdir -p "$home/.config/agents-usage"; cp "$here/tests/prices.json" "$home/.config/agents-usage/"
python3 "$here/tests/home.py" "$home" "${THEME:-}"
cd "${OMARCHY_REPO:?a checkout of omacom/omarchy, for its hidden session}"
env HOME="$home" XDG_STATE_HOME= XDG_CONFIG_HOME= XDG_CACHE_HOME= XDG_DATA_HOME= OUT="$out" PLUGIN="${PLUGIN:-$here}" USAGE_STATE="$state" OMARCHY_PATH=/usr/share/omarchy PATH="/usr/share/omarchy/bin:$PATH" \
  timeout 118 ./test/headless timeout 105 bwrap --ro-bind / / --dev-bind /dev /dev --proc /proc --bind /tmp /tmp --bind "$work" "$work" --bind "$state" "$state" --bind "$out" "$out" \
  --ro-bind "$home/.local/state/omarchy/agents/usage" "$home/.local/state/omarchy/agents/usage" --tmpfs /run/dbus --unshare-net --unshare-pid --die-with-parent \
  dbus-run-session -- quickshell -p "$work/config" --no-color >"$out/log" 2>&1 || true
grep -E "TEST|UsagePage|Entry.qml|Model.js" "$out/log" | grep -v qmlscanner || true
own=$(cd "${PLUGIN:-$here}" && ls *.qml *.js | paste -sd "|")
if grep -E "WARN.*@?($own)" "$out/log" | grep -v qmlscanner | sort | uniq -c | grep . || grep -q "TEST FAIL" "$out/log" || ! grep -q "TEST ok the end" "$out/log"; then echo "FAILED, everything it printed is in $out/log"; exit 1; fi
echo ok
