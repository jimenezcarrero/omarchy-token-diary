import QtQuick
import "file:///usr/share/omarchy/shell/plugins/local-models" as Stock

// Omarchy's own service for local models, running a second time as this plugin's service: the bar gives
// Omarchy's only to Omarchy's own widgets. It reads the same files and starts the same omarchy-models commands.
// Omarchy's keeps running and sees every change too, so telling that a model is ready and drawing launchers
// stay with that one. There is one for all screens, and it lives as long as the plugin is on.
Stock.Models {
  id: models
  function notifyModelReady(model) {}
  function syncLaunchers() {}

  // The menu asks bar.shell for the service. This stands in for it, answers that one question and hands on the rest.
  readonly property QtObject menuShell: QtObject {
    property var inner: null
    function firstPartyServiceFor(id) {
      if (id === "omarchy.local-models") return models
      return inner ? inner.firstPartyServiceFor(id) : null
    }
    function serviceFor(id) { return inner ? inner.serviceFor(id) : null }
    function updateEntryInline(id, settings) { return inner ? inner.updateEntryInline(id, settings) : false }
    function summon(id, payload) { return inner ? inner.summon(id, payload) : false }
    function hide(id) { return inner ? inner.hide(id) : false }
    function toggle(id, payload) { return inner ? inner.toggle(id, payload) : false }
    function isPluginOpen(id) { return inner ? inner.isPluginOpen(id) : false }
  }
}
