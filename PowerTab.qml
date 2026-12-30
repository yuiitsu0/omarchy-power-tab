import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// Power Tab: a bar-less power sidebar that stays hidden until Hyprland reports
// a clean 3-second Super hold or a quick three-tap Super sequence through the
// io.github.yuiitsu0:power-tab-* shortcuts (installed by setup.sh). Every
// monitor shows the same rail at once; the logical open state lives here so
// the shell's summon/hide/toggle IPC and a single Super tap can close it too.
Item {
  id: root

  property var shell: null
  property var manifest: null

  // Contract with the shell's panel loader: `opened` is the logical state,
  // `open()`/`close()` are called by summon/hide/toggle.
  property bool opened: false

  // The windows stay mapped while the exit animation plays, even though
  // `opened` has already gone false and keyboard/pointer ownership is released.
  property bool presented: false
  property bool revealed: false
  property int activeIndex: -1
  // Last focused/hovered action, kept while the label fades out so the label
  // does not empty and jump to the top of the rail as it disappears.
  property int labelIndex: -1
  property int tapCount: 0

  readonly property int tapWindowMs: 450
  readonly property int edgeGap: Style.space(14)
  readonly property int slideDistance: Style.space(16)
  readonly property int railWidth: Style.space(56)
  readonly property int railPadding: Style.space(6)
  readonly property int buttonWidth: Style.space(44)
  readonly property int buttonHeight: Style.space(52)
  readonly property int buttonSpacing: Style.space(5)
  readonly property int railHeight: root.railPadding * 2 + root.actions.length * root.buttonHeight
    + Math.max(0, root.actions.length - 1) * root.buttonSpacing
  readonly property int railRadius: Style.space(14)
  readonly property int buttonRadius: Style.space(10)
  readonly property int labelGap: Style.space(8)
  readonly property int labelRadius: Style.space(8)
  readonly property int openDuration: Style.duration(180)
  readonly property int closeDuration: Style.duration(120)
  readonly property bool rtl: Commons.I18n.rightToLeft

  readonly property color railColor: Util.alpha(Commons.Color.popups.background, 0.88)
  readonly property color railBorderColor: Commons.Color.tooltip.border
  readonly property color iconColor: Commons.Color.popups.text
  readonly property color activeIconColor: Commons.Color.background
  readonly property color labelBackground: Commons.Color.tooltip.background
  readonly property color labelTextColor: Commons.Color.tooltip.text
  readonly property color labelBorderColor: Commons.Color.tooltip.border

  readonly property var railBorderSpec: Border.surfaceSpec("tooltip", "border", root.railBorderColor, Style.normalBorderWidth)
  readonly property var labelBorderSpec: Border.surfaceSpec("tooltip", "border", root.labelBorderColor, Style.normalBorderWidth)

  readonly property var actions: [
    { key: "shutdown", labelKey: "action.shutdown", glyph: "󰐥" },
    { key: "reboot", labelKey: "action.reboot", glyph: "󰜉" },
    { key: "lock", labelKey: "action.lock", glyph: "" },
    { key: "logout", labelKey: "action.logout", glyph: "󰍃" },
    { key: "suspend", labelKey: "action.suspend", glyph: "" }
  ]

  Translations {
    id: strings
    directory: Qt.resolvedUrl("i18n")
  }

  onActiveIndexChanged: {
    if (root.activeIndex >= 0 && root.activeIndex < root.actions.length)
      root.labelIndex = root.activeIndex
  }

  function isLocked() {
    return !!(root.shell && root.shell.sessionLocked)
  }

  function resetTaps() {
    root.tapCount = 0
    tapTimer.stop()
  }

  function reveal() {
    if (root.opened && root.presented) root.revealed = true
  }

  function openInternal() {
    if (root.opened) return true
    exitTimer.stop()
    var wasMapped = root.presented
    root.opened = true
    root.presented = true
    root.revealed = false
    root.activeIndex = -1
    root.resetTaps()
    // A fresh surface reveals once it is actually mapped (see the delegate),
    // so its first frame lands at the closed position. A surface still mapped
    // from an interrupted exit can reveal on the next turn.
    if (wasMapped) Qt.callLater(root.reveal)
    return true
  }

  function openFromTrigger() {
    if (root.isLocked()) return
    root.openInternal()
  }

  function open(payloadJson) {
    if (root.isLocked()) return false
    return root.openInternal()
  }

  function close() {
    if (!root.opened) return
    root.opened = false
    root.revealed = false
    root.activeIndex = -1
    root.resetTaps()
    if (root.closeDuration <= 0) {
      exitTimer.stop()
      root.presented = false
      return
    }
    exitTimer.interval = root.closeDuration
    exitTimer.restart()
  }

  function dismissImmediately() {
    exitTimer.stop()
    root.opened = false
    root.revealed = false
    root.presented = false
    root.activeIndex = -1
    root.resetTaps()
  }

  function handleTap() {
    if (root.isLocked()) {
      root.resetTaps()
      return
    }
    if (root.opened) {
      root.close()
      return
    }
    root.tapCount += 1
    if (root.tapCount >= 3) {
      root.resetTaps()
      root.openInternal()
      return
    }
    tapTimer.restart()
  }

  function handleCancel() {
    root.resetTaps()
  }

  function moveCursor(delta) {
    if (!root.opened || root.actions.length === 0) return
    var count = root.actions.length
    if (root.activeIndex < 0) root.activeIndex = delta > 0 ? 0 : count - 1
    else root.activeIndex = (root.activeIndex + delta + count) % count
  }

  function activateActive() {
    if (!root.opened || root.activeIndex < 0) return
    root.activate(root.activeIndex)
  }

  function activate(index) {
    if (!root.opened || root.isLocked()) return
    if (index < 0 || index >= root.actions.length) return
    var action = root.actions[index]
    root.close()
    root.runAction(action.key)
  }

  function runAction(key) {
    switch (key) {
    case "shutdown":
      Util.execArgv(["omarchy-system", "shutdown"])
      break
    case "reboot":
      Util.execArgv(["omarchy-system", "reboot"])
      break
    case "lock":
      Util.execArgv(["omarchy-system-lock"])
      break
    case "logout":
      Util.execArgv(["omarchy-system", "logout"])
      break
    case "suspend":
      // Match the system menu: suspend is a no-op while it is turned off or
      // sleep is disabled. Ask logind directly so the plugin needs no shell
      // sleep command.
      Util.execDetached("if omarchy-toggle-enabled suspend-off 2>/dev/null || omarchy-sleep-disabled 2>/dev/null; then exit 0; fi; exec busctl call org.freedesktop.login1 /org/freedesktop/login1 org.freedesktop.login1.Manager Suspend b false >/dev/null")
      break
    }
  }

  function buttonCenterY(index) {
    if (index < 0 || index >= root.actions.length) return root.railPadding + root.buttonHeight / 2
    return root.railPadding + index * (root.buttonHeight + root.buttonSpacing) + root.buttonHeight / 2
  }

  // Hyprland sends these from the Super-only trigger block installed in
  // ~/.config/hypr/bindings.lua. They are no-ops when the plugin is disabled
  // because no shortcut is registered.
  GlobalShortcut {
    appid: "io.github.yuiitsu0"
    name: "power-tab-tap"
    description: "Power Tab: tap Super"
    onPressed: root.handleTap()
  }

  GlobalShortcut {
    appid: "io.github.yuiitsu0"
    name: "power-tab-hold"
    description: "Power Tab: hold Super"
    onPressed: root.openFromTrigger()
  }

  GlobalShortcut {
    appid: "io.github.yuiitsu0"
    name: "power-tab-cancel"
    description: "Power Tab: cancel pending tap"
    onPressed: root.handleCancel()
  }

  Timer {
    id: tapTimer
    interval: root.tapWindowMs
    repeat: false
    onTriggered: root.tapCount = 0
  }

  Timer {
    id: exitTimer
    interval: 1
    repeat: false
    onTriggered: if (!root.opened) root.presented = false
  }

  Connections {
    target: root.shell
    function onSessionLockedChanged() {
      if (root.isLocked()) root.dismissImmediately()
    }
  }

  Variants {
    model: Quickshell.screens

    delegate: Component {
      PanelWindow {
        id: screenWindow
        required property var modelData

        // Prime with Exclusive when opening so Hyprland gives this surface the
        // keyboard even when reopening during an exit; settle on OnDemand so
        // pointer events on every monitor still reach that monitor's surface.
        property bool focusPrimed: false

        screen: modelData
        visible: root.presented
        color: "transparent"
        exclusionMode: ExclusionMode.Ignore
        anchors {
          top: true
          left: true
          right: true
          bottom: true
        }
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "omarchy-power-tab"
        WlrLayershell.keyboardFocus: root.opened
          ? (screenWindow.focusPrimed ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.Exclusive)
          : WlrKeyboardFocus.None

        function requestKeyFocus() {
          if (!root.opened) return
          Qt.callLater(function() {
            if (root.opened && screenWindow.visible) keyCatcher.forceActiveFocus()
          })
        }

        function beginFocusPrime() {
          if (!root.opened) return
          focusPrimed = false
          focusPrimeTimer.restart()
          requestKeyFocus()
        }

        function stopFocusPrime() {
          focusPrimeTimer.stop()
          focusPrimed = false
        }

        onVisibleChanged: if (!visible) stopFocusPrime()

        onBackingWindowVisibleChanged: {
          if (backingWindowVisible) {
            if (root.opened) {
              beginFocusPrime()
              Qt.callLater(root.reveal)
            }
          } else {
            stopFocusPrime()
          }
        }

        Timer {
          id: focusPrimeTimer
          interval: 75
          repeat: false
          onTriggered: if (root.opened) screenWindow.focusPrimed = true
        }

        Connections {
          target: root
          function onOpenedChanged() {
            if (root.opened) {
              screenWindow.beginFocusPrime()
            } else {
              screenWindow.stopFocusPrime()
            }
          }
          function onRevealedChanged() {
            if (root.opened && root.revealed) screenWindow.requestKeyFocus()
          }
        }

        // No dimming or blur behind the rail: only an invisible catcher that
        // turns a click outside the rail into a close.
        MouseArea {
          anchors.fill: parent
          enabled: root.opened
          acceptedButtons: Qt.AllButtons
          onClicked: root.close()
        }

        PanelKeyCatcher {
          id: keyCatcher
          anchors.fill: parent
          focus: root.opened
          onMoveRequested: function(dx, dy) {
            if (dy !== 0) root.moveCursor(dy)
          }
          onActivateRequested: function(modifiers) { root.activateActive() }
          onCloseRequested: root.close()
        }

        Item {
          id: motion
          width: root.railWidth
          height: root.railHeight
          x: root.rtl
            ? root.edgeGap - (root.revealed ? 0 : root.slideDistance)
            : screenWindow.width - root.edgeGap - width + (root.revealed ? 0 : root.slideDistance)
          y: Math.round((screenWindow.height - height) / 2)
          opacity: root.revealed ? 1 : 0

          Behavior on x {
            NumberAnimation {
              duration: root.revealed ? root.openDuration : root.closeDuration
              easing.type: Easing.Bezier
              easing.bezierCurve: Style.easeOut
            }
          }
          Behavior on opacity {
            NumberAnimation {
              duration: root.revealed ? root.openDuration : root.closeDuration
              easing.type: Easing.Bezier
              easing.bezierCurve: Style.easeOut
            }
          }

          BorderSurface {
            id: hoverLabel
            width: labelText.implicitWidth + Style.spacing.controlPaddingX * 2
              + contentLeftInset + contentRightInset
            height: labelText.implicitHeight + Style.spacing.controlPaddingY * 2
              + contentTopInset + contentBottomInset
            x: root.rtl ? root.railWidth + root.labelGap : -(width + root.labelGap)
            y: Math.round(root.buttonCenterY(root.labelIndex) - height / 2)
            opacity: root.revealed && root.activeIndex >= 0 && root.activeIndex < root.actions.length ? 1 : 0
            color: root.labelBackground
            borderSpec: root.labelBorderSpec
            radius: root.labelRadius

            Behavior on opacity {
              NumberAnimation {
                duration: Style.duration(100)
                easing.type: Easing.OutCubic
              }
            }

            Text {
              id: labelText
              anchors.centerIn: parent
              textFormat: Text.PlainText
              text: root.labelIndex >= 0 && root.labelIndex < root.actions.length
                ? strings.t(root.actions[root.labelIndex].labelKey) : ""
              color: root.labelTextColor
              font.family: Style.font.family
              font.pixelSize: Style.font.bodySmall
            }
          }

          BorderSurface {
            id: rail
            anchors.fill: parent
            radius: root.railRadius
            color: root.railColor
            borderSpec: root.railBorderSpec

            // Swallow clicks on the rail's padding so they neither reach the
            // outside-click catcher nor fall through to the app underneath.
            MouseArea {
              anchors.fill: parent
              enabled: root.opened
              acceptedButtons: Qt.AllButtons
              onClicked: {}
            }

            Column {
              id: buttons
              anchors.centerIn: parent
              spacing: root.buttonSpacing

              Repeater {
                model: root.actions

                delegate: Item {
                  id: button
                  required property var modelData
                  required property int index
                  readonly property bool active: root.activeIndex === index

                  width: root.buttonWidth
                  height: root.buttonHeight

                  Rectangle {
                    anchors.fill: parent
                    radius: root.buttonRadius
                    color: button.active ? Commons.Color.accent : "transparent"

                    Behavior on color {
                      ColorAnimation {
                        duration: Style.duration(120)
                        easing.type: Easing.OutCubic
                      }
                    }
                  }

                  Text {
                    anchors.centerIn: parent
                    textFormat: Text.PlainText
                    text: button.modelData.glyph
                    color: button.active ? root.activeIconColor : root.iconColor
                    font.family: Style.font.family
                    font.pixelSize: Style.font.iconLarge
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter

                    Behavior on color {
                      ColorAnimation {
                        duration: Style.duration(120)
                        easing.type: Easing.OutCubic
                      }
                    }
                  }

                  MouseArea {
                    anchors.fill: parent
                    enabled: root.opened
                    hoverEnabled: true
                    acceptedButtons: Qt.LeftButton
                    cursorShape: Qt.PointingHandCursor
                    onEntered: root.activeIndex = button.index
                    onPositionChanged: if (root.activeIndex !== button.index) root.activeIndex = button.index
                    onExited: if (root.activeIndex === button.index) root.activeIndex = -1
                    onClicked: root.activate(button.index)
                  }
                }
              }
            }
          }
        }
      }
    }
  }
}
