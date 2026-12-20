pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io

// Discovery and file lifetimes live here so Panel.qml can remain a view over a
// stable, small model. The scanner is fixed to ~/Documents/Brain (Inbox.md and
// unfinished project notes under Projects/).
Item {
  id: root
  visible: false

  readonly property string home: Quickshell.env("HOME") || ""
  readonly property string vaultDir: home === "" ? "" : home + "/Documents/Brain"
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
    if (root.vaultDir === "") {
      root.errorText = "HOME is not available; cannot scan Brain vault"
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
      "/usr/bin/find", root.vaultDir,
      "-mindepth", "1", "-maxdepth", "4",
      "(",
        "-name", ".obsidian", "-o",
        "-name", ".trash", "-o",
        "-name", ".pandoc", "-o",
        "-name", "Archive", "-o",
        "-name", "Attachments", "-o",
        "-name", "Knowledge", "-o",
        "-name", "Reading notes", "-o",
        "-name", "Templates",
      ")", "-prune", "-o",
      "-type", "f", "-name", "*.md", "-print0"
    ]
    scanProcess.running = true
  }

  function maybeFinishScan() {
    if (!root.scanning || !root.scanOutputDone || !root.scanProcessDone) return
    root.scanning = false
    scanFallback.stop()

    if (root.scanExitCode !== 0) {
      var detail = root.scanStderr.replace(/\s+/g, " ").trim()
      root.errorText = detail === "" ? "Could not scan ~/Documents/Brain" : detail
    } else if (root.scanOutput.length > 1024 * 1024) {
      root.errorText = "Brain scan returned too much data"
    } else {
      root.errorText = ""
      root.applyListing(root.scanOutput)
    }

    root.storeUpdated()
    if (root.scanQueued) Qt.callLater(function() { root.refresh(false) })
  }

  function relativePathFor(path) {
    var value = String(path || "")
    var prefix = root.vaultDir + "/"
    if (value.indexOf(prefix) !== 0) return ""
    return value.substring(prefix.length)
  }

  function safeTodoPath(path) {
    var value = String(path || "")
    if (value.indexOf("\0") !== -1) return false
    var rel = root.relativePathFor(value)
    if (rel === "" || rel.slice(-3) !== ".md") return false
    if (rel === "Inbox.md") return true
    if (rel.indexOf("Projects/") !== 0) return false
    var segments = rel.split("/")
    if (segments.length < 2 || segments.length > 3) return false
    for (var i = 0; i < segments.length; i++) {
      if (segments[i] === "" || segments[i] === "." || segments[i] === "..") return false
    }
    return true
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
    var rel = root.relativePathFor(path)
    if (rel === "Inbox.md") return "Inbox"
    var parts = rel.split("/")
    var filename = parts[parts.length - 1] || rel
    return filename.slice(-3) === ".md" ? filename.slice(0, -3) : filename
  }

  function obsidianFileFor(path) {
    var rel = root.relativePathFor(path)
    return rel.slice(-3) === ".md" ? rel.slice(0, -3) : rel
  }

  function rebuildProjects() {
    var next = []
    var totalOpen = 0
    var errors = []

    for (var i = 0; i < fileInstantiator.count; i++) {
      var file = fileInstantiator.objectAt(i)
      if (!file) continue
      if (file.errorText !== "") errors.push(file.errorText)

      var fm = file.frontmatter && typeof file.frontmatter === "object" ? file.frontmatter : {}
      var isInbox = file.isInbox === true
      if (!isInbox) {
        if (String(fm.type || "").toLowerCase() !== "project") continue
        // Operon project statuses are "<Pipeline>.<Status>"; plain "active" is the pre-Operon value.
        var status = String(fm.status || "active").toLowerCase()
        if (/\.(finished|dropped|cancelled|done)$/.test(status)) continue
      }

      var openTasks = []
      var allTasks = Array.isArray(file.tasks) ? file.tasks : []
      for (var j = 0; j < allTasks.length; j++) {
        var section = String(allTasks[j].section || "").toLowerCase()
        // Project notes keep tasks under "## Tasks"; the Inbox's "## Recurring" holds Operon's weekly review.
        if (isInbox ? section === "recurring" : section !== "tasks") continue
        if (!allTasks[j].checked) openTasks.push(allTasks[j])
      }
      totalOpen += openTasks.length

      if (openTasks.length > 0 || file.errorText !== "") {
        // Operon priorities are letters S, A..F (S highest); older notes used 1-3.
        var prioRaw = String(fm.priority || "").trim().toUpperCase()
        var letterPrio = prioRaw.length === 1 ? "SABCDEF".indexOf(prioRaw) + 1 : 0
        var parsedPrio = isInbox ? 0 : (letterPrio > 0 ? letterPrio : parseInt(prioRaw, 10))
        var priority = isFinite(parsedPrio) ? parsedPrio : 9
        next.push({
          path: file.filePath,
          obsidianFile: root.obsidianFileFor(file.filePath),
          name: file.projectName,
          priority: priority,
          isInbox: isInbox,
          nextStep: openTasks.length > 0 ? String(openTasks[0].text || "") : "",
          file: file,
          tasks: openTasks,
          openCount: openTasks.length,
          loading: file.loading,
          errorText: file.errorText
        })
      }
    }

    next.sort(function(a, b) {
      if (a.priority !== b.priority) return a.priority - b.priority
      return a.name.localeCompare(b.name)
    })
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
      relativePath: root.relativePathFor(modelData)
      projectName: root.projectNameFor(modelData)
      isInbox: relativePath === "Inbox.md"
      onContentUpdated: root.rebuildProjects()
    }

    onObjectAdded: root.rebuildProjects()
    onObjectRemoved: root.rebuildProjects()
  }

  Component.onCompleted: root.refresh(true)
}
