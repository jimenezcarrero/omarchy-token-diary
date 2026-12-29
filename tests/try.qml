// For trying things: the page in the hidden session, with steps of your own.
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
  function check(name, ok) { console.log((ok ? "TEST ok " : "TEST FAIL ") + name) }
  // Nothing changes, and no step runs, until the picture is taken.
  property var then: null
  function shoot(name, next) { then = next || function() {}; camera.command = ["sh", "-c", "sleep 0.1; exec grim \"$0\"", Quickshell.env("OUT") + "/" + name + ".png"]; camera.running = true }
  Process { id: camera; onExited: { var next = root.then; root.then = null; next() } }
  // The figures of one column, in the table or beside the squares; and one model's.
  function numbers(what) { return seen("usageNumber").filter(function(n) { return n.what === what }) }
  function number(id, what) { return numbers(what).filter(function(n) { return n.row === id })[0] || { text: "" } }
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
    // Your own steps, 0.9 s apart. `check(name, ok)` prints a line, `shoot(name)` takes a picture, `press(["g"])` or `press(["-k", "Down"])` a real key.
    function() { root.page.view = "models"; root.page.breakdown = true },
    function() { check("the breakdown", root.seen("usageTable").length === 1); shoot("breakdown") },
    function() { check("the end", true); Qt.quit() }
  ]
  Timer { interval: 900; repeat: true; running: true; onTriggered: if (!root.then && root.step < root.steps.length) root.steps[root.step++]() }
}
