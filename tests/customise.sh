#!/bin/bash
# Runs customise.qml, four parts at a time. Usage: customise.sh <plugin dir> <out-dir>. Prints the failures and a count.
H=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd); P=$(realpath "$1"); O=$(realpath -m "$2"); mkdir -p "$O"; export TMPDIR; TMPDIR=$(mktemp -d /tmp/usage-customise.XXXX); trap 'rm -rf -- "$TMPDIR"' EXIT; unfinished=0
one() { local s=$TMPDIR/state-$3; mkdir -p "$s"; case $1 in
    bad) echo '{"version":1,"sect' > "$s/view.json";;
    odd) echo '{"version":1,"sections":[null,["kinds"],"x",["figures",true],["figures",false]],"columns":7}' > "$s/view.json";;
    older) echo '{"version":1,"sections":[["table",true],["gone",true],["chart",false]],"columns":[["cost",false],["zzz",true]]}' > "$s/view.json";;
    new2) echo '{"version":2,"sections":[["kinds",false]],"columns":[["cost",false]]}' > "$s/view.json";;
    text2) echo '{"version":1,"sections":[["kinds","false"],["figures",0],["chart",true],["table",false]],"columns":[["first",null],["tokens",false]]}' > "$s/view.json";;
  esac; CASE=$1 STATE=$s PLUGIN=$P "$H/page.sh" "$O/$2" "$H/customise.qml" > "$O/$2.txt" 2>&1; }
export -f one; export H P O
cases=(list hide keys save load bad odd older filters titles keys2 sort2 narrow2 count2 new2 text2)
for c in "${cases[@]}"; do rm -f "$O/$c.txt"; done
printf '%s\n' list hide keys bad odd older filters titles keys2 sort2 narrow2 count2 new2 text2 save+load | xargs -P4 -I{} bash -c 'c={}; if [[ $c == save+load ]]; then one save save kept; one load load kept; else one $c $c $c; fi'
for c in "${cases[@]}"; do
  { sed -E 's/^.*(TEST)/\1/' "$O/$c.txt" | grep -E "TEST (FAIL|note)"; grep -E "WARN.*\.(qml|js)|(Type|Reference|Syntax)Error" "$O/$c/log" | grep -vE "qmlscanner|to QColor|@plugins/agents/"; } | sort -u | sed "s/^/$c: /" | cut -c1-260
  grep -q "TEST ok the end" "$O/$c.txt" || { echo "$c: DID NOT FINISH"; unfinished=$((unfinished + 1)); }; done
total() { local c n=0; for c in "${cases[@]}"; do n=$((n + $(grep -c "$1" "$O/$c.txt"))); done; echo $n; }; ok=$(total 'TEST ok'); bad=$(total 'TEST FAIL'); echo "$ok ok, $bad failed, $unfinished unfinished"; (( bad == 0 && unfinished == 0 ))
