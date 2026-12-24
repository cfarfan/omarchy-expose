import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import QtQuick
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "ExposeLayout.js" as ExposeLayout

// Every open window as a live thumbnail on one screen. Summoned by the shell:
//   omarchy-shell shell toggle cfarfan.expose '{}'                     all windows
//   omarchy-shell shell toggle cfarfan.expose '{"mode":"app"}'         windows of the focused app
//   omarchy-shell shell toggle cfarfan.expose '{"mode":"workspace"}'   windows on this workspace
//   omarchy-shell shell toggle cfarfan.expose '{"mode":"spaces"}'      Mission Control: this
//                                       workspace's windows under a strip of the monitor's Spaces
Item {
  id: root

  property var shell: null
  property var manifest: null

  property bool opened: false
  property string mode: "all"
  property string appClass: ""
  property int workspaceId: 0
  property string filterText: ""
  property var windows: []
  property int selectedIndex: 0

  // Mission Control ("spaces" mode): the focused monitor's workspaces, in the
  // block of ten Omarchy gives each monitor (see default/hypr/monitor-workspaces.lua).
  readonly property int slots: 10
  readonly property bool spacesMode: mode === "spaces"
  property var spaces: []
  property string monitorName: ""
  // The focused monitor's logical geometry, to place windows inside the mini Spaces.
  property var monitorBox: ({ x: 0, y: 0, w: 1920, h: 1080 })
  property int hoveredSpace: -1

  readonly property color foreground: Commons.Color.menu.text
  // The stock menu scrim is light enough to read the desktop through, which fights the thumbnails.
  readonly property color scrim: Util.alpha(Commons.Color.menu.background, 0.9)
  readonly property color accent: Commons.Color.accent
  readonly property string fontFamily: Style.font.menuFamily
  readonly property int margin: Style.space(48)
  readonly property int gap: Style.space(28)
  readonly property int labelHeight: Style.font.body + Style.space(14)
  readonly property int headerHeight: Style.font.heading + Style.space(20)
  readonly property int frameWidth: Math.max(2, Style.space(3))

  readonly property var tiles: ExposeLayout.layout(
    windows.map(function(win) { return win.aspect }),
    grid.width, grid.height, gap, labelHeight, Math.round(grid.height * 0.72))

  Commons.Translations {
    id: strings
    directory: Qt.resolvedUrl("i18n")
  }

  function open(payloadJson) {
    var payload = ({})
    try { payload = JSON.parse(payloadJson || "{}") || ({}) } catch (e) { payload = ({}) }
    var wanted = String(payload.mode || "all")
    root.mode = (wanted === "app" || wanted === "workspace" || wanted === "spaces") ? wanted : "all"

    // Read what is focused before this overlay takes the keyboard.
    var active = ToplevelManager.activeToplevel
    root.appClass = active && active.appId ? String(active.appId) : ""
    var workspace = Hyprland.focusedWorkspace
    root.workspaceId = workspace ? workspace.id : 0
    root.readMonitor()
    root.hoveredSpace = -1

    root.filterText = ""
    root.opened = true
    pointerGate.reset()
    Hyprland.refreshToplevels()
    Hyprland.refreshWorkspaces()
    Hyprland.refreshMonitors()
    root.rebuild("")
    // Most recently used first, so the window you came from is one step away.
    root.selectedIndex = root.windows.length > 1 ? 1 : 0
    settle.restart()
    Qt.callLater(function() { keyCatcher.forceActiveFocus() })
  }

  function close() {
    root.opened = false
    root.windows = []
    root.spaces = []
  }

  function readMonitor() {
    var monitor = Hyprland.focusedMonitor
    root.monitorName = monitor && monitor.name ? String(monitor.name) : ""
    var ipc = monitor && monitor.lastIpcObject ? monitor.lastIpcObject : null
    if (!ipc || !(ipc.width > 0) || !(ipc.height > 0)) return
    var scale = ipc.scale > 0 ? ipc.scale : 1
    var w = ipc.width / scale, h = ipc.height / scale
    // Transforms 1, 3, 5 and 7 turn the panel a quarter, swapping its sides.
    if ((ipc.transform || 0) % 2 === 1) { var t = w; w = h; h = t }
    root.monitorBox = { x: ipc.x || 0, y: ipc.y || 0, w: w, h: h }
  }

  function blockOf(id) {
    return Math.floor((id - 1) / root.slots)
  }

  // Hyprland's IPC gives positions and sizes as Qt lists, which are not
  // JavaScript arrays (Array.isArray is false), so read them by index.
  function pair(value) {
    if (!value || value.length < 2) return null
    var a = Number(value[0]), b = Number(value[1])
    return isFinite(a) && isFinite(b) ? [a, b] : null
  }

  // The focused monitor's Spaces, each with its windows placed as on screen
  // (fractions of the monitor), plus the first free id for a new one.
  function rebuildSpaces() {
    if (!root.spacesMode || root.workspaceId <= 0) {
      root.spaces = []
      return
    }
    var block = root.blockOf(root.workspaceId)
    var byId = ({})
    var ws = Hyprland.workspaces.values
    for (var i = 0; i < ws.length; i++) {
      var w = ws[i]
      if (!w || w.id <= 0 || root.blockOf(w.id) !== block) continue
      byId[w.id] = { id: w.id, slot: (w.id - 1) % root.slots + 1, windows: [], fullscreenApp: "" }
    }
    if (!byId[root.workspaceId])
      byId[root.workspaceId] = { id: root.workspaceId, slot: (root.workspaceId - 1) % root.slots + 1, windows: [], fullscreenApp: "" }

    var box = root.monitorBox
    var list = Hyprland.toplevels.values
    for (var j = 0; j < list.length; j++) {
      var item = list[j]
      if (!item || !item.wayland || !item.workspace) continue
      var space = byId[item.workspace.id]
      if (!space) continue
      var ipc = item.lastIpcObject || ({})
      if (ipc.mapped === false || ipc.hidden === true) continue
      var at = root.pair(ipc.at) || [box.x, box.y]
      var size = root.pair(ipc.size)
      if (!size || size[0] <= 0 || size[1] <= 0) size = [box.w, box.h]
      var cls = String(ipc.class || item.wayland.appId || "")
      if ((ipc.fullscreen || 0) === 2) space.fullscreenApp = cls
      space.windows.push({
        toplevel: item.wayland,
        x: (at[0] - box.x) / box.w, y: (at[1] - box.y) / box.h,
        w: size[0] / box.w, h: size[1] / box.h,
        floating: ipc.floating === true
      })
    }

    var out = []
    for (var id in byId) out.push(byId[id])
    out.sort(function(a, b) { return a.id - b.id })
    // Floating windows sit above tiled ones in the preview, as they do on screen.
    for (var k = 0; k < out.length; k++)
      out[k].windows.sort(function(a, b) { return (a.floating ? 1 : 0) - (b.floating ? 1 : 0) })
    root.spaces = out
  }

  // The next free slot after the last Space, or 0 when the block is full.
  readonly property int newSpaceSlot: {
    if (!root.spacesMode || root.spaces.length === 0) return 0
    var last = root.spaces[root.spaces.length - 1].slot
    if (last < root.slots) return last + 1
    var used = ({})
    for (var i = 0; i < root.spaces.length; i++) used[root.spaces[i].slot] = true
    for (var s = 1; s <= root.slots; s++) if (!used[s]) return s
    return 0
  }

  function spaceLabel(space) {
    if (space.fullscreenApp && space.windows.length === 1) return space.fullscreenApp
    return strings.t("space.desktop").arg(Commons.I18n.formatNumber(space.slot))
  }

  function dispatchFocus(slot) {
    var monitor = root.monitorName.replace(/[^A-Za-z0-9._-]/g, "")
    Hyprland.dispatch("o.workspaces.focus(" + Math.floor(slot) + (monitor ? ", \"" + monitor + "\"" : "") + ")")
  }

  function focusSlot(slot) {
    if (slot <= 0) return
    // Dispatch before dismissing: dismissing unloads this overlay at once,
    // and its functions with it.
    root.dispatchFocus(slot)
    root.dismiss()
  }

  // Ctrl + Left/Right in Mission Control: go to the neighbouring Space and stay
  // in the overview, now showing that Space's windows. No wrapping, as on macOS.
  function switchSpace(delta) {
    if (!root.spacesMode || root.spaces.length === 0) return
    var index = -1
    for (var i = 0; i < root.spaces.length; i++) {
      if (root.spaces[i].id === root.workspaceId) index = i
    }
    var next = root.spaces[index + delta]
    if (index < 0 || !next) return
    // Set first, so the watcher that closes the overview on a Space change
    // sees this one as expected.
    root.workspaceId = next.id
    root.dispatchFocus(next.slot)
    pointerGate.reset()
    root.selectedIndex = 0
    root.rebuild("")
    settle.restart()
  }

  function dismiss() {
    root.close()
    if (root.shell && typeof root.shell.hide === "function")
      root.shell.hide((root.manifest && root.manifest.id) || "cfarfan.expose")
  }

  // Rebuilds the list, keeping the selection on the same window when it is still there.
  function rebuild(keepAddress) {
    var out = []
    var list = Hyprland.toplevels.values
    for (var i = 0; i < list.length; i++) {
      var item = list[i]
      if (!item || !item.wayland) continue
      var ipc = item.lastIpcObject || ({})
      if (ipc.mapped === false) continue
      var cls = String(ipc.class || item.wayland.appId || "")
      var title = String(item.title || item.wayland.title || "")
      var workspace = item.workspace
      if (root.mode === "app" && root.appClass && cls !== root.appClass) continue
      if ((root.mode === "workspace" || root.spacesMode) && (!workspace || workspace.id !== root.workspaceId)) continue
      if (root.filterText && !ExposeLayout.matches(root.filterText, cls, title)) continue
      var size = root.pair(ipc.size)
      if (!size || size[0] <= 0 || size[1] <= 0) size = [16, 10]
      out.push({
        address: String(item.address),
        toplevel: item.wayland,
        appClass: cls,
        title: title,
        workspaceName: workspace && workspace.name ? String(workspace.name).replace(/^special:/, "") : "",
        aspect: size[0] / size[1],
        recency: typeof ipc.focusHistoryID === "number" ? ipc.focusHistoryID : 100000 + i
      })
    }
    out.sort(function(a, b) { return a.recency - b.recency })
    root.windows = out
    root.rebuildSpaces()

    var index = -1
    for (var k = 0; k < out.length && keepAddress; k++) {
      if (out[k].address === keepAddress) index = k
    }
    if (index >= 0) root.selectedIndex = index
    else root.selectedIndex = Math.max(0, Math.min(root.selectedIndex, out.length - 1))
  }

  function selectedAddress() {
    var win = root.windows[root.selectedIndex]
    return win ? win.address : ""
  }

  function setFilter(text) {
    root.filterText = text
    root.selectedIndex = 0
    root.rebuild("")
  }

  function move(delta) {
    var count = root.windows.length
    if (count === 0) return
    pointerGate.reset()
    root.selectedIndex = (root.selectedIndex + delta + count) % count
  }

  function moveRow(delta) {
    if (root.windows.length === 0) return
    pointerGate.reset()
    root.selectedIndex = ExposeLayout.vertical(root.tiles, root.selectedIndex, delta)
  }

  // Focus through Hyprland and raise, as Omarchy's dock does: the Wayland
  // activate request only focuses, so on a floating workspace the window
  // would stay behind the others.
  function activate(index) {
    var win = root.windows[index]
    if (!win) return
    var toplevel = win.toplevel
    var address = String(win.address || "").replace(/^0x/, "")
    if (!/^[0-9a-f]+$/i.test(address)) {
      root.dismiss()
      if (toplevel) toplevel.activate()
      return
    }
    // Closing the overlay hands focus back to the window that had it before,
    // so Hyprland focuses and raises the pick a moment later, on its side.
    // Dispatched before dismissing, which unloads this overlay at once.
    var target = "window = \"address:0x" + address + "\""
    Hyprland.dispatch("function() hl.timer(function()"
      + " hl.dispatch(hl.dsp.focus({ " + target + " }))"
      + " hl.dispatch(hl.dsp.window.alter_zorder({ mode = \"top\", " + target + " }))"
      + " end, { type = \"oneshot\", timeout = 60 }) end")
    root.dismiss()
  }

  function closeWindow(index) {
    var win = root.windows[index]
    if (win && win.toplevel) win.toplevel.close()
  }

  readonly property string emptyText: {
    if (root.filterText) return strings.t("empty.filter").arg(root.filterText)
    if (root.mode === "app") return strings.t("empty.app")
    if (root.mode === "workspace" || root.spacesMode) return strings.t("empty.workspace")
    return strings.t("empty.all")
  }

  // refreshToplevels() answers asynchronously; pick up the fresh sizes and focus order.
  Timer {
    id: settle
    interval: 120
    onTriggered: if (root.opened) root.rebuild(root.selectedAddress())
  }

  Connections {
    target: Hyprland.toplevels
    enabled: root.opened
    function onValuesChanged() { settle.restart() }
  }

  // A workspace swipe goes to the compositor, not this overlay, and would switch
  // Spaces behind it; follow it out, as Mission Control does.
  Connections {
    target: Hyprland
    enabled: root.opened
    function onFocusedWorkspaceChanged() {
      var workspace = Hyprland.focusedWorkspace
      if (workspace && root.workspaceId > 0 && workspace.id !== root.workspaceId) root.dismiss()
    }
  }

  Connections {
    target: Hyprland.workspaces
    enabled: root.opened && root.spacesMode
    function onValuesChanged() { settle.restart() }
  }

  PointerMoveGate {
    id: pointerGate
    referenceItem: grid
  }

  OverlayWindow {
    id: panel
    shown: root.opened
    WlrLayershell.namespace: "omarchy-expose"

    Rectangle {
      anchors.fill: parent
      color: root.scrim
    }

    MouseArea {
      anchors.fill: parent
      onClicked: root.dismiss()
    }

    Item {
      id: keyCatcher
      anchors.fill: parent
      focus: true

      Keys.priority: Keys.BeforeItem
      Keys.onPressed: function(event) {
        if (event.key === Qt.Key_Escape) {
          if (root.filterText) root.setFilter("")
          else root.dismiss()
        } else if (root.spacesMode && (event.modifiers & Qt.ControlModifier)
            && (Util.readingKey(event) === Qt.Key_Left || Util.readingKey(event) === Qt.Key_Right)) {
          root.switchSpace(Util.readingKey(event) === Qt.Key_Left ? -1 : 1)
        } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
          root.activate(root.selectedIndex)
        } else if (event.key === Qt.Key_Tab) {
          root.move(1)
        } else if (event.key === Qt.Key_Backtab) {
          root.move(-1)
        } else if (Util.editsFilter(event, root.filterText)) {
          root.setFilter(Util.editedFilter(event, root.filterText))
        } else if (Util.readingKey(event) === Qt.Key_Left) {
          root.move(-1)
        } else if (Util.readingKey(event) === Qt.Key_Right) {
          root.move(1)
        } else if (event.key === Qt.Key_Up) {
          root.moveRow(-1)
        } else if (event.key === Qt.Key_Down) {
          root.moveRow(1)
        } else if (event.key === Qt.Key_Delete) {
          root.closeWindow(root.selectedIndex)
        } else if (event.text && event.text.length === 1 && event.text.charCodeAt(0) >= 32 && event.text.charCodeAt(0) !== 127) {
          root.setFilter(root.filterText + event.text)
        } else {
          return
        }
        event.accepted = true
      }
    }

    SpacesStrip {
      id: strip
      anchors.top: parent.top
      anchors.topMargin: root.spacesMode ? root.margin / 2 : 0
      anchors.horizontalCenter: parent.horizontalCenter
      visible: root.spacesMode
      expose: root
      maxWidth: parent.width - root.margin * 2
      maxTileHeight: Math.round(parent.height * 0.12)
    }

    Text {
      id: header
      anchors.top: root.spacesMode ? strip.bottom : parent.top
      anchors.topMargin: root.spacesMode ? Style.space(12) : root.margin / 2
      anchors.horizontalCenter: parent.horizontalCenter
      width: parent.width - root.margin * 2
      height: root.headerHeight
      horizontalAlignment: Text.AlignHCenter
      verticalAlignment: Text.AlignVCenter
      elide: Text.ElideRight
      textFormat: Text.PlainText
      text: root.filterText || strings.t(root.spacesMode ? "hint.spaces" : "hint.filter")
      color: root.foreground
      opacity: root.filterText ? 1 : 0.55
      font.family: root.fontFamily
      font.pixelSize: root.filterText ? Style.font.heading : Style.font.body
    }

    Item {
      id: grid
      anchors.top: header.bottom
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.bottom: parent.bottom
      anchors.leftMargin: root.margin
      anchors.rightMargin: root.margin
      anchors.bottomMargin: root.margin
      anchors.topMargin: Style.space(8)

      Text {
        anchors.centerIn: parent
        visible: root.opened && root.windows.length === 0
        textFormat: Text.PlainText
        text: root.emptyText
        color: root.foreground
        opacity: 0.7
        font.family: root.fontFamily
        font.pixelSize: Style.font.title
      }

      Repeater {
        model: root.windows

        delegate: Item {
          id: tile

          required property int index
          required property var modelData

          readonly property var box: root.tiles[index] || null
          readonly property bool selected: index === root.selectedIndex

          visible: box !== null
          x: box ? box.x : 0
          y: box ? box.y : 0
          width: box ? box.w : 0
          height: box ? box.h + root.labelHeight : 0

          Rectangle {
            id: frame
            width: parent.width
            height: tile.box ? tile.box.h : 0
            radius: Style.cornerRadius
            // Opaque, so a translucent window (a terminal, say) doesn't show the scrim through it.
            color: Commons.Color.menu.background
            border.width: root.frameWidth
            border.color: tile.selected ? root.accent : Util.alpha(root.foreground, 0.18)

            ScreencopyView {
              anchors.fill: parent
              anchors.margins: root.frameWidth
              captureSource: tile.modelData.toplevel
              live: root.opened
            }

            Rectangle {
              visible: root.mode !== "workspace" && !root.spacesMode && tile.modelData.workspaceName !== ""
              anchors.top: parent.top
              anchors.left: parent.left
              anchors.margins: root.frameWidth + Style.space(6)
              width: Math.max(height, badge.implicitWidth + Style.space(12))
              height: badge.implicitHeight + Style.space(6)
              radius: Style.cornerRadius
              color: tile.selected ? root.accent : Commons.Color.menu.background

              Text {
                id: badge
                anchors.centerIn: parent
                textFormat: Text.PlainText
                text: strings.t("tile.workspace").arg(tile.modelData.workspaceName)
                color: tile.selected ? Commons.Color.menu.background : root.foreground
                font.family: root.fontFamily
                font.pixelSize: Style.font.caption
                font.bold: true
              }
            }
          }

          Text {
            anchors.top: frame.bottom
            anchors.left: parent.left
            anchors.right: parent.right
            height: root.labelHeight
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            elide: Text.ElideRight
            textFormat: Text.PlainText
            text: tile.modelData.title
              ? strings.t("tile.label").arg(tile.modelData.appClass).arg(tile.modelData.title)
              : tile.modelData.appClass
            color: root.foreground
            opacity: tile.selected ? 1 : 0.7
            font.family: root.fontFamily
            font.pixelSize: Style.font.body
            font.bold: tile.selected
          }

          MouseArea {
            id: tileArea
            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton | Qt.MiddleButton
            cursorShape: Qt.PointingHandCursor
            onPositionChanged: function(mouse) {
              if (!pointerGate.moved(tileArea, mouse)) return
              root.selectedIndex = tile.index
            }
            onClicked: function(mouse) {
              if (mouse.button === Qt.MiddleButton) root.closeWindow(tile.index)
              else root.activate(tile.index)
            }
          }
        }
      }
    }
  }
}
