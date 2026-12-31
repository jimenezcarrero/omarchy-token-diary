#!/usr/bin/python3
"""The counting script's own logic: prices, long requests, and what a new scan may replace."""
import contextlib, importlib.machinery, importlib.util, io, json, os, subprocess, sys, tempfile
sys.dont_write_bytecode = True
os.environ["USAGE_STATE"] = tempfile.mkdtemp()
path = os.path.join(os.path.dirname(os.path.abspath(__file__)), "../bin/usage-scan")
loader = importlib.machinery.SourceFileLoader("scan", path)
scan = importlib.util.module_from_spec(importlib.util.spec_from_loader("scan", loader)); loader.exec_module(scan)

def ten(n): return [n] + [0] * 9
def one(tokens, prompts=1, model="m", **more): return {"models": {model: ten(tokens)} if tokens else {}, "prompts": prompts, **more}
def merged(old, known=(), **sessions): return scan.merge({"d1": old}, {"days": {"d1": sessions}, "known": known}).get("d1", {})
def total(sessions): return sum(map(scan.tokens_in, sessions.values()))

assert total(merged(dict(a=one(100)), a=one(150))) == 150                                      # a session grows
assert total(merged(dict(a=one(100)), b=one(150))) == 250                                      # one deleted, another begun
assert merged(dict(a=one(100, 5)), a=one(40, 1)) == {"a": one(100, 5)}                         # partly deleted
assert merged(dict(a=one(100, 1, "codex")), a=one(100, 1, "real")) == {"a": one(100, 1, "real")}  # renamed, not doubled
assert merged(dict(a=one(100, 5)), a=one(150, 1)) == {"a": one(150, 5)}                        # prompts never shrink
assert merged(dict(a=one(100, 1)), a=one(0, 3)) == {"a": one(100, 3)}
assert merged(dict(a=one(100, quiet=True)), a=one(150)) == merged(dict(a=one(100)), a=one(150, quiet=True)) == {"a": one(150)}
assert scan.merge({"d0": {"a": one(1)}}, {"days": {}, "known": []}) == {"d0": {"a": one(1)}}   # a day all gone
# Prompts without their session count until it is found.
assert merged(dict(a=one(0, 3, typed=True)), a=one(0, 2, typed=True)) == {"a": one(0, 3, typed=True)}
assert merged(dict(a=one(0, 3, typed=True), b=one(5)), ["d1"]) == {"b": one(5)}

# What Claude Code's days were counted from can't go missing: a new count would lose what its deleted sessions had.
scan.STATE.joinpath("claude.json").write_text(json.dumps({"version": 2, "complete": True, "at": 0, "zones": [[0, ""]], "days": {}, "counted": {"2026-12-10": {"a": one(1)}}}))
try: scan.saved_replies(); assert False
except ValueError: scan.STATE.joinpath("claude.json").unlink()
assert scan.saved_replies() == scan.KEPT

# Every price in the list is whole, and none is missing for long requests only.
listed = json.loads((scan.HERE / "prices.json").read_text())
with contextlib.redirect_stderr(io.StringIO()) as said: assert scan.with_own({"models": {}, "local": {}}, {k: listed[k] for k in ("models", "local")}) == {k: listed[k] for k in ("models", "local")}
assert said.getvalue() == ""

# One's own prices win, whole models at a time, and leave the list itself alone.
shared = {"models": {"a": {"input": 1, "write": 2}, "b": {"input": 3}}, "local": {}, "eur_per_usd": None}
full = {"input": 9, "output": 8, "read": 0}
mine = scan.with_own(shared, {"models": {"a": full}, "local": {"x": full}, "eur_per_usd": 0.9, "other": 1})
assert mine == {"models": {"a": full, "b": {"input": 3}}, "local": {"x": full}, "eur_per_usd": 0.9}
# An entry that isn't complete, or isn't numbers, is left out instead of making something free or failing.
for bad in ({"input": 9}, dict(full, input="9"), dict(full, read=-1), dict(full, output=True), dict(full, long={"input": 1}, long_over=5), dict(full, long=dict(full, write=1), long_over=5), *({**full, "from": change} for change in ([], {"2027-01-01": {"input": 1}}, {"20270101": full}, {"2027-01-01": {**full, "long": None}}, {"2027-01-01": {**full, "long_over": 5}})), 7):
  with contextlib.redirect_stderr(io.StringIO()) as said: assert scan.with_own(shared, {"models": {"a": bad}, "eur_per_usd": "1"}) == shared
  assert "prices: a" in said.getvalue()
dated = {**full, "from": {"2027-01-01": full}}; assert scan.with_own(shared, {"models": {"a": dated}})["models"]["a"] == dated
assert shared["models"]["a"] == {"input": 1, "write": 2} and scan.with_own(shared, {}) == shared

# Long Codex requests, in each form its files have used; a repeated line counts once, a short request not at all.
sys.path.insert(0, scan.ROOT + "/shell/plugins/agents")
import collectors
def usage(n): return {"last_token_usage": {"input_tokens": n, "cached_input_tokens": n - 10, "output_tokens": 7}, "total_token_usage": {"n": n}}
at = {"timestamp": "2026-10-24T12:00:00Z"}
turn = {"type": "turn_context", "payload": {"model": "gpt-6.2-sol"}, **at}
forms = [lambda u: {"type": "event_msg", "payload": {"type": "token_count", "info": u}}, lambda u: {"type": "token_count", "info": u},
  lambda u: {"type": "response_item", "payload": {"payload": {"type": "token_count", "info": u}}}]
for form in forms:
  rollout = scan.STATE / "rollout.jsonl"
  rollout.write_text("".join(json.dumps(e) + "\n" for e in [turn, {**form({"last_token_usage": {}, "total_token_usage": {"n": 300000}}), **at}, {**form(usage(300000)), **at}, {**form(usage(300000)), **at}, {**form(usage(1000)), **at}]))
  assert list(scan.long_requests(collectors, rollout).values()) == [[10, 7, 299990, 0]]

# A damaged history file is reported and left as it was.
scan.STATE.joinpath("claude.json").write_text("{half")
shown = scan.page({})
assert [(a["id"], a["failed"]) for a in shown["agents"]] == [("claude", True)] and scan.STATE.joinpath("claude.json").read_text() == "{half"

# An announced price starts on its day.
assert [scan.price_of("agy", "gemini-3.8-flash-high", day)["input"] for day in ("2026-12-31", "2027-01-01")] == [0.75, 1.5] and scan.price_of("agy", "gemini-4-carbon", "2027-01-12")["write"] == 5

# A saved file with something impossible in it is refused, never shown or written over.
def refused(name, read, text):
  scan.STATE.joinpath(name).write_text(text)
  try: read()
  except ValueError: return scan.STATE.joinpath(name).read_text() == text
  finally: scan.STATE.joinpath(name).unlink()
  return False
def held(one, day="2026-12-10", **more): return json.dumps({"version": 2, "complete": True, "at": 0, "zones": [[0, ""]], "days": {}, "counted": {day: {"a": one}}, **more})
fine = {"models": {"m": [1, 1, 1, 5, 0, 0, 0, 0, 5, 0]}, "prompts": 1}
wrong = [held({**fine, "models": {"m": t}}) for t in ([1] * 8, [-1] + [0] * 9, [1.5] + [0] * 9, [0] * 8 + [1, 0], None)]
wrong += [held({**fine, "prompts": True}), held({"prompts": 1}), held({**fine, "quiet": 1}), held(fine, "20261210"), held(fine, zones=[]), held(fine, zones=[["0", ""]]), held(fine, at=None), held(fine, days=[]), held(fine).replace("[1, 1", "[1e400, 1"), "[]", "{"]
assert not refused("codex.json", lambda: scan.saved_history("codex"), held(fine)) and all(refused("codex.json", lambda: scan.saved_history("codex"), text) for text in wrong)
reply = ["m", "2026-12-10", 1, 1, 1, 5, 5, 1.5, "x", False, ["a"]]
def kept(**more): return json.dumps({"version": 2, "replies": {"r": reply}, "prompts": {"p": ["2026-12-10", None, ["a"]]}, "totals": {"t": ["s", "a", "2026-12-10", None, {"m": [1, 0, 0, 0]}, ""]}, **more})
wrong = [kept(replies={"r": reply[:i] + [bad] + reply[i + 1:]}) for i, bad in ((0, 1), (1, "x"), (2, -1), (3, 1.5), (6, 6), (7, "now"), (8, None), (9, 0), (10, "oops"), (10, []))]
wrong += [kept(replies=[]), kept(replies={"r": []}), kept(prompts={"p": ["2026-12-10", None, "a"]}), kept(totals={"t": ["s", "a", "2026-12-10", None, {"m": [1]}, ""]}), kept().replace("1.5", "NaN"), kept().replace("1.5", "1e999")]
assert not refused("replies.json", scan.saved_replies, kept()) and [text for text in wrong if not refused("replies.json", scan.saved_replies, text)] == []

price = {"input": 1, "output": 10, "read": 0.1, "write": 2, "long": {"input": 2, "output": 15, "read": 0.2, "write": 4}}
m = 1000000
assert scan.dollars(price, [m, m, m, m, 0, 0, 0, 0]) == [1, 10, 0.1, 2]
assert scan.dollars(price, [0, 0, 0, 0, m, m, m, m]) == [2, 15, 0.2, 4]
assert scan.dollars(None, [1] * 8) is None
assert scan.dollars({"input": 1}, [1, 0, 0, 1, 0, 0, 0, 0]) is None
assert scan.dollars({"input": 1, "write": 1, "long": {"input": 2}}, [0, 0, 0, 0, 1, 0, 0, 1]) is None
assert scan.base_name("claude-haiku-4-5-20251001") == "claude-haiku-4-5" and scan.base_name("gpt-6.3-astra-high") == "gpt-6.3-astra"
# The level and the date in either order are the same model; an exact name wins; two unknown ones stay two.
assert {scan.base_name(name) for name in ("gpt-6.2-sol-20261104-high", "gpt-6.2-sol-high-20261104", "gpt-6.2-sol")} == {"gpt-6.2-sol"} and scan.base_name("gpt-5.1-codex-max") == "gpt-5.1-codex-max"
assert scan.base_name("foo-high") != scan.base_name("foo-low")
assert scan.price_of("local", "never-heard-of-it") is None and scan.price_of("local", "_") is None
# What Claude keeps only five minutes costs less, in both prices.
brief = {"input": 4, "output": 20, "read": 0.2, "write": 8, "write5": 5, "long": {"input": 4, "output": 20, "read": 0.2, "write": 16, "write5": 10}}
assert [scan.dollars(brief, t)[3] for t in ([0, 0, 0, m, 0, 0, 0, 0, m, 0], [0, 0, 0, m, 0, 0, 0, m, 0, m], [0, 0, 0, m, 0, 0, 0, 0])] == [5, 18, 8]
# Only the difference between the long and the normal price counts as extra, and nothing where a price is unknown.
price = {"input": 1, "output": 1, "read": 1, "long": {"input": 3, "output": 1, "read": 1}}
assert scan.long_extra(price, [10**6] * 3 + [0] + [10**6] * 3 + [0]) == [2, 0, 0, 0] and scan.long_extra(None, [1] * 8) == [0, 0, 0, 0]
price["long"] = {"input": 3, "output": 1.5, "read": 1.25}
assert scan.long_extra(price, [0, 0, 0, 0] + [10**6] * 3 + [0]) == [2, 0.5, 0.25, 0]

# A link left where a file is saved or locked is never followed.
other = scan.STATE / "other"; other.write_text("mine")
scan.STATE.joinpath("codex.part").symlink_to(other)
scan.write(scan.STATE / "codex.json", {"a": 1})
assert other.read_text() == "mine" and scan.STATE.joinpath("codex.json").read_text() == '{"a":1}' and not scan.STATE.joinpath("codex.json").is_symlink()
for link in (os.symlink, os.link):
  scan.STATE.joinpath("lock").unlink(missing_ok=True); link(other, scan.STATE / "lock")
  subprocess.run([sys.executable, path, "--daily"], env={**os.environ, "USAGE_STATE": str(scan.STATE)}, capture_output=True, timeout=60)
  assert other.read_text() == "mine"

# What a count prints is read up to a size and for a time, and only if it ended well.
def printed(code, **limits):
  process = subprocess.Popen([sys.executable, "-c", code], stdout=subprocess.PIPE)
  try: return scan.printed(process, **limits)
  except (ValueError, subprocess.TimeoutExpired) as stop: return type(stop)
  finally: process.kill(); process.wait(); process.stdout.close()
assert printed("print('x' * 200000, end='')") == b"x" * 200000 and printed("print(1); raise SystemExit(1)") is ValueError
assert printed("print('x' * 99, end='')", most=99) == b"x" * 99 and printed("print('x' * 100, end='')", most=99) is ValueError
assert printed("import os, time; os.close(1); time.sleep(30)", seconds=0.5) is subprocess.TimeoutExpired
assert printed("import os, time; os.close(1); time.sleep(0.6)", seconds=0.3) is printed("while True: print('x' * 1000)", seconds=0.3, most=2**40) is subprocess.TimeoutExpired
assert printed("while True: print('x' * 1000)", most=100000) is ValueError and printed("import time; print(1, flush=True); time.sleep(30)", seconds=0.5) is subprocess.TimeoutExpired
print("ok")
