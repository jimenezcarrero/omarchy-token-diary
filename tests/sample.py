#!/usr/bin/python3
"""An invented history for the tests and pictures, always the same but ending today. Usage: sample.py <folder>"""
import datetime, json, os, random, sys
out = sys.argv[1]; os.makedirs(out, exist_ok=True); rnd = random.Random(7); today = datetime.date.today()
# model: days ago of its first and last use, how often, and its size
USE = {"claude": {"claude-haiku-4-5": (118, 60, .3, .05), "claude-opus-5": (115, 75, .6, 1), "claude-opus-5-5": (80, 20, .6, 1), "claude-haiku-5-5": (70, 1, .3, .05), "claude-fable-5-2": (40, 25, .5, .6), "claude-opus-5-6": (14, 0, .9, 1.4)},
  "codex": {"gpt-5.5": (100, 85, .4, .4), "gpt-6-sol": (78, 60, .5, .6), "gpt-6.1-sol": (59, 35, .5, .7), "gpt-unpriced": (50, 48, 1, .1), "gpt-6.2-sol": (24, 2, .6, .9), "gpt-6.3-astra": (9, 0, .8, 1)},
  "agy": {"gemini-helium": (20, 3, .4, .3)}, "local": {"inkling-2-mini-llamacpp": (16, 5, .5, .02), "my-swift-qwen4": (4, 1, 1, .05)}}
for agent, models in USE.items():
  days = {}
  for ago in range(120, -1, -1):
    used = {}
    for model, (first, last, often, size) in models.items():
      if ago in (first, last) or first > ago > last and rnd.random() < often:
        n = size * rnd.uniform(.3, 1.7)
        used[model] = [int(6e5 * n), int(2e5 * n), int(3e7 * n), int(8e5 * n) if agent == "claude" else 0, 0, 0, 0, 0, 0, 0]
    if agent == "claude" and ago in (119, 120): used = None
    if used or used is None:
      day = (today - datetime.timedelta(ago)).isoformat()
      days[day] = {f"{agent}{ago:03}{i}": {"models": used if not i and used else {}, "prompts": rnd.randint(1, 20)} for i in range(rnd.randint(1, 2))}
  with open(f"{out}/{agent}.json", "w") as handle: json.dump({"version": 2, "days": days, "counted": {}, "complete": True, "at": 0, "zones": [[0, ""]]}, handle)
