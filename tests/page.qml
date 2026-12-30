// The menu with a stand-in for the bar: presses the button, then draws the page's other views.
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
  property int waits: 10
  PluginBarApi {
    id: api
    pluginId: "jimenezcarrero.agents-usage"; moduleName: "jimenezcarrero.agents-usage"
    foreground: Color.foreground; barForeground: Color.foreground; background: Color.background; urgent: Color.urgent
    fontFamily: Style.font.family; barSize: 30
    _requestPopout: function(owner) { if (api.activePopout && api.activePopout !== owner) api.activePopout.closeForPopoutSwitch(); api.activePopout = owner }
    _switchPanelFrom: function() { root.switched++; return true }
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
  // The filled days of the calendar for choosing dates, and the mouse area of one of its days.
  function picked() { return seen("usagePickDay").filter(function(s) { return s.inside }).map(function(s) { return s.day }).sort() }
  function square(day) { return Array.from(seen("usagePickDay").filter(function(s) { return s.day === day })[0].children).filter(function(c) { return c.hoverEnabled })[0] }
  // How often Tab went on to the bar's next panel.
  property int switched: 0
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
  // The agents in each bar: from the bottom up in one order, together as high as the bar, and named under the chart.
  function stacksRight(name, families) {
    var all = seen("usageTrendStack"), cells = root.page.cells, bars = seen("usageTrendBar").filter(function(b) { return b.modelData.value > 0 })
    check(name + ": the agents stacked", root.page.stacked.map(function(f) { return f.id }).join() === families && bars.length > 0 && bars.every(function(b) {
      var own = all.filter(function(s) { return s.parent === b }), top = 0
      return own.length === root.page.stacked.length && own.every(function(s, i) {
        var due = b.height * Model.familyPart(cells[b.index], root.page.stacked[i]) / cells[b.index].value, fits = s.modelData.id === root.page.stacked[i].id && Math.abs(b.height - s.y - s.height - top) < 0.6 && Math.abs(s.height - due) <= 1.1
        top += s.height; return fits
      }) && Math.abs(top - b.height) <= 1 }))
    check(name + ": each agent named", seen("usageFamily").length === (root.page.stacked.length > 1 ? root.page.stacked.length : 0))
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
  readonly property var opening: [
    function() {
      var c = Qt.createComponent("file://" + Quickshell.env("PLUGIN") + "/Entry.qml")
      if (c.status !== Component.Ready) { console.log("TEST FAIL " + c.errorString()); Qt.quit(); return }
      root.menu = c.createObject(host, { bar: api, width: 30, height: 30 })
      root.page = root.find(root.menu, "usagePage")
      check("nothing counted before opening", root.page.page === null)
      root.menu.open()
    },
    function() { var b = root.find(root.menu.hero, "usageButton"); check("button in the menu's own row", !!b && b.parent.children.length >= 3); b.clicked() },
    function() { check("button opens the page and closes the menu", root.page.opened && !root.menu.opened); check("page has data", !!root.page.page && !root.page.failed) }
  ]
  readonly property var dates: [
    // Any first and last day, with real keys: the first a month and nine days ago, the last a week later.
    function() { root.page.view = "trend"; root.page.range = "30"; root.press(["d"]) },
    function() { check("D opens the calendar on today, with the days shown now", root.seen("usagePicker").length === 1 && root.page.pickAt === root.page.page.today && root.picked().length === 30)
      shoot("pick-first", function() { root.press(["-k", "Prior", "-k", "Up", "-k", "Left", "-k", "Left", "-k", "Return"]) }) },
    function() { root.kept = Model.addDays(Model.addMonths(root.page.page.today, -1), -9); check("the first day, without a new period yet", root.page.pickFrom === root.kept && root.page.range === "30"); root.press(["-k", "Tab", "-k", "Down", "-k", "Down", "-k", "Up"]) },
    function() { check("Tab stays in the calendar", root.switched === 0); check("the days up to the cursor are filled", root.picked().length === 8 && root.picked()[0] === root.kept && root.seen("usagePickNote")[0].text.indexOf("8 days") > 0); shoot("pick-last", function() { root.press(["-k", "Escape"]) }) },
    function() { check("Esc leaves the period as it was", !root.page.picking && root.page.range === "30" && root.page.opened); root.page.togglePicker(); root.page.pickTo(Model.addDays(root.kept, 7)); root.press(["-k", "Return", "-k", "t", "-k", "0", "-k", "Up", "-k", "Return"]) },
    function() { check("chosen backwards, and other keys do nothing", root.page.range === root.kept + "/" + Model.addDays(root.kept, 7) && !root.page.picking)
      var c = root.page.cells; check("Trend draws exactly those days", c.length === 8 && c[0].day === root.kept && c[7].to === Model.addDays(root.kept, 7)); check("and the totals are theirs", root.page.firstDay === c[0].day && root.page.lastDay === c[7].to)
      shoot("pick-done", function() { root.page.view = "days"; root.page.pick(root.page.cells.length - 2) }) },
    function() { check("a day outside it can still be chosen", root.page.from !== "" && root.page.from > root.page.range.split("/")[1]); root.page.view = "models" },
    function() { check("and Models reaches it", root.page.grid.columns.slice(-1)[0].to >= root.page.from); root.press(["-k", "Escape"]) },
    function() { check("Esc goes back to the chosen dates", root.page.from === "" && root.page.custom); root.press(["-k", "Escape"]) },
    function() { check("and then to the period before them", root.page.range === "30"); root.page.view = "days"; find(root.page.content, "usagePick").clicked() },
    // The mouse: a month back, then two days.
    function() { root.old = root.page.pickMonth; find(root.page.content, "usageLater").clicked(); check("no month after this one", root.page.pickMonth === root.old); find(root.page.content, "usageEarlier").clicked(); check("a month back, and the cursor stays in sight", root.page.pickMonth === Model.addMonths(root.old, -1) && root.page.pickAt === Model.monthEnd(Model.addMonths(root.old, 1))) },
    function() { root.square(root.old.slice(0, 7) + "-03").clicked(null); root.square(root.old.slice(0, 7) + "-17").clicked(null); check("two clicks", root.page.range === root.old.slice(0, 7) + "-03/" + root.old.slice(0, 7) + "-17") },
    function() { root.page.togglePicker(); for (var i = 0; i < 20; i++) find(root.page.content, "usageEarlier").clicked() },
    function() { var days = root.seen("usagePickDay").filter(function(s) { return s.open }).map(function(s) { return s.day }).sort(); check("no day before the year the page has", days[0] === root.page.pickStart); shoot("pick-year-ago", function() { root.page.reset() }) },
    // The oldest day: the calendar opens on its month, not on two before it that can't be chosen, and goes on from there.
    function() { root.page.useRange(root.page.pickStart + "/" + root.page.pickStart); root.page.togglePicker() },
    function() { root.old = root.page.pickStart.slice(0, 7) + "-01"; check("opens on the oldest month", root.page.pickMonth === root.old); check("and marks its one day", root.picked().join() === root.page.pickStart)
      find(root.page.content, "usageLater").clicked(); check("a month on from there", root.page.pickMonth === Model.addMonths(root.old, 1)); find(root.page.content, "usageEarlier").clicked(); check("and back", root.page.pickMonth === root.old) },
    // A count after midnight, with a first day chosen that is no longer in the year.
    function() { root.page.pickTo(root.page.pickStart); root.page.pickDay(); root.page.pickTo(Model.addDays(root.page.pickStart, 3)); root.old = root.page.range; root.empty = root.page.page
      var now = {}; for (var k in root.empty) now[k] = root.empty[k]; now.today = Model.addDays(now.today, 1); root.page.page = now; root.press(["-k", "Return"]) },
    function() { check("a new day closes the calendar and chooses nothing", !root.page.picking && root.page.range === root.old); root.page.page = root.empty; root.page.reset(); root.page.togglePicker() },
    function() { check("nothing filled for the whole year", root.page.picking && root.picked().length === 0); root.page.reset() },
    function() { check("reset closes it", !root.page.picking && root.page.range === "365") },
    function() { check("the end", true); Qt.quit() }
  ]
  readonly property var views: [
    function() {
      var f = root.findAll(root.page.content, "usageFigure")
      check("seven figures in order", f.map(function(c) { return c.what }).join() === "tokens,cost,saved,prompts,sessions,days,streak")
      check("in equal cells across the page", f.length === 7 && f.every(function(c) { return c.width === f[0].width && c.height === f[0].height && c.mapToItem(root.page.content, 0, 0).y === f[0].mapToItem(root.page.content, 0, 0).y })
        && f[6].mapToItem(root.page.content, f[6].width, 0).x > root.page.content.width * 0.97)
      check("without re-read is a filter, not a measure", root.page.measures.indexOf("new") < 0)
      root.whole = root.page.totals
      root.page.content.textKey("x", 0)
    },
    function() {
      var now = root.page.totals, was = root.whole
      check("X leaves re-read out", root.page.excludeReread === true && now.tokens[2] === 0 && now.cost[2] === 0 && was.tokens[2] > 0 && now.tokens[1] === was.tokens[1])
      check("the squares too", root.sum(root.page.cells.map(function(c) { return c.value })) === root.sum(now.tokens))
      check("the legend's re-read is a dash", root.findAll(root.page.content, "").some(function(i) { return i.children.length === 2 && i.children[0].children.length > 0 && i.children[0].children[0].text === "Re-read" && i.children[1].text === "–" }))
      check("and the table's", root.titles().indexOf("kind2") > 0 && root.numbers("kind2").length > 5 && root.numbers("kind2").every(function(n) { return n.text === "–" }))
      shoot("without-reread", function() { root.page.range = "7"; root.page.view = "models" })
    },
    function() {
      check("and the one beside the squares", root.titles().indexOf("kind2") >= 0 && root.numbers("kind2").length === root.rows().length && root.numbers("kind2").every(function(n) { return n.text === "–" }))
      root.page.cursor = 1; root.find(root.page.content, "usageExclude").clicked(); check("its button turns it off, and lets the cursor go", !root.page.excludeReread && root.page.cursor === -1)
      root.find(root.page.content, "usageExclude").clicked(); root.page.range = "365"
    },
    function() { check("and the models", root.sum(root.page.cells.map(function(c) { return c.value })) === root.sum(root.page.totals.tokens)); shoot("models-without-reread", function() { root.page.view = "days"; root.page.content.textKey("x", 0); check("X again brings it back", root.page.totals.tokens[2] === root.whole.tokens[2]) }) },
    function() { root.press(["x"]) },
    function() { check("a real X key works", root.page.excludeReread); root.press(["-k", "Delete"]) },
    function() { check("Delete does nothing", root.page.excludeReread && root.page.opened); root.page.excludeReread = false },
    function() { root.page.model = "claude/claude-opus-5-6"; root.page.chosenMetric = "prompts"; check("prompts not offered for one model", root.page.metric === "tokens"); root.page.chosenMetric = "cost" },
    function() { shoot("model-cost") },
    function() { root.page.model = ""; root.page.agent = "local" },
    function() { shoot("local-cost") },
    function() { root.page.agent = ""; root.page.chosenMetric = "cost" },
    function() { drawn("all-cost"); shoot("all-cost") },
    function() { root.page.view = "models"; root.page.chosenMetric = "tokens" },
    function() { drawn("models-365"); shoot("models-365", function() { check("a label for this month", root.shown(new Date(root.page.page.today + "T12:00:00").toLocaleDateString(Qt.locale("en_US"), "MMM"))); check("a row per model", root.page.perColumn === 15); check("the whole year, empty months too, in large squares", root.page.cells[0].state === "none" && root.find(root.page.content, "usageCell").width >= Style.space(11)) }) },
    function() { root.page.range = "90" },
    function() { drawn("models-90"); shoot("models-90", function() { check("three days a column", root.page.cells.length === root.page.perColumn * 30) }) },
    function() { root.page.chosenMetric = "cost"; root.page.range = "30"; root.page.model = "codex/gpt-6.2-sol" },
    function() { drawn("models-30-one"); shoot("models-30-one") },
    function() {
      root.page.clear(); root.page.model = ""
      var i = root.page.cells.findIndex(function(c) { return c.state === "used" }), row = root.page.grid.rows[root.page.cells[i].row].id
      root.page.pick(i); check("a square picks its model and day", root.page.model === row && root.page.from === root.page.to && root.page.totals.activeDays === 1)
      root.page.pick(i); check("again undoes both", root.page.model === "" && root.page.from === "")
      root.page.cursor = root.page.cells.length - 1; root.page.agent = "local"; check("the cursor leaves with its row", root.page.cursor === -1)
      root.page.pick(99999); root.page.agent = ""; root.page.range = "365"
      root.page.view = "days"; root.page.range = "90"
    },
    function() { drawn("days-90"); shoot("days-90") },
    function() { root.page.range = "7"; root.page.view = "models"; root.page.chosenMetric = "tokens" },
    function() { drawn("models-7"); shoot("models-7") },
    function() { root.page.agent = "local"; root.page.range = "today" },
    function() { check("an empty grid keeps its controls", root.page.cells.length === 0 && find(root.page.content, "usageControls").visible); root.page.range = "7" },
    function() { root.page.agent = "claude" },
    function() { drawn("claude-7"); shoot("claude-7", function() { root.page.agent = "" }) },
    function() { root.page.view = "days"; root.page.range = "365" },
    function() {
      check("the table under the days has every column", root.titles() === "name,first,kind0,kind1,kind2,kind3,tokens,cost"); check("the newest model first", root.newest())
      var t = root.seen("usageTable")[0]; check("the table fits the page", !!t && root.seen("usageColumn").every(function(c) { return c.mapToItem(t, 0, 0).x >= 0 && c.mapToItem(t, c.width, 0).x <= t.width + 1 }))
      root.title("cost").clicked()
    },
    function() { check("a title sorts", root.page.sortBy === "cost" && !root.page.ascending && root.costOrder(false)); root.title("cost").clicked() },
    function() { check("again turns it round", root.page.ascending && root.costOrder(true)); shoot("days-table", function() { root.title("name").clicked() }) },
    function() { check("names from A to Z", root.page.ascending); root.press(["s"]) },
    function() { check("a real S key goes to the next column", root.page.sortBy === "first" && !root.page.ascending); root.press(["-M", "shift", "s"]) },
    function() { check("a real Shift+S turns it round", root.page.sortBy === "first" && root.page.ascending); root.page.view = "models"; root.title("tokens").clicked() },
    function() {
      check("the squares' rows follow", root.rows().join() === root.page.grid.rows.map(function(r) { return r.id }).join() && root.rows()[0] === "claude/claude-opus-5-5"); root.kept = root.rows().join()
      root.page.pick(root.page.cells.findIndex(function(c) { return c.state === "used" && c.row === 6 }))
    },
    function() { check("choosing a square moves no row", root.page.from !== "" && root.rows().join() === root.kept); root.page.clear(); root.page.model = ""; root.press(["b"]) },
    function() {
      check("a real B key shows the breakdown", root.page.breakdown && root.seen("usageTable").length === 1 && root.seen("usageCell").length === 0 && !root.shown("Less"))
      check("the same columns and order", root.titles() === "name,first,kind0,kind1,kind2,kind3,tokens,cost" && root.rows().join() === root.kept); shoot("breakdown", function() { root.title("kind2").clicked() })
    },
    function() { check("sorted by re-read", root.page.sortBy === "kind2"); root.page.excludeReread = true },
    function() { check("every column stays with the filter on", root.titles() === "name,first,kind0,kind1,kind2,kind3,tokens,cost" && root.page.sortBy === "kind2"); shoot("breakdown-without-reread", function() { root.page.excludeReread = false; root.page.view = "days" }) },
    function() { check("no breakdown under the days", root.seen("usageCell").length > 300 && !root.shown("Breakdown")); root.page.view = "models"; root.page.breakdown = false; root.press(["g"]) },
    function() {
      check("a real G key goes on to Trend", root.page.view === "trend" && root.seen("usageCell").length === 0 && root.seen("usageTable").length === 1 && !root.shown("Breakdown"))
      root.stands("the year"); root.stacksRight("the year", "claude,codex,agy,local"); check("the bars add up", Math.abs(root.sum(root.page.cells.map(function(c) { return c.value })) - root.sum(root.page.totals.tokens)) < 1)
      check("it says how much the tallest is", root.texts(root.page.content).some(function(t) { return t.indexOf("Tallest: ") === 0 })); shoot("trend", function() { root.page.cursor = root.page.cells.length - 1 })
    },
    function() {
      var c = root.page.cells[root.page.cursor], due = root.page.stacked.filter(function(f) { return Model.familyPart(c, f) > 0 }).map(function(f) { return root.page.familyName(f) + " " + Model.tokens(Model.familyPart(c, f)) }).join(" · ")
      check("the line says each agent's part", due.indexOf(" · ") > 0 && root.texts(root.page.content).some(function(t) { return t.slice(-due.length) === due })); shoot("trend-line", function() { root.page.cursor = -1; root.page.chosenMetric = "cost" })
    },
    function() { root.stands("cost"); root.stacksRight("cost", "claude,codex,agy"); shoot("trend-cost", function() { root.page.chosenMetric = "tokens"; root.press(["?"]) }) },
    function() {
      var lines = root.seen("usageHelpLine"), last = lines[lines.length - 1]
      check("a real ? key opens the help alone", root.page.helping && root.seen("usageHelpPage").length === 1 && root.seen("usageTrendBar").length === 0)
      check("help fits on one page, every line with words", lines.length === 28 && lines.every(function(l) { return l.height > 0 && root.texts(l).length === 2 && root.texts(l).every(function(t) { return t.length > 0 && t.indexOf("help.") !== 0 }) }) && last.mapToItem(root.seen("usageHelpPage")[0], 0, last.height).y <= Style.space(820))
      shoot("help", function() { root.press(["g"]) })
    },
    function() { check("other keys do nothing behind the help", root.page.helping && root.page.view === "trend"); root.press(["-k", "Tab"]) },
    function() { check("nor does Tab", root.page.helping && root.page.opened && root.switched === 0); root.press(["-k", "Escape"]) },
    function() { check("Esc closes the help only", !root.page.helping && root.page.opened && root.seen("usageTrendBar").length > 20); root.find(root.page.content, "usageHelp").clicked() },
    function() { check("the button opens it too", root.page.helping); root.press(["?"]) },
    function() { check("and ? closes it", !root.page.helping && root.page.opened); root.page.toggleModel("claude/claude-opus-5-5") },
    function() {
      root.stands("one model"); check("no stack with a model chosen", root.page.stacked.length === 0 && root.seen("usageTrendStack").length === 0 && root.seen("usageFamily").length === 0); var i = root.page.cells.findIndex(function(c) { return c.part > 0 && c.part < c.value }); check("part of a bar", i >= 0); root.page.cursor = i
    },
    function() {
      var c = root.page.cells[root.page.cursor], says = Model.tokens(c.part) + " of " + Model.tokens(c.value)
      check("the line says how much of it", root.texts(root.page.content).some(function(t) { return t === says || t.slice(-says.length - 1) === " " + says }))
      shoot("trend-model", function() { root.page.chosenMetric = "cost"; root.page.model = "codex/gpt-unpriced"; root.page.cursor = root.page.cells.findIndex(function(c) { return c.part === null }) })
    },
    function() {
      check("a part without a price is unknown, not nothing", root.page.cursor >= 0 && root.texts(root.page.content).some(function(t) { return /(^| )price unknown of ≈ /.test(t) }))
      root.page.cursor = -1; root.page.model = "local/my-swift-qwen4"
    },
    function() { root.stands("saved money"); check("the money saved, by itself", root.sum(root.page.cells.map(function(c) { return c.value })) > 0 && root.sum(root.page.cells.map(function(c) { return c.value })) < 5); root.page.model = ""; root.page.chosenMetric = "tokens"; root.page.range = "7" },
    function() { root.stands("a week"); root.page.pick(root.page.cells.findIndex(function(c) { return c.state === "used" })) },
    function() { check("a bar chooses its day", root.page.from !== "" && root.page.from === root.page.to && root.page.cells.length === 7); root.page.clear(); root.page.range = "today" },
    function() { root.stands("one day"); root.old = root.page.page.rows.map(function(r) { return r[0] }).sort()[0]; root.page.range = "30"; root.page.choose(root.old, root.old) },
    function() { root.stands("an old day"); shoot("trend-old-day", function() { root.page.view = "models" }) },
    function() { check("an old day in Models", root.page.cells.length > 0 && root.rows().length === root.page.grid.rows.length && root.rows().length > root.page.totals.models.length)
      check("a model without use that day has a dash", root.numbers("cost").filter(function(n) { return n.text === "–" }).length === root.rows().length - root.page.totals.models.length); root.page.breakdown = true },
    function() { check("and in Breakdown", root.rows().length === root.page.totals.models.length); root.page.clear(); root.page.range = "365"; root.title("tokens").clicked(); if (root.page.ascending) root.title("tokens").clicked() },
    function() { root.barsRight("tokens"); shoot("bars", function() { root.title("cost").clicked() }) },
    function() { root.barsRight("cost"); root.title("kind3").clicked() },
    function() { root.barsRight("kind3"); root.page.breakdown = false },
    function() { check("no room for cache write beside a year", root.titles() === "tokens,cost" && root.page.sortBy === "kind3"); root.barsRight("tokens"); root.page.breakdown = true; root.title("name").clicked(); root.press(["p"]) },
    function() { check("a real P key shows shares", root.page.share && root.shown("Values") && root.shown("Share")); root.sharesRight(["kind0", "kind1", "kind2", "kind3", "tokens", "cost"]); shoot("share", function() { root.page.excludeReread = true }) },
    function() { root.sharesRight(["kind0", "kind1", "kind2", "kind3", "tokens", "cost"]); root.page.excludeReread = false; root.page.breakdown = false; root.page.range = "7" },
    function() { root.sharesRight(["kind1", "tokens", "cost"]); root.barsRight("tokens"); root.page.share = false
      root.empty = root.page.page; root.page.page = { version: 1, today: root.empty.today, rows: [], activity: [], models: {}, agents: root.empty.agents, pricesReadOn: root.empty.pricesReadOn } },
    function() { check("an empty history shows seven cells", root.seen("usageFigure").length === 7); root.page.view = "trend" },
    function() { var b = root.seen("usageTrendBar"); check("and columns without a bar in Trend", b.length === 7 && b.every(function(one) { return one.height === 0 })); root.page.page = root.empty; root.page.view = "days" },
    // Trend's rare columns: two days ago only prompts, four days ago only a model without a price.
    function() {
      function ago(k) { return new Date(Date.parse(root.page.page.today + "T00:00:00Z") - k * 864e5).toISOString().slice(0, 10) }
      var was = root.page.page, now = {}; for (var k in was) now[k] = was[k]
      now.rows = was.rows.filter(function(r) { return r[0] !== ago(2) && r[0] !== ago(4) }).concat([[ago(4), "codex", "gpt-unpriced", [5, 5, 5, 0], null, [0, 0, 0, 0]]]).sort(function(x, y) { return x[0] < y[0] ? -1 : x[0] > y[0] ? 1 : 0 })
      now.activity = was.activity.filter(function(r) { return r[0] !== ago(2) }).concat([[ago(2), "codex", 3, ["zz"]]])
      root.page.page = now; root.page.view = "trend"; root.page.range = "7"; root.page.chosenMetric = "cost"; root.page.model = "codex/gpt-unpriced"; root.page.cursor = 2
    },
    function() {
      check("a column whose only use has no price says so", root.texts(root.page.content).some(function(t) { return /\d {3}price unknown$/.test(t) }))
      // In the chart, not in the legend.
      var m = root.seen("usageMark").filter(function(one) { return one.parent === find(root.page.content, "usageGrid") }); root.page.cursor = -1
      check("a mark of its own for each kind of day without a bar", m.length === 2 && m[0].state === "other" && m[1].state === "prompts" && m[0].width < m[1].width / 2); shoot("trend-marks", function() { root.page.page = root.empty; root.page.model = ""; root.page.agent = "local"; root.page.range = "365" })
    },
    function() {
      var c = root.page.cells
      check("a local agent's Trend is what it saved", root.page.totals.saved > 0 && Math.abs(root.sum(c.map(function(one) { return one.value })) - root.page.totals.saved) < 0.001 && root.texts(root.page.content).some(function(t) { return /^Tallest: .* saved$/.test(t) }))
      root.page.agent = ""; root.page.chosenMetric = "tokens"; root.page.range = "7"
      // Ten days shown for a week and a day before it; choosing a later one makes it seven again.
      var ago = new Date(Date.parse(root.page.page.today + "T00:00:00Z") - 9 * 864e5).toISOString().slice(0, 10); root.page.choose(ago, ago)
      var i = root.page.cells.length - 1; while (i > 3 && root.page.cells[i].state !== "used") i--
      check("ten days in view", root.page.cells.length === 10 && i > 3)
      root.page.cursor = i; root.kept = root.page.cells[i]; root.page.pick(i)
      check("the cursor stays on the bar it chose", root.page.cells.length === 7 && root.page.cursor === i - 3 && root.page.cells[i - 3].day === root.kept.day)
      root.page.range = "30"; root.page.choose(root.old, root.old); i = root.page.cells.findIndex(function(c) { return c.to >= root.kept.day }); root.page.cursor = i; root.kept = root.page.cells[i]; root.page.pick(i)
    },
    function() {
      var at = root.page.cells[root.page.cursor]; check("from weeks to days it goes to the chosen start", root.page.from === root.kept.day && !!at && at.day <= root.kept.day && at.to >= root.kept.day)
      var o = root.seen("usageTrendBar").map(function(b) { return b.opacity }); var lines = root.seen("usageTrendChosen").map(function(l) { return l.index }).join(), due = root.page.cells.map(function(c, n) { return c.to >= root.page.from && c.day <= root.page.to ? n : -1 }).filter(function(n) { return n >= 0 }).join()
      check("a line under the chosen stacks, which keep their shades", root.page.stacked.length > 1 && lines === due && lines !== "" && Math.min.apply(null, o) === 1); shoot("trend-chosen", function() { root.page.agent = "claude" })
    },
    function() {
      var o = root.seen("usageTrendBar").map(function(b) { return b.opacity }); check("other bars outside the choice are paler", Math.min.apply(null, o) < 1 && Math.max.apply(null, o) === 1 && root.seen("usageTrendChosen").length === 0); root.page.agent = ""
      root.page.clear(); root.page.range = "365"; root.page.view = "days"
    },
    // The days: a bar for each week, whose agent a model is, and the keys for a week and a month.
    function() {
      var w = root.seen("usageWeek"), most = Math.max.apply(null, w.map(function(b) { return b.modelData.value }))
      check("a bar for each week, as high as its part of the busiest", w.length === 53 && most > 0 && w.every(function(b) { var r = b.children[0]; return b.modelData.value ? Math.abs(r.height - Math.max(3, b.height * b.modelData.value / most)) < 1.5 && r.visible : !r.visible }))
      var cells = root.seen("usageCell"); check("over its own days", Math.abs(w[52].mapToItem(root.page.content, 0, 0).x - cells[cells.length - 1].mapToItem(root.page.content, 0, 0).x) < 1)
      var m = root.seen("usageAgent"); check("each model has its agent's mark", m.length === root.rows().length && m.every(function(one) { return Array.from(one.children).some(function(part) { return part.visible && part.radius !== undefined && String(part.color) === String(root.page.dim) }) }))
      root.page.cursor = root.page.cells.length - 10; root.kept = root.page.cells[root.page.cursor]; root.press(["w"])
    },
    function() { check("a real W key chooses the week", root.page.from <= root.kept.day && root.page.to >= root.kept.day && Date.parse(root.page.to) - Date.parse(root.page.from) === 6 * 864e5 && new Date(root.page.from).getUTCDay() === 1 && root.page.cells[root.page.cursor].day === root.kept.day)
      root.press(["-M", "shift", "-k", "Return", "-m", "shift"]) },
    function() { check("Shift and Enter its month", root.page.from === root.kept.day.slice(0, 7) + "-01" && root.page.to === [Model.monthEnd(root.kept.day), root.page.page.today].sort()[0]); shoot("days-month", function() { root.page.clear(); root.page.cursor = root.page.cells.length - 1; root.press(["w"]) }) },
    // The last week ends today, as a click on its bar does, and a bar of two weeks gives its last one.
    function() { root.kept = root.page.from; check("this week ends today", root.page.to === root.page.page.today && root.kept === root.seen("usageWeek")[52].modelData.day); root.page.clear(); root.page.view = "trend"; root.page.cursor = root.page.cells.length - 1; root.press(["w"]) },
    function() { check("so does the last bar's", root.page.from === root.kept && root.page.to === root.page.page.today); root.page.clear(); root.page.view = "days"; root.page.chosenMetric = "prompts" },
    function() { check("no bars in the table for prompts, which have no column", root.page.metric === "prompts" && root.page.sortBy === "name" && root.seen("usageBar").length === 0); root.page.chosenMetric = "tokens"
      // Unknown is never shown as zero.
      var was = root.page.page, now = {}; for (var k in was) now[k] = was[k]
      now.rows = [[was.today, "codex", "gpt-unpriced", [5, 5, 5, 0], null, [0, 0, 0, 0]]]; now.activity = [["2026-01-07", "codex", 3, ["zz"]], [was.today, "codex", 1, ["yy"]]]; root.empty = was; root.page.page = now; root.page.choose("2026-01-07", "2026-01-07") },
    function() { check("a day whose tokens are gone has no zero", root.seen("usageFigure").slice(0, 2).every(function(f) { return root.texts(f)[0] === "?" })); root.page.clear(); root.page.view = "trend"; root.page.chosenMetric = "cost" },
    function() { check("nor has a Trend without a known price", !root.texts(root.page.content).some(function(t) { return t.indexOf("Tallest") === 0 }) && root.seen("usageMark").length > 0); root.page.page = root.empty; root.page.view = "days"; root.page.chosenMetric = "tokens" },
    function() { root.page.back() },
    function() { check("back opens the menu", root.menu.opened && !root.page.opened); root.menu.close(); root.menu.open() },
    function() { var n = 0; var row = root.find(root.menu.hero, "usageButton").parent; for (var i = 0; i < row.children.length; i++) if (row.children[i].objectName === "usageButton") n++; check("one button after reopening", n === 1); check("the end", true); Qt.quit() }
  ]
  // CASE=dates is the calendar for choosing any first and last day, by itself.
  readonly property var steps: opening.concat(Quickshell.env("CASE") === "dates" ? dates : views)
  Timer { interval: 900; repeat: true; running: true; onTriggered: if (root.page && root.page.opened && !root.page.page && root.waits > 0) root.waits--; else if (!root.then && root.step < root.steps.length) root.steps[root.step++]() }
}
