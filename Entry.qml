import QtQuick
import qs.Commons
import qs.Ui
import qs.plugins.agents as Stock

// Omarchy's own agents menu, used as it is installed so its updates keep arriving, plus one button beside
// its title that opens the usage page. If a later Omarchy moves those buttons, only this one goes missing and
// the hotkey still opens the page.
Stock.Panel {
  id: root

  // Into the row of the menu's own buttons, so its title makes room for one more.
  function attach() {
    if (!hero) return
    for (var i = 0; i < hero.children.length; i++) {
      var child = hero.children[i]
      if (child.item && child.sourceComponent === hero.trailingControl) buttonComponent.createObject(child.item)
    }
  }
  onHeroChanged: attach()
  Component.onCompleted: attach()

  // Local models, from this plugin's service (LocalModels.qml). If a later Omarchy moves what that builds on, only
  // their lines go missing. The bar sets its own shell object again now and then, hence the signals.
  readonly property var ownModels: bar && bar.shell ? bar.shell.serviceFor("jimenezcarrero.agents-usage") : null
  onOwnModelsChanged: Qt.callLater(lendModels)
  Connections { target: root.bar; ignoreUnknownSignals: true; function onShellChanged() { Qt.callLater(root.lendModels) } }
  function lendModels() {
    if (!ownModels || !bar || !bar.shell || bar.shell === ownModels.menuShell) return
    ownModels.menuShell.inner = bar.shell
    bar.shell = ownModels.menuShell
  }

  Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  Component {
    id: buttonComponent
    HeroButton {
      objectName: "usageButton"
      visible: root.indexShown
      fontFamily: root.fontFamily
      glyph: "󰄨"
      tooltip: strings.t("tooltip")
      onClicked: usage.open()
    }
  }

  UsagePage {
    id: usage
    objectName: "usagePage"
    bar: root.bar
    anchorItem: root
    menu: root
  }
}
