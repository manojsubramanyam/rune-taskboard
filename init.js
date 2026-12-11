// Task board: a project-level board kept in .rune/tasks.json, with a Rune panel, three dialogs,
// palette commands, and MCP tools the agent can use.

const plugin = require("@opencode/plugin");
const board = require("./board");
const model = require("./model");
const file = require("./file");
const view = require("./ui");

const PANEL = "board";

module.exports = plugin.defineWindow((ctx) => {
  const I18n = ctx.GetService("I18n");
  const Workspace = ctx.GetService("Workspace");
  const Process = ctx.GetService("Process");
  const App = ctx.GetService("App");
  const System = ctx.GetService("System");
  const Toast = ctx.GetService("Toast");
  const Sessions = ctx.GetService("Sessions");
  const Layout = ctx.GetService("Layout");
  const Dialog = ctx.GetService("Dialog");

  const changed = ctx.CreateSignal();

  const dialog = {
    status: "backlog",
    priority: "medium",
    confirmDelete: false,
    busy: false,
  };
  const statusState = {
    directory: null,
    error: null,
  };
  const newTask = {
    status: "backlog",
    priority: "medium",
    busy: false,
  };

  const env = {
    Workspace: Workspace,
    Process: Process,
    App: App,
    System: System,
    I18n: I18n,
    Toast: Toast,
    changed: changed,
    search: ctx.CreateEditor(""),
    statusName: ctx.CreateEditor(""),
    commentText: ctx.CreateEditor(""),
    statusState: statusState,
    taskTitle: ctx.CreateEditor(""),
    taskDescription: ctx.CreateEditor(""),
    taskOwner: ctx.CreateEditor(""),
    taskTags: ctx.CreateEditor(""),
    newTitle: ctx.CreateEditor(""),
    newDescription: ctx.CreateEditor(""),
    newOwner: ctx.CreateEditor(""),
    newTags: ctx.CreateEditor(""),
    dialog: dialog,
    newTask: newTask,
  };

  function splitTags(raw) {
    const out = [];
    const seen = new Set();
    for (const part of String(raw).split(",")) {
      const text = file.trim(part);
      if (text !== "" && !seen.has(text)) {
        seen.add(text);
        out.push(text);
      }
    }
    return out;
  }

  function joinTags(tags) {
    if (!Array.isArray(tags)) {
      return "";
    }
    return tags.join(", ");
  }

  function resetTaskDialog() {
    dialog.taskId = null;
    dialog.directory = null;
    dialog.confirmDelete = false;
    dialog.error = null;
    dialog.busy = false;
  }

  function resetNewDialog() {
    newTask.directory = null;
    newTask.error = null;
    newTask.busy = false;
  }

  function closeDialog() {
    Dialog.Close();
    resetTaskDialog();
    resetNewDialog();
    changed.Fire();
  }

  function openTask(id, directory) {
    const st = board.state(env, directory);
    const task = model.find(st.tasks, id);
    if (task == null) {
      return;
    }
    dialog.taskId = id;
    dialog.directory = directory;
    dialog.status = task.status;
    dialog.priority = task.priority;
    dialog.confirmDelete = false;
    dialog.error = null;
    dialog.busy = false;
    env.taskTitle.SetText(task.title);
    env.taskDescription.SetText(task.description || "");
    env.taskOwner.SetText(task.owner || "");
    env.taskTags.SetText(joinTags(task.tags));
    env.commentText.SetText("");
    statusState.error = null;
    Dialog.Open("task");
    changed.Fire();
  }

  function openNew(directory, status) {
    newTask.directory = directory;
    newTask.status = model.validStatus(status, board.state(env, directory).statuses);
    newTask.priority = "medium";
    newTask.error = null;
    newTask.busy = false;
    env.newTitle.SetText("");
    env.newDescription.SetText("");
    env.newOwner.SetText("");
    env.newTags.SetText("");
    Dialog.Open("new-task");
    changed.Fire();
    task.delay(0.05, () => {
      env.newTitle.Focus();
    });
  }

  function refresh(directory) {
    board.refresh(env, board.state(env, directory), false);
  }

  async function saveTask() {
    if (dialog.directory == null || dialog.taskId == null || dialog.busy) {
      return;
    }
    const title = file.trim(env.taskTitle.Text());
    if (title === "") {
      dialog.error = I18n.T("error.title");
      changed.Fire();
      return;
    }

    dialog.busy = true;
    dialog.error = null;
    changed.Fire();

    const st = await board.ensure(env, dialog.directory);
    const result = await board.update(env, st, dialog.taskId, {
      title: title,
      description: env.taskDescription.Text(),
      status: dialog.status,
      priority: dialog.priority,
      owner: env.taskOwner.Text(),
      tags: splitTags(env.taskTags.Text()),
    });

    dialog.busy = false;
    if (result.task == null || result.error != null) {
      dialog.error = result.error || I18n.T("error.save");
      Toast.Error(I18n.T("toast.saveFailed"), dialog.error);
    } else {
      Toast.Success(I18n.T("toast.updated"), title);
      closeDialog();
      return;
    }
    changed.Fire();
  }

  async function deleteTask() {
    if (dialog.directory == null || dialog.taskId == null || dialog.busy) {
      return;
    }

    dialog.busy = true;
    dialog.error = null;
    changed.Fire();

    const st = await board.ensure(env, dialog.directory);
    const result = await board.remove(env, st, dialog.taskId);

    dialog.busy = false;
    if (!result.ok) {
      dialog.error = result.error || I18n.T("error.delete");
      Toast.Error(I18n.T("toast.deleteFailed"), dialog.error);
      changed.Fire();
      return;
    }

    Toast.Success(I18n.T("toast.deleted"));
    closeDialog();
  }

  async function createTask() {
    if (newTask.directory == null || newTask.busy) {
      return;
    }
    const title = file.trim(env.newTitle.Text());
    if (title === "") {
      newTask.error = I18n.T("error.title");
      changed.Fire();
      return;
    }

    newTask.busy = true;
    newTask.error = null;
    changed.Fire();

    const st = await board.ensure(env, newTask.directory);
    if (st.status === "error") {
      newTask.busy = false;
      newTask.error = st.error || I18n.T("error.read", { message: "" });
      changed.Fire();
      return;
    }

    const result = await board.add(env, st, {
      title: title,
      description: env.newDescription.Text(),
      status: newTask.status,
      priority: newTask.priority,
      owner: env.newOwner.Text(),
      tags: splitTags(env.newTags.Text()),
    });

    newTask.busy = false;
    if (result.task == null || result.error != null) {
      newTask.error = result.error || I18n.T("error.save");
      Toast.Error(I18n.T("toast.createFailed"), newTask.error);
      changed.Fire();
      return;
    }

    Toast.Success(I18n.T("toast.created"), title);
    closeDialog();
  }

  async function addComment() {
    if (dialog.directory == null || dialog.taskId == null) {
      return;
    }
    const body = file.trim(env.commentText.Text());
    if (body === "") {
      dialog.error = I18n.T("error.comment");
      changed.Fire();
      return;
    }
    const st = await board.ensure(env, dialog.directory);
    const task = model.find(st.tasks, dialog.taskId);
    if (task == null) {
      return;
    }
    const comments = model.comments(task.comments);
    const now = env.System.Now();
    const owner = file.trim(env.taskOwner.Text());
    comments.push({
      id: model.nextId(st.tasks) + "-" + String(now),
      author: owner !== "" ? owner : I18n.T("comment.you"),
      body: body,
      created: now,
    });
    const result = await board.update(env, st, dialog.taskId, { comments: comments });
    if (result.error != null) {
      dialog.error = result.error;
      Toast.Error(I18n.T("toast.commentFailed"), result.error);
      changed.Fire();
      return;
    }
    env.commentText.SetText("");
    dialog.error = null;
    Toast.Success(I18n.T("toast.commentAdded"));
    changed.Fire();
  }

  function openStatuses(directory) {
    statusState.directory = directory;
    statusState.error = null;
    env.statusName.SetText("");
    Dialog.Open("statuses");
    changed.Fire();
  }

  async function addStatus() {
    if (statusState.directory == null) {
      return;
    }
    const st = await board.ensure(env, statusState.directory);
    const result = await board.addStatus(env, st, env.statusName.Text());
    if (!result.ok) {
      statusState.error = result.error;
      changed.Fire();
      return;
    }
    env.statusName.SetText("");
    statusState.error = null;
    Toast.Success(I18n.T("toast.statusAdded"));
    changed.Fire();
  }

  async function removeStatus(status) {
    if (statusState.directory == null) {
      return;
    }
    const st = await board.ensure(env, statusState.directory);
    const result = await board.removeStatus(env, st, status);
    if (!result.ok) {
      statusState.error = result.error;
      changed.Fire();
      return;
    }
    statusState.error = null;
    Toast.Success(I18n.T("toast.statusRemoved"), status);
    changed.Fire();
  }

  function toggleColumn(directory, status) {
    const st = board.state(env, directory);
    board.toggleColumn(env, st, status);
  }

  async function copyTask() {
    if (dialog.directory == null || dialog.taskId == null) {
      return;
    }
    const st = await board.ensure(env, dialog.directory);
    const task = model.find(st.tasks, dialog.taskId);
    let title = file.trim(env.taskTitle.Text());
    if (title === "" && task != null) {
      title = task.title;
    }
    const lines = [title];
    const description = env.taskDescription.Text();
    if (description !== "") {
      lines.push("");
      lines.push(description);
    }
    lines.push("");
    lines.push(I18n.T("field.status") + ": " + I18n.T("status." + dialog.status));
    lines.push(I18n.T("field.priority") + ": " + I18n.T("priority." + dialog.priority));
    const owner = file.trim(env.taskOwner.Text());
    if (owner !== "") {
      lines.push(I18n.T("field.owner") + ": " + owner);
    }
    const tags = splitTags(env.taskTags.Text());
    if (tags.length > 0) {
      lines.push(I18n.T("field.tags") + ": " + tags.join(", "));
    }
    if (task != null && task.created > 0) {
      lines.push(I18n.T("meta.created", { date: I18n.Date(task.created, "monthDayYear") }));
    }
    if (task != null && task.updated > 0) {
      lines.push(I18n.T("meta.updated", { date: I18n.Date(task.updated, "monthDayYear") }));
    }
    const comments = task != null ? model.comments(task.comments) : [];
    if (comments.length > 0) {
      lines.push("");
      lines.push(I18n.T("field.comments", { count: comments.length }));
      for (const comment of comments) {
        const author = comment.author !== "" ? comment.author : I18n.T("comment.you");
        const when = comment.created > 0 ? I18n.Date(comment.created, "monthDayYear") : "";
        lines.push(author + (when !== "" ? "  /  " + when : "") + ": " + comment.body);
      }
    }
    lines.push(I18n.T("meta.id", { id: dialog.taskId }));
    System.CopyText(lines.join("\n"));
    Toast.Success(I18n.T("toast.copied"), title);
  }

  env.openTask = openTask;
  env.openNew = openNew;
  env.closeDialog = closeDialog;
  env.copyTask = copyTask;
  env.addComment = addComment;
  env.openStatuses = openStatuses;
  env.addStatus = addStatus;
  env.removeStatus = removeStatus;
  env.toggleColumn = toggleColumn;
  env.refresh = refresh;
  env.saveTask = saveTask;
  env.deleteTask = deleteTask;
  env.createTask = createTask;

  ctx.AddPanel({
    id: PANEL,
    title: I18n.T("panel.title"),
    description: I18n.T("panel.description"),
    icon: "circle-check",
    order: 60,
    width: 560,
    mobile: { title: I18n.T("panel.title"), order: 60, kind: "tab", icon: "circle-check" },
    render: (v, props) => view.renderBoard(env, v, props),
  });

  ctx.AddDialog({
    id: "task",
    title: I18n.T("dialog.task"),
    size: "tall",
    render: (v) => view.renderTaskDialog(env, v),
    onDismiss: () => {
      resetTaskDialog();
      changed.Fire();
    },
  });

  ctx.AddDialog({
    id: "new-task",
    title: I18n.T("dialog.newTask"),
    size: "normal",
    render: (v) => view.renderNewDialog(env, v),
    onDismiss: () => {
      resetNewDialog();
      changed.Fire();
    },
  });

  ctx.AddDialog({
    id: "statuses",
    title: I18n.T("dialog.statuses"),
    size: "normal",
    render: (v) => view.renderStatusesDialog(env, v),
    onDismiss: () => {
      statusState.directory = null;
      statusState.error = null;
      changed.Fire();
    },
  });

  ctx.AddCommand({
    id: "open",
    title: I18n.T("command.open"),
    description: I18n.T("command.openDescription"),
    group: I18n.T("command.group"),
    bind: "mod+alt+t",
    requiresSession: true,
    run: () => {
      Layout.TogglePanel(PANEL);
    },
  });

  ctx.AddCommand({
    id: "new-task",
    title: I18n.T("command.new"),
    description: I18n.T("command.newDescription"),
    group: I18n.T("command.group"),
    requiresSession: true,
    run: () => {
      const session = Sessions.Routed();
      if (session == null) {
        return;
      }
      Layout.OpenPanel(PANEL, { sessionId: session.id });
      openNew(session.directory, "backlog");
    },
  });

  const STATUS_SCHEMA = {
    type: "string",
    enum: model.STATUSES,
    description: "backlog, in_progress, review or done",
  };
  const PRIORITY_SCHEMA = {
    type: "string",
    enum: model.PRIORITIES,
    description: "low, medium or high",
  };
  const TAGS_SCHEMA = {
    type: "array",
    items: { type: "string" },
    description: "Short labels, without commas.",
  };

  async function toolState(context) {
    const st = await board.ensure(env, context.directory);
    if (st.status === "error") {
      throw new Error(st.error || I18n.T("error.read", { message: "" }));
    }
    return st;
  }

  function taskResult(st, task) {
    return { ok: true, task: task, path: board.path(st) };
  }

  function requireId(args) {
    if (typeof args.id !== "string" || args.id === "") {
      throw new Error("id is required");
    }
    return args.id;
  }

  ctx.AddMcpTool({
    name: "list_tasks",
    description: "List the tasks on this project's task board, optionally filtered by status.",
    inputSchema: {
      type: "object",
      properties: { status: STATUS_SCHEMA },
      additionalProperties: false,
    },
    call: async (args, context) => {
      const st = await toolState(context);
      const out = st.tasks.filter((task) => args.status == null || task.status === args.status);
      return { project: st.root, path: board.path(st), statuses: model.allStatuses(st.statuses), count: out.length, tasks: out };
    },
  });

  ctx.AddMcpTool({
    name: "get_task",
    description: "Read one task from this project's task board by id.",
    inputSchema: {
      type: "object",
      properties: { id: { type: "string" } },
      required: ["id"],
      additionalProperties: false,
    },
    call: async (args, context) => {
      const st = await toolState(context);
      const task = model.find(st.tasks, requireId(args));
      if (task == null) {
        throw new Error("Task not found");
      }
      return taskResult(st, task);
    },
  });

  ctx.AddMcpTool({
    name: "add_task",
    description: "Add a task with a title and description to this project's task board.",
    inputSchema: {
      type: "object",
      properties: {
        title: { type: "string", description: "Short task title." },
        description: { type: "string", description: "What the task needs." },
        status: STATUS_SCHEMA,
        priority: PRIORITY_SCHEMA,
        owner: { type: "string" },
        tags: TAGS_SCHEMA,
      },
      required: ["title"],
      additionalProperties: false,
    },
    call: async (args, context) => {
      const st = await toolState(context);
      const result = await board.add(env, st, {
        title: args.title,
        description: args.description,
        status: args.status,
        priority: args.priority,
        owner: args.owner,
        tags: args.tags,
      });
      if (result.task == null) {
        throw new Error(result.error || "Could not add the task");
      }
      return taskResult(st, result.task);
    },
  });

  ctx.AddMcpTool({
    name: "update_task",
    description: "Change a task's title, description, status, priority, owner or tags.",
    inputSchema: {
      type: "object",
      properties: {
        id: { type: "string" },
        title: { type: "string" },
        description: { type: "string" },
        status: STATUS_SCHEMA,
        priority: PRIORITY_SCHEMA,
        owner: { type: "string" },
        tags: TAGS_SCHEMA,
      },
      required: ["id"],
      additionalProperties: false,
    },
    call: async (args, context) => {
      const st = await toolState(context);
      const id = requireId(args);
      const fields = {};
      if (args.title !== undefined) fields.title = args.title;
      if (args.description !== undefined) fields.description = args.description;
      if (args.status !== undefined) fields.status = args.status;
      if (args.priority !== undefined) fields.priority = args.priority;
      if (args.owner !== undefined) fields.owner = args.owner;
      if (args.tags !== undefined) fields.tags = args.tags;

      const result = await board.update(env, st, id, fields);
      if (result.task == null) {
        throw new Error(result.error || "Task not found");
      }
      if (result.error != null) {
        return { ok: false, error: result.error, task: result.task, path: board.path(st) };
      }
      return taskResult(st, result.task);
    },
  });

  ctx.AddMcpTool({
    name: "move_task",
    description: "Move a task to another column: backlog, in_progress, review or done.",
    inputSchema: {
      type: "object",
      properties: { id: { type: "string" }, status: STATUS_SCHEMA },
      required: ["id", "status"],
      additionalProperties: false,
    },
    call: async (args, context) => {
      const st = await toolState(context);
      const result = await board.update(env, st, requireId(args), { status: args.status });
      if (result.task == null) {
        throw new Error(result.error || "Task not found");
      }
      if (result.error != null) {
        return { ok: false, error: result.error, task: result.task, path: board.path(st) };
      }
      return taskResult(st, result.task);
    },
  });

  ctx.AddMcpTool({
    name: "add_comment",
    description: "Add a comment to a task on this project's board.",
    inputSchema: {
      type: "object",
      properties: {
        id: { type: "string" },
        body: { type: "string" },
        author: { type: "string" },
      },
      required: ["id", "body"],
      additionalProperties: false,
    },
    call: async (args, context) => {
      const st = await toolState(context);
      const id = requireId(args);
      const task = model.find(st.tasks, id);
      if (task == null) {
        throw new Error("Task not found");
      }
      if (typeof args.body !== "string" || file.trim(args.body) === "") {
        throw new Error("body is required");
      }
      const comments = model.comments(task.comments);
      const now = env.System.Now();
      comments.push({
        id: model.nextId(st.tasks) + "-" + String(now),
        author: args.author || "agent",
        body: args.body,
        created: now,
      });
      const result = await board.update(env, st, id, { comments: comments });
      if (result.task == null) {
        throw new Error(result.error || "Could not add the comment");
      }
      return taskResult(st, result.task);
    },
  });

  ctx.AddMcpTool({
    name: "delete_task",
    description: "Delete a task from this project's task board.",
    inputSchema: {
      type: "object",
      properties: { id: { type: "string" } },
      required: ["id"],
      additionalProperties: false,
    },
    call: async (args, context) => {
      const st = await toolState(context);
      const id = requireId(args);
      const result = await board.remove(env, st, id);
      if (!result.ok) {
        throw new Error(result.error || "Could not delete the task");
      }
      return { ok: true, id: id, path: board.path(st) };
    },
  });

  let timer = null;
  Workspace.FileChanged.Connect((path) => {
    const changedPath = file.slashes(path);
    const suffix = "/.rune/tasks.json";
    if (changedPath === ".rune/tasks.json" || changedPath.endsWith(suffix)) {
      if (timer != null) {
        task.cancel(timer);
      }
      timer = task.delay(0.25, () => {
        timer = null;
        board.reload(env);
      });
    }
  });
});
