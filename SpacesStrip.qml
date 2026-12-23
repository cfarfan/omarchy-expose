import Quickshell
import Quickshell.Wayland
import QtQuick
import qs.Commons
import qs.Commons as Commons

// The row of Spaces along the top of Mission Control ("spaces" mode): one
// miniature per workspace on the focused monitor, its windows drawn where they
// sit on screen, the current one outlined. Click one to go there; "+" opens a
// new empty Space after the last.
Item {
  id: strip

  property var expose: null
  property real maxWidth: 1000
  property real maxTileHeight: 120

  readonly property var spaces: expose ? expose.spaces : []
  readonly property real aspect: expose && expose.monitorBox.h > 0 ? expose.monitorBox.w / expose.monitorBox.h : 16 / 9
  readonly property bool canAdd: expose ? expose.newSpaceSlot > 0 : false
  readonly property real gap: Style.space(18)
  readonly property real labelHeight: Style.font.caption + Style.space(10)
  readonly property real frameWidth: Math.max(2, Style.space(2))
  readonly property real addWidthFactor: 0.45
  // Omarchy keeps the current wallpaper behind this link.
  readonly property string wallpaper: "file://" + Quickshell.env("HOME") + "/.local/state/omarchy/current/background"

  // As tall as fits: every miniature shares the monitor's shape.
  readonly property real tileHeight: {
    var count = spaces.length
    if (count === 0) return 0
    var units = count * aspect + (canAdd ? addWidthFactor : 0)
    var gaps = gap * (count - 1 + (canAdd ? 1 : 0))
    return Math.max(24, Math.min(maxTileHeight, (maxWidth - gaps) / units))
  }
  readonly property real tileWidth: Math.round(tileHeight * aspect)

  implicitWidth: row.implicitWidth
  implicitHeight: tileHeight + labelHeight
  width: implicitWidth
  height: visible ? implicitHeight : 0

  Row {
    id: row
    spacing: strip.gap

    Repeater {
      model: strip.spaces

      delegate: Item {
        id: spaceItem

        required property int index
        required property var modelData

        readonly property bool current: modelData.id === strip.expose.workspaceId
        readonly property bool hovered: strip.expose.hoveredSpace === modelData.id

        width: strip.tileWidth
        height: strip.tileHeight + strip.labelHeight

        Rectangle {
          id: frame
          width: parent.width
          height: strip.tileHeight
          radius: Style.cornerRadius
          color: Util.alpha(Commons.Color.menu.text, 0.06)
          border.width: strip.frameWidth
          border.color: spaceItem.current ? strip.expose.accent
            : (spaceItem.hovered ? Util.alpha(strip.expose.foreground, 0.5) : Util.alpha(strip.expose.foreground, 0.18))
          clip: true

          Item {
            id: screenArea
            anchors.fill: parent
            anchors.margins: strip.frameWidth

            // The desktop's wallpaper, as in macOS's Spaces bar.
            Image {
              anchors.fill: parent
              source: strip.wallpaper
              fillMode: Image.PreserveAspectCrop
              sourceSize.width: Math.round(strip.tileWidth * 2)
              asynchronous: true
              cache: true
            }

            Repeater {
              model: spaceItem.modelData.windows

              delegate: Rectangle {
                required property var modelData

                x: Math.round(modelData.x * screenArea.width)
                y: Math.round(modelData.y * screenArea.height)
                width: Math.max(4, Math.round(modelData.w * screenArea.width))
                height: Math.max(4, Math.round(modelData.h * screenArea.height))
                color: Commons.Color.menu.background
                border.width: 1
                border.color: Util.alpha(strip.expose.foreground, 0.25)

                ScreencopyView {
                  anchors.fill: parent
                  anchors.margins: 1
                  captureSource: parent.modelData.toplevel
                  // One frame is enough for a miniature; the big tiles below stay live.
                  live: false
                }
              }
            }
          }
        }

        Text {
          anchors.top: frame.bottom
          anchors.left: parent.left
          anchors.right: parent.right
          height: strip.labelHeight
          horizontalAlignment: Text.AlignHCenter
          verticalAlignment: Text.AlignVCenter
          elide: Text.ElideRight
          textFormat: Text.PlainText
          text: strip.expose.spaceLabel(spaceItem.modelData)
          color: strip.expose.foreground
          opacity: spaceItem.current || spaceItem.hovered ? 1 : 0.65
          font.family: strip.expose.fontFamily
          font.pixelSize: Style.font.caption
          font.bold: spaceItem.current
        }

        MouseArea {
          anchors.fill: parent
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onEntered: strip.expose.hoveredSpace = spaceItem.modelData.id
          onExited: if (strip.expose.hoveredSpace === spaceItem.modelData.id) strip.expose.hoveredSpace = -1
          onClicked: strip.expose.focusSlot(spaceItem.modelData.slot)
        }
      }
    }

    // A new, empty Space after the last one.
    Item {
      visible: strip.canAdd
      width: Math.round(strip.tileHeight * strip.addWidthFactor)
      height: strip.tileHeight + strip.labelHeight

      Rectangle {
        width: parent.width
        height: strip.tileHeight
        radius: Style.cornerRadius
        color: addArea.containsMouse ? Util.alpha(Commons.Color.menu.text, 0.14) : Util.alpha(Commons.Color.menu.text, 0.06)
        border.width: strip.frameWidth
        border.color: Util.alpha(strip.expose.foreground, addArea.containsMouse ? 0.5 : 0.18)

        Text {
          anchors.centerIn: parent
          textFormat: Text.PlainText
          text: "+"
          color: strip.expose.foreground
          font.family: strip.expose.fontFamily
          font.pixelSize: Math.round(strip.tileHeight * 0.32)
        }
      }

      MouseArea {
        id: addArea
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: strip.expose.focusSlot(strip.expose.newSpaceSlot)
      }
    }
  }
}
