// NotificationSettings — the cross-restart backstop for the DND preference:
// notifications.json under the state dir, hydrated into Service's
// PersistentProperties (`persisted`) on startup and written back through a
// debounced save. The in-process copy stays on Service.

import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons

import "NotificationLogic.js" as NotificationLogic

Item {
  id: settings

  required property Item service
  // Service's PersistentProperties holding doNotDisturb.
  required property var persisted

  // ---------------------------------------------------- settings persistence

  FileView {
    id: settingsFile
    path: settings.service.settingsPath
    watchChanges: false
    atomicWrites: true
    printErrors: false
    onLoaded: settings.loadSettings(text())
    // First-run: the file doesn't exist yet. Without this branch,
    // `settingsLoaded` stays false forever and `scheduleSettingsSave` becomes
    // a no-op — so the file is never created and the DND preference vanishes
    // on shell restart.
    onLoadFailed: settings.loadSettings("")
  }

  Timer {
    id: settingsSaveTimer
    interval: 200
    repeat: false
    onTriggered: settings.flushSettings()
  }

  function scheduleSettingsSave() {
    if (!settings.settingsLoaded) return
    settingsSaveTimer.restart()
  }

  property bool settingsLoaded: false

  // Re-read the file (startup, once mkdir has had a tick).
  function reload() {
    settingsFile.reload()
  }

  function loadSettings(raw) {
    // FileView can fire onLoaded more than once during startup — the implicit
    // preload when `path` resolves, plus the explicit `settingsFile.reload()`
    // (reload(), from Service's Component.onCompleted) can both end up calling here.
    if (settings.settingsLoaded) return

    var parsed = NotificationLogic.parseSettings(raw)
    if (parsed.error) console.warn("notifications: settings parse failed:", parsed.errorMessage || "")

    if (parsed.dnd !== null) {
      settings.service._hydrating = true
      settings.persisted.doNotDisturb = parsed.dnd
      settings.service._hydrating = false
    }

    settings.settingsLoaded = true
    // Versions before the history moved into its own directory kept every
    // notification in here. Rewrite once so that dead payload doesn't sit in
    // the file until the next DND toggle happens to clear it.
    if (parsed.legacy) settings.scheduleSettingsSave()
  }

  function flushSettings() {
    settingsFile.setText(JSON.stringify({ version: 3, dnd: settings.persisted.doNotDisturb }, null, 2) + "\n")
  }
}
