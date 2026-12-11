// Board state and CRUD. One state per workspace directory; every state resolves the project root
// first, so worktrees of one repository read and write the same .rune/tasks.json.

const file = require("./file");
const model = require("./model");

const board = {};

const states = new Map();
const roots = new Map();

function fresh(directory) {
  return {
    directory: directory,
    root: null,
    tasks: [],
    statuses: [],
    collapsed: {},
    status: "idle",
    error: null,
    saveError: null,
    pending: false,
    saving: false,
    revision: 0,
  };
}

board.path = function path(st) {
  return file.path(st.root || st.directory);
};

async function load(env, st) {
  st.status = "loading";
  let root = roots.get(st.directory);
  if (root === undefined) {
    root = await file.projectRoot(env.Process, st.directory);
    roots.set(st.directory, root);
  }
  st.root = root;

  const result = await file.read(env.Workspace, file.path(root));
  if (result.error != null) {
    if (file.missing(result.error)) {
      st.tasks = [];
      st.statuses = [];
      st.error = null;
      st.status = "ready";
    } else {
      st.status = "error";
      st.error = env.I18n.T("error.read", { message: result.error });
    }
  } else {
    const parsed = model.parse(result.text);
    if (parsed.error != null) {
      st.tasks = [];
      st.statuses = [];
      st.status = "error";
      st.error = env.I18n.T("error.parse", { message: parsed.error });
    } else {
      st.tasks = parsed.tasks;
      st.statuses = parsed.statuses;
      st.error = null;
      st.status = "ready";
    }
  }
  st.revision += 1;
  env.changed.Fire();
}

function kick(env, st) {
  st.pending = true;
  task.spawn(async () => {
    try {
      await load(env, st);
    } catch (e) {
      st.status = "error";
      st.error = e && e.message ? e.message : String(e);
    } finally {
      st.pending = false;
      st.revision += 1;
      env.changed.Fire();
    }
  });
}

board.refresh = function refresh(env, st, silent) {
  if (st.pending) {
    return;
  }
  if (!silent) {
    st.status = "loading";
    st.revision += 1;
    env.changed.Fire();
  }
  kick(env, st);
};

// The state for a panel render. A first read starts in the background because renders cannot yield.
board.state = function state(env, directory) {
  let st = states.get(directory);
  if (st === undefined) {
    st = fresh(directory);
    states.set(directory, st);
  }
  if (st.status === "idle") {
    st.status = "loading";
    kick(env, st);
  }
  return st;
};

// The state for a tool or handler, loading it now and waiting for a read already under way.
board.ensure = async function ensure(env, directory) {
  let st = states.get(directory);
  if (st === undefined) {
    st = fresh(directory);
    states.set(directory, st);
  }
  while (st.pending) {
    await task.wait(0.05);
  }
  if (st.status === "idle") {
    await load(env, st);
  }
  return st;
};

board.save = async function save(env, st) {
  if (st.status === "error") {
    return { ok: false, error: st.error || env.I18n.T("error.save") };
  }
  st.saving = true;
  st.revision += 1;
  env.changed.Fire();

  let result;
  try {
    result = await file.write(env.Workspace, board.path(st), model.dump(st.tasks, st.statuses));
  } catch (e) {
    result = { ok: false, error: e && e.message ? e.message : String(e) };
  }

  st.saving = false;
  st.saveError = result.ok ? null : result.error || env.I18n.T("error.write");
  st.revision += 1;
  env.changed.Fire();
  return result;
};

board.add = async function add(env, st, fields) {
  const title = file.trim(fields.title || "");
  if (title === "") {
    return { task: null, error: env.I18n.T("error.title") };
  }
  const merged = Object.assign({}, fields, { title: title });
  const task = model.create(model.nextId(st.tasks), merged, env.System.Now(), st.statuses);

  st.tasks.push(task);
  st.revision += 1;
  env.changed.Fire();
  const result = await board.save(env, st);
  if (!result.ok) {
    st.tasks = model.remove(st.tasks, task.id);
    st.revision += 1;
    env.changed.Fire();
    return { task: null, error: result.error };
  }
  return { task: task, error: null };
};

board.update = async function update(env, st, id, fields) {
  const task = model.find(st.tasks, id);
  if (task == null) {
    return { task: null, error: env.I18n.T("error.notFound") };
  }
  if (fields.title !== undefined) {
    const title = file.trim(fields.title);
    if (title === "") {
      return { task: null, error: env.I18n.T("error.title") };
    }
    task.title = title;
  }
  if (fields.description !== undefined) {
    task.description = fields.description;
  }
  if (fields.status !== undefined) {
    task.status = model.validStatus(fields.status, st.statuses);
  }
  if (fields.priority !== undefined) {
    task.priority = model.validPriority(fields.priority);
  }
  if (fields.owner !== undefined) {
    task.owner = file.trim(fields.owner);
  }
  if (fields.tags !== undefined) {
    task.tags = model.tags(fields.tags);
  }
  if (fields.comments !== undefined) {
    task.comments = model.comments(fields.comments);
  }
  task.updated = env.System.Now();

  st.revision += 1;
  env.changed.Fire();
  const result = await board.save(env, st);
  if (!result.ok) {
    return { task: task, error: result.error };
  }
  return { task: task, error: null };
};

board.remove = async function remove(env, st, id) {
  const task = model.find(st.tasks, id);
  if (task == null) {
    return { ok: false, error: env.I18n.T("error.notFound") };
  }
  st.tasks = model.remove(st.tasks, id);
  st.revision += 1;
  env.changed.Fire();
  const result = await board.save(env, st);
  if (!result.ok) {
    return { ok: false, error: result.error };
  }
  return { ok: true, error: null };
};

board.toggleColumn = function toggleColumn(env, st, status) {
  st.collapsed[status] = !st.collapsed[status];
  st.revision += 1;
  env.changed.Fire();
};

board.addStatus = async function addStatus(env, st, raw) {
  const name = file.trim(raw);
  if (name === "") {
    return { ok: false, error: env.I18n.T("error.status") };
  }
  if (model.STATUSES.includes(name) || st.statuses.includes(name)) {
    return { ok: false, error: env.I18n.T("error.statusExists") };
  }
  const previous = st.statuses;
  st.statuses = previous.concat([name]);
  st.revision += 1;
  env.changed.Fire();
  const result = await board.save(env, st);
  if (!result.ok) {
    st.statuses = previous;
    st.revision += 1;
    env.changed.Fire();
  }
  return { ok: result.ok, error: result.error };
};

board.removeStatus = async function removeStatus(env, st, name) {
  if (!st.statuses.includes(name)) {
    return { ok: false, error: env.I18n.T("error.notFound") };
  }
  const previousStatuses = st.statuses;
  const previousTasks = st.tasks;
  const kept = st.statuses.filter((status) => status !== name);
  const moved = st.tasks.map((task) => {
    if (task.status !== name) {
      return task;
    }
    return Object.assign({}, task, { status: "backlog" });
  });
  st.statuses = kept;
  st.tasks = moved;
  st.revision += 1;
  env.changed.Fire();
  const result = await board.save(env, st);
  if (!result.ok) {
    st.statuses = previousStatuses;
    st.tasks = previousTasks;
    st.revision += 1;
    env.changed.Fire();
  }
  return { ok: result.ok, error: result.error };
};

board.reload = function reload(env) {
  for (const st of states.values()) {
    if (st.status !== "idle" && !st.pending) {
      board.refresh(env, st, true);
    }
  }
};

module.exports = board;
