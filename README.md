# Token Diary

**Where your coding agents' tokens go.**

A plugin for the [Omarchy](https://omarchy.org) bar. It is Omarchy's own agents menu with one more button, which opens a page with a year of your coding agents' tokens: by day, by model and by kind, and what they would have cost at the makers' API prices.

![Token Diary: totals, kinds of tokens, a year of days and a table of models](preview.png)

*Every picture here shows invented data.*

## What it shows

- **Agents:** Claude Code, Codex, Gemini (Antigravity), OpenCode's own plans (Zen and Go) and Omarchy's local models.
- **Totals** for today, 7, 30 or 90 days, 12 months, or any first and last day you choose in a calendar: tokens, cost, prompts, sessions, active days.
- **Kinds of tokens:** new input, output, re-read context and cache writes. "Without re-read" leaves out the context that is only read again, often most of the tokens.
- **Days,** with a bar for each week above them, **Models or Trend,** where each bar is split by agent, and a table of models you can sort by any column, as values or as shares.
- **Local models:** what the same tokens would have cost from the maker, shown as money saved and never mixed with the cost.

The cost is an estimate of what the API would charge, **not what you paid**. With a subscription you paid the subscription. OpenAI's record can lack cache writes, so the real figure may be somewhat higher.

| Breakdown | Trend | Any dates |
|---|---|---|
| ![A sorted table of models](pictures/breakdown.png) | ![Bars over a year, each split into Claude, Codex, Gemini and local models](pictures/trend.png) | ![A calendar of three months with the days from 3 November to 17 December filled](pictures/dates.png) |

## How accurate it is

[A public test](tests/accuracy/README.md) has 25 cases of invented sessions with totals counted by hand: branched, archived, deleted, damaged, written twice, around midnight and in two time zones. This version gets every day of every case right, and you can run it yourself, also on another program.

## Install

It needs Omarchy 4.6 or later; it was made and tested on 4.6.3. The page is 800 wide, so it needs a screen at least that wide after scaling, and its texts are in English.

```bash
omarchy plugin add https://github.com/jimenezcarrero/omarchy-token-diary.git --enable
```

It uses two programs besides Omarchy's own shell, and installs nothing itself:

- **Python 3** does the counting. Omarchy always has it.
- **bubblewrap** (`bwrap`) is the sandbox the count runs in. It normally comes with Omarchy's desktop programs; if `bwrap --version` finds nothing, run `omarchy pkg add bubblewrap`. Without it the menu works, but nothing new is counted.

It takes the place of Omarchy's agents menu on the bar. Plugins run as normal programs with your rights, so look at the code first.

```bash
omarchy plugin update jimenezcarrero.token-diary
omarchy plugin remove jimenezcarrero.token-diary
```

Removing it puts Omarchy's own menu back in the same place. Your saved history stays in `~/.local/state/token-diary/`, and any prices of your own in `~/.config/token-diary/`; delete those folders if you don't want them.

## Use

Click the agents icon, then the Token Diary button: the chart icon, last beside the title. Or bind a key to:

```bash
omarchy-shell jimenezcarrero.token-diary toggle
```

| Key | |
|---|---|
| Arrows, Enter | choose a square |
| W, Shift+Enter | choose its week, or its month |
| G | days, models or trend |
| T / A / M / V | time, agent, model, measure |
| D | choose any first and last day |
| X | without re-read |
| S, Shift+S | sort by the next column, reverse the order |
| B / P | timeline or breakdown, values or share |
| C | customize the page, or have it count once a day |
| 0 | reset the filters |
| R | count again |
| ? | help: all the keys, and what the words mean |
| Esc | back |

**Customize,** the middle one of the three buttons at the top right, chooses the sections and columns and their order.

**Count once a day** is also there, and off at first. Agents delete their old sessions, Claude Code after 30 days unless you tell it otherwise, and what was never counted is then lost. With this on, the menu looks once an hour, while the bar runs, whether a day has passed since the last count, and counts then even if you never open the page. If a count fails it tries again some hours later.

## Prices

`prices.json` holds the makers' prices and the day they were read. A change a maker has announced is in it with the day it starts. Nothing else updates by itself, and a model without a price is named on the page instead of being guessed.

Your own prices go in `~/.config/token-diary/prices.json`. They win over the plugin's, and updates leave them alone. All are US dollars for a million tokens:

```json
{
  "eur_per_usd": 0.85,
  "models": {
    "some-model": { "input": 2, "read": 0.1, "output": 10, "write": 4 }
  },
  "local": {
    "my-local-model": { "as": "Qwen4 35B-A3B", "exact": false, "input": 0.06, "read": 0.003, "output": 0.36, "write": 0.075 }
  }
}
```

- An entry replaces the plugin's whole entry for that model, so give `input`, `output` and `read`, and `write` if it has one. For Claude `write` is the price of keeping it an hour, and `write5` that of five minutes. An incomplete entry is left out.
- `eur_per_usd` shows euros instead of dollars.
- `local` prices a local model by its Omarchy recipe name. `as` is the model whose price it takes; `exact` is `false` for a fine-tune of it.

## What it reads and saves

- **The count reads** what the agents keep on your computer, with a copy of Omarchy's own collectors: their session files, prompt history and settings. Those of other programs that use the same models, such as OpenCode and pi, count too. That happens in a sandbox: the disk is read-only and there is no internet connection. It counts when the page is opened, when you press R, and once a day if you turn that on.
- **How sure the figures are:** they are as good as what the agents write down. Where a record doesn't say how long Claude keeps a cache write, the more expensive hour is assumed.
- **It saves** days, model names, counts, your time zones, and short hashes of session ids in `~/.local/state/token-diary/`. For Claude Code also one short line for each reply and prompt: its time, model, token counts, and hashes of its ids. Claude Code copies replies into a branched session and deletes old sessions, and with those lines each reply counts once and stays. They take about 1 MB for every 8,000 replies. For pi and Codex, whose branches can hold copies too, a one-way hash of each reply, made from its ids or from its counts and the texts around it, and of its session. Never prompts, answers, file names or project names. The history has no end date: it stays when an agent deletes its old sessions, until you delete it. The page shows the last 12 months.
- **The count and the page send nothing** anywhere. The menu around them is Omarchy's own and does what it always does, such as asking the providers for your limits.

## For developers

- `Entry.qml` loads the installed agents menu and adds the button, so Omarchy's own menu isn't copied or changed. `UsagePage.qml` draws the page, `Model.js` does its arithmetic, `bin/usage-scan` counts.
- `omarchy/` holds the parts of Omarchy 4.6.3 that read the agents' files, unchanged and with their license. The count uses these and not the installed ones, which Omarchy is rewriting in another language.
- `node tests/model-test.js`, `node tests/filter-test.js` and `python3 tests/scan-test.py` are quick and need nothing else.
- `python3 tests/accuracy/accuracy.py` runs the [accuracy test](tests/accuracy/README.md).
- `python3 tests/count-test.py` counts invented sessions from start to end, sandbox included. It needs bubblewrap.
- `python3 tests/compare.py`, after an Omarchy update, reads your agents' files afresh and compares the last six whole days with what Omarchy's own menu saved. A day with less here may be in a form that the copy in `omarchy/` can't read yet. This one does use your own data; it only prints totals, and leaves the saved history alone.
- `tests/page.sh <folder>` runs the page in a hidden session with invented data and takes pictures. It needs an Omarchy desktop, a checkout of [Omarchy](https://github.com/omacom/omarchy) in `OMARCHY_REPO`, and `grim` and `wtype`. `customise.sh . <folder>`, `real-shell.sh <folder>`, `switch.sh <folder>` and `local-models.sh <folder>` work the same way; the last three run a copy of Omarchy's whole shell. None of them uses your own data or accounts.

Not an official Omarchy plugin. [MIT license](LICENSE).
