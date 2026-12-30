#!/usr/bin/python3
"""Counts invented sessions with the real script, from the agents' files to the page's rows: sandbox, collectors, saved
history and prices. Each home is thrown away. Needs bubblewrap and Omarchy's collectors."""
import importlib.machinery, importlib.util, json, os, pathlib, shutil, sqlite3, stat, subprocess, sys, tempfile
sys.dont_write_bytecode = True
root = pathlib.Path(__file__).resolve().parent.parent; script = root / "bin/usage-scan"
# Not under /tmp, which the sandbox replaces.
base = pathlib.Path(tempfile.mkdtemp(prefix="usage-count-", dir=os.environ.get("COUNT_TMP") or pathlib.Path.home() / ".cache"))
DAY = "2026-12-10"; OPUS = "claude-opus-5-6"; homes = 0

def home():
  global homes; homes += 1
  (base / str(homes)).mkdir(); return base / str(homes)

def count(home, *args, zone="Europe/Madrid"):
  env = {"HOME": str(home), "USAGE_STATE": str(home / "state"), "PATH": "/usr/bin:/bin", "TZ": zone, "LANG": "C.UTF-8", "OMARCHY_PATH": os.environ.get("OMARCHY_PATH") or "/usr/share/omarchy"}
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
  shutil.rmtree(h / ".claude"); assert rows(count(h)) == rows(count(h, "--saved")) == [(DAY, "claude", OPUS, 1010, 101, 5000, 200)]

  # A branch copies its parent's replies under a new id, before or after the first count, and its parent may go.
  first = [prompt("a", "p1"), reply("a", "1", (1000, 100, 0, 0))]
  branch = [dict(e, sessionId="b") for e in first] + [prompt("b", "p2"), reply("b", "2", (30, 3, 0, 0))]
  for before in (True, False):
    h = home(); claude(h, "a", first)
    if before: count(h)
    claude(h, "b", branch); page = count(h)
    assert rows(page) == [(DAY, "claude", OPUS, 1030, 103, 0, 0)] and sessions(page) == 2, rows(page)
    (h / ".claude/projects/p/a.jsonl").unlink(); assert rows(count(h)) == [(DAY, "claude", OPUS, 1030, 103, 0, 0)]

  # A journey moves a reply made after midnight to the day before, and back.
  h = home(); claude(h, "a", [reply("a", "1", (1000, 100, 0, 0), DAY + "T03:00:00Z")])
  for zone, day in (("Europe/Madrid", DAY), ("America/New_York", "2026-12-09"), ("Europe/Madrid", DAY)):
    assert rows(count(h, zone=zone)) == [(day, "claude", OPUS, 1000, 100, 0, 0)]

  # What Claude keeps five minutes costs less than what it keeps an hour.
  h = home(); claude(h, "a", [reply("a", "1", (0, 1, 0, 1000000), brief=1000000), reply("a", "2", (0, 1, 0, 1000000), brief=0)])
  assert cost(count(h)) == 13.00004
  # Haiku 5.5 has a higher price for a request over its limit, and only for that one.
  h = home(); haiku = [reply("a", "1", (100000, 0, 0, 0)), reply("a", "2", (50000, 0, 60000, 0))]
  for one in haiku: one["message"]["model"] = "claude-haiku-5-5"
  claude(h, "a", haiku); assert cost(count(h)) == round((100000 * 0.1 + 50000 * 0.5 + 60000 * 0.05) / 1e6, 6)

  # Codex: a session that is in use and archived is one, and only its request over the limit has the long price.
  h = home(); at = {"timestamp": DAY + "T10:00:00Z"}
  def usage(n, total): return {"type": "event_msg", "payload": {"type": "token_count", "info": {"last_token_usage": {"input_tokens": n, "cached_input_tokens": 0, "output_tokens": 10}, "total_token_usage": {"input_tokens": total}}}, **at}
  rollout = [{"type": "session_meta", "payload": {"id": "c1", "model_provider": "openai"}, **at}, {"type": "turn_context", "payload": {"model": "gpt-6.2-sol"}, **at}, {"type": "event_msg", "payload": {"type": "user_message", "message": "hello"}, **at}, usage(300000, 300000), usage(1000, 301000)]
  name = "rollout-2026-12-10T10-00-00-c1.jsonl"; lines(h / ".codex/sessions/2026/12/10" / name, rollout); page = count(h)
  assert rows(page) == [(DAY, "codex", "gpt-6.2-sol", 301000, 20, 0, 0)] and cost(page) == round((300000 * 4 + 10 * 15 + 1000 * 2 + 10 * 10) / 1e6, 6)
  lines(h / ".codex/archived_sessions" / name, rollout); again = count(h)
  assert rows(again) == rows(page) and (prompts(again), sessions(again)) == (1, 1)

  # Gemini: its tokens belong to their conversation, and nothing someone typed becomes a model's name.
  h = home(); step = {"created_at": DAY + "T10:00:00Z"}; folder = h / ".gemini/antigravity-cli"
  note = "<USER_REQUEST>\n%s</USER_REQUEST>\n<USER_SETTINGS_CHANGE>\nThe user changed setting `Model Selection` from None to %s. No need to comment on this.</USER_SETTINGS_CHANGE>"
  for conversation, typed, chosen in (("g1", "hello", "Gemini Helium (High)"), ("g2", "`Model Selection` to My Secret Project. ", "Gemini Helium (High)")):
    lines(folder / f"brain/{conversation}/.system_generated/logs/transcript.jsonl", [{"type": "USER_INPUT", "content": note % (typed, chosen), **step}, {"type": "PLANNER_RESPONSE", "usage": {"input_tokens": 100, "output_tokens": 10}, **step}])
  lines(folder / "history.jsonl", [{"timestamp": DAY + "T10:00:00Z", "conversationId": c, "display": "hello"} for c in ("g1", "g2")])
  page = count(h); assert rows(page) == [(DAY, "agy", "gemini-helium", 200, 20, 0, 0)] and (prompts(page), sessions(page)) == (2, 2)
  lines(folder / "brain/g3/.system_generated/logs/transcript.jsonl", [{"type": "USER_INPUT", "content": "<USER_REQUEST>`Model Selection` to My Secret Project. </USER_REQUEST>", **step}, {"type": "PLANNER_RESPONSE", "usage": {"input_tokens": 5, "output_tokens": 1}, **step}])
  page = count(h); assert "secret" not in json.dumps(page).lower()
  # Tokens without a prompt don't make one session more.
  assert sessions(page) == 2 and sum(sum(r[3]) for r in page["rows"]) == 226

  # OpenCode's database can be read while OpenCode is closed, and nothing is left beside it.
  h = home(); claude(h, "a", [reply("a", "1", (1000, 100, 0, 0))]); folder = h / ".local/share/opencode"; folder.mkdir(parents=True)
  with sqlite3.connect(folder / "opencode.db") as db: db.execute("pragma journal_mode=wal"); db.execute("create table t (a)")
  db.close(); assert all(a["complete"] for a in count(h)["agents"]) and [f.name for f in folder.iterdir()] == ["opencode.db"]

  # A bad line or a damaged saved file costs only itself, and the file stays as it was.
  h = home(); claude(h, "a", [reply("a", "1", (1000, 100, 0, 0))]); (h / ".claude/history.jsonl").write_text('{"timestamp":1e400,"display":"x"}\n{"timestamp":1e35,"display":"x"}\n')
  count(h); (h / "state/codex.json").write_text('{"version":1}'); page = count(h)
  assert [(a["id"], a["failed"]) for a in page["agents"]] == [("claude", False), ("codex", True)] and rows(page) == [(DAY, "claude", OPUS, 1000, 100, 0, 0)]
  assert (h / "state/codex.json").read_text() == '{"version":1}'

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
