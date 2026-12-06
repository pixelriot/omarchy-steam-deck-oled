.pragma library

// Shared by every screen's TouchKeyboard: whether the password is changing
// because one of them typed, rather than a real keyboard. A library, so there
// is one copy per shell, and so it needs no qmldir: the lock screen's plugin
// folder has none, and a QML singleton without one is not a singleton.
var typing = false

function setTyping(value) {
  typing = value
}

function isTyping() {
  return typing
}
