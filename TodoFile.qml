import QtQuick
import Quickshell.Io
import "model/TodoMarkdown.js" as TodoMarkdown

// One TODO.md file. FileView owns the disk round-trip; this object only
// exposes parsed tasks and refuses to overwrite a line changed since parsing.
Item {
  id: root
  visible: false

  property string filePath: ""
  property string projectName: ""
  property string content: ""
  property var tasks: []
  property string errorText: ""
  property bool loading: true
  property bool saving: false
  property bool externalChangeDuringSave: false
  property string pendingContent: ""

  signal contentUpdated()

  function adopt(value) {
    if (root.saving) return
    var next = String(value === undefined || value === null ? "" : value)
    if (next.length > 4 * 1024 * 1024) {
      root.loading = false
      root.tasks = []
      root.errorText = "TODO.md is larger than 4 MiB: " + root.projectName
      root.contentUpdated()
      return
    }
    root.content = next
    root.tasks = TodoMarkdown.parse(root.content)
    root.loading = false
    root.errorText = ""
    root.contentUpdated()
  }

  function loadFailed() {
    root.loading = false
    root.tasks = []
    root.errorText = "Could not read " + root.projectName + "/TODO.md"
    root.contentUpdated()
  }

  function toggleTask(task) {
    if (root.saving) return false
    var result = TodoMarkdown.toggleTask(root.content, task)
    if (!result.ok) {
      root.errorText = "TODO.md changed externally; reloading " + root.projectName
      fileView.reload()
      root.contentUpdated()
      return false
    }

    root.saving = true
    root.pendingContent = result.content
    root.externalChangeDuringSave = false
    fileView.setText(result.content)
    return true
  }

  function saveSucceeded() {
    if (!root.saving) return
    var next = root.pendingContent
    root.pendingContent = ""
    root.saving = false
    root.adopt(next)

    if (root.externalChangeDuringSave) {
      root.externalChangeDuringSave = false
      Qt.callLater(function() { fileView.reload() })
    }
  }

  function saveFailed() {
    root.pendingContent = ""
    root.saving = false
    root.errorText = "Could not save " + root.projectName + "/TODO.md"
    root.contentUpdated()
    Qt.callLater(function() { fileView.reload() })
  }

  FileView {
    id: fileView
    path: root.filePath
    watchChanges: true
    atomicWrites: true
    printErrors: false

    onLoaded: root.adopt(text())
    onLoadFailed: root.loadFailed()
    onSaved: root.saveSucceeded()
    onSaveFailed: root.saveFailed()
    onFileChanged: {
      if (root.saving) {
        root.externalChangeDuringSave = true
        return
      }
      reload()
    }
  }
}
