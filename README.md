# Project TODOs for Omarchy

Project TODOs is a native Omarchy bar widget that reads unchecked Markdown
tasks from direct project TODO files:

```text
~/Projects/<project>/TODO.md
```

It does not create missing files and does not scan nested directories.

## Features

- Shows a TODO icon in the bar; the unchecked-task count remains in its tooltip.
- Groups tasks by project.
- Collapses projects and remembers those choices in `shell.json`.
- Scrolls through large task lists.
- Searches project and task names.
- Clicking a task changes only its checkbox character in `TODO.md`.
- Uses atomic writes and reloads external file changes.
- Completed tasks disappear from the widget after they are checked.

Checked tasks are intentionally not shown by the widget. Unchecking one again
requires editing `TODO.md` directly.

## Requirements

- Omarchy with the Quickshell shell.
- Project folders under `~/Projects`.
- A `TODO.md` file directly inside any project folder.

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
