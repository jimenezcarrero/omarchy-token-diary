// Leaving re-read tokens out reaches every figure, and the parts still add up. Run with node.
const fs = require("fs"), assert = require("assert"), vm = require("vm")
const M = {}; vm.createContext(M); vm.runInContext(fs.readFileSync(__dirname + "/../Model.js", "utf8").replace(".pragma library", ""), M)
const plain = x => JSON.parse(JSON.stringify(x)), same = (a, b, why) => assert.deepStrictEqual(plain(a), b, why)
const near = (a, b, why) => assert(Math.abs(a - b) < 1e-6, `${why}: ${a} is not ${b}`)
const add = list => list.reduce((a, b) => a + b, 0)
const page = { version: 1, today: "2026-03-01", pricesReadOn: "2026-02-01", agents: [{ id: "claude" }], models: { "claude/big": {}, "local/small": { as: "Small", exact: false } },
  rows: [["2026-02-16", "claude", "big", [8, 4, 400, 2], [1, 1, 2, 1], [0, 0, 0, 0]],
    ["2026-02-27", "claude", "big", [10, 20, 700, 5], [1, 2, 3, 4], [0.5, 0, 1.5, 0]], ["2026-02-27", "codex", "new", [1, 1, 9, 0], null, [0, 0, 0, 0]],
    ["2026-02-28", "local", "small", [5, 5, 50, 0], [0.1, 0.2, 0.3, 0], [0, 0, 0, 0]], ["2026-03-01", "claude", "big", [0, 0, 60, 0], [0, 0, 6, 0], [0, 0, 2, 0]]],
  activity: [["2026-02-16", "claude", 1, ["x"]], ["2026-02-27", "claude", 2, ["a", "b"]], ["2026-02-28", "local", 1, ["c"]], ["2026-03-01", "claude", 1, ["a"]]] }
const before = JSON.stringify(page)
const less = M.withoutReread(page)
assert.strictEqual(JSON.stringify(page), before, "the page it was given has changed")
same(less.rows.map(r => r[3]), [[8, 4, 0, 2], [10, 20, 0, 5], [1, 1, 0, 0], [5, 5, 0, 0], [0, 0, 0, 0]])
same(less.rows.map(r => r[4]), [[1, 1, 0, 1], [1, 2, 0, 4], null, [0.1, 0.2, 0, 0], [0, 0, 0, 0]])
same(less.rows.map(r => r[5]), [[0, 0, 0, 0], [0.5, 0, 0, 0], [0, 0, 0, 0], [0, 0, 0, 0], [0, 0, 0, 0]])
same({ ...less, rows: 0 }, { ...page, rows: 0 }, "something other than the rows has changed")
same(M.withoutReread(less), plain(less), "a second time changes nothing")

const all = { agent: "", model: "" }, year = M.rangeStart(page.today, "365")
const models = p => Object.fromEntries(M.summary(p, all, year, page.today, "tokens").models.map(m => [m.id, m]))
near(models(page)["claude/big"].extra, 4, "extra of long requests")
near(models(less)["claude/big"].extra, 0.5, "extra without re-read")
near(models(less)["claude/big"].cost, 10, "a model's cost without re-read")
assert.strictEqual(models(less)["codex/new"].cost, null)
// For everyone, one agent and one model: the kinds, the models and the squares all add up to the same.
for (const scope of [all, { agent: "claude", model: "" }, { agent: "", model: "claude/big" }, { agent: "local", model: "" }]) {
  const was = M.summary(page, scope, year, page.today, "tokens"), now = M.summary(less, scope, year, page.today, "tokens"), why = JSON.stringify(scope)
  same(now.tokens, [was.tokens[0], was.tokens[1], 0, was.tokens[3]], why)
  near(add(now.cost), add(was.cost) - was.cost[2], why)
  near(now.saved, was.saved - was.savedKinds[2], why)
  same([now.prompts, now.sessions, now.activeDays, now.streak], [was.prompts, was.sessions, was.activeDays, was.streak], why)
  near(add(M.calendar(less, scope, "tokens").map(c => c.value)), add(now.tokens), why)
  near(add(M.calendar(less, scope, "cost").map(c => c.value)), add(now.cost) + (scope.agent === "local" ? now.saved : 0), why)
}
near(add(M.modelGrid(less, "", "tokens", "365", "").cells.map(c => c.value)), add(M.summary(less, all, year, page.today, "tokens").tokens), "the models' squares")
near(M.change(less, { agent: "claude", model: "" }, "7", "tokens"), 35 / 14 - 1, "against the week before")
console.log("ok")
