import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "Model.js" as Model

// The usage page. Nothing runs until it is opened: it shows the saved history at once and counts again
// (bin/usage-scan) while you look.
Panel {
  id: root
  // `omarchy-shell jimenezcarrero.agents-usage toggle` opens it from a hotkey.
  ipcTarget: "jimenezcarrero.agents-usage"

  property Item anchorItem: null
  // The agents menu, which Esc goes back to.
  property var menu: null

  readonly property string scanner: String(Qt.resolvedUrl("bin/usage-scan")).replace(/^file:\/\//, "")
  property var page: null
  property bool failed: false
  // Without bubblewrap nothing is counted.
  readonly property bool boxless: !!page && page.sandbox === false
  // When the last count that worked ended, since the shell started.
  property string countedAt: ""
  property string agent: ""
  property string model: ""
  property string chosenMetric: "tokens"
  // A filter, not a measure: leaves re-read context out of every token and cost figure, whichever measure is shown.
  property bool excludeReread: false
  property string range: "365"
  // The last of the ranges with a button of its own, to go back to from chosen dates.
  property string preset: "365"
  readonly property bool custom: Model.isCustom(range)
  // The calendar for choosing any first and last day: the day its cursor is on, the first day once that is
  // chosen, and the first of the three months it shows.
  property bool picking: false
  property string pickAt: ""
  property string pickFrom: ""
  property string pickMonth: ""
  readonly property string pickStart: page ? Model.rangeStart(page.today, "365") : ""
  // A count after midnight moves the days that can be chosen.
  readonly property string today: page ? page.today : ""
  onTodayChanged: picking = false
  // A chosen day or month, which replaces the range.
  property string from: ""
  property string to: ""
  property int cursor: -1
  // The days of a year, a row per model, or a bar for each day or week.
  readonly property var views: ["days", "models", "trend"]
  property string view: "days"
  onViewChanged: cursor = -1
  readonly property bool byModel: view === "models"
  // In Models, the table in place of the squares.
  property bool breakdown: false
  readonly property bool tabled: byModel && breakdown && Model.isOn(sections, "table")
  onTabledChanged: cursor = -1
  // The models' figures as parts of their column.
  property bool share: false
  // The column the models are in order of, and which way.
  property string sortBy: "first"
  property bool ascending: false
  // The cursor's square would be another model's after a new order.
  onSortByChanged: cursor = -1
  onAscendingChanged: cursor = -1
  onExcludeRereadChanged: cursor = -1
  onAgentChanged: cursor = -1
  onCellsChanged: if (cursor >= cells.length) cursor = -1
  onRangeChanged: { cursor = -1; if (!Model.isCustom(range)) preset = range }

  // Customise: the page's sections and the table's columns in their order, each as [name, on].
  property var sections: Model.layout("").sections
  property var columns: Model.layout("").columns
  property bool customising: false
  // The page of keys and words, in place of everything else.
  property bool helping: false
  readonly property var helpLines: ({
    move: ["arrows", "enter", "month", "week", "scroll", "ends"],
    filter: ["time", "dates", "agent", "model", "reread"],
    show: ["view", "measure", "breakdown", "share", "sort", "turn"],
    page: ["customise", "reset", "count", "help", "back"],
    words: ["new", "output", "read", "write", "cost", "saved"]
  })
  // The line of its list that the keys are on.
  property string line: ""
  readonly property bool charted: Model.isOn(sections, "chart")
  onChartedChanged: cursor = -1
  readonly property bool timeline: charted && byModel && !tabled
  readonly property bool tableShown: Model.isOn(sections, "table") && !timeline && listed.length > 0
  readonly property var tableColumns: columns.filter(function(one) { return one[1] }).map(function(one) { return one[0] })
  // Those beside the squares: when each was first used isn't there, and the kinds only with room for all of them.
  readonly property var besides: tableColumns.filter(function(what) { return what !== "first" && (what.indexOf("kind") !== 0 || !!content && content.kindsFit) })
  // Whether "Reset filters" has anything to do.
  readonly property bool filtered: agent !== "" || model !== "" || range !== "365" || from !== "" || excludeReread

  // Prompts aren't recorded per model.
  readonly property var measures: model !== "" || byModel ? ["tokens", "cost"] : ["tokens", "cost", "prompts"]
  readonly property string metric: measures.indexOf(chosenMetric) < 0 ? "tokens" : chosenMetric
  // What every figure is counted from.
  readonly property var counted: page && excludeReread ? Model.withoutReread(page) : page
  readonly property var scope: ({ agent: agent, model: model })
  readonly property string firstDay: page ? (from || Model.rangeStart(page.today, range)) : ""
  readonly property string lastDay: page ? (to || Model.rangeEnd(page.today, range)) : ""
  readonly property var grid: counted && byModel ? Model.modelGrid(counted, agent, metric, range, from, to, sortBy, ascending, model) : null
  readonly property var bars: counted && view === "trend" ? Model.trend(counted, scope, metric, range, from, to) : null
  // Trend stacks the agents where it shows all of them, and not one model's part.
  readonly property var stacked: bars && agent === "" && model === "" ? Model.families(bars.cells, page.agents.map(function(a) { return a.id })) : []
  // Shades of one colour: a theme's other colours are too alike in most themes.
  function shade(family) { return Util.alpha(plot, [1, 0.62, 0.38, 0.22][family.slot]) }
  function familyName(family) { return family.id === "other" ? strings.t("trend.other") : agentName(family.id) }
  function agentName(id) { var one = page.agents.filter(function(a) { return a.id === id })[0]; return one ? one.name : id }
  readonly property var cells: grid ? grid.cells : bars ? bars.cells : counted ? Model.calendar(counted, scope, metric) : []
  readonly property int perColumn: grid ? Math.max(1, grid.rows.length) : bars ? 1 : 7
  readonly property var totals: counted ? Model.summary(counted, scope, firstDay, lastDay, metric) : null
  // The table's rows: the models of the chosen days, in the order of the whole range.
  readonly property var listed: {
    if (!totals) return []
    var order = Model.order(counted, agent, range, from, to, sortBy, ascending)
    return totals.models.slice().sort(function(x, y) { return order.indexOf(x.id) - order.indexOf(y.id) })
  }
  // The column with bars: the one sorted by, or the measure's own when that has no figures or, beside the squares, no
  // room. Prompts have no column, so no bars either.
  readonly property string barred: {
    var none = sortBy === "name" || sortBy === "first" || (timeline && besides.indexOf(sortBy) < 0)
    return !none ? sortBy : metric === "prompts" ? "" : metric
  }
  readonly property real euro: page && page.eurPerUsd ? page.eurPerUsd : 0
  readonly property bool localOnly: Model.isLocalOnly({}, scope)

  readonly property Item content: panel.loadedContent
  readonly property color ink: Commons.Color.popups.text
  // Behind the totals, the buttons at the top and a row under the mouse.
  readonly property real tint: 0.07
  readonly property color dim: Util.alpha(ink, Model.quiet(ink, Commons.Color.popups.background, tint))
  // What the data is drawn in: the theme's accent, unless it is too close to the background.
  readonly property color plot: Model.contrast(Commons.Color.accent, Commons.Color.popups.background) < 3 ? ink : Commons.Color.accent
  // Prompts whose tokens are gone: then no tokens is unknown, not zero.
  readonly property var complete: page ? Model.complete(page, scope, firstDay, lastDay, excludeReread) : null
  readonly property string unpriced: {
    var few = Model.few(totals ? totals.unpriced : [])
    return few[1] ? strings.t("more.names").arg(few[0]).arg(few[1]) : few[0]
  }
  // What the totals leave out.
  readonly property string leftOut: {
    if (!complete || !totals) return ""
    var out = []
    if (complete.share !== "") out.push(totals.unpriced.length && complete.share !== "100%" ? strings.t("complete.priceNot").arg(complete.share).arg(unpriced) : strings.t("complete.price").arg(complete.share))
    if (complete.days) {
      var gone = complete.days === 1 ? strings.t("complete.day") : strings.t("complete.days").arg(complete.days)
      out.push(model === "" ? gone : strings.t("complete.whose").arg(agentName(model.split("/")[0])).arg(gone))
    }
    return out.join(" · ")
  }

  function refresh() { if (!scan.running) scan.running = true }
  function after(list, current) { return list[(list.indexOf(current) + 1) % list.length] }
  function back() { if (menu) menu.open(); else close() }
  // Names start A to Z, everything else with the largest or newest.
  function sortOn(what) {
    if (sortBy === what) ascending = !ascending
    else { sortBy = what; ascending = what === "name" }
  }
  function called(what) {
    return strings.t(what === "name" || what === "first" ? "column." + what : what === "tokens" || what === "cost" ? "metric." + what : "kind." + what.slice(4))
  }
  function heading(what) { return called(what) + (sortBy !== what ? "" : ascending ? " ↑" : " ↓") }
  // The longest one is "≈ <$0.0001 saved".
  readonly property real priceWidth: Style.space(110)
  // "Cache write" with its arrow is wider than any figure.
  readonly property real longTitle: Style.space(16)
  // How wide a column is, where a figure of tokens has `figure`.
  function wide(what, figure) { return what === "cost" ? priceWidth : what === "first" ? Style.space(76) : figure + (what === "kind3" ? longTitle : 0) }
  function widths(list, figure) { return Model.sum(list.map(function(what) { return wide(what, figure) })) }
  function toggleModel(id) { model = model === id ? "" : id }
  function clear() { from = ""; to = ""; cursor = -1 }
  function useRange(next) { clear(); picking = false; range = next }
  function togglePicker() {
    if (picking || !page) { picking = false; return }
    customising = false
    pickFrom = ""
    pickMonth = ""
    pickTo(lastDay)
    picking = true
  }
  // Puts the calendar's cursor on a day, and turns its months no more than it takes to show it.
  function pickTo(day) {
    pickAt = day < pickStart ? pickStart : day > page.today ? page.today : day
    var month = pickAt.slice(0, 7) + "-01", oldest = pickStart.slice(0, 7) + "-01"
    if (pickMonth === "" || month > Model.addMonths(pickMonth, 2)) pickMonth = [Model.addMonths(month, -2), oldest].sort()[1]
    else if (month < pickMonth) pickMonth = month
  }
  // Turns it by a month, and the cursor stays in sight.
  function turnMonths(by) {
    var next = Model.addMonths(pickMonth, by), last = Model.monthEnd(Model.addMonths(next, 2))
    if (Model.monthEnd(next) < pickStart || last.slice(0, 7) > page.today.slice(0, 7)) return
    pickMonth = next
    pickTo(pickAt < next ? next : pickAt > last ? last : pickAt)
  }
  // The first day, and then the last one, in either order.
  function pickDay() {
    if (pickFrom === "") { pickFrom = pickAt; return }
    useRange([pickFrom, pickAt].sort().join("/"))
  }
  function reset() { picking = false; agent = ""; model = ""; range = "365"; clear(); excludeReread = false }
  function arrange(next) {
    // A column that is turned off can't stay the one sorted by.
    if (Model.isOn(columns, sortBy) && !Model.isOn(next.columns, sortBy)) { sortBy = "first"; ascending = false }
    sections = next.sections
    columns = next.columns
  }
  function customise(next) {
    arrange(next)
    choice.setText(JSON.stringify({ version: 1, sections: sections, columns: columns }))
  }
  // Moves a line of the list up (-1) or down (1), or turns it on or off (0).
  function change(what, by) {
    if (what === "defaults") { if (!by) customise(Model.layout("")); return }
    if (what === "daily") { if (!by) menu.setDaily(!menu.daily); return }
    // Also after a click, so the keys go on from there.
    line = what
    var next = { sections: sections, columns: columns }, kind = Model.placeOf(sections, what) < 0 ? "columns" : "sections"
    next[kind] = by ? Model.moved(next[kind], what, by) : Model.toggled(next[kind], what)
    customise(next)
  }
  function toggleList() { picking = false; line = ""; customising = !customising }
  function nextLine(dy) {
    var all = sections.concat(columns).map(function(one) { return one[0] }).concat(["daily", "defaults"])
    var next = all[line === "" ? 0 : Math.max(0, Math.min(all.length - 1, all.indexOf(line) + dy))]
    // Chosen anew even at the ends, which scrolls it back into view.
    line = ""
    line = next
  }
  // Never past today, which is where the squares and bars end.
  function choose(start, end) { if (end > page.today) end = page.today; if (from === start && to === end) clear(); else { from = start; to = end } }
  // The month or week around the cursor, for the keys: around its last day where a column has more of them.
  function chooseAround(month) {
    var cell = cells[cursor]
    if (!cell) return
    var last = cell.to, span = Model.around(last, month), id = grid ? grid.rows[cell.row].id : ""
    choose(span.from, span.to)
    cursor = cells.findIndex(function(one) { return one.day <= last && one.to >= last && (!grid || grid.rows[one.row].id === id) })
  }
  // A cell of the grid: its days, and in a model's row that model too. Again to undo.
  function pick(index) {
    var cell = cells[index]
    if (!cell || cell.state === "idle" || cell.state === "none") return
    var id = grid ? grid.rows[cell.row].id : model
    var same = from === cell.day && to === cell.to && model === id
    if (grid) model = same ? "" : id
    if (same) { clear(); return }
    // The columns can move with the choice, or cover other days: the cursor stays on what it chose.
    var active = cursor >= 0
    from = cell.day; to = cell.to
    if (active) cursor = cells.findIndex(function(one) { return one.day <= cell.day && one.to >= cell.day && (!grid || grid.rows[one.row].id === id) })
  }
  function shown(value) { return metric === "cost" ? "≈ " + Model.money(value, euro) : metric === "prompts" ? Model.count(value) : Model.tokens(value) }
  // A model's figure as text, or as its share of the column. Without a model, as on days it wasn't used, a dash.
  function said(m, what) {
    if (!m) return "–"
    if (what === "first") return shortDay(m.since)
    if (what === "cost" && m.cost === null) return strings.t("model.unknown")
    var part = share ? Model.shareOf(totals.models, m, what) : null
    if (share && part === null) return "–"
    if (what !== "cost") return share ? Model.percent(part, 1) : Model.figure(m, what) ? Model.tokens(Model.figure(m, what)) : "–"
    var amount = share ? Model.percent(part, 1) : "≈ " + Model.money(m.cost, euro)
    return m.local ? strings.t("model.saved").arg(amount) : m.extra >= 0.005 ? "* " + amount : amount
  }
  function shortDay(iso) { return new Date(iso + "T12:00:00").toLocaleDateString(Qt.locale(Commons.I18n.formatLocale), "d MMM") }
  function fullDay(iso) { return new Date(iso + "T12:00:00").toLocaleDateString(Qt.locale(Commons.I18n.formatLocale), "d MMM yyyy") }
  function period(day, to) { return day === to ? longDay(day) : longDay(day) + " – " + longDay(to) }
  function longDay(iso) { return new Date(iso + "T12:00:00").toLocaleDateString(Qt.locale(Commons.I18n.formatLocale), "ddd d MMM yyyy") }
  function take(text) {
    try {
      var next = JSON.parse(text)
      if (next.version === 1) { page = next; return true }
    } catch (e) { }
    return false
  }

  onOpenedChanged: {
    helping = false
    picking = false
    if (!opened) return
    // Again each time: the page of another screen can have changed it.
    choice.reload()
    arrange(Model.layout(choice.text()))
    if (!page && !saved.running) saved.running = true
    refresh()
  }

  Process {
    id: saved
    command: [root.scanner, "--saved"]
    stdout: StdioCollector { onStreamFinished: if (!root.page) root.take(text) }
  }
  Process {
    id: scan
    command: [root.scanner]
    stdout: StdioCollector { onStreamFinished: {
        root.failed = !root.take(text)
        if (!root.failed && !root.boxless) root.countedAt = new Date().toLocaleTimeString(Qt.locale(Commons.I18n.formatLocale), Locale.ShortFormat)
      }
    }
  }

  // What Customise saves. Read and written at once, so nothing is shown first in another order, or lost.
  FileView {
    id: choice
    path: (Quickshell.env("USAGE_STATE") || Quickshell.env("HOME") + "/.local/state/agents-usage") + "/view.json"
    preload: false
    blockAllReads: true
    blockWrites: true
    atomicWrites: true
    printErrors: false
  }

  Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  component Label: Text {
    textFormat: Text.PlainText
    color: root.ink
    font.family: Style.font.family
    font.pixelSize: Style.font.bodySmall
  }

  // How a figure compares with the largest of its column. It is drawn behind the figure's text, whose child it is.
  component Bar: Rectangle {
    property var one: null
    property string what: ""
    objectName: "usageBar"
    z: -1
    x: Style.space(8)
    width: one && root.totals ? (parent.width - x) * Model.barOf(root.totals.models, one, what) : 0
    height: parent.height
    radius: Style.space(2)
    color: Util.alpha(root.plot, 0.24)
    visible: what === root.barred && width > 0
  }

  // Whose model it is: Omarchy's own mark for the agent, in the colour of the text. Without one the place stays empty.
  component AgentMark: Item {
    id: mark
    property string agent: ""
    property color color: root.dim
    readonly property string folder: "file://" + (Quickshell.env("OMARCHY_PATH") || "/usr/share/omarchy") + "/shell/plugins/agents/assets/"
    objectName: "usageAgent"
    width: Style.space(12)
    height: width
    Image {
      id: markImage
      anchors.fill: parent
      visible: false
      layer.enabled: true
      source: mark.folder + mark.agent + ".svg"
      sourceSize { width: mark.width * 2; height: mark.height * 2 }
      fillMode: Image.PreserveAspectFit
    }
    // The colour through the mark's shape, as the bar's tray does it: tinting would keep a dark mark dark.
    Rectangle {
      anchors.fill: parent
      visible: markImage.status === Image.Ready
      color: mark.color
      layer.enabled: true
      layer.effect: MultiEffect { maskEnabled: true; maskSource: markImage; maskThresholdMin: 0.5; maskSpreadAtMin: 1 }
    }
  }

  // Values or shares, with the figures they change.
  component Shares: Row {
    spacing: Style.space(4)
    Repeater {
      model: [false, true]
      Button {
        required property bool modelData
        text: strings.t(modelData ? "show.share" : "show.values")
        fontSize: Style.font.bodySmall
        selected: root.share === modelData
        onClicked: root.share = modelData
      }
    }
  }

  // One of the page's own buttons, at its top.
  component Act: Button {
    width: Style.space(34)
    height: width
    background: Util.alpha(root.ink, root.tint)
    iconSize: Style.font.title
    fontSize: Style.font.title
    horizontalPadding: 0
    verticalPadding: 0
  }

  // One figure of a model, in the table or beside its squares.
  component Figure: Label {
    id: number
    property var one: null
    property string row: ""
    property string what: ""
    readonly property bool some: !!one && (what === "cost" || Model.figure(one, what) > 0)
    objectName: what === "first" ? "" : "usageNumber"
    horizontalAlignment: Text.AlignRight
    text: root.said(one, what)
    Bar { one: number.one; what: number.what }
    // Why a model cost, or saved, that much: whose price it is, or what long requests added.
    Loader {
      anchors.fill: parent
      active: number.what === "cost"
      sourceComponent: Item {
        readonly property var one: number.one
        readonly property string why: !one ? "" : one.as !== "" ? strings.t(one.exact ? "model.as" : "model.asBase").arg(one.as)
          : one.extra >= 0.005 ? strings.t("model.long").arg("≈ " + Model.money(one.extra, root.euro)) : ""
        HoverHandler { id: over }
        PanelToolTip { visible: over.hovered && parent.why !== ""; text: parent.why }
      }
    }
  }

  // Trend's mark for a column without a bar: a faint line for prompts only, a short bright one for use outside this measure.
  component Mark: Rectangle {
    property real room: 0
    objectName: "usageMark"
    width: state === "other" ? Math.max(4, Math.round(room / 3)) : room
    height: 2
    color: Util.alpha(root.ink, state === "other" ? 1 : 0.45)
  }

  // A column's title, which sorts by it.
  component Title: Label {
    id: title
    property string what: ""
    signal clicked()
    objectName: "usageColumn"
    text: root.heading(what)
    color: root.sortBy === what || titleMouse.containsMouse ? root.ink : root.dim
    font.pixelSize: Style.font.caption
    onClicked: root.sortOn(what)
    MouseArea {
      id: titleMouse
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onClicked: title.clicked()
    }
  }

  // A titled list in Help: what to press, or a word, and what it means.
  component HelpGroup: Column {
    id: group
    property string what: ""
    property real first: 0
    width: parent.width
    spacing: Style.space(5)
    Label { text: strings.t("help." + group.what); font.bold: true; bottomPadding: Style.space(2) }
    Repeater {
      model: root.helpLines[group.what]
      Item {
        id: helpLine
        required property string modelData
        objectName: "usageHelpLine"
        width: group.width
        height: Math.max(term.height, meaning.height)
        Label { id: term; width: group.first; text: strings.t("help." + helpLine.modelData + ".key") }
        Label { id: meaning; x: group.first; width: parent.width - x; wrapMode: Text.WordWrap; color: root.dim; text: strings.t("help." + helpLine.modelData) }
      }
    }
  }

  // A line under the page about its figures.
  component Note: Label {
    width: parent.width
    wrapMode: Text.WordWrap
    color: root.dim
    font.pixelSize: Style.font.caption
  }

  // A part of the page that Customise can move or turn off.
  component Section: Column {
    property string what: ""
    objectName: "usageSection"
    visible: Model.isOn(root.sections, what)
    width: parent.width
  }

  KeyboardPanel {
    id: panel
    anchorItem: root.anchorItem
    owner: root
    bar: root.bar
    open: root.opened
    focusTarget: panel.loadedContent
    contentWidth: panel.fittedContentWidth(Style.space(800))
    contentHeight: panel.fittedContentHeight(panel.loadedContentHeight, Style.space(860))

    content: PanelKeyCatcher {
      id: keys
      anchors.fill: parent
      implicitHeight: flick.contentHeight
      // The page is in English: turned round, its rows would lie over each other.
      LayoutMirroring.enabled: false
      LayoutMirroring.childrenInherit: true
      // For the page's own properties, which can't see into the panel.
      readonly property bool kindsFit: calendar.kindsFit

      function scrollTo(y) { flick.contentY = Math.max(0, Math.min(flick.contentHeight - flick.height, y)) }
      // Scrolls no more than it takes to see all of an item.
      function reveal(item) {
        var y = item.mapToItem(column, 0, 0).y
        if (y < flick.contentY) scrollTo(y)
        else if (y + item.height > flick.contentY + flick.height) scrollTo(y + item.height - flick.height)
      }
      function showList() {
        // Its place is only known once everything is laid out.
        list.forceLayout()
        column.forceLayout()
        scrollTo(list.y)
      }
      // Help starts at its top, and the page comes back where it was.
      property real leftAt: -1
      function comeBack() {
        list.forceLayout()
        column.forceLayout()
        var y = leftAt
        leftAt = -1
        if (y >= 0) scrollTo(y)
      }
      Connections {
        target: root
        function onPickingChanged() { if (root.picking) flick.contentY = 0 }
        function onHelpingChanged() {
          if (root.helping) { keys.leftAt = flick.contentY; flick.contentY = 0 }
          else Qt.callLater(keys.comeBack)
        }
      }
      onMoveRequested: function(dx, dy) {
        if (root.helping) { scrollTo(flick.contentY + dy * Style.space(60)); return }
        if (root.picking) { root.pickTo(Model.addDays(root.pickAt, dx + dy * 7)); return }
        if (root.customising) {
          if (dy) root.nextLine(dy)
          else if (root.line !== "") root.change(root.line, dx)
          return
        }
        // No squares to move over, or none above and below: the page itself moves.
        if (!root.charted || root.tabled || (root.bars && dy)) { scrollTo(flick.contentY + dy * Style.space(60)); return }
        if (!root.cells.length) return
        var row = root.cursor % root.perColumn + dy
        // Past the first or last model the page itself moves on.
        if (root.grid && root.cursor >= 0 && (row < 0 || row >= root.perColumn)) { scrollTo(flick.contentY + dy * Style.space(60)); return }
        var next = root.cursor < 0 ? root.cells.length - (root.grid ? root.perColumn : 1) : root.cursor + dx * root.perColumn + dy
        if (next < 0 || next >= root.cells.length) return
        root.cursor = next
        var top = calendar.mapToItem(column, 0, 0).y, y = top + calendar.labelRow + (root.cursor % root.perColumn) * calendar.rowStep
        // Bars down to the line under them, which says what the cursor is on.
        var end = root.bars ? top + caption.y - calendar.y + caption.height : y + Style.space(44)
        if (y < flick.contentY + calendar.labelRow) scrollTo(y - calendar.labelRow)
        else if (end > flick.contentY + flick.height) scrollTo(end - flick.height)
      }
      Keys.onPressed: function(event) {
        if (root.picking && !root.helping) {
          var day = { [Qt.Key_PageDown]: Model.addMonths(root.pickAt, 1), [Qt.Key_PageUp]: Model.addMonths(root.pickAt, -1), [Qt.Key_Home]: root.pickAt.slice(0, 7) + "-01", [Qt.Key_End]: Model.monthEnd(root.pickAt) }[event.key]
          if (day !== undefined) { root.pickTo(day); event.accepted = true }
          return
        }
        var page = { [Qt.Key_PageDown]: flick.contentY + flick.height * 0.8, [Qt.Key_PageUp]: flick.contentY - flick.height * 0.8, [Qt.Key_Home]: 0, [Qt.Key_End]: flick.contentHeight }[event.key]
        if (page !== undefined) { scrollTo(page); event.accepted = true }
        // The key catcher takes X for delete, which this page doesn't have.
        else if (event.text === "x") keys.textKey("x", event.modifiers)
      }
      onActivateRequested: function(modifiers) { if (root.helping) return; else if (root.picking) root.pickDay(); else if (root.customising) { if (root.line !== "") root.change(root.line, 0) } else if (root.cursor >= 0) { if (modifiers & Qt.ShiftModifier) root.chooseAround(true); else root.pick(root.cursor) } }
      onCloseRequested: if (root.helping) root.helping = false; else if (root.picking) root.picking = false; else if (root.customising) root.toggleList(); else if (root.from !== "" || root.cursor >= 0) root.clear(); else if (root.custom) root.useRange(root.preset); else if (root.model !== "") root.model = ""; else root.back()
      onTabRequested: function(direction) { if (root.menu && !root.helping && !root.picking) root.menu.switchPanel(direction) }
      onTextKey: function(text, modifiers) {
        if (text === "?") root.helping = !root.helping
        else if (root.helping) return
        else if (text === "d") root.togglePicker()
        // The other keys change what is behind the calendar.
        else if (root.picking) return
        else if (text === "r") root.refresh()
        else if (text === "v") root.chosenMetric = root.after(root.measures, root.metric)
        else if (text === "x") root.excludeReread = !root.excludeReread
        else if (text === "g") root.view = root.after(root.views, root.view)
        else if (text === "b" && root.byModel && Model.isOn(root.sections, "table")) root.breakdown = !root.breakdown
        else if (text === "p") root.share = !root.share
        // Shift is read from the modifiers: not every keyboard sends a capital with it.
        else if (text.toLowerCase() === "s" && modifiers & Qt.ShiftModifier) root.ascending = !root.ascending
        else if (text === "s") {
          var next = root.after(root.tableShown ? ["name"].concat(root.tableColumns) : root.timeline && root.cells.length ? root.besides : [], root.sortBy)
          // The only title there is stays as it is.
          if (next && next !== root.sortBy) root.sortOn(next)
        }
        else if (text === "t") { root.useRange(root.after(["today", "7", "30", "90", "365"], root.range)) }
        else if (text === "w") root.chooseAround(false)
        else if (text === "c") root.toggleList()
        else if (text === "0") root.reset()
        else if (text === "a" && root.page) { root.model = ""; root.agent = root.after([""].concat(root.page.agents.map(function(a) { return a.id })), root.agent) }
        else if (text === "m" && root.totals) root.model = root.after([""].concat(root.totals.models.map(function(m) { return m.id })), root.model)
      }

      Flickable {
        id: flick
        anchors.fill: parent
        contentWidth: width
        // Its place is kept before the help makes it shorter.
        contentHeight: keys.leftAt >= 0 ? help.implicitHeight : column.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        interactive: contentHeight > height
        WheelScroll { flickable: flick }

        Column {
          id: column
          visible: !root.helping
          width: flick.width
          spacing: Style.space(12)

          // ---- Title, the days shown and the model chosen, and when
          Item {
            width: parent.width
            height: Math.max(heading.height, ranges.height)
            Row {
              id: heading
              anchors.verticalCenter: parent.verticalCenter
              spacing: Style.space(14)
              Row {
                anchors.verticalCenter: parent.verticalCenter
                height: Style.space(24)
                leftPadding: 1
                spacing: Style.space(3)
                Repeater {
                  model: [9, 17, 13, 23]
                  Rectangle { required property int modelData; anchors.bottom: parent.bottom; width: Style.space(4); height: Style.space(modelData); color: root.plot }
                }
              }
              Column {
                Row {
                  spacing: Style.space(10)
                  Label { id: pageTitle; text: strings.t("title"); font.pixelSize: Style.font.title; font.bold: true }
                  // What is chosen, with its own way out, as with the days under it.
                  Label {
                    objectName: "usageChosenModel"
                    visible: root.model !== ""
                    anchors.baseline: pageTitle.baseline
                    width: Math.min(implicitWidth, column.width - ranges.width - Style.space(66) - pageTitle.width)
                    elide: Text.ElideMiddle
                    text: root.model.slice(root.model.indexOf("/") + 1) + " ×"
                    color: modelMouse.containsMouse ? root.ink : root.dim
                    MouseArea { id: modelMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.model = "" }
                  }
                }
                Label {
                  objectName: "usageDates"
                  visible: !!root.page
                  text: (root.firstDay === root.lastDay ? root.fullDay(root.firstDay) : root.fullDay(root.firstDay) + " – " + root.fullDay(root.lastDay)) + (root.from === "" && !root.custom ? "" : " ×")
                  color: (root.from !== "" || root.custom) && !daysMouse.containsMouse ? root.ink : root.dim
                  font.pixelSize: Style.font.caption
                  font.bold: true
                  font.capitalization: Font.AllUppercase
                  font.letterSpacing: Style.space(1)
                  MouseArea { id: daysMouse; anchors.fill: parent; enabled: root.from !== "" || root.custom; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: if (root.from !== "") root.clear(); else root.useRange(root.preset) }
                }
              }
            }
            Row {
              id: ranges
              anchors { right: parent.right; verticalCenter: parent.verticalCenter }
              spacing: Style.space(4)
              Repeater {
                model: ["today", "7", "30", "90", "365"]
                Button {
                  required property string modelData
                  anchors.verticalCenter: parent.verticalCenter
                  text: strings.t("range." + modelData)
                  fontSize: Style.font.bodySmall
                  selected: root.from === "" && root.range === modelData
                  onClicked: root.useRange(modelData)
                }
              }
              Button {
                objectName: "usagePick"
                anchors.verticalCenter: parent.verticalCenter
                iconText: "󰃭"
                iconSize: Style.font.body
                selected: root.picking || (root.from === "" && root.custom)
                tooltipText: strings.t("pick")
                onClicked: root.togglePicker()
              }
              Item { width: Style.space(2); height: 1 }
              Act {
                objectName: "usageCount"
                iconText: "󰑐"
                iconSpinning: scan.running
                foreground: root.failed || root.boxless ? Commons.Color.urgent : root.ink
                tooltipText: scan.running ? strings.t("counting") : root.boxless ? strings.t("noSandbox") : root.failed ? strings.t(root.page ? "failed" : "broken") : root.countedAt === "" ? strings.t("count") : strings.t("counted").arg(root.countedAt)
                onClicked: root.refresh()
              }
              Act { objectName: "usageCustomise"; iconText: "󰘮"; selected: root.customising; tooltipText: strings.t("customise"); onClicked: root.toggleList() }
              Act { objectName: "usageHelp"; text: "?"; tooltipText: strings.t("help"); onClicked: root.helping = true }
            }
          }

          // ---- Any first and last day: three months, a click or Enter on each of the two
          Column {
            id: picker
            objectName: "usagePicker"
            visible: root.picking
            width: parent.width
            spacing: Style.space(8)
            readonly property real cell: Math.floor((width - 2 * Style.space(24)) / 21)
            readonly property real between: (width - 21 * cell) / 2
            // The days from the first to the cursor. Without a first the ones shown now, unless that is the whole year.
            readonly property var chosen: root.pickFrom !== "" ? [root.pickFrom, root.pickAt].sort() : root.firstDay === root.pickStart && root.lastDay === root.today ? ["", ""] : [root.firstDay, root.lastDay]
            Item {
              width: parent.width
              height: Style.space(24)
              Repeater {
                model: root.picking ? [0, 1, 2] : []
                Label {
                  required property int modelData
                  readonly property string month: Model.addMonths(root.pickMonth, modelData)
                  x: modelData * (picker.cell * 7 + picker.between)
                  width: picker.cell * 7
                  anchors.verticalCenter: parent.verticalCenter
                  horizontalAlignment: Text.AlignHCenter
                  text: new Date(month + "T12:00:00").toLocaleDateString(Qt.locale(Commons.I18n.formatLocale), "MMMM yyyy")
                  font.bold: true
                }
              }
              Act { objectName: "usageEarlier"; height: parent.height; text: "‹"; tooltipText: strings.t("pick.earlier"); onClicked: root.turnMonths(-1) }
              Act { objectName: "usageLater"; anchors.right: parent.right; height: parent.height; text: "›"; tooltipText: strings.t("pick.later"); onClicked: root.turnMonths(1) }
            }
            Row {
              spacing: picker.between
              Repeater {
                model: root.picking ? [0, 1, 2] : []
                Grid {
                  id: month
                  required property int modelData
                  columns: 7
                  Repeater {
                    model: 7
                    Label {
                      required property int index
                      width: picker.cell
                      height: Style.space(20)
                      horizontalAlignment: Text.AlignHCenter
                      text: Qt.locale(Commons.I18n.formatLocale).dayName((index + 1) % 7, Locale.ShortFormat)
                      color: root.dim
                      font.pixelSize: Style.font.caption
                    }
                  }
                  Repeater {
                    model: Model.monthDays(Model.addMonths(root.pickMonth, month.modelData))
                    Item {
                      id: square
                      objectName: "usagePickDay"
                      required property string modelData
                      readonly property string day: modelData
                      readonly property bool open: day !== "" && day >= root.pickStart && day <= root.page.today
                      readonly property bool inside: open && day >= picker.chosen[0] && day <= picker.chosen[1]
                      readonly property bool edge: open && (root.pickFrom === "" ? day === picker.chosen[0] || day === picker.chosen[1] : day === root.pickFrom)
                      width: picker.cell
                      height: Style.space(26)
                      Rectangle { anchors { fill: parent; topMargin: 1; bottomMargin: 1 }
                        visible: square.inside; color: Util.alpha(root.plot, 0.22) }
                      Rectangle { anchors { fill: parent; margins: 1 }
                        visible: square.edge; color: root.plot; radius: Style.cornerRadius }
                      Rectangle { anchors { fill: parent; margins: 1 }
                        visible: square.open && square.day === root.pickAt; color: "transparent"; border.width: 2; border.color: root.ink; radius: Style.cornerRadius }
                      Label {
                        anchors.centerIn: parent
                        text: square.day === "" ? "" : Number(square.day.slice(8))
                        color: square.edge ? Commons.Color.popups.background : square.open ? root.ink : root.dim
                        opacity: square.open ? 1 : 0.4
                      }
                      MouseArea {
                        anchors.fill: parent
                        enabled: square.open
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        // Moved, not only under the mouse: turning the months leaves the cursor to the keys.
                        onPositionChanged: root.pickTo(square.day)
                        onClicked: { root.pickTo(square.day); root.pickDay() }
                      }
                    }
                  }
                }
              }
            }
            Label {
              objectName: "usagePickNote"
              color: root.dim
              text: {
                if (!root.picking) return ""
                if (root.pickFrom === "") return strings.t("pick.first").arg(root.longDay(root.pickAt))
                var days = picker.chosen, n = Model.daysIn(days[0], days[1])
                return strings.t("pick.last").arg(root.period(days[0], days[1])).arg(n === 1 ? strings.t("pick.day") : strings.t("pick.days").arg(n))
              }
            }
            Rectangle { width: parent.width; height: 1; color: Util.alpha(root.ink, 0.12) }
          }

          // ---- Whose, and the filter that changes every figure
          Item {
            width: parent.width
            height: agents.implicitHeight
            Row {
              id: agents
              spacing: Style.space(4)
              Repeater {
                model: [{ id: "", name: strings.t("all") }].concat(root.page ? root.page.agents : [])
                Button {
                  required property var modelData
                  text: modelData.name
                  fontSize: Style.font.bodySmall
                  selected: root.agent === modelData.id
                  onClicked: { root.model = ""; root.agent = modelData.id }
                }
              }
            }
            Row {
              anchors.right: parent.right
              spacing: Style.space(4)
              Button {
                objectName: "usageReset"
                visible: root.filtered
                text: strings.t("reset")
                fontSize: Style.font.bodySmall
                onClicked: root.reset()
              }
              Button {
                objectName: "usageExclude"
                iconText: root.excludeReread ? "󰄲" : "󰄱"
                iconSize: Style.font.body
                text: strings.t("metric.new")
                fontSize: Style.font.bodySmall
                selected: root.excludeReread
                onClicked: root.excludeReread = !root.excludeReread
              }
            }
          }

          Label {
            visible: !root.page || !root.page.activity.length
            text: strings.t(root.page ? "empty" : root.failed ? "broken" : "loading")
            color: root.dim
          }

          // ---- The parts that Customise orders and turns off, each below those before it
          Item {
            id: sections
            width: parent.width
            height: Math.max(0, places.end - column.spacing)
            readonly property var places: {
              var out = { end: 0 }, items = { figures: figures, kinds: kinds, chart: chart, table: models }
              root.sections.forEach(function(one) {
                out[one[0]] = out.end
                // One with nothing to show leaves no gap.
                if (one[1] && items[one[0]].height > 0) out.end += items[one[0]].height + column.spacing
              })
              return out
            }

            // ---- Totals: always the same seven, "–" where one doesn't apply
            Section {
              id: figures
              what: "figures"
              y: sections.places.figures
              spacing: Style.space(5)
              readonly property string changed: {
                var change = root.page && root.from === "" ? Model.change(root.counted, root.scope, root.range, root.metric) : null
                if (change === null) return ""
                var size = change >= 1 ? "×" + (change + 1).toFixed(change < 9 ? 1 : 0) : (change < 0 ? "−" : "+") + Math.round(Math.abs(change) * 100) + "%"
                // With only local models the money compared is what they saved.
                return strings.t("tile.change").arg(strings.t("tile." + (root.metric === "cost" && root.localOnly ? "saved" : root.metric))).arg(size).arg(Model.daysIn(root.firstDay, root.lastDay))
              }
              Row {
                id: tiles
                visible: !!root.totals
                width: parent.width
                spacing: Style.space(6)
                Repeater {
                  model: {
                    var t = root.totals
                    if (!t) return []
                    function money(known, usd) { return known ? "≈ " + Model.money(usd, root.euro) : "?" }
                    var all = Model.sum(t.tokens), gone = !all && !!root.complete && root.complete.days > 0
                    return [["tokens", gone ? "?" : Model.tokens(all)],
                      ["cost", t.cloud ? money(t.priced, Model.sum(t.cost)) : gone && !root.localOnly ? "?" : "–"],
                      ["saved", t.local ? money(t.savedPriced, t.saved) : "–"],
                      // Neither is recorded per model.
                      ["prompts", root.model === "" ? Model.count(t.prompts) : "–"],
                      ["sessions", root.model === "" ? Model.count(t.sessions) : "–"],
                      ["days", String(t.activeDays)],
                      ["streak", String(t.streak)]]
                  }
                  Rectangle {
                    id: figure
                    objectName: "usageFigure"
                    required property var modelData
                    readonly property string what: modelData[0]
                    width: (tiles.width - 6 * tiles.spacing) / 7
                    height: inside.implicitHeight + Style.space(16)
                    radius: Style.cornerRadius
                    color: Util.alpha(root.ink, root.tint)
                    Column {
                      id: inside
                      anchors { left: parent.left; right: parent.right; margins: Style.space(8); verticalCenter: parent.verticalCenter }
                      Label { text: figure.modelData[1]; font.pixelSize: Style.font.title; font.bold: figure.what === "tokens" || figure.what === "cost" }
                      Label { text: strings.t("tile." + figure.what); color: root.dim; font.pixelSize: Style.font.caption }
                    }
                  }
                }
              }
              Note { visible: text !== ""; text: figures.changed }
              Note { objectName: "usageComplete"; visible: text !== ""; text: root.leftOut }
            }

            // ---- Kinds
            Section {
              id: kinds
              what: "kinds"
              y: sections.places.kinds
              readonly property bool some: !!root.totals && Model.sum(root.totals.tokens) > 0
              spacing: Style.space(5)
              // Money spent and money saved are never one bar: savings show only where nothing was spent.
              readonly property string money: !root.totals ? "" : Model.sum(root.totals.cost) > 0 ? "cost" : Model.sum(root.totals.savedKinds) > 0 ? "savedKinds" : ""
              // Used, but only by models without a price: that isn't free.
              function unknown(kind) { return !root.totals[money][kind] && root.totals.unknown[money][kind] > 0 }
              Repeater {
                model: kinds.some ? (kinds.money ? ["tokens", kinds.money] : ["tokens"]) : []
                Row {
                  id: kindRow
                  required property string modelData
                  readonly property var values: root.totals ? root.totals[modelData] : [0, 0, 0, 0]
                  readonly property real whole: Model.sum(values)
                  width: kinds.width
                  spacing: 0
                  Label { width: Style.space(60); text: strings.t("kinds." + kindRow.modelData); color: root.dim }
                  Repeater {
                    model: 4
                    Item {
                      required property int modelData
                      width: kindRow.whole > 0 ? (kindRow.width - Style.space(60)) * kindRow.values[modelData] / kindRow.whole : 0
                      height: Style.space(14)
                      KindFill { anchors { fill: parent; rightMargin: parent.width > Style.space(6) ? 2 : 0 } kind: parent.modelData; ink: root.plot }
                    }
                  }
                }
              }
              Row {
                visible: kinds.some
                width: parent.width
                Repeater {
                  model: 4
                  Row {
                    id: legend
                    required property int modelData
                    width: kinds.width / 4
                    spacing: Style.space(6)
                    KindFill { width: Style.space(14); height: width; y: Style.space(1); kind: legend.modelData; ink: root.plot }
                    Column {
                      Row {
                        spacing: Style.space(10)
                        Label { text: strings.t("kind." + legend.modelData); font.pixelSize: Style.font.caption }
                        Label {
                          visible: kinds.money !== "" && !(root.excludeReread && legend.modelData === 2)
                          text: !visible ? "" : kinds.unknown(legend.modelData) ? "?" : "≈ " + Model.money(root.totals[kinds.money][legend.modelData], root.euro)
                          color: root.dim
                          font.pixelSize: Style.font.caption
                        }
                      }
                      Label {
                        font.pixelSize: Style.font.caption
                        color: root.dim
                        text: {
                          var t = root.totals
                          if (!t) return ""
                          if (root.excludeReread && legend.modelData === 2) return "–"
                          var share = Model.percent(t.tokens[legend.modelData], Model.sum(t.tokens))
                          if (!kinds.money) return strings.t("kind.shareTokens").arg(share)
                          return strings.t(kinds.money === "cost" ? "kind.share" : "kind.shareSaved").arg(share).arg(kinds.unknown(legend.modelData) ? "?" : Model.percent(t[kinds.money][legend.modelData], Model.sum(t[kinds.money])))
                        }
                      }
                    }
                  }
                }
              }
            }

            // ---- The chart. What it shows; stays when it is empty, to get back
            Section {
              id: chart
              what: "chart"
              y: sections.places.chart
              spacing: column.spacing
              Item {
                objectName: "usageControls"
                visible: !!root.page && root.page.activity.length > 0
                width: parent.width
                height: metrics.implicitHeight
                Row {
                  id: metrics
                  spacing: Style.space(4)
                  Repeater {
                    model: root.views
                    Button {
                      required property string modelData
                      text: strings.t("view." + modelData)
                      fontSize: Style.font.bodySmall
                      selected: root.view === modelData
                      onClicked: root.view = modelData
                    }
                  }
                  Item { id: breakdowns; visible: root.byModel && Model.isOn(root.sections, "table"); width: Style.space(12); height: 1 }
                  Repeater {
                    model: breakdowns.visible ? [false, true] : []
                    Button {
                      required property bool modelData
                      text: strings.t(modelData ? "view.breakdown" : "view.timeline")
                      fontSize: Style.font.bodySmall
                      selected: root.breakdown === modelData
                      onClicked: root.breakdown = modelData
                    }
                  }
                }
                Row {
                  anchors.right: parent.right
                  spacing: Style.space(4)
                  // Beside the squares are figures too.
                  Shares { visible: root.timeline }
                  Item { visible: root.timeline; width: Style.space(8); height: 1 }
                  Repeater {
                    model: root.measures
                    Button {
                      required property string modelData
                      text: strings.t("metric." + modelData)
                      fontSize: Style.font.bodySmall
                      selected: root.metric === modelData
                      onClicked: root.chosenMetric = modelData
                    }
                  }
                }
              }

              // ---- The grid: a year of days, a row per model with its figures, or bars
              Item {
                id: calendar
                objectName: "usageGrid"
                visible: root.cells.length > 0 && !root.tabled
                width: parent.width
                readonly property int columns: Math.ceil(root.cells.length / root.perColumn)
                readonly property real names: root.grid ? Style.space(156) : weekly ? Style.space(26) : 0
                // Days, which have a bar for each week above them.
                readonly property bool weekly: !root.grid && !root.bars
                readonly property var weeks: weekly ? Model.weeks(root.cells) : []
                readonly property real busiestWeek: Math.max.apply(null, [0].concat(weeks.map(function(one) { return one.value })))
                // The one under the mouse.
                property int week: -1
                onWeeklyChanged: week = -1
                readonly property real figure: Style.space(kindsFit ? 69 : 60)
                // Room for all the columns that are on, the kinds too.
                readonly property bool kindsFit: !!root.grid && width - names - columns * Style.space(16) >= root.widths(root.tableColumns.filter(function(what) { return what !== "first" }), Style.space(69))
                readonly property real numbers: root.grid ? root.widths(root.besides, figure) : 0
                readonly property var byId: {
                  var out = ({})
                  if (root.totals) root.totals.models.forEach(function(m) { out[m.id] = m })
                  return out
                }
                // Always squares: as wide as the columns allow, up to the height of a name. Bars can be wider.
                readonly property real step: root.bars ? Math.min(Style.space(40), Math.floor(width / columns))
                  : Math.min(Style.space(16), Math.floor((width - names - numbers) / Math.max(columns, 53 * !root.grid)))
                readonly property real side: step - Style.space(2)
                readonly property real rowStep: root.bars ? Style.space(112) : root.grid ? Math.max(step, Style.space(14)) : step
                // What the highest bar stands for.
                readonly property real tallest: root.bars ? Math.max.apply(null, root.bars.cells.map(function(cell) { return cell.value })) : 0
                function chosen(cell) { return cell.to >= root.firstDay && cell.day <= root.lastDay }
                readonly property real labelRow: Style.space(weekly ? 60 : 16)
                height: labelRow + rowStep * root.perColumn

                // Months, or dates where the columns are days; each chooses what it names.
                Repeater {
                  model: {
                    var out = [], cells = root.cells, spans = root.grid || root.bars, days = spans && !spans.weekly
                    var every = Math.max(1, Math.ceil(Style.space(52) / calendar.step)), last = "", room = Style.space(28)
                    // The last day label is the last one with room for its text.
                    var end = Math.min(calendar.columns - 1, Math.floor((calendar.width - calendar.names - calendar.numbers - Style.space(40)) / calendar.step))
                    for (var c = 0; c * root.perColumn < cells.length; c++) {
                      var first = cells[c * root.perColumn], day = first.day, month = day.slice(0, 7)
                      if (days) { if (c <= end && (end - c) % every === 0) out.push({ column: c, from: day, to: first.to, date: true }) }
                      else if (month !== last && (calendar.columns - c) * calendar.step >= room) out.push({ column: c, from: month + "-01", to: Model.monthEnd(month + "-01") })
                      last = month
                    }
                    // The first month gives way when the next one starts right after it.
                    if (!days && out.length > 1 && (out[1].column - out[0].column) * calendar.step < room) out.shift()
                    return out
                  }
                  Label {
                    id: columnLabel
                    required property var modelData
                    x: calendar.names + modelData.column * calendar.step
                    text: new Date(modelData.from + "T12:00:00").toLocaleDateString(Qt.locale(Commons.I18n.formatLocale), modelData.date ? "d MMM" : "MMM")
                    color: columnMouse.containsMouse ? root.ink : root.dim
                    font.pixelSize: Style.font.caption
                    MouseArea {
                      id: columnMouse
                      anchors.fill: parent
                      hoverEnabled: true
                      cursorShape: Qt.PointingHandCursor
                      onClicked: root.choose(columnLabel.modelData.from, columnLabel.modelData.to)
                    }
                  }
                }

                // How much each week was: the squares' four shades can't tell a busy day from a huge one.
                Label { visible: calendar.weekly; y: calendar.labelRow - Style.space(5) - height; text: strings.t("week"); color: root.dim; font.pixelSize: Style.font.caption }
                Repeater {
                  model: calendar.weeks
                  Item {
                    id: weekBar
                    required property var modelData
                    required property int index
                    objectName: "usageWeek"
                    x: calendar.names + index * calendar.step
                    y: Style.space(16)
                    width: calendar.step
                    height: Style.space(39)
                    opacity: calendar.chosen(modelData) ? 1 : 0.35
                    Rectangle {
                      visible: weekBar.modelData.value > 0
                      anchors.bottom: parent.bottom
                      width: calendar.side
                      height: calendar.busiestWeek > 0 ? Math.max(3, parent.height * weekBar.modelData.value / calendar.busiestWeek) : 0
                      color: Util.alpha(root.plot, calendar.week === weekBar.index ? 0.6 : 0.36)
                      Rectangle { width: parent.width; height: 2; color: root.plot }
                    }
                    MouseArea {
                      anchors.fill: parent
                      hoverEnabled: true
                      cursorShape: Qt.PointingHandCursor
                      onEntered: calendar.week = weekBar.index
                      onExited: if (calendar.week === weekBar.index) calendar.week = -1
                      onClicked: if (weekBar.modelData.value > 0) root.choose(weekBar.modelData.day, weekBar.modelData.to)
                    }
                  }
                }
                Repeater {
                  model: calendar.weekly && root.cells.length > 6 ? [0, 2, 4, 6] : []
                  Label {
                    required property int modelData
                    y: calendar.labelRow + modelData * calendar.rowStep + (calendar.side - height) / 2
                    text: new Date(root.cells[modelData].day + "T12:00:00").toLocaleDateString(Qt.locale(Commons.I18n.formatLocale), "ddd")
                    color: root.dim
                    font.pixelSize: Style.font.caption
                  }
                }

                Repeater {
                  model: root.grid ? root.grid.rows : []
                  AgentMark {
                    required property var modelData
                    required property int index
                    y: calendar.labelRow + index * calendar.rowStep + (calendar.side - height) / 2
                    agent: modelData.id.slice(0, modelData.id.indexOf("/"))
                  }
                }
                Repeater {
                  model: root.grid ? root.grid.rows : []
                  Label {
                    id: rowLabel
                    required property var modelData
                    required property int index
                    readonly property string row: modelData.id
                    objectName: "usageRow"
                    y: calendar.labelRow + index * calendar.rowStep + (calendar.side - height) / 2
                    x: Style.space(16)
                    width: calendar.names - x - Style.space(2)
                    elide: Text.ElideRight
                    text: modelData.name
                    color: root.model === modelData.id || rowMouse.containsMouse ? root.ink : root.dim
                    font.pixelSize: Style.font.caption
                    MouseArea {
                      id: rowMouse
                      anchors.fill: parent
                      hoverEnabled: true
                      cursorShape: Qt.PointingHandCursor
                      onClicked: root.toggleModel(rowLabel.row)
                    }
                  }
                }

                Row {
                  visible: !!root.grid
                  anchors.right: parent.right
                  Repeater {
                    model: root.besides
                    Title { required property string modelData; what: modelData; width: root.wide(what, calendar.figure); horizontalAlignment: Text.AlignRight }
                  }
                }
                Repeater {
                  model: root.grid ? root.grid.rows : []
                  Row {
                    id: rowFigures
                    required property var modelData
                    required property int index
                    readonly property var one: calendar.byId[modelData.id] || null
                    readonly property bool inside: !!one && (root.model === "" || root.model === modelData.id)
                    anchors.right: parent.right
                    y: calendar.labelRow + index * calendar.rowStep + (calendar.side - height) / 2
                    Repeater {
                      model: root.besides
                      Figure {
                        required property string modelData
                        one: rowFigures.one
                        row: rowFigures.modelData.id
                        what: modelData
                        width: root.wide(what, calendar.figure)
                        color: rowFigures.inside && some ? root.ink : root.dim
                        font.pixelSize: Style.font.caption
                      }
                    }
                  }
                }

                Repeater {
                  model: root.bars ? [] : root.cells
                  Rectangle {
                    id: cell
                    objectName: "usageCell"
                    required property var modelData
                    required property int index
                    readonly property bool inside: calendar.chosen(modelData)
                      && (!root.grid || root.model === "" || root.grid.rows[modelData.row].id === root.model)
                    x: calendar.names + Math.floor(index / root.perColumn) * calendar.step
                    y: calendar.labelRow + (index % root.perColumn) * calendar.rowStep
                    width: calendar.side
                    height: calendar.side
                    radius: Style.space(2)
                    opacity: inside ? 1 : 0.35
                    color: modelData.state === "used" ? Util.alpha(root.plot, [0.28, 0.5, 0.74, 1][modelData.level])
                      : modelData.state === "none" ? "transparent" : Util.alpha(root.ink, 0.07)
                    border.width: modelData.state === "used" || modelData.state === "idle" ? 0 : 1
                    border.color: Util.alpha(root.ink, modelData.state === "none" ? 0.1 : 0.45)
                    Rectangle {
                      visible: cell.modelData.state === "other"
                      anchors.centerIn: parent
                      width: Math.max(2, Math.min(parent.width, parent.height) / 4); height: width; radius: width / 2
                      color: root.ink
                    }
                  }
                }

                // Trend: a bar for everything, and in it the chosen model's part.
                Repeater {
                  model: root.bars ? root.bars.cells : []
                  Item {
                    id: bar
                    objectName: "usageTrendBar"
                    required property var modelData
                    required property int index
                    x: index * calendar.step
                    anchors.bottom: parent.bottom
                    width: calendar.side
                    height: modelData.value > 0 ? Math.max(2, calendar.rowStep * modelData.value / calendar.tallest) : 0
                    // A paler agent would look like another one: a stack has the line under it instead.
                    opacity: root.stacked.length || calendar.chosen(modelData) ? 1 : 0.35
                    Rectangle { visible: !root.stacked.length; anchors.fill: parent; color: root.model === "" ? root.plot : Util.alpha(root.plot, 0.28) }
                    // Every agent on top of those before it, with a gap where there is room for one.
                    Repeater {
                      model: root.stacked
                      Rectangle {
                        required property var modelData
                        required property int index
                        readonly property real below: Model.sum(root.stacked.slice(0, index).map(function(family) { return Model.familyPart(bar.modelData, family) }))
                        readonly property real own: Model.familyPart(bar.modelData, modelData)
                        function up(value) { return bar.modelData.value > 0 ? Math.round(bar.height * value / bar.modelData.value) : 0 }
                        readonly property real full: up(below + own) - up(below)
                        objectName: "usageTrendStack"
                        anchors { bottom: parent.bottom; bottomMargin: up(below) }
                        width: parent.width
                        height: full
                        color: root.shade(modelData)
                        Rectangle { visible: parent.below > 0 && parent.full > 2; anchors.bottom: parent.bottom; width: parent.width; height: 1; color: Commons.Color.popups.background }
                      }
                    }
                    Rectangle {
                      objectName: "usageTrendPart"
                      anchors.bottom: parent.bottom
                      width: parent.width
                      height: bar.modelData.value > 0 && bar.modelData.part > 0 ? bar.height * bar.modelData.part / bar.modelData.value : 0
                      color: root.plot
                    }
                  }
                }
                Repeater {
                  model: root.stacked.length && root.from !== "" ? root.cells : []
                  Rectangle {
                    required property var modelData
                    required property int index
                    objectName: "usageTrendChosen"
                    visible: calendar.chosen(modelData)
                    x: index * calendar.step
                    y: parent.height + Style.space(2)
                    width: calendar.side
                    height: Style.space(2)
                    color: root.ink
                  }
                }
                // Days that were used but have no bar, so they aren't taken for idle ones.
                Repeater {
                  model: root.bars ? root.bars.cells : []
                  Mark {
                    required property var modelData
                    required property int index
                    visible: modelData.state === "prompts" || modelData.state === "other"
                    state: modelData.state
                    room: calendar.side
                    x: index * calendar.step + (room - width) / 2
                    anchors.bottom: parent.bottom
                    opacity: calendar.chosen(modelData) ? 1 : 0.35
                  }
                }

                Rectangle {
                  visible: root.cursor >= 0
                  objectName: "usageCursor"
                  readonly property real off: root.bars ? 1 : 2
                  x: calendar.names + Math.floor(root.cursor / root.perColumn) * calendar.step - off
                  y: calendar.labelRow + (root.cursor % root.perColumn) * calendar.rowStep - off
                  width: calendar.side + 2 * off
                  height: root.bars ? calendar.rowStep + 2 : width
                  radius: Style.space(2)
                  color: "transparent"
                  border.width: Math.max(2, Style.space(2))
                  border.color: root.ink
                  // A line of background inside it, to show on a full square too.
                  Rectangle { visible: !root.bars; anchors { fill: parent; margins: parent.border.width } color: "transparent"; border.width: 1; border.color: Commons.Color.popups.background }
                }

                MouseArea {
                  anchors { fill: parent; topMargin: calendar.labelRow; leftMargin: calendar.names; rightMargin: calendar.numbers }
                  hoverEnabled: true
                  cursorShape: Qt.PointingHandCursor
                  function at(mouse) {
                    var row = Math.floor(mouse.y / calendar.rowStep), i = Math.floor(mouse.x / calendar.step) * root.perColumn + row
                    return row >= 0 && row < root.perColumn && i >= 0 && i < root.cells.length ? i : -1
                  }
                  onPositionChanged: function(mouse) { root.cursor = at(mouse) }
                  onExited: root.cursor = -1
                  onClicked: function(mouse) { var i = at(mouse); if (i >= 0) root.pick(i) }
                }
              }

              // ---- The day under the cursor, or what the colours mean
              Item {
                id: caption
                visible: root.cells.length > 0 && !root.tabled
                width: parent.width
                height: Style.space(16)
                readonly property var hovered: root.cursor >= 0 ? root.cells[root.cursor] : null
                // A column's whole, and what the chosen model has of it.
                function whole(value) { return root.metric === "cost" && root.localOnly ? strings.t("model.saved").arg(root.shown(value)) : root.shown(value) }
                function told(cell) {
                  if (root.grid) return root.metric === "cost" && root.grid.rows[cell.row].local ? strings.t("model.saved").arg(root.shown(cell.value)) : root.shown(cell.value)
                  if (!root.bars) return whole(cell.value)
                  if (root.stacked.length) return whole(cell.value) + "   " + root.stacked.filter(function(family) { return Model.familyPart(cell, family) > 0 }).map(function(family) { return root.familyName(family) + " " + root.shown(Model.familyPart(cell, family)) }).join(" · ")
                  if (root.model === "") return whole(cell.value)
                  if (cell.part === null && !cell.value) return strings.t("model.unknown")
                  return strings.t("trend.part").arg(cell.part === null ? strings.t("model.unknown") : root.shown(cell.part)).arg(whole(cell.value))
                }
                Label {
                  visible: !!parent.hovered || calendar.week >= 0
                  text: {
                    var h = parent.hovered, week = calendar.weeks[calendar.week]
                    if (!h && week) return root.period(week.day, week.to) + "   " + (week.value > 0 ? root.shown(week.value) : "–")
                    if (!h) return ""
                    return (root.grid ? root.grid.rows[h.row].name + "   " : "") + root.period(h.day, h.to) + "   " + (h.state === "used" || h.part === null ? caption.told(h) : h.state === "prompts" ? strings.t("legend.prompts")
                      : h.state === "other" ? strings.t("legend.other") : h.state === "none" ? strings.t("legend.none") : "–")
                  }
                }
                Label {
                  objectName: "usageBusiest"
                  visible: calendar.weekly && text !== "" && !parent.hovered && calendar.week < 0
                  anchors.right: parent.right
                  text: {
                    if (!calendar.weekly) return ""
                    var top = root.cells.reduce(function(best, one) { return calendar.chosen(one) && one.value > (best ? best.value : 0) ? one : best }, null)
                    return top ? strings.t("busiest").arg(root.shortDay(top.day)).arg(root.shown(top.value)) : ""
                  }
                  color: root.dim
                  font.pixelSize: Style.font.caption
                }
                Row {
                  visible: !parent.hovered && calendar.week < 0
                  spacing: Style.space(4)
                  // Without a figure there is nothing to say: none of it may be known.
                  Label { visible: calendar.tallest > 0; text: strings.t("trend.top").arg(caption.whole(calendar.tallest)); color: root.dim; font.pixelSize: Style.font.caption }
                  Repeater {
                    model: root.stacked
                    Row {
                      id: family
                      required property var modelData
                      objectName: "usageFamily"
                      leftPadding: Style.space(10)
                      spacing: Style.space(4)
                      Rectangle { width: Style.space(10); height: width; radius: Style.space(2); color: root.shade(family.modelData); anchors.verticalCenter: parent.verticalCenter }
                      Label { text: root.familyName(family.modelData) + (family.modelData.id === "other" ? " (" + family.modelData.ids.map(root.agentName).join(", ") + ")" : ""); color: root.dim; font.pixelSize: Style.font.caption }
                    }
                  }
                  Label { visible: !root.bars; text: strings.t("less"); color: root.dim; font.pixelSize: Style.font.caption }
                  Repeater {
                    model: root.bars ? [] : [0.28, 0.5, 0.74, 1]
                    Rectangle { required property real modelData; width: Style.space(10); height: width; radius: Style.space(2); color: Util.alpha(root.plot, modelData); anchors.verticalCenter: parent.verticalCenter }
                  }
                  Label { visible: !root.bars; text: strings.t("more"); color: root.dim; font.pixelSize: Style.font.caption }
                  Repeater {
                    model: ["prompts", "other"].filter(function(state) { return root.cells.some(function(cell) { return cell.state === state }) })
                    Row {
                      id: mark
                      required property string modelData
                      leftPadding: Style.space(10)
                      spacing: Style.space(4)
                      // As it is drawn: under Trend a line.
                      Mark { visible: !!root.bars; state: mark.modelData; room: Style.space(16); anchors.verticalCenter: parent.verticalCenter }
                      Rectangle {
                        visible: !root.bars
                        anchors.verticalCenter: parent.verticalCenter
                        width: Style.space(10); height: width; radius: Style.space(2)
                        color: Util.alpha(root.ink, 0.07); border.width: 1; border.color: Util.alpha(root.ink, 0.45)
                        Rectangle { visible: mark.modelData === "other"; anchors.centerIn: parent; width: Math.max(2, parent.width / 4); height: width; radius: width / 2; color: root.ink }
                      }
                      Label { text: strings.t("legend." + mark.modelData); color: root.dim; font.pixelSize: Style.font.caption }
                    }
                  }
                }
              }
            }

            // ---- The table of models: under the days, and as the Breakdown
            Section {
              id: models
              what: "table"
              y: sections.places.table
              spacing: Style.space(4)
              Item {
                visible: root.tableShown
                width: parent.width
                height: shares.height + Style.space(8)
                Rectangle { width: parent.width; height: 1; color: Util.alpha(root.ink, 0.14) }
                Row {
                  x: table.edge
                  anchors.verticalCenter: shares.verticalCenter
                  spacing: Style.space(9)
                  Label { id: tableTitle; text: strings.t("table"); font.pixelSize: Style.font.body; font.bold: true }
                  Label { anchors.baseline: tableTitle.baseline; text: root.listed.length; color: root.dim; font.pixelSize: Style.font.caption }
                }
                Shares { id: shares; anchors { right: parent.right; bottom: parent.bottom } }
              }
              Column {
                id: table
                objectName: "usageTable"
                visible: root.tableShown
                width: parent.width
                readonly property real edge: Style.space(6)
                readonly property real figure: Style.space(68)
                // The name has what the figures leave.
                readonly property real name: width - 2 * edge - root.widths(root.tableColumns, figure)
                Item {
                  id: header
                  z: 1
                  width: parent.width
                  height: Style.space(20)
                  // The titles stay at the top of the page while rows scroll under it, and leave with the last one.
                  Rectangle {
                    y: Math.max(0, Math.min(flick.contentY - sections.y - models.y - table.y, table.height - height))
                    width: parent.width
                    height: parent.height
                    color: y > 0 ? Util.alpha(Commons.Color.popups.background, 1) : "transparent"
                    // Between the titles, the rows behind them can't be clicked.
                    MouseArea { anchors.fill: parent; hoverEnabled: true }
                    Row {
                      x: table.edge
                      Repeater {
                        model: ["name"].concat(root.tableColumns)
                        Title { required property string modelData; what: modelData; width: what === "name" ? table.name : root.wide(what, table.figure); horizontalAlignment: what === "name" ? Text.AlignLeft : Text.AlignRight }
                      }
                    }
                  }
                }
                Repeater {
                  model: root.listed
                  Rectangle {
                    id: line
                    required property var modelData
                    width: table.width
                    height: Math.max(Style.space(20), named.height + Style.space(4))
                    radius: Style.cornerRadius
                    readonly property bool chosen: root.model === modelData.id
                    color: chosen ? Util.alpha(root.ink, 0.14) : lineHover.hovered ? Util.alpha(root.ink, root.tint) : "transparent"
                    HoverHandler { id: lineHover }
                    // Below the figures: on top it would keep the mouse from a cost that explains itself.
                    MouseArea {
                      anchors.fill: parent
                      cursorShape: Qt.PointingHandCursor
                      onClicked: root.toggleModel(line.modelData.id)
                    }
                    Row {
                      x: table.edge
                      anchors.verticalCenter: parent.verticalCenter
                      Item {
                        width: table.name
                        height: named.height
                        anchors.verticalCenter: parent.verticalCenter
                        Row {
                          id: named
                          spacing: Style.space(6)
                          AgentMark { id: whose; y: (named.height - height) / 2; agent: line.modelData.id.slice(0, line.modelData.id.indexOf("/")) }
                          // A long name takes a second line rather than being cut.
                          Label {
                            objectName: "usageRow"
                            readonly property string row: line.modelData.id
                            width: Math.min(implicitWidth, table.name - whose.width - named.spacing - (tag.visible ? tag.implicitWidth + named.spacing : 0) - named.spacing)
                            wrapMode: Text.Wrap
                            text: line.modelData.name
                          }
                          Label { id: tag; visible: line.modelData.local; text: strings.t("model.local"); color: line.chosen ? root.ink : root.dim; font.pixelSize: Style.font.caption }
                        }
                      }
                      Repeater {
                        model: root.tableColumns
                        Figure {
                          required property string modelData
                          one: line.modelData
                          row: line.modelData.id
                          what: modelData
                          anchors.verticalCenter: parent.verticalCenter
                          width: root.wide(what, table.figure)
                          color: some || line.chosen ? root.ink : root.dim
                        }
                      }
                    }
                  }
                }
              }
            }
          }

          // ---- What the numbers leave out
          Column {
            visible: !!root.page
            width: parent.width
            spacing: Style.space(2)
            // Under the totals, or here when Customise has turned those off.
            Note { objectName: "usageComplete"; visible: text !== "" && !Model.isOn(root.sections, "figures"); text: root.leftOut }
            Repeater {
              model: {
                var out = []
                if (!root.page) return out
                if (root.failed) out.push(strings.t("failed"))
                if (root.boxless) out.push(strings.t("noSandbox"))
                root.page.agents.forEach(function(a) {
                  if (a.failed && !root.boxless) out.push(strings.t("failedAgent").arg(a.name))
                  else if (!a.failed && !a.complete) out.push(strings.t("incomplete").arg(a.name))
                })
                if (root.excludeReread) out.push(strings.t("note.exclude"))
                out.push(strings.t("note").arg(root.page.pricesReadOn))
                return out
              }
              Note { required property string modelData; text: modelData }
            }
          }

          // ---- Customise: its list, opened by the button at the top
          Column {
            id: list
            visible: root.customising
            width: parent.width
            spacing: Style.space(8)
            // Not when it is only back from behind the help.
            onVisibleChanged: if (visible && keys.leftAt < 0) Qt.callLater(keys.showList)
            // Turning something above it on or off doesn't move it on the screen.
            property real before: 0
            onYChanged: {
              if (visible && before < flick.contentY + flick.height) flick.contentY = Math.max(0, flick.contentY + y - before)
              before = y
            }
            Repeater {
              model: root.customising ? ["sections", "columns"] : []
              Item {
                id: kind
                required property string modelData
                readonly property real titled: Style.space(20)
                readonly property real step: Style.space(26)
                width: Math.min(parent.width, Style.space(320))
                height: titled + step * root[modelData].length
                Label { text: strings.t("customise." + kind.modelData); color: root.dim; font.pixelSize: Style.font.caption }
                Repeater {
                  // Always the same lines, which only change places: the one that is clicked isn't made anew.
                  model: Model.NAMES[kind.modelData]
                  Rectangle {
                    id: option
                    objectName: "usageLine"
                    required property string modelData
                    readonly property string what: modelData
                    readonly property int place: Model.placeOf(root[kind.modelData], what)
                    readonly property bool on: Model.isOn(root[kind.modelData], what)
                    readonly property bool chosen: root.line === what
                    onChosenChanged: if (chosen) keys.reveal(option)
                    onYChanged: if (chosen) keys.reveal(option)
                    onOnChanged: if (chosen) keys.reveal(option)
                    y: kind.titled + kind.step * place
                    width: parent.width
                    height: kind.step
                    radius: Style.cornerRadius
                    color: chosen ? Util.alpha(root.ink, 0.14) : "transparent"
                    Button {
                      objectName: "usageToggle"
                      anchors { left: parent.left; right: arrows.left }
                      height: parent.height
                      leftAlign: true
                      iconText: option.on ? "󰄲" : "󰄱"
                      iconSize: Style.font.body
                      text: kind.modelData === "sections" ? strings.t("section." + option.what) : root.called(option.what)
                      fontSize: Style.font.bodySmall
                      foreground: option.on ? root.ink : root.dim
                      onClicked: root.change(option.what, 0)
                    }
                    Row {
                      id: arrows
                      anchors.right: parent.right
                      Repeater {
                        model: [-1, 1]
                        Button {
                          required property int modelData
                          objectName: modelData < 0 ? "usageUp" : "usageDown"
                          height: option.height
                          text: modelData < 0 ? "↑" : "↓"
                          fontSize: Style.font.bodySmall
                          // One that can't go further is still there.
                          enabled: modelData < 0 ? option.place > 0 : option.place < root[kind.modelData].length - 1
                          opacity: enabled ? 1 : 0.3
                          onClicked: root.change(option.what, modelData)
                        }
                      }
                    }
                  }
                }
              }
            }
            // Saved with the menu's own settings, as it is the menu that counts then.
            Button {
              id: daily
              objectName: "usageDailySwitch"
              hasCursor: root.line === "daily"
              onHasCursorChanged: if (hasCursor) keys.reveal(daily)
              iconText: root.menu && root.menu.daily ? "󰄲" : "󰄱"
              iconSize: Style.font.body
              text: strings.t("customise.daily")
              fontSize: Style.font.bodySmall
              onClicked: root.change("daily", 0)
            }
            Row {
              id: listEnd
              spacing: Style.space(4)
              Button {
                objectName: "usageDefaults"
                hasCursor: root.line === "defaults"
                onHasCursorChanged: if (hasCursor) keys.reveal(listEnd)
                text: strings.t("customise.defaults")
                fontSize: Style.font.bodySmall
                onClicked: root.customise(Model.layout(""))
              }
              Button { objectName: "usageListClose"; text: strings.t("customise.close"); fontSize: Style.font.bodySmall; onClicked: root.toggleList() }
            }
          }
        }

        // ---- Help: the keys in groups, side by side, and what the words mean
        Column {
          id: help
          objectName: "usageHelpPage"
          visible: root.helping
          width: flick.width
          spacing: Style.space(16)
          Item {
            width: parent.width
            height: closeHelp.implicitHeight
            Label { anchors.verticalCenter: parent.verticalCenter; text: strings.t("help"); font.pixelSize: Style.font.title; font.bold: true }
            Button { id: closeHelp; objectName: "usageHelpClose"; anchors.right: parent.right; text: strings.t("help.close"); fontSize: Style.font.bodySmall; onClicked: root.helping = false }
          }
          Row {
            width: parent.width
            spacing: Style.space(24)
            Repeater {
              model: [["move", "filter"], ["show", "page"]]
              Column {
                id: side
                required property var modelData
                width: (parent.width - parent.spacing) / 2
                spacing: Style.space(16)
                Repeater {
                  model: side.modelData
                  HelpGroup { required property string modelData; what: modelData; first: Style.space(110) }
                }
              }
            }
          }
          HelpGroup { what: "words"; first: Style.space(110) }
        }
      }
    }
  }
}
