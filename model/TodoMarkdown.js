.pragma library

// Keep line boundaries and the exact source line so a toggle can change one
// checkbox character without normalizing the user's Markdown.
function lineRecords(content) {
  var value = String(content === undefined || content === null ? "" : content)
  var records = []
  var start = 0
  var endings = /\r\n|\n|\r/g
  var match

  while ((match = endings.exec(value)) !== null) {
    records.push({
      line: records.length,
      text: value.slice(start, match.index),
      start: start,
      end: match.index,
      ending: match[0]
    })
    start = match.index + match[0].length
  }

  records.push({
    line: records.length,
    text: value.slice(start),
    start: start,
    end: value.length,
    ending: ""
  })
  return records
}

function indentationDepth(indent) {
  var expanded = String(indent || "").replace(/\t/g, "    ")
  return Math.min(6, Math.floor(expanded.length / 2))
}

function fenceForLine(line) {
  var match = String(line || "").match(/^\s*(`{3,}|~{3,})/)
  if (!match) return null
  return { character: match[1].charAt(0), length: match[1].length }
}

function parse(content) {
  var records = lineRecords(content)
  var tasks = []
  var fence = null

  for (var i = 0; i < records.length; i++) {
    var record = records[i]
    var nextFence = fenceForLine(record.text)

    if (nextFence) {
      if (fence && nextFence.character === fence.character
          && nextFence.length >= fence.length) {
        fence = null
      } else if (!fence) {
        fence = nextFence
      }
      continue
    }
    if (fence) continue

    // The whitespace after the closing bracket is part of the Markdown list
    // grammar. This intentionally ignores prose such as "[ ] not a task".
    var match = record.text.match(/^(\s*)([-*+])(\s+)\[([ xX])\](.*)$/)
    if (!match) continue
    if (match[5] !== "" && !/^\s/.test(match[5])) continue

    tasks.push({
      line: record.line,
      rawLine: record.text,
      statusIndex: match[1].length + match[2].length + match[3].length + 1,
      checked: match[4].toLowerCase() === "x",
      text: match[5].replace(/^\s+/, "").replace(/\s+$/, ""),
      depth: indentationDepth(match[1]),
      marker: match[2]
    })
  }

  return tasks
}

// Returns a conflict instead of writing when the source line no longer
// matches the snapshot from which the user selected the task.
function toggleTask(content, task) {
  var value = String(content === undefined || content === null ? "" : content)
  if (!task || !isFinite(Number(task.line)) || !isFinite(Number(task.statusIndex))) {
    return { ok: false, reason: "invalid-task" }
  }

  var records = lineRecords(value)
  var lineNumber = Number(task.line)
  var statusIndex = Number(task.statusIndex)
  if (lineNumber < 0 || lineNumber >= records.length) {
    return { ok: false, reason: "changed" }
  }

  var record = records[lineNumber]
  var actualState = record.text.charAt(statusIndex)
  var expectedState = task.checked ? "x" : " "
  if (record.text !== String(task.rawLine || "")
      || (actualState !== " " && actualState.toLowerCase() !== "x")
      || actualState.toLowerCase() !== expectedState) {
    return { ok: false, reason: "changed" }
  }

  var replacement = actualState.toLowerCase() === "x" ? " " : "x"
  var absoluteIndex = record.start + statusIndex
  return {
    ok: true,
    content: value.slice(0, absoluteIndex) + replacement + value.slice(absoluteIndex + 1)
  }
}
