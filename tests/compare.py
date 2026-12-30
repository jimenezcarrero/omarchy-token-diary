#!/usr/bin/env python3
"""Compares what the page's reader finds on this computer with what Omarchy's own agents menu saved, for the last six whole
days. Run it after an Omarchy update, once the menu has counted: the menu reads the agents' files with Omarchy's newest
code, the page with the copy in omarchy/, so a day the page has less of may be in a form the copy can't read.

  compare.py [folder with the menu's files]

It reads everything afresh into a folder of its own, so the page's saved history neither changes nor hides what is missing.
It fails when the page has less, or when there is nothing to compare. Less is a reason to look, not proof: the menu may
remember a session that was deleted since, and can count the copied replies of a branched Claude session twice in some
running totals."""
import collections, json, os, subprocess, sys, tempfile
from pathlib import Path

STATE = os.environ.get("XDG_STATE_HOME") or Path.home() / ".local/state"
MENU = Path(sys.argv[1]) if len(sys.argv) > 1 else Path(STATE) / "omarchy/agents/usage"

with tempfile.TemporaryDirectory() as empty:
  scan = subprocess.run([Path(__file__).resolve().parent.parent / "bin/usage-scan"], env={**os.environ, "USAGE_STATE": empty}, stdout=subprocess.PIPE, check=True)
page = json.loads(scan.stdout)
mine = collections.Counter()
for day, agent, model, tokens, *_ in page["rows"]: mine[agent, day] += sum(tokens)
known = {agent["id"]: agent for agent in page["agents"]}

wrong = compared = 0
# All of them, also one the page found nothing of: that is what a form it can't read at all looks like.
for name in ("claude", "codex", "agy", "opencode", "local"):
  if name in known and (known[name]["failed"] or not known[name]["complete"]):
    print(f"{name}: the page couldn't read everything")
    wrong += 1
    continue
  try: menu = json.loads((MENU / f"{name}.json").read_text())
  except FileNotFoundError:
    print(f"{name}: the menu has saved nothing")
    continue
  days = {one["date"]: one["messageCount"] for one in menu["recentDays"]}   # tokens, whatever its name says
  if max(days, default="") != page["today"]:
    print(f"{name}: the menu hasn't counted today, open it and wait a moment")
    wrong += 1
    continue
  for day, theirs in sorted(days.items()):
    ours = mine[name, day]
    # Today still goes on.
    if day == page["today"] or not (ours or theirs): continue
    compared += 1
    wrong += ours < theirs
    print(f"{name:7} {day} page {ours:>14,}  menu {theirs:>14,}  {'same' if ours == theirs else 'LESS' if ours < theirs else 'more'}")
print(f"{compared} days compared: " + ("look at the lines above" if wrong or not compared else "nothing missing"))
sys.exit(1 if wrong or not compared else 0)
