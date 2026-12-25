import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Ui

// Two icons for the tablet second screen:
//   left  - turn the AVNC session on and off (pad-screen toggle)
//   right - switch what it shows: an extended desktop or a mirror of this one
// State comes from `pad-screen state`, which writes a small JSON file on every
// transition, including the ones systemd makes on its own.
BarWidget {
  id: root
  moduleName: "yllw.pad-screen"

  readonly property string bin: (Quickshell.env("HOME") || "/home") + "/.local/bin/pad-screen"
  readonly property string statePath: (Quickshell.env("XDG_RUNTIME_DIR") || "/run/user/1000") + "/pad-screen.state"

  property bool running: false
  property string view: "extend"

  implicitWidth: row.implicitWidth
  implicitHeight: row.implicitHeight

  Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  function applyState(payload) {
    try {
      var s = JSON.parse(payload)
      root.running = s.active === true
      root.view = String(s.view === "mirror" ? "mirror" : "extend")
    } catch (error) {
      // A half-written file keeps the last good state.
    }
  }

  // Starting or switching takes a moment, so poll briefly instead of waiting
  // for the next file watch.
  function poke() {
    settle.ticks = 0
    settle.running = true
  }

  FileView {
    id: stateFile
    path: root.statePath
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: root.applyState(text())
  }

  // The shell can start before systemd has written the state file, so ask once.
  Component.onCompleted: {
    if (root.bar) root.bar.run(root.bin + " state")
    root.poke()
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

  Row {
    id: row
    anchors.fill: parent
    spacing: 0

    BarIconButton {
      bar: root.bar
      text: root.running ? "\u{F0119}" : "\u{F04F6}"
      active: root.running
      tooltipText: root.running ? strings.t("tooltip.on") : strings.t("tooltip.off")
      onPressed: function(mouseButton) {
        if (!root.bar) return
        root.bar.run(root.bin + " toggle")
        root.poke()
      }
    }

    BarIconButton {
      bar: root.bar
      text: root.view === "mirror" ? "\u{F0191}" : "\u{F037A}"
      active: root.view === "mirror"
      tooltipText: root.view === "mirror" ? strings.t("tooltip.mirror") : strings.t("tooltip.extend")
      onPressed: function(mouseButton) {
        if (!root.bar) return
        root.bar.run(root.bin + " view toggle")
        root.poke()
      }
    }
  }
}
