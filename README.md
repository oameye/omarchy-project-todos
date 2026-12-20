# Project TODOs for Omarchy

Project TODOs is a native Omarchy bar widget that reads unchecked Markdown
tasks from an Obsidian vault at `~/Documents/Brain`:

```text
~/Documents/Brain/Inbox.md
~/Documents/Brain/Projects/<project>/<project>.md
```

A project note is shown when its frontmatter has `type: project` and an active
status (`status: Project.InProgress` from Operon, or `status: active`). Only
tasks under its `## Tasks` heading are listed; Operon's inline
`{{key:: value}}` fields are hidden. Projects are ordered by `priority`
(`A`/`B`/`C`, or `1`-`3`). Inbox tasks are listed except those under
`## Recurring`.

It does not create missing files.

## Features

- Shows a TODO icon in the bar; the unchecked-task count remains in its tooltip.
- Groups tasks by project.
- Collapses projects and remembers those choices in `shell.json`.
- Scrolls through large task lists.
- Searches project and task names.
- Clicking a task changes only its checkbox character in its note.
- Uses atomic writes and reloads external file changes.
- Completed tasks disappear from the widget after they are checked.

Checked tasks are intentionally not shown by the widget. Unchecking one again
requires editing the note directly.

## Requirements

- Omarchy with the Quickshell shell.
- An Obsidian vault at `~/Documents/Brain` with project notes as described above.

## Install

Install and enable the public plugin with Omarchy:

```bash
omarchy plugin add https://github.com/oameye/omarchy-project-todos.git --enable
```

The widget appears in the right side of the bar. Move it with:

```bash
omarchy bar move oameye.project-todos --before omarchy.clock
```

To update or remove it:

```bash
omarchy plugin update oameye.project-todos
omarchy plugin remove oameye.project-todos
```

For a local checkout, validate and enable the plugin manually:

```bash
omarchy plugin validate ~/.config/omarchy/plugins/oameye.project-todos
omarchy plugin enable oameye.project-todos
omarchy restart shell
```

If the plugin was already enabled, restart the shell after updating its QML.

## Controls

- Left-click the bar icon to open the panel.
- Middle-click the icon or press `r` to rescan projects and files.
- Right-click the icon to collapse or expand all visible projects.
- Click a project header to collapse or expand it.
- Click a task to mark it complete.
- Use `j`/`k` or arrow keys to navigate, then Enter or Space to activate.
- Press Escape to close the panel, or clear an active search first.

## Development

Run the pure parser tests with `qmltestrunner` and lint the QML with the
Omarchy shell import path:

```bash
qmltestrunner tests/tst_TodoMarkdown.qml
qmllint -I /usr/share/omarchy/shell Panel.qml TodoFile.qml TodoStore.qml
```

Restart the shell after changing QML; rescanning the plugin registry alone can
leave the previous QML code cached.

The plugin runs unsandboxed inside `omarchy-shell`; review local plugin code
before enabling it.

## License

MIT. See [LICENSE](LICENSE).
