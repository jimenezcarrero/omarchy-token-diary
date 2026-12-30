#!/usr/bin/python3
"""Invented sessions with totals counted by hand, for this plugin or any other program. See the README beside this.

  accuracy.py                              run this plugin on every case
  accuracy.py results                      print this plugin's own results, in the form that `check` reads
  accuracy.py export FOLDER [FIRST-DAY]    write every case as home folders, for another program
  accuracy.py check RESULTS.csv [FIRST-DAY]  compare another program's results; it is only read, as plain text
"""
import concurrent.futures, csv, datetime, io, json, pathlib, re, shutil, sqlite3, subprocess, sys, tempfile, zoneinfo
from compression import zstd
sys.dont_write_bytecode = True
here = pathlib.Path(__file__).resolve().parent
FIRST = datetime.date(2026, 12, 10)
FIELDS = ["case", "step", "day", "agent", "model", "input", "output", "read", "write"]
OPUS, SOL, GEMINI = "claude-opus-5-6", "gpt-6.2-sol", "gemini-helium"


def at(clock, day=1, first=FIRST):
  """A moment as the agents write it, in UTC, from the clock in Madrid on the first day or a later one."""
  there = datetime.datetime.combine(first + datetime.timedelta(day - 1), datetime.time.fromisoformat(clock), zoneinfo.ZoneInfo("Europe/Madrid"))
  return there.astimezone(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")


# ---------------------------------------------------------------- what the agents write

def claude(session, *lines): return {f".claude/projects/p/{session}.jsonl": [dict(line, sessionId=session) for line in lines]}
def asked(id, when): return {"type": "user", "uuid": id, "timestamp": when, "message": {"role": "user", "content": "hello"}}
def replied(id, when, new, out, read=0, write=0, request=None, **more):
  usage = {"input_tokens": new, "output_tokens": out, "cache_read_input_tokens": read, "cache_creation_input_tokens": write}
  return {"type": "assistant", "uuid": "u" + id, "requestId": request or "r" + id, "timestamp": when, "message": {"id": "m" + id, "role": "assistant", "model": OPUS, "usage": usage}, **more}

def codex(id, *requests, archived=False, packed=False, repeat=False, branch=None, model=SOL, prompt="hello"):
  """Each request is (moment, input with its cached part, cached part, output). `branch` is what a Codex from before
  version 0.158 started a branch with: a copy of the original's lines, each with the moment of the branch."""
  day = requests[0][0][:10]; folder = "archived_sessions" if archived else "sessions/" + day.replace("-", "/")
  lines, total = [("session_meta", {"id": id, "model_provider": "openai"}), ("turn_context", {"model": model}), ("event_msg", {"type": "user_message", "message": prompt})], 0
  lines = [{"type": kind, "payload": payload, "timestamp": requests[0][0]} for kind, payload in lines]
  if branch:
    copied, began = branch
    [original] = copied.values()
    lines = [dict(line, timestamp=began) for line in lines[:1] + original] + lines[1:]
    total = original[-1]["payload"]["info"]["total_token_usage"]["input_tokens"]
    # A notice of the limits repeats the last total, after the new prompt.
    lines.append(dict(original[-1], timestamp=requests[0][0]))
  for when, sent, cached, out in requests:
    total += sent
    one = {"last_token_usage": {"input_tokens": sent, "cached_input_tokens": cached, "output_tokens": out}, "total_token_usage": {"input_tokens": total}}
    lines += [{"type": "event_msg", "payload": {"type": "token_count", "info": one}, "timestamp": when}] * (2 if repeat else 1)
  return {f".codex/{folder}/rollout-{day}T10-00-00-{id}.jsonl" + (".zst" if packed else ""): lines}

def gemini(id, *replies):
  note = "<USER_REQUEST>\nhello</USER_REQUEST>\n<USER_SETTINGS_CHANGE>\nThe user changed setting `Model Selection` from None to Gemini Helium (High). No need to comment on this.</USER_SETTINGS_CHANGE>"
  return {f".gemini/antigravity-cli/brain/{id}/.system_generated/logs/transcript.jsonl": [{"type": "USER_INPUT", "content": note, "created_at": replies[0][0]}]
    + [{"type": "PLANNER_RESPONSE", "created_at": when, "usage": {"input_tokens": new, "output_tokens": out}} for when, new, out in replies]}

def pi(name, start, *replies, parent=None, provider="anthropic", model=OPUS, api="anthropic-messages"):
  """Each reply is (id, moment, input, output); a branch copies its original's with their ids and moments."""
  head = {"type": "session", "version": 3, "id": name, "timestamp": start, "cwd": "/x"}
  if parent: head["parentSession"] = f"~/.pi/agent/sessions/--x--/{parent}.jsonl"
  lines = [head]
  for id, when, new, out in replies:
    lines += [{"type": "message", "id": "q" + id, "timestamp": when, "message": {"role": "user", "content": "hello"}},
      {"type": "message", "id": id, "parentId": "q" + id, "timestamp": when, "message": {"role": "assistant", "provider": provider, "model": model, "api": api, "stopReason": "stop",
        "usage": {"input": new, "output": out, "cacheRead": 0, "cacheWrite": 0, "totalTokens": new + out}}}]
  return {f".pi/agent/sessions/--x--/{name}.jsonl": lines}

def opencode(sessions, messages):
  """OpenCode's database: sessions are (id, moment), messages (id, session, moment, provider, model, input, output, thinking, read, write)."""
  def ms(when): return int(datetime.datetime.fromisoformat(when).timestamp() * 1000)
  sql = ["create table session (id text primary key, parent_id text, time_created integer)", "create table message (id text primary key, session_id text, time_created integer, data text)"]
  rows = [("insert into session values (?, null, ?)", (id, ms(when))) for id, when in sessions]
  for id, session, when, provider, model, new, out, thinking, read, write in messages:
    data = {"role": "assistant", "providerID": provider, "modelID": model, "parentID": "q" + id, "time": {"created": ms(when)}, "tokens": {"input": new, "output": out, "reasoning": thinking, "cache": {"read": read, "write": write}}}
    rows.append(("insert into message values (?, ?, ?, ?)", (id, session, ms(when), json.dumps(data))))
  return {".local/share/opencode/opencode.db": (sql, rows)}


# ---------------------------------------------------------------- the cases

def cases(first=FIRST):
  """{case: its steps}. A step is the whole home at that time and the time zone the computer is in. A program counts
  after each step, keeping what it saved from one to the next, and starts afresh with each case."""
  def t(clock, day=1): return at(clock, day, first)
  def home(*parts, zone="Europe/Madrid", raw=None): return {"zone": zone, "raw": raw or {}, "files": {name: lines for part in parts for name, lines in part.items()}}
  out = {}

  one, two = replied("1", t("10:00:00"), 1000, 100, 5000, 200), replied("2", t("11:00:00", 2), 30, 3)
  out["claude-plain"] = [home(claude("a", asked("p1", t("09:59:00")), one, two))]
  # Two requests of the same size are two; one written again as it grows is one, and its last line counts.
  out["claude-equal"] = [home(claude("a", replied("1", t("10:00:00"), 500, 50), replied("2", t("10:00:00"), 500, 50)))]
  out["claude-rewritten"] = [home(claude("a", replied("1", t("10:00:00"), 1000, 1), replied("1", t("10:00:01"), 1000, 40), replied("1", t("10:00:02"), 1000, 100)))]
  # A second on either side of midnight in Madrid.
  out["claude-midnight"] = [home(claude("a", replied("1", t("23:59:59"), 7, 1), replied("2", t("00:00:01", 2), 9, 2)))]
  out["claude-grows"] = [home(claude("a", one)), home(claude("a", one)), home(claude("a", one, two))]
  out["claude-deleted"] = [home(claude("a", one)), home(claude("b", two))]
  out["claude-damaged"] = [home(claude("a", one), raw={".claude/projects/p/a.jsonl": '{"type": "assistant", "message": {"usa\n\0\n'})]
  # A branch holds copies of the original's replies. Then the original goes, and the branch grows.
  branch, more = claude("b", one, replied("3", t("12:00:00"), 20, 2)), replied("4", t("13:00:00"), 5, 1)
  out["claude-branch"] = [home(claude("a", one)), home(claude("a", one), branch), home(branch), home(claude("b", one, replied("3", t("12:00:00"), 20, 2), more))]
  # A question asked aside starts from a copy of the reply before it, under another request.
  out["claude-aside"] = [home(claude("a", one, replied("1", t("10:00:00"), 1000, 100, 5000, 200, request="aside", isSidechain=True)))]
  # Counted in Madrid at four in the morning; in New York that was still the day before.
  early = replied("1", t("04:00:00", 2), 1000, 100)
  out["journey"] = [home(claude("a", early)), home(claude("a", early), zone="America/New_York")]

  usual = [(t("10:00:00"), 1000, 400, 50), (t("11:00:00", 2), 300, 0, 7)]
  out["codex-plain"] = [home(codex("c1", *usual))]
  out["codex-equal"] = [home(codex("c1", (t("10:00:00"), 500, 0, 5), (t("10:00:01"), 500, 0, 5)))]
  out["codex-repeated"] = [home(codex("c1", *usual, repeat=True))]
  # In use and archived at once, then only archived and compressed, then deleted.
  kept = {"archived": True}
  out["codex-archived"] = [home(codex("c1", *usual)), home(codex("c1", *usual), codex("c1", *usual, **kept)), home(codex("c1", *usual, packed=True, **kept)), home()]
  # Only ever seen compressed, so nothing saved before can stand in for reading it.
  out["codex-compressed"] = [home(codex("c1", *usual, packed=True, **kept))]

  # A branch made the day after holds a copy of the original, dated that day. Then a branch of the branch, answered at
  # once; and the original and the first branch go.
  a = codex("c1", *usual[:1]); b = codex("c2", (t("12:00:00", 2), 60, 10, 4), branch=(a, t("11:55:00", 2))); c = codex("c3", (t("13:00:00", 2), 8, 0, 1), branch=(b, t("13:00:00", 2)))
  out["codex-branch"] = [home(a), home(a, b), home(b), home(b, c), home(c)]
  # Two branches of one original, with different questions and answers of the same size.
  out["codex-branches"] = [home(a), home(a, b, codex("c4", (t("12:00:00", 2), 60, 10, 4), branch=(a, t("11:56:00", 2)), prompt="bye"))]

  out["gemini-plain"] = [home(gemini("g1", (t("10:00:00"), 100, 10), (t("10:05:00"), 200, 20)), gemini("g2", (t("10:00:00"), 100, 10)))]
  out["gemini-deleted"] = [home(gemini("g1", (t("10:00:00"), 100, 10))), home(gemini("g2", (t("10:00:00", 2), 1, 1)))]

  first_, second, third = ("1", t("10:00:00"), 1000, 100), ("2", t("11:00:00"), 30, 3), ("3", t("12:00:00"), 7, 1)
  a, b, c = pi("a", t("09:00:00"), first_), pi("b", t("10:30:00"), first_, second, parent="a"), pi("c", t("10:40:00"), first_, third, parent="a")
  out["pi-branch"] = [home(a), home(a, b), home(b)]
  out["pi-branches"] = [home(a), home(b, c), home(c)]
  far = pi("d", t("12:30:00"), first_, second, ("4", t("13:00:00"), 5, 1), parent="b")
  out["pi-branch-of-branch"] = [home(a), home(a, b), home(b, far), home(far)]
  # The branch is counted first, as when the original lay in a backup.
  out["pi-branch-first"] = [home(b), home(a, b), home(a)]

  # Whose tokens they are depends on who is asked, not on the program: OpenCode's own plan, or Anthropic.
  s, m = [("s1", t("09:00:00"))], [("m1", "s1", t("10:00:00"), "opencode", "glm-5", 1000, 100, 20, 5000, 0), ("m2", "s1", t("11:00:00"), "anthropic", OPUS, 40, 4, 0, 0, 10)]
  # A branch copies messages under new ids, with their own moments.
  s2, m2 = s + [("s2", t("12:00:00"))], m + [("m3", "s2", t("10:00:00"), "opencode", "glm-5", 1000, 100, 20, 5000, 0), ("m4", "s2", t("13:00:00"), "opencode", "glm-5", 6, 1, 0, 0, 0)]
  out["opencode-plain"] = [home(opencode(s, m))]
  out["opencode-branch"] = [home(opencode(s, m)), home(opencode(s2, m2)), home(opencode(s2[1:], m2[2:]))]
  return out


def write(folder, step):
  """Makes a folder the home that a step describes, except for `state`, which is the program's own."""
  folder.mkdir(parents=True, exist_ok=True)
  for old in folder.iterdir():
    if old.name != "state": shutil.rmtree(old)
  for name, lines in step["files"].items():
    path = folder / name; path.parent.mkdir(parents=True, exist_ok=True)
    if name.endswith(".db"):
      with sqlite3.connect(path) as db:
        for sql in lines[0]: db.execute(sql)
        for sql, values in lines[1]: db.execute(sql, values)
      db.close()
      continue
    text = "".join(json.dumps(line) + "\n" for line in lines) + step["raw"].get(name, "")
    path.write_bytes(zstd.compress(text.encode()) if name.endswith(".zst") else text.encode())


# ---------------------------------------------------------------- results

def shifted(day, first): return (datetime.date.fromisoformat(day) + (first - FIRST)).isoformat()


def expected(first=FIRST):
  with open(here / "expected.csv", newline="") as handle: rows = list(csv.DictReader(handle))
  return {(r["case"], int(r["step"]), shifted(r["day"], first), r["agent"], r["model"]): tuple(int(r[k]) for k in FIELDS[5:]) for r in rows}


def results(path):
  """Somebody's results: exactly this form, or nothing. A case that a program can't do has one line, `case,,unsupported,,,,,,`."""
  if path.stat().st_size > 1_000_000: raise SystemExit("too large for results")
  try: rows = list(csv.reader(io.StringIO(path.read_text("ascii")), strict=True))
  except (UnicodeDecodeError, csv.Error): raise SystemExit("not plain CSV") from None
  known, found, without = {name: len(steps) for name, steps in cases().items()}, {}, set()
  if rows[:1] != [FIELDS]: raise SystemExit("the first line must be " + ",".join(FIELDS))
  for n, row in enumerate(rows[1:], 2):
    if len(row) == 9 and row[0] in known and row[2] == "unsupported" and not any(row[1:2] + row[3:]) and row[0] not in without: without.add(row[0]); continue
    try: good = len(row) == 9 and row[0] in known and re.fullmatch("[1-9]", row[1]) and int(row[1]) <= known[row[0]] and datetime.date.fromisoformat(row[2]).isoformat() == row[2] \
      and row[3] in ("claude", "codex", "agy", "opencode", "local") and re.fullmatch(r"[A-Za-z0-9.-]{1,60}", row[4]) and all(re.fullmatch(r"\d{1,12}", n) for n in row[5:])
    except ValueError: good = False
    if not good: raise SystemExit(f"line {n} isn't a result")
    key = (row[0], int(row[1]), row[2], row[3], row[4].lower())
    if key in found: raise SystemExit(f"line {n} is there twice")
    # Nothing used is the same as no line.
    found[key] = tuple(map(int, row[5:]))
  if both := without & {key[0] for key in found}: raise SystemExit(f"both unsupported and with results: {', '.join(sorted(both))}")
  return {key: four for key, four in found.items() if any(four)}, without


def report(found, first=FIRST, without=()):
  """Compares every figure and says what differs. A figure too many is as wrong as one too few."""
  due, right = expected(first), 0
  for case in cases():
    if case in without: print(f"{case:18} not supported"); continue
    wrong = [f"  step {key[1]}, {' '.join(key[2:])}: {'/'.join(map(str, found.get(key, (0,) * 4)))} and not {'/'.join(map(str, due.get(key, (0,) * 4)))}"
      for key in sorted({*due, *found}) if key[0] == case and due.get(key) != found.get(key)]
    right += not wrong
    print(f"{case:18} {'WRONG' if wrong else 'right'}", *wrong, sep="\n" if wrong else " ")
  print(f"{right} of {len(cases())} right" + (f", {len(without)} not supported" if without else ""))
  return right > 0 and right + len(without) == len(cases())


def ours(first=FIRST):
  """This plugin's own results. A count that failed, or that couldn't read everything, is no result."""
  base = pathlib.Path(tempfile.mkdtemp(prefix="usage-accuracy-", dir=pathlib.Path.home() / ".cache"))   # not under /tmp, which the sandbox replaces
  def run(case, steps):
    found = {}
    for n, step in enumerate(steps, 1):
      write(base / case, step)
      env = {"HOME": str(base / case), "USAGE_STATE": str(base / case / "state"), "PATH": "/usr/bin:/bin", "TZ": step["zone"], "LANG": "C.UTF-8"}
      done = subprocess.run([here.parent.parent / "bin/usage-scan"], env=env, capture_output=True, text=True)
      if done.returncode: raise SystemExit(f"{case}, step {n}: {done.stderr}")
      page = json.loads(done.stdout)
      if bad := [a["id"] for a in page["agents"] if a["failed"] or not a["complete"]]: raise SystemExit(f"{case}, step {n}: couldn't read everything of {', '.join(bad)}")
      for row in page["rows"]:
        key = (case, n, row[0], row[1], row[2].lower())
        if key in found: raise SystemExit(f"{case}, step {n}: a model is there twice")
        found[key] = tuple(row[3])
    return found
  try:
    with concurrent.futures.ThreadPoolExecutor(4) as pool: return {key: four for found in pool.map(run, *zip(*cases(first).items())) for key, four in found.items()}
  finally: shutil.rmtree(base)


def main(args):
  first = datetime.date.fromisoformat(args[2]) if len(args) == 3 else FIRST
  if not args: return report(ours())
  if args == ["results"]:
    csv.writer(sys.stdout, lineterminator="\n").writerows([FIELDS, *([*key, *four] for key, four in sorted(ours().items()))])
    return True
  if args[0] == "check" and len(args) in (2, 3):
    found, without = results(pathlib.Path(args[1]))
    return report(found, first, without)
  if args[0] == "export" and len(args) in (2, 3):
    folder = pathlib.Path(args[1]); folder.mkdir(parents=True)
    with open(folder / "steps.csv", "w") as handle:
      print("case,step,home,zone", file=handle)
      for case, steps in cases(first).items():
        for n, step in enumerate(steps, 1): write(folder / case / str(n), step); print(f"{case},{n},{case}/{n},{step['zone']}", file=handle)
    return True
  raise SystemExit(__doc__)


if __name__ == "__main__": sys.exit(not main(sys.argv[1:]))
