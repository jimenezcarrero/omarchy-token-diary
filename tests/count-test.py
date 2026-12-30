#!/usr/bin/python3
"""Counts invented sessions with the real script, from the agents' files to the page's rows: sandbox, collectors, saved
history and prices. Each home is thrown away. Needs bubblewrap."""
import datetime, fcntl, importlib.machinery, importlib.util, json, os, pathlib, shutil, sqlite3, stat, subprocess, sys, tempfile, time
from compression import zstd
sys.dont_write_bytecode = True
root = pathlib.Path(__file__).resolve().parent.parent; script = root / "bin/usage-scan"
# Not under /tmp, which the sandbox replaces.
base = pathlib.Path(tempfile.mkdtemp(prefix="usage-count-", dir=os.environ.get("COUNT_TMP") or pathlib.Path.home() / ".cache"))
DAY = "2026-12-10"; OPUS = "claude-opus-5-6"; homes = 0

def home():
  global homes; homes += 1
  (base / str(homes)).mkdir(); return base / str(homes)

def count(home, *args, zone="Europe/Madrid", **more):
  env = {"HOME": str(home), "USAGE_STATE": str(home / "state"), "PATH": "/usr/bin:/bin", "TZ": zone, "LANG": "C.UTF-8", "OMARCHY_PATH": "/nowhere", **more}
  done = subprocess.run([script, *args], env=env, capture_output=True, text=True); assert done.returncode == 0, done.stderr
  return json.loads(done.stdout)

def rows(page): return sorted((r[0], r[1], r[2], *r[3]) for r in page["rows"])
def cost(page): return round(sum(sum(r[4]) for r in page["rows"]), 6)
def sessions(page): return len({a[1] + key for a in page["activity"] for key in a[3]})
def prompts(page): return sum(a[2] for a in page["activity"])
def lines(path, entries, mode="w"):
  path.parent.mkdir(parents=True, exist_ok=True)
  with open(path, mode) as file: file.writelines(json.dumps(e) + "\n" for e in entries)

def prompt(session, id, at=DAY + "T10:00:00Z"): return {"type": "user", "sessionId": session, "uuid": id, "timestamp": at, "message": {"role": "user", "content": "hello"}}
def reply(session, id, tokens, at=DAY + "T10:01:00Z", brief=None):
  usage = dict(zip(("input_tokens", "output_tokens", "cache_read_input_tokens", "cache_creation_input_tokens"), tokens))
  if brief is not None: usage["cache_creation"] = {"ephemeral_5m_input_tokens": brief, "ephemeral_1h_input_tokens": tokens[3] - brief}
  return {"type": "assistant", "sessionId": session, "uuid": "u" + id, "requestId": "r" + id, "timestamp": at, "message": {"id": "m" + id, "role": "assistant", "model": OPUS, "usage": usage}}
def claude(home, session, entries, mode="w"): lines(home / f".claude/projects/p/{session}.jsonl", entries, mode)
def codex(id, *requests, at=DAY + "T10:00:00Z"):
  entries, total = [("session_meta", {"id": id, "model_provider": "openai"}), ("turn_context", {"model": "gpt-6.2-sol"}), ("event_msg", {"type": "user_message", "message": "hello"})], 0
  for sent, said in requests:
    total += sent; entries.append(("event_msg", {"type": "token_count", "info": {"last_token_usage": {"input_tokens": sent, "cached_input_tokens": 0, "output_tokens": said}, "total_token_usage": {"input_tokens": total}}}))
  return [{"type": type, "payload": payload, "timestamp": at} for type, payload in entries]

def tests():
  # A session counted twice is there once, and grows with what is added. Nobody else can read what is saved.
  h = home(); claude(h, "a", [prompt("a", "p1"), reply("a", "1", (1000, 100, 5000, 200))])
  for again in range(2): page = count(h)
  assert rows(page) == [(DAY, "claude", OPUS, 1000, 100, 5000, 200)] and (prompts(page), sessions(page)) == (1, 1)
  assert cost(page) == round((1000 * 4 + 100 * 20 + 5000 * 0.2 + 200 * 8) / 1e6, 6)
  assert {stat.S_IMODE(f.stat().st_mode) for f in (h / "state").glob("*.json")} == {0o600} and stat.S_IMODE((h / "state").stat().st_mode) == 0o700
  assert not any(word in f.read_text() for f in (h / "state").glob("*.json") for word in ("hello", '"a"', "m1", str(h)))
  claude(h, "a", [reply("a", "2", (10, 1, 0, 0))], "a"); assert rows(count(h)) == [(DAY, "claude", OPUS, 1010, 101, 5000, 200)]
  # Saved figures outlive the session.
  claude(h, "a", [prompt("a", "p2", "2026-12-11T10:00:00Z")], "a"); count(h)
  shutil.rmtree(h / ".claude"); page = count(h); assert rows(page) == rows(count(h, "--saved")) == [(DAY, "claude", OPUS, 1010, 101, 5000, 200)] and prompts(page) == 2
  # Of two copies of a reply the finished one counts, also when it is the one that goes.
  h = home(); claude(h, "a", [reply("a", "1", (1000, 100, 0, 0))]); count(h); (h / ".claude/projects/p/a.jsonl").unlink(); claude(h, "b", [reply("b", "1", (1000, 1, 0, 0))]); assert rows(count(h)) == [(DAY, "claude", OPUS, 1000, 100, 0, 0)]

  # A branch copies its parent's replies under a new id, before or after the first count, and its parent may go.
  first = [prompt("a", "p1"), reply("a", "1", (1000, 100, 0, 0))]
  branch = [dict(e, sessionId="b") for e in first] + [prompt("b", "p2"), reply("b", "2", (30, 3, 0, 0))]
  for before in (True, False):
    h = home(); claude(h, "a", first)
    if before: count(h)
    claude(h, "b", branch); page = count(h)
    assert rows(page) == [(DAY, "claude", OPUS, 1030, 103, 0, 0)] and sessions(page) == 2, rows(page)
    # One goes while the other grows, on the same day.
    gone, left = ("a", "b") if before else ("b", "a")
    (h / f".claude/projects/p/{gone}.jsonl").unlink(); page = count(h); assert rows(page) == [(DAY, "claude", OPUS, 1030, 103, 0, 0)] and prompts(page) == 2
    claude(h, left, [reply(left, "3", (20, 2, 0, 0))], "a"); page = count(h); assert rows(page) == [(DAY, "claude", OPUS, 1050, 105, 0, 0)] and prompts(page) == 2

  # A journey moves nothing that was counted before it, also when a session is branched or unreadable meanwhile.
  h = home(); night = DAY + "T03:00:00Z"; claude(h, "a", [reply("a", "1", (1000, 100, 0, 0), night)]); expected = [(DAY, "claude", OPUS, 1000, 100, 0, 0)]
  lines(h / ".codex/sessions/2026/12/10/rollout-2026-12-10T03-00-00-c1.jsonl", codex("c1", (1000, 7), at=night)); expected.append((DAY, "codex", "gpt-6.2-sol", 1000, 7, 0, 0))
  assert rows(count(h)) == expected
  (h / ".claude/projects/p/a.jsonl").rename(h / "away"); assert rows(count(h, zone="America/New_York")) == expected; (h / "away").rename(h / ".claude/projects/p/a.jsonl")
  claude(h, "b", [reply("b", "1", (1000, 100, 0, 0), night), reply("b", "2", (30, 3, 0, 0), night)]); expected[0] = (DAY, "claude", OPUS, 1030, 103, 0, 0)
  for zone in ("America/New_York", "Europe/Madrid"): assert rows(count(h, zone=zone)) == expected
  # What is done after it falls on the days of the new place.
  since = json.loads((h / "state/claude.json").read_text()); since.update(zones=[[0, "Europe/Madrid"]], at=int(datetime.datetime(2026, 12, 11, tzinfo=datetime.timezone.utc).timestamp())); (h / "state/claude.json").write_text(json.dumps(since))
  claude(h, "a", [reply("a", "4", (5, 0, 0, 0), "2026-12-12T03:00:00Z")], "a"); assert rows(count(h, zone="America/New_York")) == expected + [("2026-12-11", "claude", OPUS, 5, 0, 0, 0)]

  # Claude Code's running total also has requests without a reply, and passes from session to session. Whichever of
  # them go, or come late, the count is the same.
  def running(session, tokens, at): return [{"type": "system", "sessionId": session, "timestamp": at}, {"type": "cost-state", "sessionId": session, "startTime": 7, "modelUsage": {OPUS: {"inputTokens": tokens, "outputTokens": 0}}}]
  for copied in (False, True):
    h = home(); one = [prompt("a", "p1"), reply("a", "1", (1000, 0, 0, 0))]; claude(h, "a", one + running("a", 1500, DAY + "T11:00:00Z")); assert rows(count(h)) == [(DAY, "claude", OPUS, 1500, 0, 0, 0)]
    two = [dict(e, sessionId="b") for e in one if copied] + [reply("b", "2", (30, 0, 0, 0), "2026-12-11T10:00:00Z")]
    claude(h, "b", two + running("b", 1600, "2026-12-11T11:00:00Z")); expected = [(DAY, "claude", OPUS, 1500, 0, 0, 0), ("2026-12-11", "claude", OPUS, 100, 0, 0, 0)]; assert rows(count(h)) == expected
    (h / ".claude/projects/p/a.jsonl").unlink(); assert rows(count(h)) == expected, rows(count(h))
    claude(h, "b", running("b", 1700, "2026-12-11T12:00:00Z"), "a"); assert sum(r[3] for r in rows(count(h))) == 1700
  # A branch that has no total yet, then one, with the same start or its own.
  for start in (7, 8):
    h = home(); claude(h, "a", one + running("a", 1500, DAY + "T11:00:00Z")); count(h); claude(h, "b", [dict(one[1], sessionId="b"), reply("b", "2", (30, 0, 0, 0), DAY + "T12:00:00Z")]); assert sum(r[3] for r in rows(count(h))) == 1530
    claude(h, "b", [{**e, "startTime": start} if "startTime" in e else e for e in running("b", 1030, DAY + "T13:00:00Z")], "a"); assert sum(r[3] for r in rows(count(h))) == 1530
  # Nothing beyond the replies, and the first session goes.
  h = home(); claude(h, "a", one + running("a", 1000, DAY + "T11:00:00Z")); claude(h, "b", [reply("b", "2", (30, 0, 0, 0), DAY + "T12:00:00Z")] + running("b", 1030, DAY + "T13:00:00Z")); count(h)
  (h / ".claude/projects/p/a.jsonl").unlink(); assert sum(r[3] for r in rows(count(h))) == 1030
  # A subagent's file comes late, or goes while its session grows.
  h = home(); claude(h, "a", one + running("a", 1500, DAY + "T11:00:00Z")); assert sum(r[3] for r in rows(count(h))) == 1500; claude(h, "sub", [reply("a", "s", (400, 0, 0, 0))]); assert sum(r[3] for r in rows(count(h))) == 1500
  h = home(); claude(h, "a", one); claude(h, "sub", [reply("a", "s", (400, 0, 0, 0))]); count(h); (h / ".claude/projects/p/sub.jsonl").unlink(); claude(h, "a", [reply("a", "3", (20, 0, 0, 0))], "a"); assert sum(r[3] for r in rows(count(h))) == 1420
  # A side question repeats its parent's reply under another request, also where a branch copied both.
  h = home(); side = [one[1], {**one[1], "requestId": "other", "uuid": "side", "isSidechain": True}]; claude(h, "a", one[:1] + side); assert sum(r[3] for r in rows(count(h))) == 1000
  claude(h, "b", [dict(e, sessionId="b") for e in side]); (h / ".claude/projects/p/a.jsonl").unlink(); assert sum(r[3] for r in rows(count(h))) == 1000
  h = home(); claude(h, "a", one); count(h); claude(h, "b", [dict(e, sessionId="b") for e in side]); assert sum(r[3] for r in rows(count(h))) == 1000
  # A name that only the running total had goes when its reply comes, and one a reply lacked is replaced.
  def named(entry, model): return {**entry, "message": {**entry["message"], "model": model}}
  h = home(); claude(h, "a", [named(one[1], "claude-haiku-4-5-20251001")] + [{**e, **({"modelUsage": {"claude-haiku-4-5": {"inputTokens": 1400}}} if "startTime" in e else {})} for e in running("a", 0, DAY + "T11:00:00Z")]); assert sum(r[3] for r in rows(count(h))) == 1400
  claude(h, "sub", [named(reply("a", "s", (400, 0, 0, 0)), "claude-haiku-4-5-20251001")]); assert sum(r[3] for r in rows(count(h))) == 1400
  h = home(); claude(h, "a", [named(reply("a", "1", (1000, 1, 0, 0)), None)]); count(h); claude(h, "a", [reply("a", "1", (1000, 10, 0, 0))], "a"); assert rows(count(h)) == [(DAY, "claude", OPUS, 1000, 10, 0, 0)]

  # Another provider later doesn't take over what was done before, nor the other way round.
  h = home(); claude(h, "a", [named(one[1], "my-model"), one[0]]); expected = [(DAY, "local", "my-model", 1000, 0, 0, 0)]
  def sent_to(url): (h / ".claude/settings.json").write_text(json.dumps({"env": {"ANTHROPIC_BASE_URL": url}}))
  sent_to("http://localhost:8080"); assert rows(count(h)) == expected
  sent_to(""); assert rows(count(h)) == expected; claude(h, "a", [reply("a", "2", (5, 0, 0, 0))], "a"); expected.insert(0, (DAY, "claude", OPUS, 5, 0, 0, 0)); assert rows(count(h)) == expected
  sent_to("https://api.kimi.com/coding"); claude(h, "a", [reply("a", "3", (7, 0, 0, 0))], "a"); assert rows(count(h)) == expected; sent_to(""); assert rows(count(h)) == expected

  # The running total goes on over such a change: only what is new in it goes with the new provider.
  h = home(); total = lambda models, at: [running("a", 0, at)[0], {**running("a", 0, at)[1], "modelUsage": {model: {"inputTokens": n} for model, n in models.items()}}]
  claude(h, "a", one + total({OPUS: 1500}, DAY + "T11:00:00Z")); count(h); sent_to("http://localhost:8080")
  claude(h, "a", [named(reply("a", "2", (30, 0, 0, 0), DAY + "T12:00:00Z"), "my-model")] + total({OPUS: 1500, "my-model": 40}, DAY + "T12:00:01Z"), "a"); expected = [(DAY, "claude", OPUS, 1500, 0, 0, 0), (DAY, "local", "my-model", 40, 0, 0, 0)]
  assert rows(count(h)) == expected; sent_to(""); assert rows(count(h)) == expected

  # A prompt that a local model answered is only its own, though Claude Code's history has it too.
  h = home(); claude(h, "a", [one[0], named(one[1], "my-model")]); sent_to("http://localhost:8080"); lines(h / ".claude/history.jsonl", [{"timestamp": 1796896800000, "sessionId": "a", "display": "hello"}])
  page = count(h); assert (prompts(page), sessions(page), [a["id"] for a in page["agents"]]) == (1, 1, ["local"])
  # Without any session its history has the prompt.
  shutil.rmtree(h / ".claude/projects"); (h / "state/replies.json").unlink(); (h / "state/local.json").unlink(); (h / "state/claude.json").unlink(); page = count(h); assert (prompts(page), [a["id"] for a in page["agents"]]) == (1, ["claude"])

  # Whichever of a session and its branch is seen first, both were in use on the day of what they share.
  later = reply("b", "2", (30, 0, 0, 0), "2026-12-11T10:00:00Z")
  for shared, first in ((one[:1], "a"), (one[:1], "b"), (one[1:], "a"), (one[1:], "b")):
    h = home(); files = {"a": shared, "b": [dict(e, sessionId="b") for e in shared] + [later]}
    claude(h, first, files.pop(first)); count(h); [claude(h, name, entries) for name, entries in files.items()]; page = count(h); assert [len(a[3]) for a in page["activity"]] == [2, 1] and sessions(page) == 2 and prompts(page) == (shared == one[:1])

  # A command isn't a prompt, also when its output comes after the count.
  h = home(); claude(h, "a", one + [{**prompt("a", "c"), "message": {"role": "user", "content": "<command-name>/model</command-name>"}}]); before = prompts(count(h))
  claude(h, "a", [{"type": "user", "sessionId": "a", "uuid": "o", "parentUuid": "c", "timestamp": DAY + "T10:00:01Z", "message": {"role": "user", "content": "<local-command-stdout>Set model</local-command-stdout>"}}], "a"); assert (before, prompts(count(h))) == (2, 1), before

  # Many requests together aren't one long request.
  h = home(); claude(h, "a", [reply("a", "1", (1, 0, 0, 0))] + [{**running("a", 0, DAY + "T11:00:00Z")[0]}, {**running("a", 0, "")[1], "modelUsage": {"claude-haiku-5-5": {"inputTokens": 1000000}}}]); assert cost(count(h)) == round(0.1 + 4 / 1e6, 6)

  # What Claude keeps five minutes costs less than what it keeps an hour.
  h = home(); claude(h, "a", [reply("a", "1", (0, 1, 0, 1000000), brief=1000000), reply("a", "2", (0, 1, 0, 1000000), brief=0)])
  assert cost(count(h)) == 13.00004
  # Haiku 5.5 has a higher price for a request over its limit, and only for that one.
  h = home(); haiku = [reply("a", "1", (100000, 0, 0, 0)), reply("a", "2", (50000, 0, 60000, 0))]
  for one in haiku: one["message"]["model"] = "claude-haiku-5-5"
  claude(h, "a", haiku); assert cost(count(h)) == round((100000 * 0.1 + 50000 * 0.5 + 60000 * 0.05) / 1e6, 6)

  # Codex: a session that is in use and archived is one, and only its request over the limit has the long price.
  h = home(); rollout = codex("c1", (300000, 10), (1000, 10))
  name = "rollout-2026-12-10T10-00-00-c1.jsonl"; lines(h / ".codex/sessions/2026/12/10" / name, rollout); page = count(h)
  assert rows(page) == [(DAY, "codex", "gpt-6.2-sol", 301000, 20, 0, 0)] and cost(page) == round((300000 * 4 + 10 * 15 + 1000 * 2 + 10 * 10) / 1e6, 6)
  lines(h / ".codex/archived_sessions" / name, rollout); again = count(h)
  assert rows(again) == rows(page) and (prompts(again), sessions(again)) == (1, 1)
  # The archived copy is compressed, so it is smaller even with more in it. A damaged one costs only itself.
  packed = h / ".codex/archived_sessions" / (name + ".zst"); (h / ".codex/archived_sessions" / name).unlink()
  packed.write_bytes(zstd.compress("".join(json.dumps(e) + "\n" for e in codex("c1", (300000, 10), (1000, 10), (500, 10))).encode())); assert rows(count(h)) == [(DAY, "codex", "gpt-6.2-sol", 301500, 30, 0, 0)]
  h = home(); lines(h / ".codex/sessions/2026/12/10" / name, rollout); bad = h / ".codex/sessions/2026/12/10/rollout-2026-12-10T10-00-00-c2.jsonl.zst"; bad.write_bytes(zstd.compress(b"x" * 9999)[:-4] + b"zzzz"); page = count(h)
  assert rows(page) == rows(again) and cost(page) == cost(again) and not any(a["complete"] or a["failed"] for a in page["agents"])
  # Its newer files name each response, which may be written again with other details.
  h = home(); response = lambda id, n, **more: {"type": "token_usage_record", "timestamp": DAY + "T10:00:00Z", "payload": {"response_id": id, "usage": {"input_tokens": n, "output_tokens": 7}, "thread_token_usage": {"input_tokens": 300000, **more}}}
  lines(h / ".codex/sessions/2026/12/10" / name, rollout[:3] + [response("r1", 300000), response("r1", 300000, other=1), response("r2", 100000)]); page = count(h)
  assert rows(page) == [(DAY, "codex", "gpt-6.2-sol", 400000, 14, 0, 0)] and cost(page) == round((300000 * 4 + 7 * 15 + 100000 * 2 + 7 * 10) / 1e6, 6)

  # Gemini: its tokens belong to their conversation, and nothing someone typed becomes a model's name.
  h = home(); step = {"created_at": DAY + "T10:00:00Z"}; folder = h / ".gemini/antigravity-cli"
  note = "<USER_REQUEST>\n%s</USER_REQUEST>\n<USER_SETTINGS_CHANGE>\nThe user changed setting `Model Selection` from None to %s. No need to comment on this.</USER_SETTINGS_CHANGE>"
  sample = "<USER_SETTINGS_CHANGE>\nThe user changed setting `Model Selection` from None to Gemini Secret Project. No need.</USER_SETTINGS_CHANGE>"
  for conversation, typed, chosen in (("g1", "hello", "Gemini Helium (High)"), ("g2", "`Model Selection` to My Secret Project. ", "Gemini Helium (High)")):
    lines(folder / f"brain/{conversation}/.system_generated/logs/transcript.jsonl", [{"type": "USER_INPUT", "content": note % (typed, chosen), **step}, {"type": "PLANNER_RESPONSE", "usage": {"input_tokens": 100, "output_tokens": 10}, **step}])
  lines(folder / "history.jsonl", [{"timestamp": DAY + "T10:00:00Z", "conversationId": c, "display": "hello"} for c in ("g1", "g2")])
  page = count(h); assert rows(page) == [(DAY, "agy", "gemini-helium", 200, 20, 0, 0)] and (prompts(page), sessions(page)) == (2, 2)
  for n, typed in enumerate(("<USER_REQUEST>`Model Selection` to My Secret Project. </USER_REQUEST>", f"<USER_REQUEST>{sample}</USER_REQUEST>", note % ("x", "Gemini Helium (High)") + " `Model Selection` to Gemini Secret Project. ")):
    lines(folder / f"brain/g{n + 3}/.system_generated/logs/transcript.jsonl", [{"type": "USER_INPUT", "content": typed, **step}, *([{"type": "PLANNER_RESPONSE", "usage": {"input_tokens": 5, "output_tokens": 1}, **step}] if n < 2 else [])])
  page = count(h); assert "secret" not in json.dumps(page).lower() + (h / "state/agy.json").read_text().lower()
  # Tokens without a prompt don't make one session more.
  assert sessions(page) == 2 and sum(sum(r[3]) for r in page["rows"]) == 232
  # A request over the limit has the long price here too.
  h = home(); lines(h / ".gemini/antigravity-cli/brain/g1/.system_generated/logs/transcript.jsonl", [{"type": "PLANNER_RESPONSE", "model": "gemini-3.1-pro", "usage": {"input_tokens": n, "output_tokens": 10}, **step} for n in (300000, 1000)])
  assert cost(count(h)) == round((300000 * 4 + 10 * 18 + 1000 * 2 + 10 * 12) / 1e6, 6)

  # OpenCode's database can be read while OpenCode is closed, and nothing is left beside it.
  h = home(); claude(h, "a", [reply("a", "1", (1000, 100, 0, 0))]); folder = h / ".local/share/opencode"; folder.mkdir(parents=True)
  with sqlite3.connect(folder / "opencode.db") as db: db.execute("pragma journal_mode=wal"); db.execute("create table t (a)")
  db.close(); assert all(a["complete"] for a in count(h)["agents"]) and [f.name for f in folder.iterdir()] == ["opencode.db"]

  # So can the one it is told to use, or its older one, whatever else lies there.
  for used, more in (("opencode-v2.db", {}), ("mine.db", {"OPENCODE_DB": "mine.db"})):
    (folder / "opencode.db").rename(folder / used); (folder / "other.db-shm").touch(); assert all(a["complete"] for a in count(h, **more)["agents"]) and not (folder / (used + "-shm")).exists(); (folder / used).rename(folder / "opencode.db")
  (h / "elsewhere").mkdir(); (folder / "opencode.db").rename(h / "elsewhere/real.db"); (folder / "opencode.db").symlink_to(h / "elsewhere/real.db"); assert all(a["complete"] for a in count(h)["agents"]) and [f.name for f in (h / "elsewhere").iterdir()] == ["real.db"]

  # A bad line or a damaged saved file costs only itself, and the file stays as it was.
  h = home(); claude(h, "a", [reply("a", "1", (1000, 100, 0, 0))]); (h / ".claude/history.jsonl").write_text('{"timestamp":1e400,"display":"x"}\n{"timestamp":1e35,"display":"x"}\n')
  count(h); (h / "state/codex.json").write_text('{"version":1}'); page = count(h)
  assert [(a["id"], a["failed"]) for a in page["agents"]] == [("claude", False), ("codex", True)] and rows(page) == [(DAY, "claude", OPUS, 1000, 100, 0, 0)]
  assert (h / "state/codex.json").read_text() == '{"version":1}'

  # compare.py: the menu's own totals beside what the page's reader finds now, whatever the page has saved.
  h = home(); menu = h / "menu"; menu.mkdir(); today = datetime.datetime.now(datetime.timezone.utc).date(); ago = lambda n: (today - datetime.timedelta(n)).isoformat()
  def compare(**totals):
    for name, (found, back) in totals.items(): (menu / f"{name}.json").write_text(json.dumps({"recentDays": [{"date": ago(n + back), "messageCount": found if n == 1 else 0} for n in range(6, -1, -1)]}))
    done = subprocess.run([sys.executable, root / "tests/compare.py", menu], env={"HOME": str(h), "USAGE_STATE": str(h / "state"), "PATH": "/usr/bin:/bin", "TZ": "UTC"}, capture_output=True, text=True)
    assert not done.stderr, done.stderr
    return done.returncode, done.stdout
  assert compare()[0] == 1
  claude(h, "a", [reply("a", id, (100, 1, 0, 0), ago(n) + "T10:00:00Z") for id, n in (("1", 1), ("2", 21))]); count(h, zone="UTC"); saved = {f.name: f.read_bytes() for f in (h / "state").glob("*.json")}
  assert compare(claude=(101, 0))[0] == 0 and compare(claude=(102, 0))[0] == 1 and compare(claude=(100, 0))[0] == 0
  for name in ("codex", "opencode"): assert compare(claude=(101, 0), **{name: (999, 0)})[0] == 1; (menu / f"{name}.json").unlink()   # an agent the page finds nothing of
  assert compare(claude=(101, 20))[0] == 1   # a menu that stopped counting, right about its own days
  (h / ".claude/projects/p/a.jsonl").unlink(); assert compare(claude=(101, 0))[0] == 1   # what is only saved isn't read
  assert saved == {f.name: f.read_bytes() for f in (h / "state").glob("*.json")}

  sys.path.insert(0, str(root / "tests/accuracy")); import accuracy
  # Once a day: not again within one, nor while another count runs, and one that failed is tried again some hours later.
  h = home(); claude(h, "a", [reply("a", "1", (1000, 100, 0, 0))]); state = h / "state"
  def daily(zone="UTC", failing=0):
    done = subprocess.run([script, "--daily"], env={"HOME": str(h), "USAGE_STATE": str(state), "PATH": "/usr/bin:/bin", "TZ": zone}, capture_output=True, text=True); assert (done.returncode, done.stdout) == (failing, ""), done.stderr
    return sum(r[3] for r in rows(count(h, "--saved", zone=zone)))
  def ago(hours, *agents):
    for agent in agents: old = json.loads((state / f"{agent}.json").read_text()); (state / f"{agent}.json").write_text(json.dumps({**old, "at": int(time.time() - hours * 3600)}))
  every = ("claude", "codex", "agy", "opencode", "local")
  assert daily() == 1000; claude(h, "a", [reply("a", "2", (5, 0, 0, 0))], "a"); assert daily() == 1000
  ago(23, *every); assert daily() == 1000; ago(25, "claude"); assert daily() == 1000   # tried just now
  def tried(hours): (state / "lock").write_text(str(int(time.time() - hours * 3600)))
  tried(7)
  with open(state / "lock", "w") as held: fcntl.flock(held, fcntl.LOCK_EX); assert daily() == 1000
  assert daily() == 1005; claude(h, "a", [reply("a", "3", (7, 0, 0, 0))], "a"); ago(-48, *every); tried(-48); assert daily() == 1012   # a clock that was wrong
  (state / "claude.json").rename(h / "whole"); (state / "claude.json").write_text("{half"); claude(h, "a", [reply("a", "4", (9, 0, 0, 0))], "a"); tried(7); assert daily(failing=1) == 0 and daily() == 0
  (h / "whole").rename(state / "claude.json"); assert daily() == 1012; tried(7); assert daily() == 1012; ago(25, "claude"); assert daily() == 1021

  # One that couldn't read everything keeps what it found, and is tried again some hours later too.
  h = home(); state = h / "state"; accuracy.write(h, accuracy.cases()["codex-compressed"][0]); [packed] = (h / ".codex").rglob("*.zst"); good = packed.read_bytes(); packed.write_bytes(b"no")
  assert daily(failing=1) == 0; packed.write_bytes(good); assert daily() == 0; tried(7); assert daily() == 900

  # Which session a pi reply was first counted in is saved whole, or that agent isn't counted; a history from before has none.
  h = home(); steps = accuracy.cases()["pi-branch"]; due = [(DAY, "claude", OPUS, 1030, 103, 0, 0)]; saved = h / "state/claude.json"
  accuracy.write(h, steps[0]); count(h); old = json.loads(saved.read_text()); assert len(old["first"]) == 1 and all(len(key) == 24 for key in old["first"]); del old["first"]; saved.write_text(json.dumps(old))
  for step in steps[1:]: accuracy.write(h, step); page = count(h); assert rows(page) == due and (prompts(page), sessions(page)) == (2, 2)
  whole = saved.read_text(); saved.write_text(json.dumps({**json.loads(whole), "first": {"x": 1}})); before = saved.read_text(); assert [a["failed"] for a in count(h)["agents"]] == [True] and saved.read_text() == before
  for first in ({"x": 1}, {next(iter(json.loads(whole)["first"])): ""}, []): saved.write_text(json.dumps({**json.loads(whole), "first": first})); assert [a["failed"] for a in count(h)["agents"]] == [True]
  saved.write_text(whole); assert rows(count(h)) == due
  # A reply may be called anything, also what the collector calls a line without a name.
  h = home(); named = [{**step, "files": json.loads(json.dumps(step["files"]).replace('"id": "1"', '"id": "line"'))} for step in steps]; assert named != steps
  for step in named: accuracy.write(h, step); page = count(h)
  assert rows(page) == due
  # A request that both OpenCode's and Codex's collectors take for theirs is one, with Codex as it was before.
  h = home(); accuracy.write(h, {**steps[0], "files": accuracy.pi("a", DAY + "T09:00:00Z", ("1", DAY + "T10:00:00Z", 1000, 100), provider="opencode-go", model="glm-5", api="openai-codex-responses")}); assert rows(count(h)) == [(DAY, "codex", "glm-5", 1000, 100, 0, 0)]
  # Codex's old branches: the prompts copied with the requests aren't new, however they are written down.
  steps = accuracy.cases()["codex-branch"]; name = lambda id: next(f for f in steps[3 if id == "c3" else 1]["files"] if id in f); lines_of = lambda id: steps[3 if id == "c3" else 1]["files"][name(id)]
  def codex_home(h, *files): accuracy.write(h, {**steps[0], "files": dict(files)})
  asked = {"type": "event_msg", "payload": {"type": "item_completed", "item": {"type": "UserMessage", "content": []}}, "timestamp": "2026-12-11T10:55:00Z"}
  h = home(); accuracy.write(h, steps[0]); assert prompts(count(h)) == 1; accuracy.write(h, steps[1]); assert prompts(count(h)) == 2; both = lines_of("c2"); codex_home(h, (name("c2"), both[:2] + [asked] + both[2:])); assert prompts(count(h)) == 2
  # An original that was gone before the first count: what its branches share counts once, on the only day there is
  # for it, and still once when the original comes back.
  second = accuracy.codex("c4", ("2026-12-11T15:00:00Z", 500, 0, 5), branch=(steps[0]["files"], "2026-12-11T14:00:00Z")); [(fourth, more)] = second.items(); later = [("2026-12-11", "codex", "gpt-6.2-sol", 1150, 59, 410, 0)]
  h = home(); codex_home(h, (name("c2"), both), (fourth, more)); page = count(h); assert rows(page) == later, rows(page)
  codex_home(h, (name("c2"), both), (fourth, more), *steps[0]["files"].items()); assert rows(count(h)) == later; codex_home(h, *steps[0]["files"].items()); assert rows(count(h)) == later
  # The same without the running total, and where the original's time can't be read but the copy's can.
  bare = lambda lines: [{**e, "payload": {**e["payload"], "info": {**e["payload"]["info"], "total_token_usage": None}}} if e["payload"].get("type") == "token_count" else e for e in lines]
  notice = next(n for n in range(len(both) - 1, 0, -1) if both[n]["payload"].get("type") == "token_count" and n < len(both) - 1); [(first_name, original)] = steps[0]["files"].items()
  h = home(); codex_home(h, (first_name, bare(original)), (name("c2"), bare(both[:notice] + both[notice + 1:]))); assert rows(count(h)) == [(DAY, "codex", "gpt-6.2-sol", 600, 50, 400, 0), ("2026-12-11", "codex", "gpt-6.2-sol", 50, 4, 10, 0)]
  h = home(); codex_home(h, (first_name, [{**e, "timestamp": "never"} for e in original]), (name("c2"), both)); assert sum(r[3] for r in rows(count(h))) == 650
  # Without the original nobody can tell whose its requests were: the page says that something is missing.
  h = home(); foreign = [{**e, "payload": {**e["payload"], "model_provider": "ollama"}} if n == 1 else e for n, e in enumerate(both)]; codex_home(h, (name("c2"), foreign)); assert [a["complete"] for a in count(h)["agents"] if a["id"] == "codex"] == [False]
  # A copied long request isn't priced again, and a damaged branch isn't taken for a whole one.
  dear = accuracy.codex("c1", (DAY + "T10:00:00Z", 300000, 0, 10)); far = accuracy.codex("c2", (DAY + "T12:00:00Z", 1000, 0, 10), branch=(dear, DAY + "T11:00:00Z")); h = home(); codex_home(h, *dear.items(), *far.items())
  assert cost(count(h)) == round((300000 * 4 + 10 * 15 + 1000 * 2 + 10 * 10) / 1e6, 6)
  h = home(); state = h / "state"; codex_home(h, *steps[0]["files"].items(), (name("c2"), both)); [plain] = (h / ".codex").rglob("*c2.jsonl"); text = plain.read_bytes(); plain.unlink(); packed = plain.with_name(plain.name + ".zst")
  packed.write_bytes(zstd.compress(text[:-1000]) + zstd.compress(text[-1000:])[:-9]); assert daily(failing=1) < 660; packed.write_bytes(zstd.compress(text)); tried(7); assert daily() == 650
  # Only in pi's sessions: OpenCode's own database is nobody else's.
  h = home(); step = accuracy.cases()["opencode-plain"][0]; [(sql, stored)] = step["files"].values()
  accuracy.write(h, {**step, "files": {name: (sql, [(s, (*v[:-1], v[-1].replace("{", '{"api": "openai-codex-responses", ', 1) if "message" in s else v[-1])) for s, v in stored]) for name in step["files"]}}); assert len(rows(count(h))) == 2
  # accuracy.py on other dates, in summer time too.
  for first in (datetime.date(2026, 7, 10), datetime.date(2027, 2, 27)): assert accuracy.ours(first) == accuracy.expected(first)

  # Somebody else's results for accuracy.py: only its own form is read, and one figure off is seen.
  import contextlib, io
  sheet = base / "results.csv"; right = (root / "tests/accuracy/expected.csv").read_text()
  def said(text):
    sheet.write_text(text)
    with contextlib.redirect_stdout(io.StringIO()) as out:
      try: return accuracy.main(["check", str(sheet)]), out.getvalue()
      except SystemExit as stop: return None, str(stop)
  line = "claude-equal,1,2026-12-10,claude,claude-opus-5-6,1000,100,0,0\n"; assert right.count(line) == 1 and said(right)[0] is True
  for text in (right.replace(line, ""), right.replace(line, line.replace("1000", "1001")), right + line.replace("claude,", "codex,", 1), right + line.replace("12-10", "12-11")): assert said(text)[0] is False
  assert said(right.replace(line, "claude-equal,,unsupported,,,,,,\n"))[0] is True and said(right + line.replace("12-10", "12-11").replace("1000,100", "0,0"))[0] is True
  for text in (right + line, right + "claude-equal,,unsupported,,,,,,\n", right + "x" + line, right + line.replace(",1,", ",2,"), right + line.replace("1000", "-1"), right + line.replace("1000", "1e3"), right + line.replace("opus", "\x1b[2J"), right + '"', right[1:], ""): assert said(text)[0] is None, text[-90:]
  none = [f"{case},,unsupported,,,,,,\n" for case in accuracy.cases()]; assert said("".join([right[:right.index("\n") + 1], *none]))[0] is False and said("".join([right[:right.index("\n") + 1], *none, none[0]]))[0] is None

  # The sandbox: the disk can't be written, and there is no way out.
  os.environ["USAGE_STATE"] = str(h / "state"); loader = importlib.machinery.SourceFileLoader("scan", str(script))
  scan = importlib.util.module_from_spec(importlib.util.spec_from_loader("scan", loader)); loader.exec_module(scan)
  inside = scan.sandboxed("claude"); inside = inside[:inside.index("/usr/bin/python3")] + ["/usr/bin/python3", "-c", """
import os, socket, sys
print(sorted(name for _, name in socket.if_nameindex()))
for name in sys.argv[1:]:
  try: open(name, "a"); print("written")
  except OSError: print("read-only")"""]
  said = subprocess.run([*inside, str(h / "x"), str(h / "state/claude.json")], capture_output=True, text=True).stdout.split("\n")
  assert said[:3] == ["['lo']", "read-only", "read-only"], said

try: tests()
finally: shutil.rmtree(base)
print("ok")
