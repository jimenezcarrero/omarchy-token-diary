# Accuracy test

Invented sessions with totals counted by hand, for this plugin and for any other program that counts coding agents' tokens. It asks one question: after a session is branched, archived, deleted or counted again, is every day still right?

Nothing here is anybody's real data, and nothing goes online.

## What is in it

- `accuracy.py` writes the files that Claude Code, Codex, Gemini (Antigravity), pi and OpenCode would leave in a home folder. Each case has one or more steps, and each step is the whole home at that time.
- `expected.csv` holds what is right after each step, by day, agent, model and kind of token. It was written by hand from the sessions, not by a program.

A program counts after every step and may keep what it saved from one step to the next. Between cases it starts afresh. A case is right only if every figure of every step is, with nothing missing and nothing extra.

## What counts as right

- **Input** is what didn't come from the cache, **read** what did, **write** what was stored in it. **Output** includes thinking.
- A request counts **once**, on the day it was made, however many files hold a copy of it. A question asked aside in Claude Code (`claude-aside`) starts with a copy of the last reply that has the same message and tokens but another request id: that is one request too.
- What was counted **stays** when its session is deleted.
- The day is the one where the computer was when it was counted. The time zone of each step is in `steps.csv`; travelling moves nothing that was counted before.
- The **agent** is the one whose service the request went to: `claude`, `codex`, `agy` (Gemini), `opencode` (OpenCode's own plans) or `local`.

## This plugin

```bash
python3 tests/accuracy/accuracy.py
```

It needs bubblewrap, as the plugin does, and Python 3.14 and `rg`, which Omarchy has. The result of this version: **25 of 25 right**.

The test and the plugin have the same author, so the plugin was corrected until it passed. That makes this a check that anyone can repeat, not an independent ranking.

## Another program

```bash
python3 tests/accuracy/accuracy.py export some-new-folder
```

For each line of `steps.csv` in that folder, in order, put that home's files into one test home, count, and write down the results in the form of `expected.csv`. Replace the agents' files at each step, but keep the test home's path and the program's own saved data until the case ends. If it only looks some days back, give a first day after the folder's name: `export some-new-folder 2027-02-01`.

```bash
python3 tests/accuracy/accuracy.py check results.csv
```

Add the first day here too if you gave one. A case the program isn't made for has the single line `case-name,,unsupported,,,,,,`, and is listed apart, not as wrong. `accuracy.py results` prints this plugin's own results as an example.

Results from other programs are welcome as an issue, with the program's version. They would be listed here as reported by their author. Please run a program you don't know in a sandbox or a virtual machine.

## What it doesn't cover

- **Prompts and sessions:** only tokens are compared.
- **Cost:** prices change and programs choose them differently.
- **Requests that no reply shows,** which only appear in Claude Code's running total.
- **What was deleted before the first count.** A program can only count what it finds. OpenCode branches leave out what they share with a deleted original. Older Codex branches still hold it, but dated the day of the branch: this plugin counts it once, on that day, and says that the history is incomplete where the original used another provider.
- **Days that a version of this plugin from before this test counted twice** stay as they are.
- **Two rare cases of older Codex branches.** Separate requests with the same texts around them and the same token counts may count once, even with different models. And if a branch that changed provider is counted before its original, what they share can stay with the branch's provider, even after the original comes back and the page no longer says that the history is incomplete.
