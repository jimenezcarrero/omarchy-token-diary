#!/bin/bash
# Turns the plugin on and off in Omarchy's installed shell while it runs, as `omarchy plugin enable` does on a
# desktop in use, starting from the original agents menu, and restarts the shell once. Isolated like
# real-shell.sh. Usage: switch.sh <out-dir>
set -eu
here=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd); out=$(realpath -m "$1"); plugin=${PLUGIN:-$here}
work=$(mktemp -d "${TMPDIR:-/tmp}/usage-switch.XXXX"); home=$work/home; mkdir -p "$out"; rm -f "$out"/{first,second}.log "$out/steps"; mkdir -p "$home/.config/omarchy/plugins" "$home/.local/state/omarchy/agents"
python3 "$here/tests/sample.py" "$home/.local/state/agents-usage"; mkdir "$work/plugin"; cp -r "$plugin"/{bin,i18n,*.qml,*.js,*.json} "$work/plugin/"
cp -rL ~/.local/state/omarchy/current "$home/.local/state/omarchy/"; cp -r ~/.local/state/omarchy/agents/usage "$home/.local/state/omarchy/agents/"
echo '{"version":1,"bar":{"layout":{"left":[],"center":[{"id":"omarchy.clock"}],"right":[{"id":"omarchy.agents"}]}},"plugins":[]}' >"$home/.config/omarchy/shell.json"
cat >"$work/inner.sh" <<'I'
#!/bin/bash
cfg=/usr/share/omarchy/shell; id=jimenezcarrero.agents-usage
start() { quickshell -p $cfg --no-color >"$OUT/$1.log" 2>&1 & shell=$!; for _ in {1..60}; do qs ipc -n -p $cfg show 2>/dev/null | grep -q "omarchy.agents\|$id" && break; sleep 0.25; done; sleep 1; }
look() { sleep 1.5; echo "$1: $(qs ipc -n -p $cfg show 2>/dev/null | grep -oE "target (omarchy.agents|$id)$" | sort -u | tr '\n' ' ') $(jq -c '[.bar.layout.right[].id]' ~/.config/omarchy/shell.json)"; }
page() { timeout 5 qs ipc -n -p $cfg call -- $id open >/dev/null 2>&1 || { echo "the page did not open: $1"; exit 1; }; sleep 1.5; grim "$OUT/$1.png"; wtype -k Escape; sleep 0.3; wtype -k Escape; sleep 0.5; }
start first; hyprctl dismissnotify >/dev/null 2>&1; timeout 5 qs ipc -n -p $cfg call -- shell summon omarchy.agents "{}" >/dev/null 2>&1 || { echo "the menu did not open"; exit 1; }; sleep 1; wtype -k Escape; look "original"
cp -r "$PLUGIN_DIR" ~/.config/omarchy/plugins/$id; sleep 2; omarchy plugin enable $id; look "turned on while running"; page on
omarchy plugin disable $id; look "turned off"; omarchy plugin enable $id; look "on again"; page again
kill $shell; sleep 1; start second; look "after a restart"; page restart
echo " " >>~/.config/omarchy/plugins/$id/README.md; echo "// " >>~/.config/omarchy/plugins/$id/KindFill.qml; sleep 2; look "after a plugin reload"; page reload
omarchy plugin disable $id; look "turned off again"; kill $shell; exit 0
I
chmod +x "$work/inner.sh"; cd "${OMARCHY_REPO:?a checkout of omacom/omarchy, for its hidden session}"
env -u USAGE_STATE HOME="$home" XDG_STATE_HOME= XDG_CONFIG_HOME= XDG_CACHE_HOME= XDG_DATA_HOME= OUT="$out" PLUGIN_DIR="$work/plugin" OMARCHY_PATH=/usr/share/omarchy PATH="/usr/share/omarchy/bin:$PATH" \
  timeout 80 ./test/headless timeout 70 bwrap --ro-bind / / --dev-bind /dev /dev --proc /proc --bind /tmp /tmp --bind "$work" "$work" --bind "$out" "$out" --tmpfs /run/dbus --unshare-net --unshare-pid --die-with-parent \
  dbus-run-session -- "$work/inner.sh" >"$out/steps" 2>&1 || { tail -5 "$out/steps"; echo "FAIL: the session ended early"; exit 1; }
cat "$out/steps" | grep -E "^(original|turned|on again|after)" || true
bad=0
want() { grep -qE "^$1: target .*$2.* \\[\"$2\"\\]$" "$out/steps" || { echo "FAIL: $1"; bad=1; }; }
for step in "original" "turned off" "turned off again"; do want "$step" omarchy.agents; done
for step in "turned on while running" "on again" "after a restart" "after a plugin reload"; do want "$step" jimenezcarrero.agents-usage; done
if [[ ! -s $out/first.log || ! -s $out/second.log ]]; then echo "FAIL: no log"; bad=1; fi
if grep -hE "not a type|unavailable|TypeError|ReferenceError|widget .* failed" "$out"/{first,second}.log; then bad=1; fi
(( bad )) && exit 1
echo ok
