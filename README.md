# Agents with usage

A plugin for the [Omarchy](https://omarchy.org) bar. It is Omarchy's own agents menu with one more button, which opens a page with a year of your coding agents' tokens: by day, by model and by kind, and what they would have cost at the makers' API prices.

![The page: totals, kinds of tokens, a year of days and a table of models](preview.png)

*Every picture here shows invented data.*

## What it shows

- **Agents:** Claude Code, Codex, Gemini (Antigravity) and Omarchy's local models.
- **Totals** for today, 7, 30 or 90 days, or 12 months: tokens, cost, prompts, sessions, active days.
- **Kinds of tokens:** new input, output, re-read context and cache writes. "Without re-read" leaves out the context that is only read again, often most of the tokens.
- **Days,** with a bar for each week above them, **Models or Trend,** where each bar is split into Claude, Codex, Gemini and local models, and a table of models you can sort by any column, as values or as shares.
- **Local models:** what the same tokens would have cost from the maker, shown as money saved and never mixed with the cost.

The cost is an estimate of what the API would charge, **not what you paid**. With a subscription you paid the subscription. OpenAI's record can lack cache writes, so the real figure may be somewhat higher.

| Breakdown | Trend |
|---|---|
| ![A sorted table of models](pictures/breakdown.png) | ![Bars over a year, each split into Claude, Codex, Gemini and local models](pictures/trend.png) |

## Install

It needs Omarchy 4.6 or later; it was made and tested on 4.6.3.

```bash
omarchy plugin add https://github.com/jimenezcarrero/omarchy-agents-usage.git --enable
```

It uses two programs besides Omarchy's own shell and collectors, and installs nothing itself:

- **Python 3** does the counting. Omarchy always has it.
- **bubblewrap** (`bwrap`) is the sandbox the count runs in. It normally comes with Omarchy's desktop programs; if `bwrap --version` finds nothing, run `omarchy pkg add bubblewrap`. Without it the menu works, but nothing new is counted.

It takes the place of Omarchy's agents menu on the bar. Plugins run as normal programs with your rights, so look at the code first.

```bash
omarchy plugin update jimenezcarrero.agents-usage
omarchy plugin remove jimenezcarrero.agents-usage
```

Removing it puts Omarchy's own menu back. Your saved history stays in `~/.local/state/agents-usage/`; delete that folder if you don't want it.

## Use

Click the agents icon, then the chart button beside the title. Or bind a key to:

```bash
omarchy-shell jimenezcarrero.agents-usage toggle
```

| Key | |
|---|---|
| Arrows, Enter | choose a square |
| W, Shift+Enter | choose its week, or its month |
| G | days, models or trend |
| T / A / M / V | time, agent, model, measure |
| X | without re-read |
| S, Shift+S | sort by the next column, turn the order round |
| B / P | timeline or breakdown, values or share |
| C | customise the page |
| 0 | reset the filters |
| R | count again |
| ? | help: all the keys, and what the words mean |
| Esc | back |

**Customise,** the middle one of the three buttons at the top right, chooses the sections and columns and their order.

## Prices

`prices.json` holds the makers' prices and the day they were read. Nothing updates them by itself, and a model without a price is named on the page instead of being guessed.

Your own prices go in `~/.config/agents-usage/prices.json`. They win over the plugin's, and updates leave them alone. All are US dollars for a million tokens:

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

- An entry replaces the plugin's whole entry for that model, so give `input`, `output` and `read`, and `write` if it has one. An incomplete entry is left out.
- `eur_per_usd` shows euros instead of dollars.
- `local` prices a local model by its Omarchy recipe name. `as` is the model whose price it takes; `exact` is `false` for a fine-tune of it.

## What it reads and saves

- **The count reads** the session files the agents keep on your computer, with Omarchy's own collectors. That happens in a sandbox: the disk is read-only and there is no network. It counts only when the page is opened, or when you press R.
- **It saves** days, model names, counts and short hashes of session ids in `~/.local/state/agents-usage/`. Never prompts, answers, file names or project names. The history stays when an agent deletes its old sessions.
- **The count and the page send nothing** anywhere. The menu around them is Omarchy's own and does what it always does, such as asking the providers for your limits.

## For developers

- `Entry.qml` loads the installed agents menu and adds the button, so Omarchy's own files aren't copied or changed. `UsagePage.qml` draws the page, `Model.js` does its arithmetic, `bin/usage-scan` counts.
- `node tests/model-test.js`, `node tests/filter-test.js` and `python3 tests/scan-test.py` are quick and need nothing else.
- `tests/page.sh <folder>` runs the page in a hidden session with invented data and takes pictures. It needs a checkout of [Omarchy](https://github.com/omacom/omarchy) in `OMARCHY_REPO`. `customise.sh`, `real-shell.sh`, `switch.sh` and `local-models.sh` work the same way; the last three run a copy of Omarchy's whole shell.

Not an official Omarchy plugin. [MIT licence](LICENSE).
