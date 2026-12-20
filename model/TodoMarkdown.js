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
  var section = ""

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

    var heading = record.text.match(/^##\s+(.*?)\s*$/)
    if (heading) {
      section = heading[1]
      continue
    }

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
      // Operon stores task metadata inline as {{key:: value}}; show only the description.
      text: match[5].replace(/\{\{[^{}]*\}\}/g, "").replace(/\s+/g, " ").replace(/^\s+/, "").replace(/\s+$/, ""),
      section: section,
      depth: indentationDepth(match[1]),
      marker: match[2]
    })
  }

  return tasks
}

// Extract flat scalar YAML frontmatter keys (type, status, priority, next, area)
// so Brain project notes can be filtered and ordered without an external YAML parser.
function parseFrontmatter(content) {
  var records = lineRecords(content)
  var meta = {}
  if (records.length < 3 || records[0].text.trim() !== "---") return meta

  var endLine = -1
  for (var i = 1; i < records.length; i++) {
    var trimmed = records[i].text.trim()
    if (trimmed === "---" || trimmed === "...") {
      endLine = i
      break
    }
  }
  if (endLine === -1) return meta

  for (var j = 1; j < endLine; j++) {
    var line = records[j].text
    if (/^\s/.test(line) || line.trim() === "" || line.trim().charAt(0) === "#") continue
    var colon = line.indexOf(":")
    if (colon <= 0) continue
    var key = line.slice(0, colon).trim()
    var raw = line.slice(colon + 1).trim()
    if (raw === "" || raw === "[]") continue
    if ((raw.charAt(0) === "\"" && raw.charAt(raw.length - 1) === "\"")
        || (raw.charAt(0) === "'" && raw.charAt(raw.length - 1) === "'")) {
      raw = raw.slice(1, -1).replace(/\\"/g, "\"")
    }
    meta[key] = raw
  }
  return meta
}

// Returns a conflict instead of writing when the source line no longer
// matches the snapshot from which the user selected the task.
function toggleTask(content, task, now) {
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
  var line = record.text.slice(0, statusIndex) + replacement + record.text.slice(statusIndex + 1)
  line = syncOperonFields(line, replacement === "x", now instanceof Date ? now : new Date())
  return {
    ok: true,
    content: value.slice(0, record.start) + line + value.slice(record.end)
  }
}

function pad2(n) {
  return (n < 10 ? "0" : "") + n
}

// Operon keeps task state in inline {{key:: value}} fields; keep them in step
// with the checkbox. Lines without an Operon status are left as they are.
function syncOperonFields(line, done, now) {
  if (!/\{\{status:: [^}]*\}\}/.test(line)) return line
  var date = now.getFullYear() + "-" + pad2(now.getMonth() + 1) + "-" + pad2(now.getDate())
  var stamp = date + "T" + pad2(now.getHours()) + ":" + pad2(now.getMinutes()) + ":" + pad2(now.getSeconds())
  line = line.replace(/\{\{status:: ([^}.]*\.)?[^}]*\}\}/, function(_, pipeline) {
    return "{{status:: " + (pipeline || "") + (done ? "Finished" : "Planned") + "}}"
  })
  line = line.replace(/ ?\{\{dateCompleted:: [^}]*\}\}/, "")
  if (/\{\{datetimeModified:: [^}]*\}\}/.test(line))
    line = line.replace(/\{\{datetimeModified:: [^}]*\}\}/, "{{datetimeModified:: " + stamp + "}}")
  if (done) line = line.replace(/\s*$/, "") + " {{dateCompleted:: " + date + "}}"
  return line
}
