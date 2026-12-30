#!/usr/bin/python3
"""The counting script's own logic: prices, long requests, and what a new scan may replace."""
import contextlib, importlib.machinery, importlib.util, io, json, os, sys, tempfile
sys.dont_write_bytecode = True
os.environ["USAGE_STATE"] = tempfile.mkdtemp()
path = os.path.join(os.path.dirname(os.path.abspath(__file__)), "../bin/usage-scan")
loader = importlib.machinery.SourceFileLoader("scan", path)
scan = importlib.util.module_from_spec(importlib.util.spec_from_loader("scan", loader)); loader.exec_module(scan)

def one(tokens, prompts=1, model="m"): return {"models": {model: [tokens] + [0] * 7} if tokens else {}, "prompts": prompts}
def saved(complete=True, **sessions): return {"d1": {"sessions": sessions}}
def merged(old, complete=True, **sessions): return scan.merge(old, {"days": {"d1": sessions}})["d1"]["sessions"]
def total(sessions): return sum(sum(map(sum, s["models"].values())) for s in sessions.values())

assert total(merged(saved(a=one(100)), a=one(150))) == 150                                      # a session grows
assert total(merged(saved(a=one(100)), b=one(150))) == 250                                      # one deleted, another begun
assert merged(saved(a=one(100, 5)), a=one(40, 1)) == {"a": one(100, 5)}                         # partly deleted
assert merged(saved(a=one(100, 1, "codex")), a=one(100, 1, "real")) == {"a": one(100, 1, "real")}  # renamed, not doubled
assert merged(saved(a=one(100, 5)), a=one(150, 1)) == {"a": one(150, 5)}                        # prompts never shrink
assert merged(saved(a=one(100, 1)), a=one(0, 3)) == {"a": one(100, 3)}
assert "d0" in scan.merge({"d0": saved(a=one(1))["d1"]}, {"days": {}})                # a day all gone
assert merged(saved(a=one(100, 3)), b=one(0, 3)) == {"a": one(100, 3)}                          # only its prompts left
# A scan that couldn't read everything adds what it found, and takes nothing away.
assert total(merged(saved(a=one(100), b=one(30)), False, a=one(150))) == 180
assert total(merged(saved(a=one(100)), False, a=one(50))) == 100

# A running total passes to other days as its sessions come and go: the saved ones stay, and only its growth is added.
def ten(n): return [n] + [0] * 9
def running(days): return {day: {"sessions": {"t": {"models": {"m": ten(n)}, "prompts": 0, "quiet": True}}} for day, n in days.items()}
def grown(new):
  days = scan.merge(running({"d1": 5, "d2": 3}), {"days": {day: entry["sessions"] for day, entry in running(new).items()}, "totals": ["t"]})
  return [days.get(day, {"sessions": {}})["sessions"].get("t", {"models": {"m": [0]}})["models"]["m"][0] for day in ("d1", "d2", "d3")]
assert [grown(new) for new in ({"d2": 8}, {"d2": 10}, {"d2": 6}, {"d1": 5, "d2": 3, "d3": 4}, {"d2": 7, "d3": 4})] == [[5, 3, 0], [5, 5, 0], [5, 3, 0], [5, 3, 4], [5, 3, 3]]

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
for bad in ({"input": 9}, dict(full, input="9"), dict(full, read=-1), dict(full, output=True), dict(full, long={"input": 1}, long_over=5), dict(full, long=dict(full, write=1), long_over=5), {**full, "from": {"2027-01-01": {"input": 1}}}, 7):
  with contextlib.redirect_stderr(io.StringIO()) as said: assert scan.with_own(shared, {"models": {"a": bad}, "eur_per_usd": "1"}) == shared
  assert "prices: a" in said.getvalue()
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

# A saved file with impossible numbers is refused, never shown.
def held(one, zones=[[0, ""]]): return json.dumps({"version": 2, "complete": True, "zones": zones, "days": {"2026-12-10": {"sessions": {"a": one}}}})
fine = {"models": {"m": [1, 1, 1, 5, 0, 0, 0, 0, 5, 0]}, "prompts": 1, "items": ["x"]}
wrong = [{**fine, "models": {"m": ten}} for ten in ([1] * 8, [-1] + [0] * 9, [1.5] + [0] * 9, [0] * 8 + [1, 0], None)] + [{**fine, "items": [[]]}, {**fine, "prompts": True}, {"prompts": 1}]
for text, good in [(held(fine), True)] + [(held(one), False) for one in wrong] + [(held(fine).replace("[1, 1", "[1e400, 1"), False), (held(fine, []), False), (held(fine, [["0", ""]]), False)]:
  scan.STATE.joinpath("codex.json").write_text(text)
  try: scan.saved_history("codex"); read = True
  except ValueError: read = False
  assert read == good, text
scan.STATE.joinpath("codex.json").unlink()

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
print("ok")
