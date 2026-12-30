#!/usr/bin/env python3
"""Compares the days counted on this computer with the totals Omarchy's own agents menu saved for the last seven days.
Run it after an Omarchy update: the menu reads the agents' files with Omarchy's newest code, the page with the copy in
omarchy/, so a day the page has less of may be in a form the copy can't read. It counts again first, as R on the page does.

  compare.py [folder with the menu's files]

Fails when the page has less on a day that was over when the menu last counted. For Claude that is also what a branched
session does: the menu counts its copied replies twice in a running total, and the page doesn't."""
import collections, datetime, json, os, subprocess, sys
from pathlib import Path

STATE = os.environ.get("XDG_STATE_HOME") or Path.home() / ".local/state"
MENU = Path(sys.argv[1]) if len(sys.argv) > 1 else Path(STATE) / "omarchy/agents/usage"

page = json.loads(subprocess.run([Path(__file__).resolve().parent.parent / "bin/usage-scan"], stdout=subprocess.PIPE, check=True).stdout)
mine = collections.Counter()
for day, agent, model, tokens, *_ in page["rows"]: mine[agent, day] += sum(tokens)

less = compared = 0
for agent in page["agents"]:
  name = agent["id"]
  if agent["failed"] or not agent["complete"]: sys.exit(f"{name}: the page's own count isn't complete")
  try: menu = json.loads((MENU / f"{name}.json").read_text())
  except FileNotFoundError:
    print(f"{name}: the menu has saved nothing")
    continue
  counted = datetime.datetime.fromisoformat(menu["updatedAt"]).astimezone().date().isoformat()
  for one in menu["recentDays"]:
    day, theirs, ours = one["date"], one["messageCount"], mine[name, one["date"]]   # tokens, whatever its name says
    if day >= counted or not (ours or theirs): continue
    compared += 1
    less += ours < theirs
    print(f"{name:7} {day} page {ours:>14,}  menu {theirs:>14,}  {'same' if ours == theirs else 'LESS' if ours < theirs else 'more'}")
print(f"{compared} days compared, less on {less}")
sys.exit(1 if less or not compared else 0)
