pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io

// Discovery and file lifetimes live here so Panel.qml can remain a view over a
// stable, small model. The scanner is deliberately fixed to direct project
// children and never accepts a path from the shell configuration.
Item {
  id: root
  visible: false

  readonly property string home: Quickshell.env("HOME") || ""
  readonly property string projectsDir: home === "" ? "" : home + "/Projects"
  property int refreshIntervalSec: 30

  property var filePaths: []
  property var projects: []
  property int openCount: 0
  property string errorText: ""
  property bool scanning: false
  property bool scanQueued: false
  property bool scanOutputDone: true
  property bool scanProcessDone: true
  property bool scanExited: true
  property string scanOutput: ""
  property string scanStderr: ""
  property int scanExitCode: 0

  signal storeUpdated()

  function refresh(force) {
    if (root.projectsDir === "") {
      root.errorText = "HOME is not available; cannot scan Projects"
      root.storeUpdated()
      return
    }
    if (root.scanning) {
      root.scanQueued = true
      return
    }
    root.startScan()
  }

  function startScan() {
    root.scanning = true
    root.scanQueued = false
    root.scanOutputDone = false
    root.scanProcessDone = false
    root.scanExited = false
    root.scanOutput = ""
    root.scanStderr = ""
    root.scanExitCode = 0
    scanProcess.command = [
      "/usr/bin/find", root.projectsDir,
      "-mindepth", "2", "-maxdepth", "2",
      "-type", "f", "-name", "TODO.md", "-print0"
    ]
    scanProcess.running = true
  }

  function maybeFinishScan() {
    if (!root.scanning || !root.scanOutputDone || !root.scanProcessDone) return
    root.scanning = false
    scanFallback.stop()

    if (root.scanExitCode !== 0) {
      var detail = root.scanStderr.replace(/\s+/g, " ").trim()
      root.errorText = detail === "" ? "Could not scan ~/Projects" : detail
    } else if (root.scanOutput.length > 1024 * 1024) {
      root.errorText = "Project scan returned too much data"
    } else {
      root.errorText = ""
      root.applyListing(root.scanOutput)
    }

    root.storeUpdated()
    if (root.scanQueued) Qt.callLater(function() { root.refresh(false) })
  }

  function safeTodoPath(path) {
    var value = String(path || "")
    var prefix = root.projectsDir + "/"
    if (value.indexOf(prefix) !== 0 || value.indexOf("\0") !== -1) return false
    var relative = value.substring(prefix.length).split("/")
    return relative.length === 2 && relative[0] !== ""
      && relative[0] !== "." && relative[0] !== ".." && relative[1] === "TODO.md"
  }

  function applyListing(output) {
    var found = []
    var values = String(output || "").split("\0")
    for (var i = 0; i < values.length; i++) {
      var path = values[i]
      if (root.safeTodoPath(path)) found.push(path)
    }
    found.sort()
    if (JSON.stringify(found) !== JSON.stringify(root.filePaths)) root.filePaths = found
  }

  function projectNameFor(path) {
    var prefix = root.projectsDir + "/"
    var relative = String(path || "").indexOf(prefix) === 0
      ? String(path).substring(prefix.length) : String(path || "")
    return relative.split("/")[0]
  }

  function rebuildProjects() {
    var next = []
    var totalOpen = 0
    var errors = []

    for (var i = 0; i < fileInstantiator.count; i++) {
      var file = fileInstantiator.objectAt(i)
      if (!file) continue
      if (file.errorText !== "") errors.push(file.errorText)

      var openTasks = []
      var allTasks = Array.isArray(file.tasks) ? file.tasks : []
      for (var j = 0; j < allTasks.length; j++) {
        if (!allTasks[j].checked) openTasks.push(allTasks[j])
      }
      totalOpen += openTasks.length

      // Completed-only files disappear from the panel, while their FileView
      // stays alive so a newly added task can reappear without a rescan.
      if (openTasks.length > 0 || file.errorText !== "") {
        next.push({
          path: file.filePath,
          name: file.projectName,
          file: file,
          tasks: openTasks,
          openCount: openTasks.length,
          loading: file.loading,
          errorText: file.errorText
        })
      }
    }

    next.sort(function(a, b) { return a.name.localeCompare(b.name) })
    root.projects = next
    root.openCount = totalOpen
    root.errorText = errors.length === 0 ? "" : errors.join("\n")
    root.storeUpdated()
  }

  function toggleTask(file, task) {
    return !!file && typeof file.toggleTask === "function" && file.toggleTask(task)
  }

  Process {
    id: scanProcess
    running: false

    onExited: function(exitCode) {
      root.scanExitCode = exitCode
      root.scanExited = true
      root.scanProcessDone = true
      root.maybeFinishScan()
    }

    // A missing executable can drop running without emitting exited in
    // Quickshell. The short fallback only starts after the process stopped, so
    // a normal scan still gets its real exit code first.
    onRunningChanged: if (!running && root.scanning) scanFallback.restart()

    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        root.scanOutput = text
        root.scanOutputDone = true
        root.maybeFinishScan()
      }
    }

    stderr: StdioCollector {
      waitForEnd: true
      onStreamFinished: root.scanStderr = String(text || "")
    }
  }

  Timer {
    id: scanFallback
    interval: 350
    repeat: false
    onTriggered: {
      if (!root.scanning) return
      if (!root.scanExited) root.scanExitCode = 127
      root.scanProcessDone = true
      root.scanOutputDone = true
      root.maybeFinishScan()
    }
  }

  Timer {
    interval: Math.max(10, Number(root.refreshIntervalSec) || 30) * 1000
    running: true
    repeat: true
    triggeredOnStart: true
    onTriggered: root.refresh(false)
  }

  Instantiator {
    id: fileInstantiator
    model: root.filePaths

    delegate: TodoFile {
      required property string modelData
      filePath: modelData
      projectName: root.projectNameFor(modelData)
      onContentUpdated: root.rebuildProjects()
    }

    onObjectAdded: root.rebuildProjects()
    onObjectRemoved: root.rebuildProjects()
  }

  Component.onCompleted: root.refresh(true)
}
