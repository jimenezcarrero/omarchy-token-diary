#!/bin/bash
# Runs Omarchy's installed shell with this plugin in a hidden session and takes pictures. The disk is
# read-only, there is no network, the message buses are private and the home folder is thrown away, so nothing
# reaches the desktop in use. Usage: real-shell.sh <out-dir> [theme]
set -euo pipefail
here=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd); out=$(realpath -m "$1"); theme=${2:-}
work=$(mktemp -d "${TMPDIR:-/tmp}/usage-real.XXXX"); home=$work/home; mkdir -p "$out" "$home/.config/omarchy/plugins"; shots=(1-menu 2-hover 3-one-day 4-after-esc 4b-keys 5-back-in-menu 7-models-keys 7b-down 8-model-and-day 8b-pagedown 6-closed); for shot in "${shots[@]}"; do rm -f "$out/$shot.png"; done; trap 'rm -rf -- "$work"' EXIT
p="$home/.config/omarchy/plugins/jimenezcarrero.agents-usage"; mkdir -p "$p"; cp -r "$here"/{bin,i18n,omarchy,*.qml,*.js,*.json} "$p/"
python3 "$here/tests/sample.py" "$home/.local/state/agents-usage"
python3 "$here/tests/home.py" "$home" "$theme"
echo '{"version":1,"bar":{"layout":{"left":[],"center":[{"id":"omarchy.clock"}],"right":[{"id":"jimenezcarrero.agents-usage"}]}},"plugins":[]}' >"$home/.config/omarchy/shell.json"
cat >"$work/inner.sh" <<'I'
#!/bin/bash
cfg=/usr/share/omarchy/shell
call() { echo "CALL $* -> $(timeout 5 qs ipc -n -p $cfg call -- "$@" 2>&1 | head -3)"; }
quickshell -p $cfg --no-color >"$OUT/shell.log" 2>&1 & shell=$!
for _ in {1..60}; do qs ipc -n -p $cfg show 2>/dev/null | grep -q jimenezcarrero.agents-usage && break; sleep 0.25; done
qs ipc -n -p $cfg show 2>/dev/null | grep -i "agents"
hyprctl dismissnotify >/dev/null 2>&1
state() { echo "STATE $1: $(hyprctl -j layers | jq -c '[.. | objects | select(.namespace? and .w > 0 and .h > 0) | [.namespace, .w, .h]]')"; }
call shell summon jimenezcarrero.agents-usage "{}"; sleep 2.5; grim "$OUT/1-menu.png"
hyprctl dispatch "hl.dsp.cursor.move({ x = ${CLICK_X:-0}, y = ${CLICK_Y:-0} })" >/dev/null; sleep 0.5; grim "$OUT/2-hover.png"
call jimenezcarrero.agents-usage open; sleep 1.5
wtype -k Left; sleep 0.2; wtype -k Left; sleep 0.2; wtype -k Return; sleep 0.8; grim "$OUT/3-one-day.png"
wtype -k Escape; sleep 0.6; grim "$OUT/4-after-esc.png"
wtype l; wtype a; wtype a; sleep 0.3; wtype v; wtype v; sleep 0.3; wtype t; sleep 0.8; grim "$OUT/4b-keys.png"
wtype -k Escape; sleep 1.5; grim "$OUT/5-back-in-menu.png"
call jimenezcarrero.agents-usage open; sleep 0.8; wtype aaa; sleep 0.2; wtype tttt; sleep 0.2; wtype vv; sleep 0.2; wtype g; sleep 0.8; grim "$OUT/7-models-keys.png"
wtype -k Left; sleep 0.2; wtype -k Left; sleep 0.2; for _ in {1..20}; do wtype -k Down; done; sleep 0.4; grim "$OUT/7b-down.png"; wtype -k Return; sleep 0.8; wtype -k Home; sleep 0.4; grim "$OUT/8-model-and-day.png"; wtype -k Next; sleep 0.4; grim "$OUT/8b-pagedown.png"
wtype -k Escape; sleep 0.3; wtype -k Escape; sleep 0.3; wtype -k Escape; sleep 0.3; wtype -k Escape; sleep 0.8; grim "$OUT/6-closed.png"
# Counting once a day is off until its line in Customise is chosen, and then it counts with the page closed too.
daily() { echo "DAILY $1: $(jq -c '[.bar.layout.right[] | .countDaily // false]' ~/.config/omarchy/shell.json) $(( $(jq .at ~/.local/state/agents-usage/claude.json) > $2 ))"; }
call jimenezcarrero.agents-usage open; sleep 3; daily "at first" 0; jq -c '.at = 1' ~/.local/state/agents-usage/claude.json >"$OUT/at"; for f in ~/.local/state/agents-usage/{claude,codex,agy,opencode,local}.json; do [[ ! -e $f ]] || { jq -c '.at = 1' "$f" >"$OUT/at"; cp "$OUT/at" "$f"; }; done; rm -f "$OUT/at"; echo 1 >~/.local/state/agents-usage/lock
wtype c; sleep 0.5; for _ in {1..14}; do wtype -k Down; done; wtype -k Up; sleep 0.3; grim "$OUT/9-daily.png"; daily "before the key" 1; wtype -k Return; sleep 4; grim "$OUT/9b-daily-on.png"; daily "after it" 1
# Themes switched the way omarchy-theme-set does it, with the page open. THEMES="a b" to choose.
[[ -z ${THEMES:-} ]] || { call jimenezcarrero.agents-usage open; sleep 1; wtype aaa; sleep 0.3; wtype ttt; sleep 0.5; }
for name in ${THEMES:-}; do
  timeout 5 qs ipc -n -p $cfg call -- shell applyTheme "$(base64 -w0 "/usr/share/omarchy/themes/$name/colors.toml")" "" >/dev/null; sleep 1.2; grim "$OUT/theme-$name.png"
done
kill $shell; exit 0
I
chmod +x "$work/inner.sh"
cd "${OMARCHY_REPO:?a checkout of omacom/omarchy, for its hidden session}"
env -u USAGE_STATE HOME="$home" XDG_STATE_HOME= XDG_CONFIG_HOME= XDG_CACHE_HOME= XDG_DATA_HOME= OUT="$out" OMARCHY_PATH=/usr/share/omarchy PATH="/usr/share/omarchy/bin:$PATH" \
  timeout 80 ./test/headless timeout 60 bwrap --ro-bind / / --dev-bind /dev /dev --proc /proc --bind /tmp /tmp --bind "$work" "$work" --bind "$out" "$out" --ro-bind "$home/.local/state/omarchy/agents/usage" "$home/.local/state/omarchy/agents/usage" --tmpfs /run/dbus --unshare-net --unshare-pid --die-with-parent \
  dbus-run-session -- "$work/inner.sh" 2>&1 | tee "$out/said" | tail -24
grep -E "WARN|ERROR" "$out/shell.log" | grep -iE "usage|Model.js|Entry" | sort | uniq -c | head -20 || true
for shot in "${shots[@]}"; do [[ -s $out/$shot.png ]] || { echo "FAIL: no picture $shot"; exit 1; }; done
grep -qF 'DAILY before the key: [false] 0' "$out/said" && grep -qF 'DAILY after it: [true] 1' "$out/said" || { echo "FAIL: counting once a day"; exit 1; }
! grep -E "TypeError|ReferenceError|not a type" "$out/shell.log" || exit 1
echo ok
