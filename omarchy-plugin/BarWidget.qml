import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// One icon for the tablet second screen. The icon lights up while the tablet is
// connected; clicking it opens a card holding the on/off switch and the
// extend/mirror switch, so the bar carries a single slot instead of two.
// State comes from `pad-screen state`, a small JSON file rewritten on every
// transition, including the ones systemd makes on its own.
BarWidget {
  id: root
  moduleName: "yllw.pad-screen"

  readonly property string bin: (Quickshell.env("HOME") || "/home") + "/.local/bin/pad-screen"
  readonly property string statePath: (Quickshell.env("XDG_RUNTIME_DIR") || "/run/user/1000") + "/pad-screen.state"

  property bool running: false
  property string view: "extend"
  property bool popupOpen: false

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  function close() { popupOpen = false }

  function applyState(payload) {
    try {
      var s = JSON.parse(payload)
      root.running = s.active === true
      root.view = String(s.view === "mirror" ? "mirror" : "extend")
    } catch (error) {
      // A half-written file keeps the last good state.
    }
  }

  // Starting or switching takes a moment, so poll briefly after each command
  // instead of waiting for the next file watch.
  function poke() {
    settle.ticks = 0
    settle.running = true
  }

  function runCommand(args) {
    if (!root.bar) return
    root.bar.run(root.bin + " " + args)
    root.poke()
  }

  function toggle() { runCommand("toggle") }

  function setView(target) {
    if (!root.running) return
    runCommand("view " + target)
  }

  FileView {
    id: stateFile
    path: root.statePath
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: root.applyState(text())
  }

  Timer {
    id: settle
    property int ticks: 0
    interval: 300
    repeat: true
    running: false
    onTriggered: {
      stateFile.reload()
      if (++ticks > 15) {
        running = false
        ticks = 0
      }
    }
  }

  // The shell can start before systemd has written the state file, so ask once.
  Component.onCompleted: {
    if (root.bar) root.bar.run(root.bin + " state")
    root.poke()
  }

  BarIconButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: root.running ? "\u{F0119}" : "\u{F04F6}"
    // No active tint: the two glyphs already tell the states apart, and the
    // bar keeps a single colour in every state.
    active: false
    tooltipText: root.running ? strings.t("tooltip.on") : strings.t("tooltip.off")
    onPressed: function(mouseButton) {
      // Right click is the old one-click shortcut for on/off; left opens the card.
      if (mouseButton === Qt.RightButton) root.toggle()
      else root.popupOpen = !root.popupOpen
    }
  }

  PopupCard {
    id: popup
    anchorItem: root
    bar: root.bar
    owner: root
    open: root.popupOpen
    contentWidth: popup.fittedContentWidth(Style.space(300))
    contentHeight: popup.fittedContentHeight(column.implicitHeight)

    Column {
      id: column
      anchors.fill: parent
      spacing: Style.space(10)

      Text {
        width: column.width
        textFormat: Text.PlainText
        text: strings.t("card.title")
        color: Commons.Color.popups.text
        font.family: Style.font.family
        font.pixelSize: Style.font.subtitle
        font.bold: true
        elide: Text.ElideRight
      }

      Text {
        width: column.width
        textFormat: Text.PlainText
        text: root.running ? strings.t("card.connected") : strings.t("card.disconnected")
        color: Qt.darker(Commons.Color.popups.text, 1.4)
        font.family: Style.font.family
        font.pixelSize: Style.font.bodySmall
        elide: Text.ElideRight
      }

      Button {
        width: column.width
        text: root.running ? strings.t("card.turnOff") : strings.t("card.turnOn")
        iconText: root.running ? "\u{F0425}" : "\u{F0118}"
        bordered: true
        foreground: Commons.Color.popups.text
        onClicked: root.toggle()
      }

      PanelSeparator {
        width: column.width
        foreground: Commons.Color.popups.text
      }

      Text {
        width: column.width
        textFormat: Text.PlainText
        text: strings.t("card.mode")
        color: Qt.darker(Commons.Color.popups.text, 1.4)
        font.family: Style.font.family
        font.pixelSize: Style.font.caption
      }

      Row {
        id: modeRow
        width: column.width
        spacing: Style.space(6)

        Button {
          width: Math.round((modeRow.width - modeRow.spacing) / 2)
          text: strings.t("card.extend")
          iconText: "\u{F037A}"
          selected: root.view === "extend"
          bordered: true
          enabled: root.running
          opacity: enabled ? 1.0 : 0.45
          foreground: Commons.Color.popups.text
          onClicked: root.setView("extend")
        }

        Button {
          width: Math.round((modeRow.width - modeRow.spacing) / 2)
          text: strings.t("card.mirror")
          iconText: "\u{F0191}"
          selected: root.view === "mirror"
          bordered: true
          enabled: root.running
          opacity: enabled ? 1.0 : 0.45
          foreground: Commons.Color.popups.text
          onClicked: root.setView("mirror")
        }
      }
    }
  }
}
