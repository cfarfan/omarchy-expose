import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io

// Keeps the default key bindings in place: bin/bind-keys adds them to the running Hyprland
// unless the user has their own. Hyprland forgets runtime bindings on a config reload, so
// they are added again after each one.
Item {
  id: root

  // Injected by omarchy-shell.
  property var shell: null

  function apply() {
    if (!binder.running) binder.running = true
  }

  Component.onCompleted: apply()

  Process {
    id: binder
    command: ["bash", String(Qt.resolvedUrl("bin/bind-keys")).replace(/^file:\/\//, "")]
  }

  // Let Hyprland finish loading the config before reading its bindings.
  Timer {
    id: afterReload
    interval: 400
    onTriggered: root.apply()
  }

  Connections {
    target: Hyprland
    function onRawEvent(event) {
      if (event && String(event.name) === "configreloaded") afterReload.restart()
    }
  }
}
