// The checks of Customise, completeness, Reset filters and the titles that stay. CASE chooses the part.
import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Ui
import "Model.js" as Model
import qs.plugins.agents as Agents   // makes the folder importable, as in the real shell

ShellRoot {
  id: root
  property var menu
  property var page
  property var whole
  property int step: 0
  PluginBarApi {
    id: api
    pluginId: "jimenezcarrero.agents-usage"; moduleName: "jimenezcarrero.agents-usage"
    foreground: Color.foreground; barForeground: Color.foreground; background: Color.background; urgent: Color.urgent
    fontFamily: Style.font.family; barSize: 30
    _requestPopout: function(owner) { if (api.activePopout && api.activePopout !== owner) api.activePopout.closeForPopoutSwitch(); api.activePopout = owner }
    _releasePopout: function(owner) { if (api.activePopout === owner) api.activePopout = null }
  }
  PanelWindow {
    anchors { top: true; left: true; right: true }
    implicitHeight: 30
    color: Color.background
    Item { id: host; anchors.right: parent.right; anchors.rightMargin: 8; width: 30; height: 30 }
  }
  function find(item, name) {
    if (item.objectName === name) return item
    for (var i = 0; i < item.children.length; i++) { var f = find(item.children[i], name); if (f) return f }
    return null
  }
  function findAll(item, name) {
    var out = item.objectName === name ? [item] : []
    for (var i = 0; i < item.children.length; i++) out = out.concat(findAll(item.children[i], name))
    return out
  }
  function texts(item) {
    var out = item.visible && typeof item.text === "string" ? [item.text] : []
    for (var i = 0; i < item.children.length; i++) if (item.children[i].visible) out = out.concat(texts(item.children[i]))
    return out
  }
  function shown(text) { return texts(root.page.content).indexOf(text) >= 0 }
  function press(key) { Quickshell.execDetached(["wtype"].concat(key)) }
  function sum(list) { return list.reduce(function(a, b) { return a + b }, 0) }
  function seen(name) { return findAll(root.page.content, name).filter(function(i) { return i.visible }) }
  function byY(a, b) { return a.mapToItem(root.page.content, 0, 0).y - b.mapToItem(root.page.content, 0, 0).y }
  function rows() { return seen("usageRow").sort(byY).map(function(i) { return i.row }) }
  function titles() { return seen("usageColumn").sort(function(a, b) { return a.mapToItem(root.page.content, 0, 0).x - b.mapToItem(root.page.content, 0, 0).x }).map(function(i) { return i.what }).join() }
  function title(what) { return seen("usageColumn").filter(function(i) { return i.what === what })[0] }
  // The shown rows' groups by cost: cloud 0, local 1, unknown 2; and whether each group runs in the right direction.
  function costOrder(up) {
    var m = {}, last = null; root.page.totals.models.forEach(function(one) { m[one.id] = one })
    return rows().length === root.page.totals.models.length && rows().every(function(id) {
      var one = m[id], g = one.cost === null ? 2 : one.local ? 1 : 0
      var ok = !last || g > last.g || g === last.g && (g === 2 || (up ? one.cost >= last.cost : one.cost <= last.cost))
      last = { g: g, cost: one.cost }; return ok
    })
  }
  function newest() {
    var since = {}; root.page.page.rows.forEach(function(r) { var id = r[1] + "/" + r[2]; if (!since[id] || r[0] < since[id]) since[id] = r[0] })
    var r = rows(); return r.length > 5 && r.every(function(id, i) { return !i || since[id] <= since[r[i - 1]] })
  }
  property var kept
  property string old
  property var empty
  // Trend's bars: one per column, side by side on one line, as high as their part of the tallest.
  function stands(name) {
    var bars = seen("usageTrendBar"), cells = root.page.cells, top = Math.max.apply(null, cells.map(function(c) { return c.value })), grid = find(root.page.content, "usageGrid")
    function left(b) { return b.mapToItem(grid, 0, 0).x }
    function bottom(b) { return b.mapToItem(grid, 0, b.height).y }
    var step = bars.length > 1 ? left(bars[1]) - left(bars[0]) : 0
    check(name + " in bars", bars.length === cells.length && bars.every(function(b, n) {
      var cell = cells[b.index], high = !cell.value ? 0 : Math.max(2, Style.space(112) * cell.value / top)
      return b.index === n && Math.abs(b.height - high) < 1.5 && Math.abs(bottom(b) - bottom(bars[0])) < 1 && Math.abs(left(b) - left(bars[0]) - n * step) < 1
        && b.width >= 4 && (!n || step >= b.width) && left(b) + b.width <= grid.width + 1 }))
    var parts = seen("usageTrendPart")
    check(name + ": the chosen model's part", (root.page.model === "" || parts.length > 0) && parts.every(function(p) {
      var bar = p; while (bar && bar.objectName !== "usageTrendBar") bar = bar.parent
      var cell = cells[bar.index]; return Math.abs(p.height - (cell.value ? bar.height * (cell.part || 0) / cell.value : 0)) < 1.5 && (!p.height || Math.abs(bottom(p) - bottom(bar)) < 1) }))
  }
  // The bars in the rows: behind the figures of one column only, as long as their part of its largest.
  function barsRight(what) {
    var bars = seen("usageBar"), all = root.page.totals.models, due = all.filter(function(m) { return Model.barOf(all, m, what) > 0 })
    check("bars behind " + what, due.length > 0 && bars.length === due.length && due.every(function(m) {
      var b = bars.filter(function(one) { return one.one.id === m.id })[0]
      return b && b.what === what && b.z < 0 && b.parent.row === m.id && b.parent.what === what && Math.abs(b.width - (b.parent.width - Style.space(8)) * Model.barOf(all, m, what)) < 1.5 }))
  }
  // Every figure on the page as a share of its own column.
  function sharesRight(columns) {
    var all = root.page.totals.models
    check("each share in its own place: " + columns.join(), columns.every(function(what) { return numbers(what).length > 0 && all.every(function(m) {
      var share = Model.percent(Model.shareOf(all, m, what), 1), text = number(m.id, what).text
      return what !== "cost" ? text === (Model.shareOf(all, m, what) === null ? "–" : share) : m.cost === null ? text === "price unknown" : text.replace("* ", "") === share + (m.local ? " saved" : "") }) }))
  }
  function check(name, ok) { console.log((ok ? "TEST ok " : "TEST FAIL ") + name) }
  // Drawn, not only counted: squares of a sensible size, clear of the figures at the right.
  function drawn(name) {
    var grid = find(root.page.content, "usageGrid"), cells = grid ? grid.children.filter(function(c) { return c.objectName === "usageCell" }) : []
    var last = cells[cells.length - 1]
    check(name + " is drawn in squares", cells.length === root.page.cells.length && cells.every(function(c) { return c.width === c.height && c.width >= 6 })
      && last.x + last.width <= grid.width - grid.numbers && last.y + last.height <= grid.height)
  }
  // Nothing changes, and no step runs, until the picture is taken.
  property var then: null
  function shoot(name, next) { then = next || function() {}; camera.command = ["sh", "-c", "sleep 0.1; exec grim \"$0\"", Quickshell.env("OUT") + "/" + name + ".png"]; camera.running = true }
  Process { id: camera; onExited: { var next = root.then; root.then = null; next() } }
  // The figures of one column, in the table or beside the squares; and one model's.
  function numbers(what) { return seen("usageNumber").filter(function(n) { return n.what === what }) }
  function number(id, what) { return numbers(what).filter(function(n) { return n.row === id })[0] || { text: "" } }

  readonly property string kase: Quickshell.env("CASE")
  readonly property string defaults: "figures,kinds,chart,table,first,kind0,kind1,kind2,kind3,tokens,cost"
  property var note
  property var flick
  function flickOf(item) { if (item.contentY !== undefined && item.contentHeight !== undefined) return item; for (var i = 0; i < item.children.length; i++) { var f = flickOf(item.children[i]); if (f) return f } return null }
  // One wtype for all, as separate ones arrive in any order.
  function keysOf(key, n) { var out = []; for (var i = 0; i < n; i++) out.push("-s", "25", "-k", key); return out }
  function lines() { return seen("usageLine").sort(byY) }
  function names() { return lines().map(function(l) { return l.what }).join() }
  function states() { return lines().map(function(l) { return l.what + (l.on ? "" : "-") }).join() }
  function line(what) { return lines().filter(function(l) { return l.what === what })[0] }
  function act(what, name) { var l = line(what), b = l ? find(l, name) : null; if (b) b.clicked(); else check("a " + name + " for " + what, false) }
  function tap(name) { var b = seen(name)[0]; if (b) b.clicked(); else check("a visible " + name, false) }
  function section(what) { return findAll(root.page.content, "usageSection").filter(function(s) { return s.what === what })[0] || { visible: null, y: 0 } }
  function sections() { return seen("usageSection").sort(byY).map(function(s) { return s.what }).join() }
  // Every figure ends where its title ends.
  function aligned() {
    var ends = {}; seen("usageColumn").forEach(function(t) { ends[t.what] = t.mapToItem(root.page.content, t.width, 0).x })
    var all = seen("usageNumber"), rows = seen("usageRow").length
    if (Object.keys(ends).some(function(w) { return w !== "name" && w !== "first" && numbers(w).length !== rows })) return false
    return all.length > 0 && all.every(function(n) { return ends[n.what] !== undefined && Math.abs(n.mapToItem(root.page.content, n.width, 0).x - ends[n.what]) < 1.5 })
  }
  function day(k) { return new Date(Date.parse(root.page.page.today + "T00:00:00Z") - k * 864e5).toISOString().slice(0, 10) }
  function told() { var c = seen("usageComplete")[0]; return c ? c.text : "" }
  function share() { var m = /known for ([<>≈ ]*)([\d.,]+)%/.exec(told()); return m ? Number(m[2].replace(",", ".")) - (m[1].indexOf("<") >= 0 ? 0.05 : 0) : -1 }
  function all100(end) { return Math.abs(share() - 100) < 0.001 && end.test(told()) }
  function many() { var rows = root.page.page.rows.slice(); for (var i = 0; i < 18; i++) rows.push(row(20 + i, "codex", "extra-" + i, [1000 + i, 500, 9000, 0], true)); use(rows, root.page.page.activity) }
  property string file
  Process { id: reader; command: ["cat", Quickshell.env("USAGE_STATE") + "/view.json"]; stdout: StdioCollector { onStreamFinished: root.file = text } }
  function saved() { try { var f = JSON.parse(root.file); return f.sections.concat(f.columns).map(function(e) { return e[0] + (e[1] ? "" : "-") }).join() } catch (e) { return "unreadable" } }
  function use(rows, activity) { var was = root.page.page, now = {}; for (var k in was) now[k] = was[k]; now.rows = rows; now.activity = activity; root.page.page = now }
  function row(k, agent, model, four, priced) { return [day(k), agent, model, four, priced ? four.map(function(n) { return n / 1e6 }) : null, [0, 0, 0, 0]] }
  function titleTops() { return seen("usageColumn").map(function(t) { return t.mapToItem(root.flick, 0, 0).y }) }
  property var parts: ({})
  readonly property var all: ({
    "list": [
    function() { check("no list yet", names() === ""); check("Customise can be pressed", seen("usageCustomise").length === 1); root.press(["c"]) },
    function() { check("key C opens the list, in the default order, all on: " + states(), states() === root.defaults); shoot("list", function() { root.press(["c"]) }) },
    function() { check("key C closes it", names() === ""); tap("usageCustomise") },
    function() { root.flick = flickOf(root.page.content); root.flick.contentY = 300; root.press(["?"]) },
    function() { check("help over the list, from its top", root.page.helping && root.flick.contentY === 0 && names() === ""); root.press(["?"]) },
    function() { check("back where the page was, the list still open: " + root.flick.contentY, !root.page.helping && root.flick.contentY === 300 && names() === root.defaults) },
    function() { check("the button opens it", names() === root.defaults); act("kinds", "usageToggle"); act("kind0", "usageToggle") },
    function() { check("a section off is gone", section("kinds").visible === false && line("kinds").on === false); check("a column off is gone: " + titles(), titles() === "name,first,kind1,kind2,kind3,tokens,cost" && numbers("kind0").length === 0); check("figures under their titles", aligned())
      act("table", "usageUp"); act("table", "usageUp"); for (var i = 0; i < 6; i++) act("cost", "usageUp") },
    function() { check("sections move: " + sections(), sections() === "figures,table,chart"); check("columns move: " + titles(), titles() === "name,cost,first,kind1,kind2,kind3,tokens"); check("figures under their moved titles", aligned())
      check("the list shows the order: " + states(), states() === "figures,table,kinds-,chart,cost,first,kind0-,kind1,kind2,kind3,tokens"); shoot("moved", function() { act("figures", "usageUp"); act("cost", "usageUp"); act("tokens", "usageDown"); act("chart", "usageDown") }) },
    function() { check("nothing moves past its own kind", states() === "figures,table,kinds-,chart,cost,first,kind0-,kind1,kind2,kind3,tokens"); root.page.view = "models"; root.page.range = "7" },
    function() { check("the same columns beside the squares: " + titles(), titles() === "cost,kind1,kind2,kind3,tokens"); check("their figures under them", aligned()); shoot("timeline"); },
    function() { root.page.range = "365" },
    function() { check("without room no kinds: " + titles(), titles() === "cost,tokens" && aligned()); root.page.view = "trend" },
    function() { check("bars and moved sections", seen("usageTrendBar").length > 20 && sections() === "figures,table,chart"); tap("usageDefaults") },
    function() { check("defaults are back: " + states(), states() === root.defaults); check("and on the page", sections() === "figures,kinds,chart,table" && titles() === "name,first,kind0,kind1,kind2,kind3,tokens,cost") }
    ],
    "hide": [
    function() { many(); root.page.view = "models"; root.page.breakdown = false; root.page.cursor = 3; root.press(["c"]) },
    function() { act("chart", "usageToggle") },
    function() { check("chart off: the table in Models too", section("chart").visible === false && seen("usageTable").length === 1 && titles().indexOf("name,first") === 0 && seen("usageCell").length === 0); check("and its cursor is gone", root.page.cursor < 0); root.press(["-k", "Escape"]) },
    function() { root.flick.contentY = 0; root.press(["-k", "Down"]) },
    function() { check("arrows without a chart scroll", root.page.opened && root.page.cursor < 0 && root.flick.contentY > 10); root.press(["c"]) },
    function() { act("chart", "usageToggle"); root.page.breakdown = true },
    function() { check("breakdown", seen("usageTable").length === 1 && shown("Breakdown")); act("table", "usageToggle") },
    function() { check("table off: squares, and no Breakdown offered", seen("usageCell").length > 20 && seen("usageTable").length === 0 && !seen("usageSection").some(function(s) { return texts(s).indexOf("Breakdown") >= 0 })); act("table", "usageToggle") },
    function() { check("Breakdown was remembered", seen("usageTable").length === 1 && seen("usageCell").length === 0); act("table", "usageToggle"); root.press(["-k", "Escape"]) },
    function() { root.press(["b"]) },
    function() { root.press(["c"]) },
    function() { check("nor by key B", seen("usageCell").length > 20 && seen("usageTable").length === 0); act("chart", "usageToggle"); act("figures", "usageToggle"); act("kinds", "usageToggle") },
    function() { check("everything off leaves the way back", sections() === "" && seen("usageCustomise").length === 1 && names() === root.defaults); shoot("nothing", function() { tap("usageDefaults"); root.page.view = "days" }) },
    function() { if (root.page.sortBy !== "cost") title("cost").clicked() },
    function() { check("sorted by cost", root.page.sortBy === "cost"); act("cost", "usageToggle") },
    function() { check("a hidden column doesn't sort", root.page.sortBy !== "cost" && newest()); act("first", "usageToggle") },
    function() { check("newest first with that column hidden", newest()); act("kind0", "usageToggle"); act("kind1", "usageToggle"); root.old = ""; root.press(["-k", "Escape"]) },
    function() { root.press(["s"]) },
    function() { root.old += root.page.sortBy + " "; root.press(["s"]) },
    function() { root.old += root.page.sortBy + " "; root.press(["s"]) },
    function() { root.old += root.page.sortBy + " "; root.press(["s"]) },
    function() { root.old += root.page.sortBy; check("key S goes round the shown titles: " + root.old, root.old.split(" ").every(function(w) { return ["name", "kind2", "kind3", "tokens"].indexOf(w) >= 0 }) && new Set(root.old.split(" ")).size === 4); root.press(["c"]) },
    function() { ["kind2", "kind3", "tokens"].forEach(function(w) { act(w, "usageToggle") }) },
    function() { root.press(["-k", "Escape"]) },
    function() { root.press(["s"]) },
    function() { check("with only names left: " + titles(), titles() === "name" && seen("usageBar").length === 0 && root.page.sortBy === "name") }
    ],
    "keys": [
    function() { root.page.model = root.page.totals.models[0].id; root.press(["c"]) },
    function() { root.note = root.flick.contentY; root.press(["-k", "Down"]) },
    function() { root.press(["-k", "Down"]) },
    function() { root.kept = states().split(","); root.press(["-k", "Return"]) },
    function() { var now = states().split(","), at = now.findIndex(function(s, i) { return s !== root.kept[i] }); root.parts = { at: at, what: now[at] }
      check("Enter turns one line off: " + now[at], at >= 0 && now.filter(function(s, i) { return s !== root.kept[i] }).length === 1 && now[at] === root.kept[at] + "-"); check("the chart's cursor is left alone", root.page.cursor < 0); root.press(["-k", "Right"]) },
    function() { check("right moves it down: " + states(), states().split(",").indexOf(root.parts.what) === root.parts.at + 1); shoot("keys", function() { root.press(["-k", "Left"]) }) },
    function() { check("left moves it up, and the line stays chosen", states().split(",").indexOf(root.parts.what) === root.parts.at); root.press(["-k", "Return"]) },
    function() { check("Enter turns it on again", states() === root.defaults); root.press(["-k", "Up"]) },
    function() { root.press(["-k", "Return"]) },
    function() { check("up goes back to the first line: " + states(), states().indexOf("figures-,kinds,") === 0); root.press(["-k", "Return"]) },
    function() { root.press(["-k", "Escape"]) },
    function() { check("Esc closes only the list", names() === "" && root.page.opened && root.page.model !== ""); root.page.model = ""; root.page.view = "trend"; root.page.range = "30"; root.press(["-k", "Left"]) },
    function() { check("the arrows are the chart's again", root.page.cursor >= 0); root.page.clear(); root.press(["c"]) },
    function() { root.press(["-k", "Down"]) }, function() { root.press(["-k", "Down"]) }, function() { root.press(["-k", "Down"]) }, function() { root.press(["-k", "Down"]) }, function() { root.press(["-k", "Down"]) },
    function() { root.kept = states().split(","); root.press(["-k", "Return"]) },
    function() { var now = states().split(","), at = now.findIndex(function(s, i) { return s !== root.kept[i] }); check("down goes on into the columns: " + now[at], at >= 4); var l = lines()[Math.max(0, at)]
      var y = l.mapToItem(root.flick, 0, 0).y; check("the chosen line is in view", y >= -1 && y + l.height <= root.flick.height + 1); many(); tap("usageDefaults"); root.page.view = "trend" },
    function() { act("table", "usageUp"); act("table", "usageUp"); act("table", "usageUp") },
    function() { root.press(["-k", "Escape"]) },
    function() { root.flick.contentY = 0; root.press(["-k", "Left"]) },
    function() { var b = seen("usageTrendBar"), y = b[b.length - 1].mapToItem(root.flick, 0, b[b.length - 1].height).y; check("the cursor is scrolled to, wherever the chart stands: " + Math.round(y) + " of " + root.flick.height, root.page.cursor >= 0 && y > 0 && y <= root.flick.height + 1) }
    ],
    "save": [
    function() { root.press(["c"]) },
    function() { act("kinds", "usageToggle"); act("cost", "usageUp") },
    function() { reader.running = true },
    function() { check("saved at once: " + saved(), saved() === "figures,kinds-,chart,table,first,kind0,kind1,kind2,kind3,cost,tokens") }
    ],
    "load": [
    function() { check("still there: " + sections() + " " + titles(), sections() === "figures,chart,table" && titles() === "name,first,kind0,kind1,kind2,kind3,cost,tokens"); root.press(["c"]) },
    function() { check("in the list too", states() === "figures,kinds-,chart,table,first,kind0,kind1,kind2,kind3,cost,tokens"); root.page.back() },
    function() { root.menu.close(); root.menu.open(); root.find(root.menu.hero, "usageButton").clicked() },
    function() { check("and after reopening the page", sections() === "figures,chart,table"); if (!names()) root.press(["c"]) },
    function() { tap("usageDefaults") },
    function() { reader.running = true },
    function() { check("Restore defaults is saved: " + saved(), saved() === root.defaults) }
    ],
    "bad": [
    function() { root.press(["c"]) },
    function() { check("the defaults: " + states(), states() === root.defaults); act("kinds", "usageToggle") },
    function() { check("and it can be changed", section("kinds").visible === false) }
    ],
    "odd": [
    function() { root.press(["c"]) },
    function() { check("odd entries skipped, the first of two counts: " + states(), states() === root.defaults); act("kinds", "usageToggle") },
    function() { check("and it can be changed", section("kinds").visible === false) }
    ],
    "older": [
    function() { root.press(["c"]) },
    function() { check("unknown names skipped, missing ones in their place: " + states(), states() === "figures,kinds,table,chart-,first,kind0,kind1,kind2,kind3,tokens,cost-") }
    ],
    "filters": [
    function() { check("nothing to reset", seen("usageReset").length === 0); root.page.view = "models"; root.page.breakdown = true; root.page.chosenMetric = "cost"; root.page.share = true; title("tokens").clicked(); root.page.agent = "codex" },
    function() { check("an agent can be reset", seen("usageReset").length === 1); shoot("reset", function() { tap("usageReset") }) },
    function() { check("it is", root.page.agent === "" && seen("usageReset").length === 0); root.page.excludeReread = true },
    function() { check("re-read can be reset", seen("usageReset").length === 1); root.press(["0"]) },
    function() { check("key 0 does", !root.page.excludeReread); root.page.range = "7" },
    function() { check("so can the range", seen("usageReset").length === 1); tap("usageReset") },
    function() { check("12 months again", root.page.range === "365"); root.page.choose(day(3), day(3)) },
    function() { check("a day alone", seen("usageReset").length === 1); root.press(["0"]) },
    function() { check("and it is reset", root.page.from === "" && root.page.to === ""); root.press(["c"]) },
    function() { act("kinds", "usageToggle"); title("tokens").clicked(); root.note = root.page.ascending; root.page.model = root.page.totals.models[1].id },
    function() { check("a model", seen("usageReset").length === 1); root.page.choose(day(3), day(3)) },
    function() { tap("usageReset") },
    function() { check("a model and a day together", root.page.model === "" && root.page.from === "" && root.page.to === "" && seen("usageReset").length === 0)
      check("the rest stays", root.page.view === "models" && root.page.breakdown && root.page.metric === "cost" && root.page.share && root.page.sortBy === "tokens" && root.page.ascending === root.note && section("kinds").visible === false); tap("usageDefaults"); root.page.share = false; root.empty = root.page.page
      use([row(4, "claude", "claude-opus-5-6", [10, 10, 980, 0], true), row(1, "claude", "claude-opus-5-6", [10, 10, 980, 0], true), row(1, "codex", "gpt-unpriced", [10, 10, 0, 0], false)],
        [[day(4), "claude", 1, ["a"]], [day(4), "codex", 1, ["b"]], [day(3), "codex", 1, ["c"]], [day(2), "claude", 3, ["d"]], [day(2), "codex", 3, ["e"]], [day(1), "claude", 2, ["f"]], [day(1), "codex", 1, ["g"]]]) },
    function() { check("A share and days: " + told(), Math.abs(share() - 99) < 0.6 && / · 3 days with prompts only, tokens gone$/.test(told())); shoot("complete", function() { root.page.agent = "claude" }) },
    function() { check("B one agent, one day: " + told(), all100(/ of the tokens · 1 day with/)); root.page.agent = "codex" },
    function() { check("C nothing priced: " + told(), share() === 0 && /3 days with/.test(told())); root.page.agent = ""; root.page.excludeReread = true },
    function() { check("D without re-read: " + told(), Math.abs(share() - 66.7) < 0.8); root.page.excludeReread = false; root.page.model = "claude/claude-opus-5-6" },
    function() { check("E a model, and its agent's days: " + told(), all100(/ of the tokens · Claude: 1 day with prompts only, tokens gone$/)); root.page.model = ""; root.page.choose(day(2), day(2)) },
    function() { check("F a day without tokens: " + told(), /^1 day with prompts only, tokens gone$/.test(told())); root.page.clear(); use([row(1, "claude", "claude-opus-5-6", [0, 0, 3e9, 0], true), row(1, "codex", "gpt-unpriced", [9, 0, 0, 0], false)], [[day(1), "claude", 1, ["a"]], [day(1), "codex", 1, ["b"]]]) },
    function() { check("G never quite 100%: " + told(), share() >= 99 && share() < 100); use([row(40, "codex", "gpt-unpriced", [900, 0, 0, 0], false), row(1, "local", "my-swift-qwen4", [5, 5, 0, 0], true)], [[day(1), "local", 1, ["a"]]]); root.page.range = "7" },
    function() { check("H only the chosen days, and local with a price is known: " + told(), all100(/ of the tokens$/)); root.page.range = "365"; use([], []) },
    function() { check("I an empty history says nothing", told() === ""); root.page.page = root.empty }
    ],
    "titles": [
    function() { many() },
    function() { root.kept = titleTops()[0]; check("titles in their place", titles().split(",").length === 8); var r = seen("usageRow").sort(byY)[4]; root.flick.contentY += r.mapToItem(root.flick, 0, 0).y },
    function() { var t = titleTops(); check("the titles stay at the top: " + t.map(Math.round).join(), t.length === 8 && t.every(function(y) { return y >= -1 && y < 24 })); shoot("scrolled", function() { title("tokens").clicked() }) },
    function() { check("and sort there", root.page.sortBy === "tokens" && rows()[0] === "claude/claude-opus-5-5"); check("figures under them", aligned()); root.flick.contentY = 0 },
    function() { check("back in their place", Math.abs(titleTops()[0] - root.kept) < 1.5); root.press(["c"]) },
    function() { act("table", "usageUp"); act("table", "usageUp"); act("table", "usageUp") },
    function() { root.press(["c"]); root.flick.contentY = 0 },
    function() { var t = seen("usageTable")[0]; root.flick.contentY = Math.min(root.flick.contentHeight - root.flick.height, t.mapToItem(root.flick, 0, t.height).y - 10); root.note = t },
    function() { var end = root.note.mapToItem(root.flick, 0, root.note.height).y, t = seen("usageColumn").map(function(c) { return c.mapToItem(root.flick, 0, c.height).y }); if (end > 60) console.log("TEST note the page ends before the table does"); check("they leave with the last row: table ends " + Math.round(end) + ", titles " + Math.round(Math.max.apply(null, t.concat([-1]))), t.every(function(y) { return y <= Math.max(end, 0) + 1 })); shoot("last", function() { root.page.view = "models"; root.page.range = "30"; root.flick.contentY = 0 }) },
    function() { check("the squares have their own titles", titles().indexOf("name") < 0 && titles().indexOf("tokens") >= 0) }
    ],
    "keys2": [
    function() { root.press(["c"]) },
    function() { root.note = root.page.view; root.press(["g"]) },
    function() { check("other keys work with the list open", root.page.view !== root.note && names() !== ""); root.press(keysOf("Down", 5)) },
    function() { root.kept = states().split(","); root.press(["-k", "Right"]) },
    function() { check("a column moves by key: " + states(), states() === "figures,kinds,chart,table,kind0,first,kind1,kind2,kind3,tokens,cost"); root.press(keysOf("Left", 2)) },
    function() { check("and stops at its own kind's top: " + states(), states() === root.defaults); reader.running = true },
    function() { check("moves by key are saved: " + saved(), saved() === root.defaults); root.press(keysOf("Down", 13).concat(keysOf("Up", 2))) },
    function() { root.press(["-k", "Return"]) },
    function() { check("the last column is two above Restore defaults: " + states(), states() === root.defaults + "-"); root.press(keysOf("Down", 3)) },
    function() { check("down stops at Restore defaults", root.page.line === "defaults" && seen("usageDefaults")[0].hasCursor); root.press(["-k", "Return"]) },
    function() { check("which a key can press: " + states(), states() === root.defaults); root.press(keysOf("Up", 2)) },
    function() { root.press(["-k", "Return"]) },
    function() { root.press(keysOf("Up", 14)) },
    function() { root.press(["-k", "Return"]) },
    function() { check("up stops at the first: " + states(), states().indexOf("figures-,") === 0); var l = line("figures"), y = l.mapToItem(root.flick, 0, 0).y; check("and it stays in view: " + Math.round(y), y >= -1 && y + l.height <= root.flick.height + 1); root.page.range = "7"; root.press(["0"]) },
    function() { check("0 resets with the list open", root.page.range === "365"); check("0 keeps the customised page", section("figures").visible === false && states().slice(-5) === "cost-"); tap("usageDefaults"); root.press(["-k", "Escape"]) },
    function() { root.press(["-k", "Escape"]) },
    function() { check("a second Esc goes back to the menu", !root.page.opened || root.menu.hero.visible) }
    ],
    "sort2": [
    function() { root.page.view = "days"; title("tokens").clicked(); root.press(["c"]) },
    function() { act("cost", "usageToggle"); act("kind1", "usageToggle") },
    function() { check("hiding others keeps the order", root.page.sortBy === "tokens"); root.note = root.page.ascending; act("tokens", "usageUp") },
    function() { check("so does moving it", root.page.sortBy === "tokens" && root.page.ascending === root.note); title("name").clicked(); act("tokens", "usageToggle") },
    function() { check("by name too", root.page.sortBy === "name"); act("tokens", "usageToggle"); act("cost", "usageToggle"); act("kind1", "usageToggle"); title("first").clicked() },
    function() { root.page.ascending = true; act("kind0", "usageToggle") },
    function() { check("oldest first stays when another column goes", root.page.sortBy === "first" && root.page.ascending); act("first", "usageToggle") },
    function() { check("but not when it goes itself", newest()); root.page.view = "models"; root.page.range = "7"; title("kind2").clicked() },
    function() { root.page.range = "365" },
    function() { check("a kind without room keeps the order", root.page.sortBy === "kind2"); act("tokens", "usageToggle"); act("cost", "usageToggle") },
    function() { check("Timeline with no titles left is fine: " + titles(), seen("usageCell").length > 20); root.press(["s"]) },
    function() { check("and S does nothing there", root.page.sortBy === "kind2") }
    ],
    "narrow2": [
    function() { root.press(["c"]) },
    function() { var w = root.flick.width, off = []; ["usageLine", "usageToggle", "usageUp", "usageDown", "usageCustomise", "usageDefaults", "usageListClose"].forEach(function(n) { seen(n).forEach(function(b) { var x = b.mapToItem(root.flick, 0, 0).x; if (x < -1 || x + b.width > w + 1 || b.width < 8 || b.height < 8) off.push(n) }) }); check("the list fits the page: " + off, off.length === 0)
      var l = lines(), over = false; for (var i = 1; i < l.length; i++) { var a = l[i - 1].mapToItem(root.flick, 0, 0), b = l[i].mapToItem(root.flick, 0, 0); if (Math.abs(a.x - b.x) < 5 && a.y + l[i - 1].height > b.y + 1) over = true } check("no line over another", !over)
      ;["figures", "kinds", "table"].forEach(function(n) { act(n, "usageUp") }); act("chart", "usageUp"); act("chart", "usageUp") },
    function() { var s = seen("usageSection").sort(byY), over = false; for (var i = 1; i < s.length; i++) { var a = s[i - 1], y = a.mapToItem(root.flick, 0, a.height).y; if (y > s[i].mapToItem(root.flick, 0, 0).y + 1) over = true } check("no section over another: " + sections(), s.length === 4 && !over)
      var c = seen("usageDefaults")[0]; check("the list stays under them", c.mapToItem(root.flick, 0, 0).y > s[3].mapToItem(root.flick, 0, s[3].height).y - 1); shoot("all", function() { many(); tap("usageDefaults"); root.press(["-k", "Escape"]) }) },
    function() { root.flick.contentY = 0; root.page.model = root.page.totals.models[2].id },
    function() { var r = seen("usageRow").sort(byY)[6]; root.flick.contentY += r.mapToItem(root.flick, 0, 0).y },
    function() { check("titles stay with a model chosen", titleTops().every(function(y) { return y >= -1 && y < 24 })); root.page.range = "7" },
    function() { var ys = titleTops(), t = seen("usageTable")[0], y = t.mapToItem(root.flick, 0, 0).y; check("and go back when the table shrinks: " + Math.round(ys[0]) + " " + Math.round(y), ys.every(function(v) { return v >= y - 1 && v <= Math.max(y, 0) + 24 })) }
    ],
    "count2": [
    function() { root.empty = root.page.page; use([row(1, "codex", "gpt-unpriced", [0, 0, 500, 0], false), row(2, "claude", "claude-opus-5-6", [0, 0, 0, 0], true), row(3, "claude", "claude-opus-5-6", [50, 50, 0, 0], true)],
        [[day(1), "codex", 2, ["a"]], [day(2), "claude", 2, ["b"]], [day(3), "claude", 0, ["c"]], [day(4), "agy", 0, ["d"]]]) },
    function() { check("a day with a row of no tokens is lost, one without prompts isn't: " + told(), Math.abs(share() - 16.7) < 0.8 && / · 1 day with/.test(told())); root.page.excludeReread = true },
    function() { check("a day of only re-read tokens isn't lost: " + told(), all100(/ of the tokens · 1 day with/)); root.page.excludeReread = false; root.page.model = "codex/gpt-unpriced" },
    function() { check("a model without a price: " + told(), share() === 0 && !/day/.test(told())); root.page.excludeReread = true },
    function() { check("with nothing left to count, no line: " + told(), told() === ""); root.page.model = ""; root.page.excludeReread = false; use([row(1, "codex", "gpt-unpriced", [3e9, 0, 0, 0], false), row(1, "claude", "claude-opus-5-6", [1, 0, 0, 0], true)], []) },
    function() { check("a tiny known share isn't wrong: " + told(), share() >= 0 && share() < 1); root.page.page = root.empty }
    ],
    "new2": [
    function() { root.press(["c"]) },
    function() { check("a newer version means the defaults: " + states(), states() === root.defaults); act("kinds", "usageToggle"); act("kinds", "usageToggle"); act("chart", "usageToggle"); act("cost", "usageUp"); act("cost", "usageUp") },
    function() { reader.running = true },
    function() { check("quick changes all saved: " + saved(), saved() === "figures,kinds,chart-,table,first,kind0,kind1,kind2,cost,kind3,tokens") }
    ],
    "text2": [
    function() { root.press(["c"]) },
    function() { check("only true and false count: " + states(), states() === "figures,kinds,chart,table-,first,kind0,kind1,kind2,kind3,tokens-,cost") },
    function() { root.press(["-k", "Down"]) },
    function() { act("kinds", "usageToggle") },
    function() { root.press(["-k", "Return"]) },
    function() { check("Enter goes on from the line last clicked: " + states(), line("kinds").on && line("figures").on) }
    ]
  })
  readonly property var steps: [
    function() {
      var c = Qt.createComponent("file://" + Quickshell.env("PLUGIN") + "/Entry.qml")
      if (c.status !== Component.Ready) { console.log("TEST FAIL " + c.errorString()); Qt.quit(); return }
      root.menu = c.createObject(host, { bar: api, width: 30, height: 30 })
      root.page = root.find(root.menu, "usagePage")
      check("nothing counted before opening", root.page.page === null)
      root.menu.open()
    },
    function() { var b = root.find(root.menu.hero, "usageButton"); check("button in the menu's own row", !!b && b.parent.children.length >= 3); b.clicked() },
    function() { check("button opens the page and closes the menu", root.page.opened && !root.menu.opened); check("page has data", !!root.page.page && !root.page.failed) },
    function() { var up = seen("usageTable")[0]; while (up && (up.contentY === undefined || up.contentHeight === undefined)) up = up.parent; root.flick = up || flickOf(root.page.content); check("the page scrolls", !!root.flick) }
  ].concat(root.all[root.kase]).concat([ function() { check("the end", true); Qt.quit() } ])
  // The first count can be slow on a busy computer: up to nine seconds more.
  property int waits: 10
  Timer { interval: 900; repeat: true; running: true; onTriggered: if (root.page && root.page.opened && !root.page.page && root.waits > 0) root.waits--; else if (!root.then && root.step < root.steps.length) root.steps[root.step++]() }
}
