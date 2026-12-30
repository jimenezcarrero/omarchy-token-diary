#!/usr/bin/python3
"""An invented home folder for the hidden sessions: a theme, two accounts, and one local model. Nothing in it comes from
the computer's own home. Usage: home.py <home> [theme]"""
import datetime, json, pathlib, shutil, sys
home, theme = pathlib.Path(sys.argv[1]), sys.argv[2] if len(sys.argv) > 2 and sys.argv[2] else "tokyo-night"
state = home / ".local/state/omarchy"; now = datetime.datetime.now(datetime.timezone.utc)
def save(name, value): path = state / name; path.parent.mkdir(parents=True, exist_ok=True); path.write_text(json.dumps(value))

(state / "current/theme").mkdir(parents=True); (state / "current/theme.name").write_text(theme)
for file in pathlib.Path("/usr/share/omarchy/themes", theme).glob("*.toml"): shutil.copy(file, state / "current/theme")

days = [(now - datetime.timedelta(n)).date().isoformat() for n in range(6, -1, -1)]
def account(id, name, tier, model, limits):
  save(f"agents/usage/{id}.json", {"schemaVersion": 1, "id": id, "name": name, "updatedAt": now.isoformat(), "ready": True, "hasLocalStats": True, "hasPromptStats": True,
    "tierLabel": tier, "usageStatusText": "", "authHelpText": "", "accountName": "", "limitsStale": False, "limitsFetchedAt": int(now.timestamp()),
    "limits": [{"label": label, "percent": percent, "resetsAt": (now + datetime.timedelta(hours=hours)).isoformat()} for label, percent, hours in limits],
    "todayPrompts": 12, "todaySessions": 2, "todayTotalTokens": 4200000, "todayTokensByModel": {model: 4200000}, "recentDays": [{"date": day, "messageCount": 3000000 + 400000 * n} for n, day in enumerate(days)],
    "totalPrompts": 300, "totalSessions": 40, "activeDays": 7, "activeDates": days, "modelUsage": {model: {"inputTokens": 900000, "outputTokens": 300000, "cacheReadInputTokens": 26000000, "cacheCreationInputTokens": 700000}}})
account("claude", "Claude", "Pro", "claude-opus-5-6", [("5h", 34.0, 3), ("7d", 61.0, 90)])
account("codex", "Codex", "Plus", "gpt-6.3-astra", [("5h", 12.0, 2), ("7d", 45.0, 60)])

model = {"name": "Inkling 2 Mini", "vendor": "Thinking Machines", "runtime": "llama.cpp", "kind": "text", "memory_kind": "ram", "edit": False}
save("agent-local/status.json", {"models": {"inkling-2-mini-llamacpp": {**model, "error": "", "fits": True, "fit_reason": "", "shared": False, "recipe": "inkling-2-mini-llamacpp", "image": "", "ctx": 65536, "unit": "inactive", "sub_state": "dead",
  "result": "success", "port": 8080, "endpoint": "http://127.0.0.1:8080/v1", "observed": {"load_seconds": 9.0, "ram_used_gib": 9.0, "gpu_used_gib": 0.0}, "ram_total_gib": 32.0, "since_ms": None, "expected_load_seconds": 9.0, "expected_stop_seconds": 2.0,
  "expected_remove_seconds": None, "update": None, "updating": False}}, "share_error": "", "last": "inkling-2-mini-llamacpp", "ram_total_gib": 32.0, "best": "inkling-2-mini-llamacpp", "link": {"state": "none"}})
save("agent-local/list.json", [{**model, "id": "inkling-2-mini-llamacpp", "vocals": False, "tier": "cpu", "publisher": "thinkingmachines", "architecture": "x86_64", "installed": True, "experimental": False, "retired": False, "available": True, "reason": "",
  "best": True, "active": False, "memory_gib": 9, "ram_gib": 9, "download_gib": 8.0, "context": None, "decode_tok_s": None, "prefill_tok_s": None}])
save("agent-local/network.json", {"schema": 1, "updated_ms": int(now.timestamp() * 1000), "tailnet": False, "can_share": False, "self": "", "hosts": {}, "models": {}})
save("agents/local-models.json", ["inkling-2-mini-llamacpp"])
