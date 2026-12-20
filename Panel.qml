pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell.Io
import qs.Commons
import qs.Ui

Panel {
  id: root
  moduleName: "oameye.project-todos"
  ipcTarget: "oameye.project-todos"
  manageIpc: false

  readonly property var barIdentity: root
  readonly property color foreground: Color.popups.text
  readonly property color dim: Qt.darker(foreground, 1.55)
  readonly property color accent: Color.accent
  readonly property color urgent: bar ? bar.urgent : Color.urgent
  readonly property string fontFamily: bar ? bar.fontFamily : Style.font.family
  readonly property string taskIcon: String.fromCodePoint(0xf096)
  readonly property string barIcon: String.fromCodePoint(0xf00c)

  readonly property int openCount: store.openCount
  readonly property int projectCount: store.projects.length
  readonly property var configuredCollapsedProjects: {
    var value = setting("collapsedProjects", [])
    return value instanceof Array ? value : []
  }
  readonly property bool allCollapsed: projectCount > 0
    && collapsedCount === projectCount
  readonly property int collapsedCount: {
    var count = 0
    for (var i = 0; i < store.projects.length; i++)
      if (isCollapsed(store.projects[i].path)) count++
    return count
  }

  property string query: ""
  property var visibleRows: []
  property int selectedIndex: -1

  readonly property int listViewportHeight: {
    if (visibleRows.length === 0) return Style.space(150)
    return Math.min(Style.space(380), Math.max(Style.space(110), visibleRows.length * Style.space(40)))
  }
  readonly property int desiredPanelHeight: Style.space(128) + listViewportHeight
    + (store.errorText !== "" ? Style.space(60) : 0)

  function refresh(force) { store.refresh(force === true) }

  function contains(value, needle) {
    return String(value || "").toLowerCase().indexOf(needle) !== -1
  }

  function isCollapsed(path) {
    return configuredCollapsedProjects.indexOf(String(path)) !== -1
  }

  function rebuildRows() {
    var needle = root.query.trim().toLowerCase()
    var result = []

    for (var i = 0; i < store.projects.length; i++) {
      var project = store.projects[i]
      var projectMatches = needle === "" || contains(project.name, needle)
      var matchingTasks = []
      for (var j = 0; j < project.tasks.length; j++) {
        var task = project.tasks[j]
        if (projectMatches || contains(task.text, needle)) matchingTasks.push(task)
      }
      if (needle !== "" && !projectMatches && matchingTasks.length === 0) continue

      var collapsed = root.isCollapsed(project.path)
      result.push({
        type: "project",
        projectPath: project.path,
        obsidianFile: project.obsidianFile,
        projectName: project.name,
        priority: project.priority,
        isInbox: project.isInbox,
        openCount: project.openCount,
        collapsed: collapsed
      })

      if (!collapsed) {
        for (var k = 0; k < matchingTasks.length; k++) {
          result.push({
            type: "task",
            projectPath: project.path,
            obsidianFile: project.obsidianFile,
            projectName: project.name,
            file: project.file,
            task: matchingTasks[k]
          })
        }
      }
    }

    root.visibleRows = result
    root.clampSelection()
  }

  function clampSelection() {
    if (visibleRows.length === 0) {
      selectedIndex = -1
      return
    }
    selectedIndex = Math.max(0, Math.min(selectedIndex < 0 ? 0 : selectedIndex,
                                         visibleRows.length - 1))
    Qt.callLater(function() {
      if (selectedIndex >= 0 && selectedIndex < taskList.count)
        taskList.positionViewAtIndex(selectedIndex, ListView.Contain)
    })
  }

  function moveSelection(delta) {
    if (visibleRows.length === 0) return
    selectedIndex = Math.max(0, Math.min(visibleRows.length - 1,
                                         (selectedIndex < 0 ? 0 : selectedIndex) + delta))
    taskList.positionViewAtIndex(selectedIndex, ListView.Contain)
  }

  function horizontalAction(delta) {
    if (selectedIndex < 0 || selectedIndex >= visibleRows.length) return
    var row = visibleRows[selectedIndex]
    if (row.type !== "project") return
    if (delta < 0 && !row.collapsed) toggleProject(row.projectPath)
    else if (delta > 0 && row.collapsed) toggleProject(row.projectPath)
  }

  function activateSelection() {
    if (selectedIndex < 0 || selectedIndex >= visibleRows.length) return
    var row = visibleRows[selectedIndex]
    if (row.type === "project") toggleProject(row.projectPath)
    else store.toggleTask(row.file, row.task)
  }

  function collapsedPaths() {
    var result = []
    for (var i = 0; i < configuredCollapsedProjects.length; i++) {
      var path = String(configuredCollapsedProjects[i] || "")
      if (path !== "" && result.indexOf(path) === -1) result.push(path)
    }
    return result
  }

  function persistSettings(values) {
    var entry = { id: root.moduleName }
    var current = root.settings && typeof root.settings === "object" ? root.settings : {}
    for (var existing in current) if (existing !== "id") entry[existing] = current[existing]
    for (var key in values) entry[key] = values[key]

    root.settings = entry
    if (root.bar && root.bar.shell && typeof root.bar.shell.updateEntryInline === "function")
      root.bar.shell.updateEntryInline(root.moduleName, entry)
  }

  function setCollapsed(path, collapsed) {
    var next = collapsedPaths()
    var index = next.indexOf(String(path))
    if (collapsed && index === -1) next.push(String(path))
    if (!collapsed && index !== -1) next.splice(index, 1)
    next.sort()
    persistSettings({ collapsedProjects: next })
  }

  function toggleProject(path) { setCollapsed(path, !isCollapsed(path)) }

  function collapseAll() {
    var next = []
    for (var i = 0; i < store.projects.length; i++) next.push(store.projects[i].path)
    next.sort()
    persistSettings({ collapsedProjects: next })
  }

  function expandAll() { persistSettings({ collapsedProjects: [] }) }

  function toggleCollapseAll() { allCollapsed ? expandAll() : collapseAll() }

  function clearSearch() {
    root.query = ""
    searchField.text = ""
  }

  function openInObsidian(obsidianFile) {
    var target = String(obsidianFile || "")
    var uri = target === ""
      ? "obsidian://open?vault=Brain"
      : "obsidian://open?vault=Brain&file=" + encodeURIComponent(target)
    openObsidianProcess.command = ["/usr/bin/xdg-open", uri]
    openObsidianProcess.running = true
    root.close()
  }

  function openSelectionInObsidian() {
    if (selectedIndex >= 0 && selectedIndex < visibleRows.length) {
      var row = visibleRows[selectedIndex]
      if (row && row.obsidianFile) {
        openInObsidian(row.obsidianFile)
        return
      }
    }
    openInObsidian("")
  }

  Process {
    id: openObsidianProcess
    running: false
  }

  readonly property color barColor: openCount > 0
    ? (bar ? bar.barForeground : Color.foreground)
    : (bar ? Qt.darker(bar.barForeground, 1.35) : dim)
  readonly property string barTooltip: {
    if (store.errorText !== "") return "Project TODOs: " + store.errorText.split("\n")[0]
    if (openCount === 0) return "Project TODOs: all caught up"
    return openCount + " open task" + (openCount === 1 ? "" : "s")
      + " in " + projectCount + " project" + (projectCount === 1 ? "" : "s")
  }

  readonly property real openPanelIndicatorWidth: Math.round(button.implicitWidth)

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  WidgetButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: root.barIcon
    labelVisible: false
    fixedWidth: root.bar && root.bar.vertical
      ? -1 : contentRow.implicitWidth + button.scaledHorizontalMargin * 2
    foreground: root.barColor
    tooltipText: root.barTooltip

    onPressed: function(buttonCode) {
      if (buttonCode === Qt.MiddleButton) root.refresh(true)
      else if (buttonCode === Qt.RightButton) root.toggleCollapseAll()
      else root.toggle()
    }

    Row {
      id: contentRow
      x: Math.round((parent.width - contentRow.implicitWidth) / 2)
      anchors.verticalCenter: parent.verticalCenter
      spacing: 0

      Text {
        text: root.barIcon
        textFormat: Text.PlainText
        color: button.foreground
        font.family: root.fontFamily
        font.pixelSize: button.fontSize
        renderType: Text.NativeRendering
        verticalAlignment: Text.AlignVCenter
      }

    }
  }

  TodoStore {
    id: store
    refreshIntervalSec: Math.max(10, Number(root.setting("refreshIntervalSec", 30)) || 30)
  }

  Connections {
    target: store
    function onStoreUpdated() { root.rebuildRows() }
  }

  onQueryChanged: rebuildRows()
  onConfiguredCollapsedProjectsChanged: rebuildRows()

  onOpenedChanged: if (opened) {
    selectedIndex = visibleRows.length > 0 ? 0 : -1
    taskList.positionViewAtBeginning()
    refresh(false)
    Qt.callLater(function() { keyCatcher.forceActiveFocus() })
  }

  IpcHandler {
    target: root.ipcTarget
    function open(): void { root.open() }
    function close(): void { root.close() }
    function show(): void { root.open() }
    function hide(): void { root.close() }
    function toggle(): void { root.toggle() }
    function refresh(): string { root.refresh(true); return "ok" }
    function collapseAll(): string { root.collapseAll(); return "ok" }
  }

  KeyboardPanel {
    id: panel
    anchorItem: button
    owner: root.barIdentity
    bar: root.bar
    open: root.opened
    focusTarget: keyCatcher
    contentWidth: panel.fittedContentWidth(Style.space(430))
    contentHeight: panel.fittedContentHeight(root.desiredPanelHeight, Style.space(650))

    PanelKeyCatcher {
      id: keyCatcher
      anchors.fill: parent
      blocked: searchField.activeFocus

      onMoveRequested: function(dx, dy) {
        if (dx !== 0) root.horizontalAction(dx)
        else root.moveSelection(dy)
      }
      onActivateRequested: root.activateSelection()
      onCloseRequested: root.close()
      onTextKey: function(text) {
        if (text === "r" || text === "R") root.refresh(true)
        else if (text === "o" || text === "O") root.openSelectionInObsidian()
      }

      ColumnLayout {
        id: column
        anchors.fill: parent
        spacing: Style.space(9)

        PanelHero {
          Layout.fillWidth: true
          title: "Brain TODOs"
          meta: store.scanning ? "Scanning ~/Documents/Brain" : (openCount + " open across " + projectCount + " active projects")
          foreground: root.foreground
          fontFamily: root.fontFamily
          iconComponent: Component {
            Text {
              text: String.fromCodePoint(0xf00c)
              color: root.accent
              font.family: root.fontFamily
              font.pixelSize: Style.font.display
            }
          }
        }

        RowLayout {
          Layout.fillWidth: true
          spacing: Style.space(6)

          TextField {
            id: searchField
            Layout.fillWidth: true
            placeholderText: "Search projects and tasks"
            activeFocusOnPress: true
            onTextEdited: root.query = text
            Keys.priority: Keys.BeforeItem
            Keys.onPressed: function(event) {
              if (event.key === Qt.Key_Escape) {
                if (root.query !== "") root.clearSearch()
                else root.close()
                event.accepted = true
              }
            }
          }

          PanelActionButton {
            iconText: String.fromCodePoint(0xf08e)
            tooltipText: "Open Brain in Obsidian"
            foreground: root.dim
            hoverColor: root.foreground
            fontFamily: root.fontFamily
            fontSize: Style.font.caption
            size: Style.space(24)
            onClicked: root.openInObsidian("")
          }

          PanelActionButton {
            iconText: String.fromCodePoint(0xf021)
            tooltipText: "Refresh Brain tasks"
            foreground: root.dim
            hoverColor: root.foreground
            fontFamily: root.fontFamily
            fontSize: Style.font.caption
            size: Style.space(24)
            onClicked: root.refresh(true)
          }

          PanelActionButton {
            iconText: String.fromCodePoint(0xf00d)
            tooltipText: "Close"
            foreground: root.dim
            hoverColor: root.foreground
            fontFamily: root.fontFamily
            fontSize: Style.font.caption
            size: Style.space(24)
            onClicked: root.close()
          }
        }

        RowLayout {
          Layout.fillWidth: true
          spacing: Style.space(8)

          Text {
            Layout.fillWidth: true
            text: root.query.trim() === "" ? "Open tasks" : visibleRows.length + " matching rows"
            textFormat: Text.PlainText
            color: root.dim
            font.family: root.fontFamily
            font.pixelSize: Style.font.caption
          }

          BorderSurface {
            id: collapseButton
            implicitWidth: collapseText.implicitWidth + Style.space(16)
            implicitHeight: Math.max(Style.space(24), Style.font.caption + Style.space(8))
            radius: Style.cornerRadius
            color: collapseMouse.containsMouse ? Style.hoverFillFor(root.foreground, root.accent) : "transparent"
            borderSpec: Border.controlSpec("normal", root.foreground, root.accent)

            Text {
              id: collapseText
              anchors.centerIn: parent
              text: root.allCollapsed ? "Expand all" : "Collapse all"
              textFormat: Text.PlainText
              color: root.foreground
              font.family: root.fontFamily
              font.pixelSize: Style.font.caption
            }

            MouseArea {
              id: collapseMouse
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onClicked: root.toggleCollapseAll()
            }
          }
        }

        BorderSurface {
          Layout.fillWidth: true
          visible: store.errorText !== ""
          implicitHeight: errorText.implicitHeight + Style.space(18)
          color: Util.alpha(root.urgent, 0.10)
          borderSpec: Border.flat(Util.alpha(root.urgent, 0.35), 1)
          radius: Style.cornerRadius

          Text {
            id: errorText
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            anchors.leftMargin: Style.space(10)
            anchors.rightMargin: Style.space(10)
            text: store.errorText
            textFormat: Text.PlainText
            color: root.urgent
            font.family: root.fontFamily
            font.pixelSize: Style.font.caption
            wrapMode: Text.WordWrap
          }
        }

        Item {
          id: listViewport
          Layout.fillWidth: true
          Layout.preferredHeight: root.listViewportHeight
          Layout.minimumHeight: Style.space(80)

          ListView {
            id: taskList
            anchors.fill: parent
            clip: true
            spacing: Style.space(5)
            model: root.visibleRows
            currentIndex: root.selectedIndex
            boundsBehavior: Flickable.StopAtBounds
            interactive: contentHeight > height
            ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

            onCurrentIndexChanged: {
              if (currentIndex >= 0) positionViewAtIndex(currentIndex, ListView.Contain)
            }

            delegate: Item {
              id: rowDelegate
              required property int index
              readonly property var rowData: index >= 0 && index < root.visibleRows.length
                ? root.visibleRows[index] : null
              readonly property bool projectRow: !rowData || rowData.type === "project"
              width: taskList.width
              height: projectRow ? projectSurface.implicitHeight : taskSurface.implicitHeight

              CursorSurface {
                id: projectSurface
                visible: rowDelegate.projectRow
                width: parent.width
                implicitHeight: projectContent.implicitHeight + Style.space(8)
                height: implicitHeight
                hasCursor: root.selectedIndex === rowDelegate.index
                foreground: root.foreground
                accent: root.accent

                RowLayout {
                  id: projectContent
                  anchors.left: parent.left
                  anchors.right: parent.right
                  anchors.verticalCenter: parent.verticalCenter
                  anchors.leftMargin: Style.space(9)
                  anchors.rightMargin: Style.space(9)
                  spacing: Style.space(8)

                  Text {
                    text: rowDelegate.rowData && rowDelegate.rowData.collapsed ? ">" : "v"
                    textFormat: Text.PlainText
                    color: root.accent
                    font.family: root.fontFamily
                    font.pixelSize: Style.font.body
                    font.bold: true
                  }

                  Text {
                    Layout.fillWidth: true
                    text: rowDelegate.rowData ? rowDelegate.rowData.projectName : ""
                    textFormat: Text.PlainText
                    color: root.foreground
                    font.family: root.fontFamily
                    font.pixelSize: Style.font.body
                    font.bold: true
                    elide: Text.ElideRight
                  }

                  Text {
                    visible: !!rowDelegate.rowData && !rowDelegate.rowData.isInbox
                      && rowDelegate.rowData.priority >= 1 && rowDelegate.rowData.priority <= 7
                    text: rowDelegate.rowData ? "SABCDEF".charAt(rowDelegate.rowData.priority - 1) : ""
                    textFormat: Text.PlainText
                    color: rowDelegate.rowData && rowDelegate.rowData.priority <= 2 ? root.accent : root.dim
                    font.family: root.fontFamily
                    font.pixelSize: Style.font.caption
                    font.bold: rowDelegate.rowData && rowDelegate.rowData.priority <= 2
                  }

                  Text {
                    text: rowDelegate.rowData ? rowDelegate.rowData.openCount + " open" : ""
                    textFormat: Text.PlainText
                    color: root.dim
                    font.family: root.fontFamily
                    font.pixelSize: Style.font.caption
                  }
                }

                MouseArea {
                  anchors.fill: parent
                  acceptedButtons: Qt.LeftButton | Qt.RightButton
                  hoverEnabled: true
                  cursorShape: Qt.PointingHandCursor
                  onEntered: root.selectedIndex = rowDelegate.index
                  onClicked: function(mouse) {
                    if (!rowDelegate.rowData) return
                    if (mouse.button === Qt.RightButton)
                      root.openInObsidian(rowDelegate.rowData.obsidianFile)
                    else
                      root.toggleProject(rowDelegate.rowData.projectPath)
                  }
                }
              }

              CursorSurface {
                id: taskSurface
                visible: !rowDelegate.projectRow
                width: parent.width
                implicitHeight: Math.max(Style.space(34), taskContent.implicitHeight + Style.space(8))
                height: implicitHeight
                hasCursor: root.selectedIndex === rowDelegate.index
                foreground: root.foreground
                accent: root.accent

                RowLayout {
                  id: taskContent
                  anchors.left: parent.left
                  anchors.right: parent.right
                  anchors.verticalCenter: parent.verticalCenter
                  anchors.leftMargin: Style.space(10) + Math.min(4,
                    Number(rowDelegate.rowData && rowDelegate.rowData.task
                      ? rowDelegate.rowData.task.depth : 0)) * Style.space(10)
                  anchors.rightMargin: Style.space(10)
                  spacing: Style.space(8)

                  Text {
                    text: root.taskIcon
                    textFormat: Text.PlainText
                    color: root.accent
                    font.family: root.fontFamily
                    font.pixelSize: Style.font.body
                  }

                  Text {
                    Layout.fillWidth: true
                    text: rowDelegate.rowData && rowDelegate.rowData.task
                      ? (rowDelegate.rowData.task.text || "Untitled task") : ""
                    textFormat: Text.PlainText
                    color: root.foreground
                    font.family: root.fontFamily
                    font.pixelSize: Style.font.bodySmall
                    wrapMode: Text.WordWrap
                    maximumLineCount: 3
                    elide: Text.ElideRight
                  }
                }

                MouseArea {
                  anchors.fill: parent
                  hoverEnabled: true
                  cursorShape: Qt.PointingHandCursor
                  onEntered: root.selectedIndex = rowDelegate.index
                  onClicked: root.activateSelection()
                }
              }
            }
          }

          Column {
            anchors.centerIn: parent
            visible: taskList.count === 0
            spacing: Style.space(5)

            Text {
              anchors.horizontalCenter: parent.horizontalCenter
              text: root.query.trim() !== "" ? "No matching tasks"
                : (store.filePaths.length === 0 ? "No Brain project notes found" : "All caught up")
              textFormat: Text.PlainText
              color: root.dim
              font.family: root.fontFamily
              font.pixelSize: Style.font.body
            }

            Text {
              anchors.horizontalCenter: parent.horizontalCenter
              visible: root.query.trim() === "" && store.filePaths.length === 0
              text: "Add active project notes in ~/Documents/Brain/Projects"
              textFormat: Text.PlainText
              color: root.dim
              font.family: root.fontFamily
              font.pixelSize: Style.font.caption
            }
          }
        }

        Text {
          Layout.fillWidth: true
          text: "Click completes | o or right-click opens Obsidian | r refreshes | Esc closes"
          textFormat: Text.PlainText
          color: Qt.darker(root.foreground, 1.65)
          font.family: root.fontFamily
          font.pixelSize: Style.font.caption
          wrapMode: Text.WordWrap
          horizontalAlignment: Text.AlignHCenter
        }
      }
    }
  }
}
