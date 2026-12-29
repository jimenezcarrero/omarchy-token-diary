#!/bin/bash
# The local models in the original menu and in this one, side by side in a hidden session. omarchy-models and the
# launcher and notification commands are stand-ins that only write down how they were called. Isolated like
# real-shell.sh. Needs a local text model set up in Omarchy. Usage: local-models.sh <out-dir>
set -eu
here=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd); out=$(realpath -m "$1"); mkdir -p "$out"; bad=0
one() {
  local id=$1 work home; work=$(mktemp -d "${TMPDIR:-/tmp}/usage-local.XXXX"); home=$work/home; rm -f "$out/$id".*
  mkdir -p "$home/.config/omarchy/plugins" "$home/.local/state/omarchy/agents" "$work/bin"
  p="$home/.config/omarchy/plugins/jimenezcarrero.agents-usage"; mkdir -p "$p"; cp -r "$here"/{bin,i18n,*.qml,*.js,*.json} "$p/"; python3 "$here/tests/sample.py" "$home/.local/state/agents-usage"
  cp -rL ~/.local/state/omarchy/current "$home/.local/state/omarchy/"
  cp -r ~/.local/state/omarchy/agents/usage ~/.local/state/omarchy/agents/local-models.json "$home/.local/state/omarchy/agents/"
  mkdir "$home/.local/state/omarchy/agent-local"; cp ~/.local/state/omarchy/agent-local/{status,list,network}.json "$home/.local/state/omarchy/agent-local/"
  for name in omarchy-models omarchy-models-launchers omarchy-notification-send; do printf '#!/bin/bash\necho "%s $*" >>"$OUT/$ID.calls"\n' $name >"$work/bin/$name"; done; chmod +x "$work"/bin/*
  echo '{"version":1,"bar":{"layout":{"left":[],"center":[{"id":"omarchy.clock"}],"right":[{"id":"'$id'"}]}},"plugins":[]}' >"$home/.config/omarchy/shell.json"
  cat >"$work/inner.sh" <<'I'
#!/bin/bash
cfg=/usr/share/omarchy/shell; s=~/.local/state/omarchy/agent-local/status.json; r=$(jq -r 'first(.models | to_entries[] | select((.value.kind // "text") == "text") | .key)' $s)
quickshell -p $cfg --no-color >"$OUT/$ID.log" 2>&1 & shell=$!
summon() { said=$(timeout 5 qs ipc -n -p $cfg call -- shell summon $ID "{}" 2>&1) || true; [[ $said == ok ]] || { echo "the menu did not open: $said"; exit 1; }; echo "$said" >>"$OUT/$ID.summons"; }
for _ in {1..60}; do qs ipc -n -p $cfg show 2>/dev/null | grep -q "target $ID" && break; sleep 0.25; done; hyprctl dismissnotify >/dev/null 2>&1
summon; sleep 2; wtype -k End; sleep 0.7; grim "$OUT/$ID.png"
# A model that finishes its setup: one notice, not two.
set_unit() { jq --arg r $r --arg u "$1" --arg s "$2" '.models[$r].unit=$u | .models[$r].sub_state=$s | .models[$r].kind="text"' $s >$s.new && mv $s.new $s; sleep 1; }
set_unit installing downloading; set_unit active running; sleep 0.5; grim "$OUT/$ID.active.png"
# A second screen comes and goes; the models must still be there.
wtype -k Escape; hyprctl output create headless EXTRA >/dev/null; sleep 1.5; hyprctl -j monitors | jq length >"$OUT/$ID.screens"; hyprctl output remove EXTRA >/dev/null; sleep 1.5; hyprctl -j monitors | jq length >>"$OUT/$ID.screens"
summon; sleep 1.5; wtype -k End; sleep 0.7; grim "$OUT/$ID.after.png"
cp ~/.local/state/omarchy/agents/local-models.json "$OUT/$ID.added"; kill $shell; exit 0
I
  chmod +x "$work/inner.sh"
  (cd "${OMARCHY_REPO:?a checkout of omacom/omarchy, for its hidden session}"; env -u USAGE_STATE HOME="$home" XDG_STATE_HOME= XDG_CONFIG_HOME= XDG_CACHE_HOME= XDG_DATA_HOME= OUT="$out" ID="$id" OMARCHY_PATH=/usr/share/omarchy PATH="$work/bin:/usr/share/omarchy/bin:$PATH" \
    timeout 60 ./test/headless timeout 50 bwrap --ro-bind / / --dev-bind /dev /dev --proc /proc --bind /tmp /tmp --bind "$work" "$work" --bind "$out" "$out" --ro-bind "$home/.local/state/omarchy/agents/usage" "$home/.local/state/omarchy/agents/usage" --tmpfs /run/dbus --unshare-net --unshare-pid --die-with-parent \
    dbus-run-session -- "$work/inner.sh" >"$out/$id.steps" 2>&1) || touch "$out/$id.failed"
}
one omarchy.agents & one jimenezcarrero.agents-usage & wait
count() { grep -c "^$1" "$out/$2.calls" || true; }
fail() { echo "FAIL: $*"; bad=1; }
for id in omarchy.agents jimenezcarrero.agents-usage; do
  [[ ! -e $out/$id.failed ]] || fail "$id ended early: $(tail -n 1 "$out/$id.steps")"
  echo "$id: notices $(count omarchy-notification-send $id), launcher runs $(count omarchy-models-launchers $id), refreshes $(count 'omarchy-models refresh' $id), screens $(paste -sd, "$out/$id.screens")"
  if grep -hE "not a type|unavailable|TypeError|ReferenceError|Cannot assign|overrid|[Bb]inding loop|widget .* failed|null for" "$out/$id.log"; then bad=1; fi
  [[ $(count omarchy-notification-send $id) == 1 ]] || fail "$id: notices"
  [[ $(paste -sd, "$out/$id.screens") == 2,1 ]] || fail "$id: the second screen did not come and go"
done
[[ $(count omarchy-models-launchers omarchy.agents) == $(count omarchy-models-launchers jimenezcarrero.agents-usage) ]] || fail "launcher runs"
(( $(count 'omarchy-models refresh' jimenezcarrero.agents-usage) == $(count 'omarchy-models refresh' omarchy.agents) + 1 )) || fail "more than one service"
cmp "$out"/{omarchy.agents,jimenezcarrero.agents-usage}.added || fail "the saved list"
# Below the title, where only this menu has one more button, both must look the same.
for shot in png active.png after.png; do
  a=$out/omarchy.agents.$shot b=$out/jimenezcarrero.agents-usage.$shot
  if [[ ! -s $a || ! -s $b ]]; then fail "no picture $shot"; continue; fi
  code=0; off=$(magick compare -metric AE "$a[760x850+1140+200]" "$b[760x850+1140+200]" null: 2>&1) || code=$?
  [[ $code -le 1 && $off =~ ^[0-9]+ ]] || { fail "compare: $off"; continue; }
  echo "$shot: ${BASH_REMATCH[0]} of 646000 pixels differ"; (( BASH_REMATCH[0] < 500 )) || fail "the menus differ"
done
(( bad )) && exit 1; echo ok
