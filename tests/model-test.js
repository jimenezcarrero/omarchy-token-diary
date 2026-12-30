// The page's arithmetic on a small made-up history. Run with node.
const fs = require("fs"), assert = require("assert"), vm = require("vm")
const M = {}; vm.createContext(M); vm.runInContext(fs.readFileSync(__dirname + "/../Model.js", "utf8").replace(".pragma library", ""), M)
const same = (a, b) => assert.deepStrictEqual(JSON.parse(JSON.stringify(a)), b)
const page = { today: "2026-03-01", models: { "claude/big": {}, "local/small": { as: "Small", exact: false }, "codex/new": {} },
  rows: [["2026-02-27", "claude", "big", [10, 20, 70, 0], [1, 2, 3, 0]], ["2026-02-28", "local", "small", [5, 5, 0, 0], [0.1, 0.2, 0, 0]], ["2026-03-01", "codex", "new", [1, 1, 1, 0], null]],
  activity: [["2026-02-20", "claude", 4, ["a"]], ["2026-02-27", "claude", 2, ["a", "b"]], ["2026-02-28", "local", 1, ["a"]]] }
const all = { agent: "", model: "" }, year = M.rangeStart(page.today, "365")
let s = M.summary(page, all, year, page.today, "tokens")
same([s.tokens, s.cost, s.saved.toFixed(2), s.unpriced], [[16, 26, 71, 0], [1, 2, 3, 0], "0.30", ["new"]])   // saved money never in the cost
same([s.prompts, s.sessions, s.activeDays, s.streak], [7, 3, 4, 3])                                       // a session on two days counts once, 28 Feb to 1 Mar is one day apart
same(M.summary(page, all, year, page.today, "cost").models.map(m => m.name), ["big", "new", "small"])     // local after cloud
same(M.summary(page, all, "2026-02-28", "2026-02-28", "tokens").tokens, [5, 5, 0, 0])
same(M.summary(page, { agent: "local", model: "" }, year, page.today, "tokens").cost, [0, 0, 0, 0])
const cells = (scope, metric) => Object.fromEntries(M.calendar(page, scope, metric).filter(c => c.value || !["none", "idle"].includes(c.state)).map(c => [c.day.slice(5), c.state]))
same(cells(all, "tokens"), { "02-20": "prompts", "02-27": "used", "02-28": "used", "03-01": "used" })
same(cells(all, "cost"), { "02-20": "prompts", "02-27": "used", "02-28": "other", "03-01": "other" })     // local and unpriced days are marked, not blank
same(cells({ agent: "local", model: "" }, "cost"), { "02-28": "used" })
same(cells({ agent: "", model: "claude/big" }, "tokens"), { "02-27": "used" })
same(cells(all, "prompts"), { "02-20": "used", "02-27": "used", "02-28": "used" })
for (const today of ["2026-03-01", "2026-12-27", "2028-02-29"]) {
  const c = M.calendar({ today, rows: [], activity: [], models: {} }, all, "tokens")
  assert(new Date(c[0].day + "T00:00:00Z").getUTCDay() === 1 && c[c.length - 1].day === today && c.length <= 371 && c[0].day <= M.rangeStart(today, "365"))
}
same([M.money(1146.4), M.money(12.345), M.money(0.0039), M.money(100, 0.85), M.percent(0, 5), M.percent(1, 5000), M.monthEnd("2028-02-01")], ["$1,146", "$12.35", "$0.0039", "€85.00", "0%", "<0.1%", "2028-02-29"])
// A row per model, newest first and none left out; days up to a month, three days up to three, then two weeks.
let g = M.modelGrid(page, "", "tokens", "30", "", "")
same([g.rows.map(x => x.name), g.columns.length, g.cells.length], [["new", "small", "big"], 30, 90])
same(g.cells.filter(c => c.value).map(c => [c.day.slice(5), g.rows[c.row].name, c.value, c.level]), [["02-27", "big", 100, 3], ["02-28", "small", 10, 1], ["03-01", "new", 3, 0]])
g = M.modelGrid(page, "", "tokens", "90", "", "")
same([g.columns.length, g.columns[29]], [30, { day: "2026-02-27", to: "2026-03-01" }])
// A year is squares of two weeks from a Monday, the months before the first record included; only the range, so it adds up to the totals.
g = M.modelGrid({ ...page, rows: [...page.rows, [year, "claude", "big", [0, 0, 0, 0], null, [0, 0, 0, 0]]] }, "", "cost", "365", "", "")
for (const c of [g.columns, M.modelGrid(page, "", "cost", "365", "", "").columns]) {
  assert(c.length >= 27 && c.length <= 28 && c[0].day === year && c[c.length - 1].to === page.today)
  assert(c.slice(1).every((x, i) => new Date(x.day + "T00:00:00Z").getUTCDay() === 1 && Date.parse(x.day) - Date.parse(c[i].to) === 86400000) && c.slice(1, -1).every(x => Date.parse(x.to) - Date.parse(x.day) === 13 * 86400000))
}
same(g.cells.filter(c => c.day > year && !["idle", "none"].includes(c.state)).map(c => [g.rows[c.row].name, c.state]).sort(), [["big", "used"], ["new", "other"], ["small", "other"]])
same(M.modelGrid(page, "", "tokens", "7", "2026-02-10", "2026-02-10").columns[0].day, "2026-02-10")   // a day chosen before the range stays in view
assert(M.modelGrid(page, "", "tokens", "7", "2025-05-05", "2025-05-05").columns.length < 46)   // long ago: weeks, not a hundred slivers
const many = { ...page, rows: Array.from({ length: 14 }, (_, i) => ["2026-03-01", "codex", "m" + i, [100 - i, 0, 0, 0], null]) }
same(M.modelGrid(many, "", "tokens", "today", "", "").rows.length, 14)
// Against the days before: only where the record reaches back that far.
const two = { ...page, activity: [], rows: [["2026-02-15", "codex", "x", [50, 0, 0, 0], null], ["2026-02-20", "codex", "x", [40, 0, 0, 0], null], ["2026-02-28", "codex", "x", [60, 0, 0, 0], null]] }
same([M.change(two, all, "7", "tokens"), M.change(two, all, "30", "tokens"), M.change(two, all, "today", "tokens")], [0.5, null, null])
const with7 = (rows, activity = [], scope = all, metric = "tokens") => M.change({ ...two, rows: [...two.rows, ...rows], activity }, scope, "7", metric)
same([with7([["2026-03-09", "codex", "x", [99, 0, 0, 0], null]]), with7([], [["2026-02-27", "codex", 3, ["a"]]]), with7([], [["2026-02-28", "codex", 3, ["a"]]])], [0.5, null, 0.5])   // days to come don't count; prompts without tokens spoil it
same([with7([], [], all, "cost"), with7([["2026-01-01", "local", "y", [9, 0, 0, 0], null], ["2026-02-21", "claude", "z", [9, 0, 0, 0], null]], [], { agent: "claude", model: "" })], [null, null])   // no price; another agent's older record
// Sorting: a new list, equal ones by name, and by cost first cloud, then local, then unknown, whichever way.
const four = (n) => [n, 0, 0, 0], list = [{ name: "b", since: "2026-01-02", tokens: four(5), cost: 2, local: false }, { name: "c", since: "2026-01-03", tokens: four(5), cost: null, local: false },
  { name: "a", since: "2026-01-03", tokens: four(9), cost: 9, local: true }, { name: "e", since: "2026-01-01", tokens: [0, 7, 0, 0], cost: 3, local: false }, { name: "d", since: "2026-01-04", tokens: four(1), cost: 1, local: true }]
const order = (by, up) => M.sorted(list, by, up).map(m => m.name).join(""), kept = JSON.stringify(list)
same([order("name", true), order("name", false), order("first", false), order("first", true)], ["abcde", "edcba", "dacbe", "ebacd"])
same([order("tokens", false), order("tokens", true), order("kind1", false), order("kind1", true)], ["aebcd", "dbcea", "eabcd", "abcde"])
same([order("cost", false), order("cost", true)], ["ebadc", "bedac"])
assert.strictEqual(JSON.stringify(list), kept)
same(M.summary({ ...page, rows: [["2025-12-01", "claude", "big", [1, 0, 0, 0], [0, 0, 0, 0], [0, 0, 0, 0]], ...page.rows] }, all, "2026-02-27", page.today, "tokens").models.map(m => [m.name, m.since]).sort(), [["big", "2025-12-01"], ["new", "2026-03-01"], ["small", "2026-02-28"]])
// A model that only a day before the range has is put in its place, not after the rest.
const old = { today: "2026-12-28", models: {}, activity: [], rows: [["2026-09-05", "claude", "old", four(1), [1, 0, 0, 0]], ["2026-12-20", "local", "small", four(5), [0.1, 0, 0, 0]], ["2026-12-21", "claude", "big", four(5), [3, 0, 0, 0]]] }
same(M.modelGrid(old, "", "tokens", "30", "2026-09-05", "2026-09-05", "cost", false).rows.map(r => r.name), ["big", "old", "small"])
// As `same`, but NaN and undefined are not taken for null.
const exact = (a, b) => assert.deepStrictEqual(JSON.parse(JSON.stringify(a, (k, v) => v === undefined || Number.isNaN(v) ? String(v) : v)), b)
// Shares and bars: money spent and money saved are never compared, and no price is no share.
const priced = [{ local: false, tokens: [6, 0, 0, 2], cost: 3 }, { local: false, tokens: [2, 0, 0, 0], cost: 1 }, { local: true, tokens: [0, 0, 0, 0], cost: 0.5 }, { local: false, tokens: [2, 0, 0, 0], cost: null }]
exact(["tokens", "kind0", "kind1", "cost", "name"].map(w => priced.map(m => M.shareOf(priced, m, w))), [[2 / 3, 1 / 6, 0, 1 / 6], [0.6, 0.2, 0, 0.2], [null, null, null, null], [0.75, 0.25, 1, null], [null, null, null, null]])
exact(["tokens", "kind1", "cost", "first"].map(w => priced.map(m => M.barOf(priced, m, w))), [[1, 0.25, 0, 0.25], [0, 0, 0, 0], [1, 1 / 3, 0, 0], [0, 0, 0, 0]])
// Money saved has bars only where nothing was spent.
exact(priced.filter(m => m.local).concat({ local: true, tokens: [0, 0, 0, 0], cost: 0.25 }).map((m, i, all) => M.barOf(all, m, "cost")), [1, 0.5])
// The weeks add up to the days, and what is around a day: across a month's end, on a Sunday, on a Monday.
const whole = M.calendar(page, { agent: "", model: "" }, "tokens")
exact([M.weeks(whole).length, M.weeks(whole).every((w, i) => w.day === whole[7 * i].day && w.value === whole.slice(7 * i, 7 * i + 7).reduce((t, c) => t + c.value, 0)), M.weeks(whole).slice(-1)[0].to], [53, true, page.today])
exact([M.around("2026-03-01", false), M.around("2026-03-02", false), M.around("2026-02-10", true)], [{ from: "2026-02-23", to: "2026-03-01" }, { from: "2026-03-02", to: "2026-03-08" }, { from: "2026-02-01", to: "2026-02-28" }])
// Used only without a price is unknown, not free. One model's missing days are its agent's.
const mixed = { today: "2026-12-30", models: {}, activity: [["2026-12-30", "claude", 3, ["a"]]], rows: [["2026-12-29", "claude", "c1", [1000, 0, 0, 0], [1, 0, 0, 0], [0, 0, 0, 0]], ["2026-12-29", "codex", "x", [0, 2000, 0, 0], null, [0, 0, 0, 0]]] }
const both = M.summary(mixed, { agent: "", model: "" }, "2026-12-29", "2026-12-30", "tokens")
exact([both.cost, both.unknown], [[1, 0, 0, 0], { cost: [0, 2000, 0, 0], savedKinds: [0, 0, 0, 0] }])
exact(["claude/c1", "codex/x"].map(model => M.complete(mixed, { agent: "", model }, mixed.today, mixed.today, false).days), [1, 0])
// Quiet text can be read, also on a tint, in the themes where 62% of the main colour couldn't: Catppuccin Latte, Rose Pine, Kanagawa.
const rgb = h => ({ r: parseInt(h.slice(0, 2), 16) / 255, g: parseInt(h.slice(2, 4), 16) / 255, b: parseInt(h.slice(4), 16) / 255 })
same(M.contrast(rgb("000000"), rgb("ffffff")).toFixed(1), "21.0")
for (const [ink, back] of [["4c4f69", "eff1f5"], ["575279", "faf4ed"], ["dcd7ba", "1f1f28"]].map(two => two.map(rgb))) {
  const mix = (one, part) => ({ r: one.r + (ink.r - one.r) * part, g: one.g + (ink.g - one.g) * part, b: one.b + (ink.b - one.b) * part })
  const part = M.quiet(ink, back, 0.07), tile = mix(back, 0.07)
  same(part < 0.95 && M.contrast(mix(tile, part), tile) >= 4.5 && M.contrast(mix(back, part), back) >= 4.5, true)
}
// A chosen local model's savings show among the models too, in shades of their own; without it they are left out.
const mix = { today: "2026-12-30", models: {}, activity: [], rows: [["2026-12-29", "local", "s", [9, 0, 0, 0], [0.5, 0, 0, 0], [0, 0, 0, 0]], ["2026-12-30", "local", "s", [9, 0, 0, 0], [1, 0, 0, 0], [0, 0, 0, 0]], ["2026-12-30", "claude", "c", [9, 0, 0, 0], [800, 0, 0, 0], [0, 0, 0, 0]]] }
const shown = model => { const g = M.modelGrid(mix, "", "cost", "7", "", "", "name", true, model); return g.cells.filter(c => g.rows[c.row].local && c.state !== "idle" && c.state !== "none").map(c => [c.state, c.value, c.level > 0]) }
exact([shown("local/s"), shown("claude/c")], [[["used", 0.5, false], ["used", 1, true]], [["other", 0, false], ["other", 0, false]]])
exact([M.few(["a", "b", "c", "d"]), M.few(["a", "b", "c", "d", "e"])], [["a, b, c, d", 0], ["a, b, c", 2]])
exact([7, 999, 2692, 1234567].map(M.count), ["7", "999", "2,692", "1,234,567"])
// Trend: the whole of the agent, the chosen model's part of it, and why a column is empty.
const bar = (scope, metric, range, from) => M.trend(page, scope, metric, range, from || "", from || "").cells
const told = (cells) => cells.filter(c => c.state !== "idle" && c.state !== "none").map(c => [c.day.slice(5), c.value, c.part, c.state])
// Two chosen days as the period: only its own days in the columns, whatever was done after it, and compared with as many before.
const feb = "2026-02-19/2026-02-27", around = M.trend(page, all, "tokens", feb, "", "")
exact([around.columns.length, around.columns[0].day, around.columns[8].to, told(around.cells)], [9, "2026-02-19", "2026-02-27", [["02-20", 0, 0, "prompts"], ["02-27", 100, 0, "used"]]])
exact(M.modelGrid(page, "", "tokens", feb, "", "").rows.map(r => r.name), ["big"])
exact(M.modelGrid(page, "", "tokens", feb, "2026-03-01", "2026-03-01").rows.map(r => r.name), ["new", "small", "big"])   // a day chosen after it stays in view, and so do its models
exact([M.trend(page, all, "tokens", feb, "2026-03-01", "2026-03-01").columns.slice(-1)[0].to, M.trend(page, all, "tokens", "2025-03-02/2026-02-27", "", "").columns.length < 29], ["2026-03-01", true])
const pair = { today: "2026-03-01", models: {}, activity: [], rows: [["2026-02-01", "claude", "big", [10, 0, 0, 0], null], ["2026-02-05", "claude", "big", [30, 0, 0, 0], null], ["2026-03-01", "claude", "big", [900, 0, 0, 0], null]] }
exact([M.change(pair, all, "2026-02-04/2026-02-06", "tokens"), M.change(pair, all, "2026-02-05/2026-02-05", "tokens")], [2, null])
exact([M.addMonths("2026-01-31", 1), M.addMonths("2026-03-31", -1), M.addMonths("2025-12-15", 1), M.addMonths("2028-01-30", 1), M.addDays("2026-02-28", 1)], ["2026-02-28", "2026-02-28", "2026-01-15", "2028-02-29", "2026-03-01"])
const feb26 = M.monthDays("2026-02-10"), mar26 = M.monthDays("2026-03-01")   // 1 Feb and 1 Mar 2026 are Sundays
exact([feb26.length, feb26.indexOf("2026-02-01"), feb26.filter(Boolean).length, mar26.indexOf("2026-03-31"), mar26.filter(Boolean).length], [42, 6, 28, 36, 31])
const big = { agent: "", model: "claude/big" }
exact(told(bar(all, "tokens", "30")), [["02-20", 0, 0, "prompts"], ["02-27", 100, 0, "used"], ["02-28", 10, 0, "used"], ["03-01", 3, 0, "used"]])
exact(told(bar(big, "tokens", "7")), [["02-27", 100, 100, "used"], ["02-28", 10, 0, "used"], ["03-01", 3, 0, "used"]])
exact(told(bar(all, "cost", "7")), [["02-27", 6, 0, "used"], ["02-28", 0, 0, "other"], ["03-01", 0, 0, "other"]])
exact(told(bar({ agent: "", model: "local/small" }, "cost", "7")).map(c => [c[0], c[1].toFixed(2), c[2].toFixed(2), c[3]]), [["02-28", "0.30", "0.30", "used"]])
exact(told(bar(all, "prompts", "30")), [["02-20", 4, 0, "used"], ["02-27", 2, 0, "used"], ["02-28", 1, 0, "used"], ["03-01", 0, 0, "other"]])
exact([bar(all, "tokens", "today").length, bar(all, "tokens", "7").length, bar(all, "tokens", "7", "2026-02-20").length, M.trend(page, all, "tokens", "365", "").weekly, bar(all, "tokens", "365")[0].state], [1, 7, 10, true, "none"])
exact(M.trend({ today: page.today, models: {}, rows: [], activity: [] }, all, "tokens", "7", "").cells.map(c => c.value), [0, 0, 0, 0, 0, 0, 0])
// Several agents in one column; an agent chosen; re-read left out; and a model without a price among others with one.
const busy = { today: "2026-03-01", models: {}, activity: [], rows: [["2026-02-28", "claude", "big", [4, 1, 5, 0], [1, 1, 1, 0], four(0)], ["2026-02-28", "codex", "new", [2, 0, 3, 0], null, four(0)], ["2026-02-28", "codex", "old", [1, 0, 0, 0], [2, 0, 0, 0], four(0)], ["2026-03-01", "local", "small", [2, 0, 0, 0], [0.5, 0, 0, 0], four(0)]] }
const last = (p, agent, model, metric) => M.trend(p, { agent, model }, metric, "365", "").cells.slice(-1).concat(M.trend(p, { agent, model }, metric, "today", "").cells).map(c => [c.value, c.part, c.state])
exact(last(busy, "", "claude/big", "tokens"), [[18, 10, "used"], [2, 0, "used"]])
exact(last(busy, "codex", "codex/new", "tokens"), [[6, 5, "used"], [0, 0, "idle"]])
exact(last(M.withoutReread(busy), "", "claude/big", "tokens"), [[10, 5, "used"], [2, 0, "used"]])
exact(last(busy, "", "codex/new", "cost"), [[5, null, "used"], [0, 0, "other"]])
exact(last(busy, "", "local/small", "cost"), [[0.5, 0.5, "used"], [0.5, 0.5, "used"]])
// The stack: what each agent has of a column adds up to it, in an order of its own; savings aren't in it under Cost.
const by = (p, scope, metric, range) => M.trend(p, scope, metric, range, "").cells.slice(-1)[0].by
exact([by(busy, all, "tokens", "365"), by(busy, all, "cost", "365"), by(busy, { agent: "codex", model: "" }, "tokens", "365")], [{ claude: 10, codex: 6, local: 2 }, { claude: 3, codex: 2 }, { codex: 6 }])
const four4 = ["claude", "codex", "agy", "local"], shades = (cells, agents) => M.families(cells, agents).map(f => [f.id, f.slot])
exact([shades(M.trend(busy, all, "tokens", "365", "").cells, four4), shades(M.trend(busy, all, "cost", "365", "").cells, four4), shades([], four4), shades([{ by: { local: 2 } }], four4)], [[["claude", 0], ["codex", 1], ["local", 3]], [["claude", 0], ["codex", 1]], [], []])
// Of five the three largest over all bars stay, in their usual order, and the rest are one; nothing is lost.
const five = [{ by: { claude: 1, codex: 9, agy: 2 } }, { by: { claude: 7, opencode: 3, local: 4 } }], split = M.families(five, M.FAMILIES)
exact(split, [{ id: "claude", ids: ["claude"], slot: 0 }, { id: "codex", ids: ["codex"], slot: 1 }, { id: "local", ids: ["local"], slot: 2 }, { id: "other", ids: ["agy", "opencode"], slot: 3 }])
exact(five.map(c => split.map(f => M.familyPart(c, f))), [[1, 9, 0, 2], [7, 0, 4, 3]])
exact(shades(five.slice(1), M.FAMILIES), [["claude", 0], ["opencode", 1], ["local", 2]])
for (const metric of ["tokens", "cost", "prompts"]) for (const c of bar(all, metric, "30")) same(Object.values(c.by).reduce((a, b) => a + b, 0).toFixed(6), c.value.toFixed(6))
// Trend for local models alone is their savings, by agent as by model; and days with prompts only are marked with a model chosen too.
same([bar({ agent: "local", model: "" }, "cost", "7"), bar({ agent: "", model: "local/small" }, "cost", "7")].map(c => c.reduce((t, x) => t + x.value, 0).toFixed(2)), ["0.30", "0.30"])
same(bar({ agent: "", model: "codex/new" }, "tokens", "30").filter(c => c.day === "2026-02-20").map(c => c.state), ["prompts"])
console.log("ok")
