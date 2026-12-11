# Task board for Rune

A project-level task board for [Rune](https://github.com/anomalyco/opencode-rune), stored in
`.rune/tasks.json` at the git project root and shared by every worktree. It adds a side panel,
task and status dialogs, palette commands, and seven MCP tools so an agent can maintain the board
while it works.

This repository **is** the plugin: `plugin.toml` and `init.js` sit at the repository root, so the
repository can be cloned straight into Rune's plugin directory.

## Features

- Board panel with Backlog, In progress, Review, Done, and custom statuses.
- Cards with priority, updated date, title, description, tags, and owner.
- Search, refresh, per-column collapse, per-column add, and a responsive narrow layout.
- Task dialog with editing, comments, copy-to-clipboard, and confirmed delete.
- New-task dialog and a manage-statuses dialog.
- Commands: **Open task board** (`Mod+Alt+T`) and **New task**.
- MCP tools: `list_tasks`, `get_task`, `add_task`, `update_task`, `move_task`, `add_comment`,
  `delete_task`.
- External file changes reload the board after a 250 ms debounce.
- Saves to `.rune/tasks.json` at the git root, so linked worktrees share one board.

## Requirements

- Rune desktop with plugin contract **1.19** (current builds).
- Git for the recommended install method. A ZIP fallback is below.
- No Node.js, npm, or build step. Rune loads `init.js` directly.

## Install

### For humans

**Recommended: clone into Rune's plugin directory.**

Windows PowerShell:

```powershell
$plugins = Join-Path $env:APPDATA "rune-opencode\plugins"
$target = Join-Path $plugins "taskboard"

# Close Rune before replacing an existing install.
if (Test-Path $target) {
  Move-Item $target (Join-Path $plugins "taskboard.bak")
}

New-Item -ItemType Directory -Force $plugins | Out-Null
git clone https://github.com/manojsubramanyam/rune-taskboard.git $target
```

If you already have a clone there, update it instead:

```powershell
git -C (Join-Path $env:APPDATA "rune-opencode\plugins\taskboard") pull --ff-only
```

On macOS or Linux, use Rune's app-data directory instead — the folder that contains
`opencode.sqlite`. Put the clone at `<rune-app-data>/plugins/taskboard`.

**Enable it once in Rune:**

1. Start Rune.
2. Open **Settings → Extensions → Plugins**.
3. Find **Task board**, switch it on, and accept the trust prompt.
4. Open a project, then run **Open task board** from the command palette or press
   `Ctrl+Alt+T` (`Mod+Alt+T`).

**ZIP fallback (no Git):**

1. On GitHub, choose **Code → Download ZIP**.
2. Extract it.
3. Copy the **contents** of `rune-taskboard-main/` into
   `%APPDATA%\rune-opencode\plugins\taskboard\`, so that `plugin.toml` sits directly inside
   `taskboard\` — not inside a nested `plugin\` folder.
4. Enable and trust it in Rune as above.

### For agents

An agent can install the files, but **it cannot accept Rune's trust prompt**. Complete the file
install, verify it, then stop and ask the human to enable and trust the plugin in Rune.

Run this on the machine where Rune is installed:

```powershell
$plugins = Join-Path $env:APPDATA "rune-opencode\plugins"
$target = Join-Path $plugins "taskboard"

if (Test-Path $target) {
  throw "Already present at $target. Update with: git -C $target pull --ff-only"
}

New-Item -ItemType Directory -Force $plugins | Out-Null
git clone https://github.com/manojsubramanyam/rune-taskboard.git $target

if (-not (Test-Path (Join-Path $target "plugin.toml"))) {
  throw "Install failed: plugin.toml is missing"
}

Write-Host "Files installed at $target."
Write-Host "Ask the human to enable and trust Task board in Rune: Settings -> Extensions -> Plugins."
```

The agent's job ends there. The human must toggle **Task board** on and accept the trust prompt.
Without that step the plugin will not load.

To update later:

```powershell
git -C (Join-Path $env:APPDATA "rune-opencode\plugins\taskboard") pull --ff-only
```

Rune may ask the human to trust the updated version.

### Why not `opencode.json`?

OpenCode's `plugins` array in `opencode.json` — and `opencode plugin add` — installs **server-side**
JS/TS plugins from npm or Git. This project is a Rune **window plugin**: it declares
`plugin.toml` and uses Rune's UI services (`AddPanel`, `AddDialog`, `AddCommand`, `AddMcpTool`).
Rune loads it from its own plugin directory and manages trust in the desktop UI.

Adding `rune-taskboard` to `opencode.json` will not install or load this board.

## Update

```powershell
$target = Join-Path $env:APPDATA "rune-opencode\plugins\taskboard"
git -C $target pull --ff-only
```

Rune reloads the plugin when its files change. If the update is not picked up, restart Rune. If
Rune prompts for trust again, accept it.

## Uninstall

1. Disable or remove **Task board** in **Settings → Extensions → Plugins**.
2. Delete `%APPDATA%\rune-opencode\plugins\taskboard`.
3. Optionally delete `.rune/tasks.json` in each project where the board was used.

## What it does

- **Board panel** (`board`, title "Task board", icon `circle-check`, order 60, width 560, mobile
  tab): default statuses are Backlog, In progress, Review, and Done, plus any custom statuses.
  Cards show priority, updated date, title, description, up to three tags, and the owner. The
  panel has search, refresh, collapse/expand per column, per-column add, empty/loading/error
  states, and a responsive layout: columns side by side at 720 px and wider, stacked when
  narrower.
- **Task dialog:** edit title, description, status, priority, owner, and tags; read and add
  comments; copy a task summary to the clipboard; delete with confirmation.
- **New-task dialog:** create a task directly into a chosen column.
- **Statuses dialog:** add custom columns and remove them. Removing a status moves its tasks to
  Backlog.
- **Commands:** `open` (`Mod+Alt+T`, toggles the panel) and `new-task` (opens the panel and the
  new-task dialog for the routed session).
- **MCP tools:** the seven tools listed below.
- **File watching:** external edits to `.rune/tasks.json` reload the board after a 250 ms
  debounce.
- **Persistence:** pretty-printed JSON written through Rune's `Workspace` service; the `.rune`
  directory is created on first write.

## Planning with an agent

The board is most useful when the human sets the plan and the agent maintains the task state. The
plugin does not enforce a workflow, but the default statuses support a simple one:

1. **Backlog** — planned and not started.
2. **In progress** — the task the agent is actively working on.
3. **Review** — implementation and tests are done; waiting for human testing.
4. **Done** — accepted.

A useful convention is to let the agent move tasks up to **Review**, and let the human make the
final move to **Done** after testing. The agent moves tasks with `move_task`; the human can use the
task dialog.

Checklists live in the task `description` — there is no separate checklist field yet — and
comments work well for progress notes and review feedback.

### Example prompts

**Plan a feature before coding**

```text
Before writing code, plan this feature in the task board.
Create one Backlog task per workstream, with a detailed checklist in each description.
Add priority and tags, and keep each task small enough to finish in one session.
Do not start implementing yet. Show me the board and suggest an order.
```

**Work a task and hand it off for review**

```text
Implement task 10007.
Move it to in_progress first and keep its description checklist up to date.
Add a comment with the files changed, what you verified, and any follow-ups.
When it is complete, move it to review and stop. Do not mark it done.
```

**Send a task back after review**

```text
Task 10007 failed review: <what failed>.
Move it back to in_progress, fix the issue, add a comment describing the fix and how to verify it,
then move it to review again.
```

**Accept a task**

```text
Task 10007 passed review. Move it to done and add a comment with the final verification steps.
```

**Triage findings into the backlog**

```text
Add these review findings to the board as Backlog tasks: <list>.
Give blockers high priority. Include reproduction steps, expected behavior, and a checklist in each
description. Do not start work until I approve the list.
```

### Status names for agent prompts

Humans see **Backlog**, **In progress**, **Review**, and **Done** in the panel. Agents should use
the tool values below:

| Panel | Tool value |
|---|---|
| Backlog | `backlog` |
| In progress | `in_progress` |
| Review | `review` |
| Done | `done` |

Custom statuses are also valid; call `list_tasks` to see the current status IDs. Use `add_task` to
create tasks, `update_task` to edit details, `move_task` to change status, and `add_comment` to
record progress or review notes.

## Source map

| File | Lines | Role |
|---|---:|---|
| `init.js` | 654 | Entry point. Resolves services, registers the panel, 3 dialogs, 2 commands, 7 MCP tools, and the file-change watcher. |
| `board.js` | 265 | Per-directory board state, project-root caching, load/save, CRUD, rollback when a save fails. |
| `model.js` | 207 | Task normalization, default/custom statuses, priorities, tags, comments, IDs, parse/dump. |
| `ui.js` | 726 | Panel columns and cards, header/search, and the task/new-task/statuses dialogs. |
| `file.js` | 93 | Path helpers, git common-dir resolution, `Workspace` read/write wrappers. |
| `json.js` | 21 | Pretty JSON encode/decode with BOM handling. The runtime has native `JSON`. |
| `plugin.toml` | 7 | `id = "taskboard"`, `version = "1.0.0"`, `contract = "1.19"`, `entry = "init.js"`. |
| `locales/en.json` | 84 | Flat English message keys used through `I18n.T`. |

Runtime service dependencies: `I18n`, `Workspace`, `Process`, `App`, `System`, `Toast`,
`Sessions`, `Layout`, `Dialog`.

## Data model

The board file lives at the **git project root**, not necessarily the workspace folder. The plugin
resolves it with:

```text
git -C <workspace> rev-parse --git-common-dir
```

That makes linked worktrees of one repository share a single `.rune/tasks.json`.

Current file shape:

```json
{
  "version": 2,
  "statuses": ["blocked"],
  "tasks": [
    {
      "id": "10001",
      "title": "Ship the board",
      "description": "What needs to happen",
      "status": "backlog",
      "priority": "medium",
      "owner": "Manoj",
      "tags": ["ui", "plugin"],
      "comments": [
        {
          "id": "10001-1796201052637",
          "author": "agent",
          "body": "Looks good",
          "created": 1796201052637
        }
      ],
      "created": 1796201052637,
      "updated": 1796201052637
    }
  ]
}
```

- Default statuses are always present: `backlog`, `in_progress`, `review`, `done`.
  `statuses` stores only custom additions, deduplicated and appended after the defaults.
- Priorities: `low`, `medium`, `high`. Unknown values fall back to `medium`; unknown statuses fall
  back to `backlog`.
- `created` and `updated` are millisecond timestamps.
- Parsing is tolerant: a top-level array (legacy) or missing `version` still loads; unrecognized
  task fields are ignored and invalid tasks are dropped. Keep the schema backward compatible —
  real board files already exist.

`json.js` exists only for BOM-safe parse and pretty-print; it delegates to native JSON.

## MCP tools

Registered with `ctx.AddMcpTool`. All operate on the board for the calling session's project
directory.

| Tool | Arguments | Result |
|---|---|---|
| `list_tasks` | optional `status` | `{ project, path, statuses, count, tasks }` |
| `get_task` | `id` | `{ ok, task, path }` |
| `add_task` | `title` (required), `description`, `status`, `priority`, `owner`, `tags` | `{ ok, task, path }` |
| `update_task` | `id` (required), plus any of `title`, `description`, `status`, `priority`, `owner`, `tags` | `{ ok, task, path }` |
| `move_task` | `id`, `status` (both required) | `{ ok, task, path }` |
| `add_comment` | `id`, `body` (required), `author` | `{ ok, task, path }` |
| `delete_task` | `id` | `{ ok, id, path }` |

Failures throw. A failed disk write during `update_task`/`move_task` returns
`{ ok: false, error, task, path }` so the caller can see that the in-memory change was not
persisted.

## Development

Clone the repository wherever you normally keep code. To make Rune load that working copy, either
clone it directly into Rune's plugin directory or point a directory junction at it (Windows,
close Rune first):

```powershell
$plugins = Join-Path $env:APPDATA "rune-opencode\plugins"
$target = Join-Path $plugins "taskboard"

if (Test-Path $target) {
  Move-Item $target (Join-Path $plugins "taskboard.bak")
}

New-Item -ItemType Junction -Path $target -Target "C:\path\to\rune-taskboard"
```

Saving a file in the plugin folder reloads the plugin in place. If Rune prompts for trust after an
edit, accept it.

Notes:

- **Contract docs:**
  [writing-a-plugin.md](https://raw.githubusercontent.com/anomalyco/opencode-rune/dev/crates/opencode-plugin-spec/docs/writing-a-plugin.md)
  and [api.md](https://raw.githubusercontent.com/anomalyco/opencode-rune/dev/crates/opencode-plugin-spec/docs/api.md).
  Built-in JS plugins in the Rune repository (`plugins/file`, `plugins/review`, `plugins/terminal`,
  …) are the best idiomatic examples.
- **Rendering:** panel/dialog renders must be synchronous and wrapped in `view.Memo`; the version
  is derived from board revision, search/editor versions, collapse state, and status. See
  `renderBoard` at the bottom of `ui.js`.
- **State:** `board.js` keeps one state per workspace directory in a `Map`, resolves the project
  root once per directory, and fires a shared `changed` signal after mutations. Reads triggered by
  a render start in the background (`task.spawn`); tool handlers await `board.ensure`.
- **Saves:** mutations update memory first, then save; if the save fails, add/status mutations roll
  back and the error surfaces as a banner or tool error. Keep this behavior.
- **IDs:** new IDs are five-digit strings starting at `10000`, skipping existing IDs. Comment IDs
  are `<newId>-<timestamp>`.
- **Locales:** add keys to `locales/en.json`; access them with `I18n.T("key", { … })`. Only
  English exists today.
- **Do not rename** `plugin.toml` `id` or the panel id `board`; command bindings and stored panel
  state depend on them.

## Test checklist

1. Enable and trust the plugin; the Plugins row is Enabled with no `Failed`.
2. `Mod+Alt+T` opens the board; existing tasks from the project's `.rune/tasks.json` appear in the
   right columns.
3. Create a task from the header and from a column's `+`; confirm it persists and the file is
   pretty-printed.
4. Open a card; edit every field; verify `updated` changes. Add a comment.
5. Copy a task summary; delete a task and confirm the confirmation step.
6. Move a task by changing its status; verify the column changes and survives a Rune restart.
7. Add a custom status, create/move a task into it, then remove the status and verify its tasks
   move to Backlog.
8. Edit `.rune/tasks.json` in an external editor; the panel refreshes within ~250 ms.
9. Open the board from a linked worktree; it must read/write the same project-root file.
10. From an agent session call `list_tasks`, `add_task`, `update_task`, `move_task`, `add_comment`,
    `get_task`, and `delete_task`; check both tool results and the file.
11. Narrow the panel to confirm the single-column responsive layout and search/collapse behavior.
12. Malformed JSON and a missing file show a readable error or an empty board, not a crash.

## Known gaps / good next steps

- Keyboard polish is still a backlog item: initial focus in the new-task dialog, Enter to submit,
  Escape to close.
- No drag-and-drop between columns; status moves currently go through the task dialog.
- English-only locale.
- No automated tests. The checklist above is the current regression suite; a small headless test
  for `model.js` parse/dump compatibility would be the cheapest first win.
- The board is intentionally per-repository; it is not a global cross-project task list.

## Repository layout

```text
rune-taskboard/
├── plugin.toml
├── init.js
├── board.js
├── model.js
├── file.js
├── json.js
├── ui.js
├── locales/en.json
├── docs/
│   ├── design-sketch.md      ← original GenUI sketch of the board and dialogs
│   └── legacy-luau/          ← pre-port Luau source, reference only
└── README.md
```

## Security

Rune plugins run with the privileges of the Rune process and can read and write workspace files.
Review the source and only install or trust plugins from a source you trust.
