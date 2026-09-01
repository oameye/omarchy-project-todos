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

  function test_rejects_stale_task_snapshot() {
    var original = "- [ ] original\n"
    var task = TodoMarkdown.parse(original)[0]
    var result = TodoMarkdown.toggleTask("- [ ] edited\n", task)

    compare(result.ok, false)
    compare(result.reason, "changed")
  }
}
