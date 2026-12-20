import QtQuick
import QtTest
import "../model/TodoMarkdown.js" as TodoMarkdown

TestCase {
  name: "TodoMarkdown"

  function test_parses_checkbox_variants_and_nested_depth() {
    var tasks = TodoMarkdown.parse([
      "- [ ] first task",
      "  * [x] finished task",
      "\t+ [X] another finished task",
      "not a task: [ ] prose",
      "```markdown",
      "- [ ] code sample",
      "```",
      "- [ ] second task"
    ].join("\n"))

    compare(tasks.length, 4)
    compare(tasks[0].checked, false)
    compare(tasks[0].text, "first task")
    compare(tasks[0].depth, 0)
    compare(tasks[1].checked, true)
    compare(tasks[1].depth, 1)
    compare(tasks[2].checked, true)
    compare(tasks[3].text, "second task")
  }

  function test_strips_operon_fields_and_tracks_section() {
    var tasks = TodoMarkdown.parse([
      "- [ ] loose",
      "## Tasks",
      "",
      "- [ ] Compute LC equations {{operonId:: 5swwr7y}} {{status:: Project.Planned}} {{priority:: C}}",
      "## Notes",
      "- [ ] note checkbox"
    ].join("\n"))

    compare(tasks.length, 3)
    compare(tasks[0].section, "")
    compare(tasks[1].text, "Compute LC equations")
    compare(tasks[1].section, "Tasks")
    compare(tasks[2].section, "Notes")
  }

  function test_ignores_tilde_fenced_tasks() {
    var tasks = TodoMarkdown.parse([
      "~~~",
      "- [ ] hidden",
      "~~~",
      "- [ ] visible"
    ].join("\n"))

    compare(tasks.length, 1)
    compare(tasks[0].text, "visible")
  }

  function test_toggle_changes_only_checkbox_and_preserves_crlf() {
    var content = "# Tasks\r\n- [ ] keep this\r\n- [x] done\r\n"
    var tasks = TodoMarkdown.parse(content)
    var result = TodoMarkdown.toggleTask(content, tasks[0])

    compare(result.ok, true)
    compare(result.content, "# Tasks\r\n- [x] keep this\r\n- [x] done\r\n")
  }

  function test_toggle_checked_task_unchecks_it() {
    var content = "* [X] finished\n"
    var task = TodoMarkdown.parse(content)[0]
    var result = TodoMarkdown.toggleTask(content, task)

    compare(result.ok, true)
    compare(result.content, "* [ ] finished\n")
  }

  function test_toggle_syncs_operon_fields() {
    var now = new Date(2026, 11, 20, 9, 5, 7)
    var open = "- [ ] Do it {{operonId:: abc}} {{status:: Project.Planned}} {{datetimeModified:: 2026-12-01T10:00:00}}\n"
    var done = TodoMarkdown.toggleTask(open, TodoMarkdown.parse(open)[0], now)
    compare(done.content, "- [x] Do it {{operonId:: abc}} {{status:: Project.Finished}} {{datetimeModified:: 2026-12-20T09:05:07}} {{dateCompleted:: 2026-12-20}}\n")
    var back = TodoMarkdown.toggleTask(done.content, TodoMarkdown.parse(done.content)[0], now)
    compare(back.content, "- [ ] Do it {{operonId:: abc}} {{status:: Project.Planned}} {{datetimeModified:: 2026-12-20T09:05:07}}\n")
  }

  function test_rejects_stale_task_snapshot() {
    var original = "- [ ] original\n"
    var task = TodoMarkdown.parse(original)[0]
    var result = TodoMarkdown.toggleTask("- [ ] edited\n", task)

    compare(result.ok, false)
    compare(result.reason, "changed")
  }

  function test_parses_yaml_frontmatter_scalars() {
    var content = [
      "---",
      "type: project",
      "status: active",
      "priority: 1",
      "next: \"Ship <img src=x> safe text\"",
      "repos:",
      "  - PIMC.jl",
      "---",
      "",
      "- [ ] run benchmark"
    ].join("\n")

    var fm = TodoMarkdown.parseFrontmatter(content)
    compare(fm.type, "project")
    compare(fm.status, "active")
    compare(fm.priority, "1")
    compare(fm.next, "Ship <img src=x> safe text")

    var tasks = TodoMarkdown.parse(content)
    compare(tasks.length, 1)
    compare(tasks[0].text, "run benchmark")
  }

  function test_frontmatter_returns_empty_when_absent_or_unclosed() {
    compare(Object.keys(TodoMarkdown.parseFrontmatter("- [ ] plain\n")).length, 0)
    compare(Object.keys(TodoMarkdown.parseFrontmatter("---\ntype: project\n")).length, 0)
  }
}
