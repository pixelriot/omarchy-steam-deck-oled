import QtQuick
import QtQuick.Shapes
import Quickshell.Io
import "TouchKeyboardState.js" as TouchKeyboardState

// An on-screen keyboard for the unlock prompt and the login screen
// (Splash.qml), and through LockTouchKeyboard.qml for the lock screen, for
// machines whose only input at that screen is a touchscreen: handhelds such
// as the Steam Deck or the Legion Go, tablets, detachables without their
// keyboard.
//
// It types into the shell's Password object directly, as Splash.qml's key
// handler does, rather than faking key presses: no uinput, no keymap, and a
// key types the character on its cap whatever layout the compositor is in.
// The layout toggle only rearranges the keys (QWERTZ for de, QWERTY for the
// rest).
//
// It shows while the field is up on a machine with a touchscreen, hides as
// soon as a real keyboard types (or its own hide key is tapped), and comes
// back on the next touch. Keys show no magnified preview, so the password
// can't be read off the glass. Its icons are drawn rather than typed: the boot
// image carries one font, Noto Sans Mono, which has none of ⇧ ⌫ ⏎.
//
// Splash.qml draws it last, so it lies over the rest, and its logo makes way
// for it:
//
//   Logo { id: logo; anchors.centerIn: parent
//          anchors.verticalCenterOffset: -touchKeyboard.lift; ... }
//   ...
//   TouchKeyboard { id: touchKeyboard; shell: window.shell; fontFamily: mono.name }
Item {
  id: keyboard

  required property var shell
  property string fontFamily: ""

  readonly property var colors: shell.colors
  readonly property var password: shell.password
  readonly property var layouts: shell.layouts
  readonly property bool fieldUp: shell.phase === "password"

  // A device with INPUT_PROP_DIRECT, looked for each time the field comes up
  // (an I2C touchscreen can probe late), or any touch at all.
  property bool touchscreen: false
  // A real keyboard typed, or the hide key was tapped. A touch undoes it.
  property bool dismissed: false

  // "letters", "symbols" or "more".
  property string page: "letters"
  property bool shifted: false
  property bool capsLock: false
  property real lastShift: 0

  visible: fieldUp && touchscreen && !dismissed
  onFieldUpChanged: if (fieldUp) {
    probe.running = true
  } else {
    page = "letters"
    shifted = false
    capsLock = false
  }

  // --- Layout ------------------------------------------------------------

  readonly property string layoutName: layouts.names[layouts.index] ?? "us"

  readonly property var letterRows: layoutName === "de" ? [
    "qwertzuiopü".split(""),
    "asdfghjklöä".split(""),
    ["shift", ..."yxcvbnmß".split(""), "back"]
  ] : [
    "qwertyuiop".split(""),
    "asdfghjkl".split(""),
    ["shift", ..."zxcvbnm".split(""), "back"]
  ]
  readonly property var symbolRows: [
    "1234567890".split(""),
    ["@", "#", "$", "%", "&", "*", "-", "+", "(", ")"],
    ["more", "!", "\"", "'", ":", ";", "/", "?", "back"]
  ]
  readonly property var moreRows: [
    ["~", "`", "|", "\\", "^", "°", "€", "£", "§", "µ"],
    ["_", "=", "{", "}", "[", "]", "<", ">", ",", "."],
    ["symbols", "¡", "¿", "«", "»", "·", "¨", "´", "back"]
  ]
  readonly property var rows: page === "symbols" ? symbolRows : page === "more" ? moreRows : letterRows
  // A screen whose password field cannot show what was typed (the lock
  // screen) gets a key that does, from its shell (canReveal, revealed,
  // toggleReveal()); the boot splash has an eye of its own.
  readonly property bool canReveal: shell.canReveal ?? false
  readonly property var bottomRow: [
    page === "letters" ? "symbols" : "letters",
    ...(layouts.count > 1 ? ["layout"] : []),
    ...(canReveal ? ["reveal"] : []),
    "space",
    "hide",
    "enter"
  ]

  function weight(key) {
    switch (key) {
    case "shift": case "back": case "more": case "symbols": case "letters":
      return 1.5
    case "layout": case "reveal": return 1.25
    // The reveal key's room comes out of the space bar's.
    case "space": return canReveal ? 3.25 : 4.5
    case "hide": return 1.25
    case "enter": return 2
    }
    return 1
  }

  function rowWeight(row) {
    return row.reduce((sum, key) => sum + weight(key), 0)
  }

  // As wide as the widest row allows, at most 90px a key, and taller than
  // wide, as on a phone: up to 1.5 units and 110px a row, and no more than
  // 40% of the screen in all.
  //
  // Splash.qml centres the logo, with the field under it. While the keyboard
  // shows, both move up as far as it needs (`lift`, which Splash.qml's logo
  // takes as its offset), keeping the logo 24px off the top. Only where that
  // isn't enough do the rows get shorter, down to 34px. Without `canLift` (a
  // Splash.qml whose logo couldn't be given the offset) they only shrink.
  property bool canLift: true
  readonly property real gap: 6
  readonly property real margin: 8
  readonly property real columns: Math.max(...rows.map(rowWeight), rowWeight(bottomRow))
  readonly property real unit: Math.min((parent.width - 2 * margin + gap) / columns, 90)
  readonly property real logoHeight: Math.min(810, parent.width - 80) * 19 / 81
  // Where Splash.qml's field ends with the logo centred, and room under it
  // for a boot hook's message. Another screen (the lock screen's
  // LockTouchKeyboard) gives its own.
  property real fieldBottom: (parent.height + logoHeight) / 2 + 40 + 48 + 56
  readonly property real wantedKeyHeight: Math.min(unit * 1.5, 110, (parent.height * 0.4 - 3 * gap) / 4)
  readonly property real maxLift: canLift ? Math.max(0, (parent.height - logoHeight) / 2 - 24) : 0
  readonly property real liftNeeded: Math.min(maxLift,
    Math.max(0, fieldBottom + 4 * wantedKeyHeight + 3 * gap + margin - parent.height))
  readonly property real keyHeight: Math.max(34, Math.min(wantedKeyHeight,
    (parent.height - (fieldBottom - liftNeeded) - margin - 3 * gap) / 4))
  // How far the logo is moved up, easing along as the keyboard comes and goes.
  property real lift: visible ? liftNeeded : 0
  Behavior on lift {
    NumberAnimation { duration: 180; easing.type: Easing.OutCubic }
  }
  // What the caps are sized by: the key's shorter side.
  readonly property real capSize: Math.min(keyHeight, unit * 1.1)

  width: columns * unit - gap
  height: 4 * keyHeight + 3 * gap
  anchors.horizontalCenter: parent.horizontalCenter
  anchors.bottom: parent.bottom
  anchors.bottomMargin: margin

  // --- Typing ------------------------------------------------------------

  function label(key) {
    switch (key) {
    case "shift": case "back": case "enter": case "space": case "hide": case "reveal":
      return ""
    case "symbols": return "?123"
    case "more": return "=\\<"
    case "letters": return "ABC"
    case "layout": return layouts.label
    }
    return shifted || capsLock ? upper(key) : key
  }

  // ß has no capital a password would expect.
  function upper(key) {
    return key === "ß" ? key : key.toUpperCase()
  }

  function press(key) {
    switch (key) {
    case "shift":
      const now = Date.now()
      if (capsLock) {
        capsLock = false
        shifted = false
      } else if (shifted && now - lastShift < 400) {
        capsLock = true
      } else {
        shifted = !shifted
      }
      lastShift = now
      return
    case "back":
      edit(() => password.removeLast())
      return
    case "enter":
      shell.submit()
      return
    case "hide":
      dismissed = true
      return
    case "reveal":
      shell.toggleReveal()
      return
    case "symbols": case "more": case "letters":
      page = key
      return
    case "layout":
      layouts.next()
      password.touchReveal()
      return
    case "space":
      type(" ")
      return
    }
    type(page === "letters" && (shifted || capsLock) ? upper(key) : key)
    if (!capsLock) shifted = false
  }

  function type(text) {
    edit(() => password.append(text))
  }

  // Every change goes through here, so the screens' keyboards can tell it
  // from a real keyboard's.
  function edit(change) {
    TouchKeyboardState.setTyping(true)
    try {
      change()
    } finally {
      TouchKeyboardState.setTyping(false)
    }
  }

  // A change this keyboard (or the one on another screen) didn't make came
  // from a real keyboard: get out of its way.
  Connections {
    target: keyboard.password
    function onTextChanged() {
      if (!TouchKeyboardState.isTyping() && keyboard.password.text !== "") keyboard.dismissed = true
    }
  }

  // Any touch on the screen brings the keyboard (back), keys or not. Watched
  // from an item of its own over the whole screen, which sees a touch first
  // and passes it on: a handler on the screen itself would never see one that
  // a MouseArea on it took first, as the lock screen's does.
  Item {
    parent: keyboard.parent
    anchors.fill: parent
    z: 1

    PointHandler {
      acceptedDevices: PointerDevice.TouchScreen
      onActiveChanged: if (active) {
        keyboard.touchscreen = true
        keyboard.dismissed = false
      }
    }
  }

  // INPUT_PROP_DIRECT (bit 1 of a device's properties) marks a touchscreen,
  // as opposed to a touchpad.
  Process {
    id: probe
    running: true
    command: ["sh", "-c", "for f in /sys/class/input/input*/properties; do read -r p < \"$f\" || continue; [ $((0x${p##* } & 2)) -ne 0 ] && exit 0; done; exit 1"]
    onExited: exitCode => {
      if (exitCode === 0) keyboard.touchscreen = true
    }
  }

  // --- Drawing -----------------------------------------------------------

  Column {
    spacing: keyboard.gap

    Repeater {
      model: [...keyboard.rows, keyboard.bottomRow]

      Row {
        id: row
        required property var modelData
        spacing: keyboard.gap
        // Narrower rows sit centred, as on a phone.
        x: (keyboard.width - (keyboard.rowWeight(modelData) * keyboard.unit - keyboard.gap)) / 2

        Repeater {
          model: row.modelData

          Rectangle {
            id: key
            required property string modelData

            readonly property bool special: modelData.length > 1 && modelData !== "µ"
            readonly property bool lit: (modelData === "shift" && (keyboard.shifted || keyboard.capsLock)) || modelData === "enter"
              || (modelData === "reveal" && (keyboard.shell.revealed ?? false))

            width: keyboard.weight(modelData) * keyboard.unit - keyboard.gap
            height: keyboard.keyHeight
            radius: 6
            color: area.pressed ? keyboard.colors.accent
              : Qt.tint(keyboard.colors.background, Qt.alpha(keyboard.colors.foreground, special ? 0.16 : 0.08))
            border.width: lit ? 2 : 1
            border.color: lit ? keyboard.colors.accent : Qt.alpha(keyboard.colors.foreground, 0.25)

            KeyIcon {
              anchors.centerIn: parent
              width: Math.round(keyboard.capSize * 0.4)
              name: key.modelData
              color: area.pressed ? keyboard.colors.background : keyboard.colors.foreground
              filled: (key.modelData === "shift" && (keyboard.shifted || keyboard.capsLock))
                || (key.modelData === "reveal" && (keyboard.shell.revealed ?? false))
              bar: key.modelData === "shift" && keyboard.capsLock
            }

            Text {
              anchors.centerIn: parent
              text: keyboard.label(key.modelData)
              textFormat: Text.PlainText
              font.family: keyboard.fontFamily
              font.pixelSize: Math.round(keyboard.capSize * (key.special && text.length > 1 ? 0.3 : 0.45))
              color: area.pressed ? keyboard.colors.background : keyboard.colors.foreground
            }

            MouseArea {
              id: area
              anchors.fill: parent
              onPressed: {
                keyboard.press(key.modelData)
                if (key.modelData === "back") repeat.start()
              }
              onReleased: repeat.stop()
              onCanceled: repeat.stop()
            }

            // Holding backspace deletes on, as a real key's autorepeat does.
            Timer {
              id: repeat
              interval: 450
              repeat: true
              onTriggered: {
                interval = 70
                keyboard.edit(() => keyboard.password.removeLast())
              }
              onRunningChanged: if (!running) interval = 450
            }
          }
        }
      }
    }
  }
  // The keys' icons, on a 24x24 grid: shift (filled while on, underlined
  // while locked), backspace, enter and hide.
  component KeyIcon: Shape {
    id: icon

    property string name
    property color color
    property bool filled: false
    property bool bar: false

    readonly property var shapes: ({
      shift: [[[12, 3], [21, 12], [16, 12], [16, 19], [8, 19], [8, 12], [3, 12], [12, 3]]],
      back: [[[8, 5], [21, 5], [21, 19], [8, 19], [2, 12], [8, 5]], [[11, 9], [17, 15]], [[17, 9], [11, 15]]],
      enter: [[[20, 5], [20, 14], [5, 14]], [[9, 10], [5, 14], [9, 18]]],
      hide: [[[6, 9], [12, 15], [18, 9]]],
      // The pupil first, so it fills while the password shows.
      reveal: [[[15, 12], [14.1, 14.1], [12, 15], [9.9, 14.1], [9, 12], [9.9, 9.9], [12, 9], [14.1, 9.9], [15, 12]],
        [[2, 12], [5, 8.5], [8.5, 6.5], [12, 6], [15.5, 6.5], [19, 8.5], [22, 12], [19, 15.5], [15.5, 17.5], [12, 18], [8.5, 17.5], [5, 15.5], [2, 12]]]
    })
    readonly property var lines: (shapes[name] ?? []).concat(bar ? [[[8, 22], [16, 22]]] : [])

    function points(line) {
      return line.map(p => Qt.point(p[0] * width / 24, p[1] * width / 24))
    }

    visible: lines.length > 0
    height: width
    preferredRendererType: Shape.CurveRenderer

    // The outline, which shift fills while it is on.
    ShapePath {
      strokeColor: icon.color
      strokeWidth: Math.max(1.5, icon.width / 12)
      fillColor: icon.filled ? icon.color : "transparent"
      joinStyle: ShapePath.RoundJoin
      capStyle: ShapePath.RoundCap
      PathPolyline { path: icon.lines.length > 0 ? icon.points(icon.lines[0]) : [] }
    }

    ShapePath {
      strokeColor: icon.color
      strokeWidth: Math.max(1.5, icon.width / 12)
      fillColor: "transparent"
      joinStyle: ShapePath.RoundJoin
      capStyle: ShapePath.RoundCap
      PathMultiline { paths: icon.lines.slice(1).map(line => icon.points(line)) }
    }
  }
}
