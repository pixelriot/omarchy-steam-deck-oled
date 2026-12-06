import QtQuick
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons

// The touch keyboard (TouchKeyboard.qml) on Omarchy's lock screen. It goes
// into a copy of the lock plugin's LockView.qml, which deck-lock-keyboard
// makes from Omarchy's own after every update, as its last child:
//
//   LockTouchKeyboard { view: root; field: inputField }
//
// TouchKeyboard talks to a shell as the boot splash's is (ui/shell.qml): a
// phase, a Password, the layouts, submit(). This stands in for it, through
// LockView's own surface: the password it is handed, the signal it reports
// edits with, the signal Enter submits with. Nothing else of the lock is
// touched; PAM, fingerprint and the lock itself stay Omarchy's.
TouchKeyboard {
  id: lockKeyboard

  // LockView, and its password field.
  required property var view
  required property Item field

  // The field stays centred: the keys go under it, and under the line a
  // broken fingerprint reader shows there, and shrink to fit.
  canLift: false
  fieldBottom: field.y + field.height + 18 + Style.font.heading * 1.5
  fontFamily: Style.font.family

  // A keyboard reads left to right in any language.
  LayoutMirroring.enabled: false
  LayoutMirroring.childrenInherit: true

  shell: QtObject {
    readonly property var colors: ({
      background: Commons.Color.lock.background,
      foreground: Commons.Color.lock.text,
      accent: Commons.Color.lock.borderActive
    })

    // Up while the field takes a password: not in the preview, nor while one
    // is being checked.
    readonly property string phase: lockKeyboard.view.inputEnabled && !lockKeyboard.view.authenticatingPassword
      ? "password" : "busy"

    readonly property QtObject password: QtObject {
      readonly property string text: lockKeyboard.view.passwordText

      // As the boot splash's Password: no control characters, and only the
      // last character can go.
      function append(typed) {
        const kept = typed.replace(/[\x00-\x1f\x7f-\x9f]/g, "")
        if (kept === "") return
        lockKeyboard.view.passwordTextEdited(text + kept)
        touchReveal()
      }

      function removeLast() {
        const characters = [...text]
        characters.pop()
        lockKeyboard.view.passwordTextEdited(characters.join(""))
        touchReveal()
      }

      // Typing keeps a shown password shown a while longer.
      function touchReveal() {
        if (lockKeyboard.shell.revealed) revealTimer.restart()
      }
    }

    // The lock's field only ever shows dots; the keyboard's eye key shows the
    // password in it instead, until 15 seconds after the last key, or the
    // field goes.
    readonly property bool canReveal: true
    property bool revealed: false

    function toggleReveal() {
      revealed = !revealed
      if (revealed) revealTimer.restart()
    }

    // Hyprland's layouts, which only rearrange the keys here (QWERTZ for de):
    // a key types what is on it, whatever layout a real keyboard is in.
    readonly property QtObject layouts: QtObject {
      property var names: ["us"]
      property int index: 0
      readonly property int count: names.length
      readonly property string label: String(names[index] ?? "us").toUpperCase()

      function next() {
        index = (index + 1) % count
      }
    }

    // As the field's own Enter (LockView's onAccepted).
    function submit() {
      const submitted = lockKeyboard.view.passwordText
      lockKeyboard.view.passwordTextEdited("")
      if (submitted.length > 0) lockKeyboard.view.submitPassword(submitted)
    }
  }

  // The field's TextInput, found rather than named: its id is LockView's own.
  property var input: null

  function findInput(item) {
    if (!item) return null
    if (item.echoMode !== undefined && item.passwordCharacter !== undefined) return item
    for (let i = 0; i < item.children.length; i++) {
      const found = findInput(item.children[i])
      if (found) return found
    }
    return null
  }

  Component.onCompleted: input = findInput(field)

  Binding {
    target: lockKeyboard.input
    property: "echoMode"
    value: TextInput.Normal
    when: lockKeyboard.input !== null && lockKeyboard.shell.revealed
  }

  Timer {
    id: revealTimer
    interval: 15000
    onTriggered: lockKeyboard.shell.revealed = false
  }

  // omarchy-system-lock switches every keyboard to the first layout as it
  // locks, so the keys start there too; a shown password hides again.
  // (A Connections, as TouchKeyboard has an onFieldUpChanged of its own.)
  Connections {
    target: lockKeyboard
    function onFieldUpChanged() {
      if (!lockKeyboard.fieldUp) {
        lockKeyboard.shell.revealed = false
        return
      }
      lockKeyboard.shell.layouts.index = 0
      layoutProbe.running = true
    }
  }

  Process {
    id: layoutProbe
    command: ["hyprctl", "getoption", "input:kb_layout", "-j"]
    stdout: StdioCollector {
      onStreamFinished: {
        try {
          const names = String(JSON.parse(text).str ?? "").split(",").map(name => name.trim()).filter(name => name !== "")
          if (names.length > 0) {
            lockKeyboard.shell.layouts.names = names
            lockKeyboard.shell.layouts.index = 0
          }
        } catch (error) {
          // Keep US.
        }
      }
    }
  }
}
