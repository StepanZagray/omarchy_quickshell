// NotificationIpc — the `notifications` IpcHandler (DND, history replay,
// dismiss/invoke). A thin front: every call lands on Service.

import QtQuick
import Quickshell
import Quickshell.Io

Item {
  id: ipc

  required property Item service

  // ---------------------------------------------------- IPC

  IpcHandler {
    target: "notifications"

    function dndState(): string {
      return ipc.service.doNotDisturb ? "on" : "off"
    }

    function toggleDnd(): string {
      ipc.service.setDoNotDisturb(!ipc.service.doNotDisturb)
      return dndState()
    }

    function setDnd(value: string): string {
      var v = String(value || "").toLowerCase()
      var on = v === "true" || v === "1" || v === "on" || v === "yes"
      ipc.service.setDoNotDisturb(on)
      return dndState()
    }

    function isDnd(): string {
      return dndState()
    }

    // Replay the notifications that have been moved into the history dir.
    function showHistory(): string {
      return ipc.service.showRecentHistory()
    }

    // `clear` forgets the recorded history; the toasts on screen stay put.
    function clear(): string {
      ipc.service.clearHistory()
      return "ok"
    }

    function dismissAll(): string {
      ipc.service.clearPanels()
      return "ok"
    }

    // Dismiss the most recent panel.
    function dismissOne(): string {
      if (ipc.service.panelModel.count === 0) return "none"
      ipc.service.dismissPanel(0)
      return "ok"
    }

    // Fire the default action on the most recent panel, then dismiss it.
    function invokeLast(): string {
      if (ipc.service.panelModel.count === 0) return "none"
      ipc.service.invokePanelDefault(0)
      return "ok"
    }

    // Take a toast off the screen by summary substring, used by the
    // first-run notifications once their action has been clicked.
    function dismiss(summary: string): string {
      var needle = String(summary || "")
      if (!needle) return "none"
      var hit = false
      for (var i = ipc.service.panelModel.count - 1; i >= 0; i--) {
        var row = ipc.service.panelModel.get(i)
        if (row && String(row.summary || "").indexOf(needle) !== -1) {
          ipc.service.dismissPanel(i)
          hit = true
        }
      }
      return hit ? "ok" : "none"
    }

    function ping(): string { return "ok" }
  }
}
