# Project task board — GenUI sketch v2

```ui
row
  col
    title Backlog · 2
    box Scaffold taskboard plugin
      item {todo} todo
      text Adds plugin.toml, the side panel, and .rune/tasks.json loading.
      chips luau, panel
    box Board file schema
      item {todo} todo
      text id, title, description, status, owner, tags, created, updated.
      chips schema, json
  col
    title In progress · 2
    box Side panel contribution
      item {working} working · agent
      text Opens from the + launcher and remembers its tab per session.
      chips panel, ui
    box Card layout
      item {working} working · agent
      text Title, description, status dot, tags, and owner on one card.
      chips ui, design
  col
    title Review · 1
    box Read/write board file
      item {review} review · me
      text Debounced 250 ms save; reloads when the file changes on disk.
      chips storage, watcher
  col
    title Done · 2
    box Storage decided
      item {done} done
      text A .rune/tasks.json file in the repo, committed with the project.
      chips decision
    box Project scoping
      item {done} done
      text Keyed by project directory, so worktrees share one board.
      chips scoping
```

```ui
box Card
  title Scaffold taskboard plugin
  kv Status: {todo} Backlog
  kv Owner: agent
  kv Priority: {risk} High
  kv Created: 2 Dec 2026
  rule
  text Description: create plugin.toml, init.luau, register the side panel, and load tasks from .rune/tasks.json with debounced saves.
  chips luau, panel, storage
  button {primary} Start
  button Edit
```

```ui
screen New task
  title Add a task
  field Task title
  field Description
  row
    col
      toggle {on} Assign to agent
      toggle {off} Blocked
    col
      chips bug, polish, docs
  rule
  button {primary} Add to backlog
  button Cancel
```
