# Task board for OpenCode Rune

A project-level task board for [OpenCode Rune](https://github.com/anomalyco/opencode-rune). It
stores tasks in `.rune/tasks.json` at the git project root, so every worktree shares one board. The
plugin adds a panel, task dialogs, and seven MCP tools for agents.

This repository is the plugin: `plugin.toml` sits at the root, so you can clone it straight into
OpenCode Rune's plugin directory. Requires OpenCode Rune with plugin contract **1.19**. No Node.js,
npm, or build step. It is not a server-side OpenCode plugin.

## Compatibility

This plugin works only in **OpenCode Rune** desktop. It does not work in the OpenCode CLI/TUI or in
a non-Rune OpenCode desktop build, because the board needs Rune's panel, dialog, command, and
workspace services. `opencode.json` cannot load it.

The `.rune/tasks.json` file is portable, but the board UI and MCP tools only run inside OpenCode
Rune.

## Features

- Board columns: Backlog, In progress, Review, Done, plus custom statuses.
- Cards with priority, owner, tags, description, and comments; search and collapse columns.
- Create, edit, move, comment on, and delete tasks from the panel.
- MCP tools so agents can plan and update tasks while they work.
- One board per git project, shared by linked worktrees.

## Install

### For humans

Windows PowerShell:

```powershell
$plugins = Join-Path $env:APPDATA "rune-opencode\plugins"
$target = Join-Path $plugins "taskboard"

# Close OpenCode Rune before replacing an existing install.
if (Test-Path $target) {
  Move-Item $target (Join-Path $plugins "taskboard.bak")
}

New-Item -ItemType Directory -Force $plugins | Out-Null
git clone https://github.com/manojsubramanyam/rune-taskboard.git $target
```

Then:

1. Start OpenCode Rune and open **Settings → Extensions → Plugins**.
2. Enable **Task board** and accept the trust prompt.
3. Open a project and press `Ctrl+Alt+T` (`Mod+Alt+T`), or run **Open task board** from the
   command palette.

On macOS or Linux, clone into `<rune-app-data>/plugins/taskboard`, where `<rune-app-data>` is the
folder containing `opencode.sqlite`.

**No Git?** Download the ZIP, extract it, and copy the contents of `rune-taskboard-main/` into
`%APPDATA%\rune-opencode\plugins\taskboard\` so `plugin.toml` sits directly inside
`taskboard\`.

### For agents

An agent can install the files, but cannot accept OpenCode Rune's trust prompt. Run this, then ask
the human to enable and trust **Task board** in OpenCode Rune:

```powershell
$plugins = Join-Path $env:APPDATA "rune-opencode\plugins"
$target = Join-Path $plugins "taskboard"

if (Test-Path $target) { throw "Already present at $target. Update with: git -C $target pull --ff-only" }

New-Item -ItemType Directory -Force $plugins | Out-Null
git clone https://github.com/manojsubramanyam/rune-taskboard.git $target

if (-not (Test-Path (Join-Path $target "plugin.toml"))) {
  throw "Install failed: plugin.toml is missing"
}
```

### Why not `opencode.json`?

OpenCode's `plugins` array and `opencode plugin add` install server-side JS/TS plugins. This is an
OpenCode Rune window plugin: it uses `plugin.toml` and OpenCode Rune's UI services, so it must live
in OpenCode Rune's plugin directory and be trusted in **Settings**. Adding it to `opencode.json`
will not load the board.

## Update and uninstall

Update with:

```powershell
git -C (Join-Path $env:APPDATA "rune-opencode\plugins\taskboard") pull --ff-only
```

OpenCode Rune reloads the plugin when files change. Restart OpenCode Rune if needed, and accept
trust again if prompted.

To uninstall, disable or remove **Task board** in **Settings → Extensions → Plugins**, delete the
plugin folder, and optionally delete `.rune/tasks.json` in projects where you used the board.

## Planning with an agent

The human sets the plan; the agent keeps task state current. A simple convention:

- The agent creates tasks in **Backlog**, moves the active task to **In progress**, and moves
  finished work to **Review**.
- The human tests the work and moves it to **Done**, or sends it back with feedback.

The panel labels map to the tool values `backlog`, `in_progress`, `review`, and `done`; call
`list_tasks` to see custom statuses. Checklists go in the task description — there is no separate
checklist field yet.

**Plan before coding:**

```text
Before writing code, plan this feature in the task board.
Create one Backlog task per workstream with a detailed checklist in each description.
Add priority and tags, and suggest an order. Do not start implementing yet.
```

**Work a task and hand it off for review:**

```text
Implement task 10007. Move it to in_progress, keep its checklist updated, and add a comment with
the files changed and tests run. When complete, move it to review and stop.
```

**Send it back after review:**

```text
Task 10007 failed review: <what failed>. Move it back to in_progress, fix it, add a comment
describing the fix, then move it to review again.
```

After it passes, ask the agent to move it to `done` and record the verification steps. For triage,
ask the agent to add findings as Backlog tasks with reproduction steps and a checklist.

## MCP tools

All tools operate on the current project's board.

| Tool | What it does |
|---|---|
| `list_tasks` | List tasks, optionally filtered by `status` |
| `get_task` | Get one task by `id` |
| `add_task` | Create a task with title, description, status, priority, owner, tags |
| `update_task` | Edit a task's fields |
| `move_task` | Change a task's status |
| `add_comment` | Append a comment to a task |
| `delete_task` | Delete a task |

## Development

Clone the repository wherever you keep code, then clone or junction it into OpenCode Rune's plugin
directory as `taskboard`. Saving a file reloads the plugin; accept trust if OpenCode Rune prompts.

- Contract docs:
  [writing-a-plugin.md](https://raw.githubusercontent.com/anomalyco/opencode-rune/dev/crates/opencode-plugin-spec/docs/writing-a-plugin.md)
  and [api.md](https://raw.githubusercontent.com/anomalyco/opencode-rune/dev/crates/opencode-plugin-spec/docs/api.md).
- Built-in JS plugins in the OpenCode Rune repository (`plugins/file`, `plugins/review`,
  `plugins/terminal`) are the best examples.
- `docs/design-sketch.md` has the original design; `docs/legacy-luau/` is reference only.

## Security

OpenCode Rune plugins run with OpenCode Rune's privileges and can read and write workspace files.
Review the source and only install or trust plugins from a source you trust.
