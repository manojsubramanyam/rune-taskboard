// Task model: normalization, statuses, priorities, comments, parse and dump.

const json = require("./json");

const model = {};

model.STATUSES = ["backlog", "in_progress", "review", "done"];
model.PRIORITIES = ["low", "medium", "high"];

function trim(text) {
  return String(text == null ? "" : text).replace(/^\s+|\s+$/g, "");
}

model.customStatuses = function customStatuses(value) {
  const out = [];
  const seen = new Set(model.STATUSES);
  if (Array.isArray(value)) {
    for (const item of value) {
      if (typeof item !== "string") {
        continue;
      }
      const text = trim(item);
      if (text !== "" && !seen.has(text)) {
        seen.add(text);
        out.push(text);
      }
    }
  }
  return out;
};

model.allStatuses = function allStatuses(custom) {
  const out = [];
  const seen = new Set();
  for (const status of model.STATUSES) {
    seen.add(status);
    out.push(status);
  }
  for (const status of model.customStatuses(custom)) {
    if (!seen.has(status)) {
      seen.add(status);
      out.push(status);
    }
  }
  return out;
};

model.validStatus = function validStatus(status, custom) {
  return model.allStatuses(custom).includes(status) ? status : "backlog";
};

model.validPriority = function validPriority(priority) {
  return model.PRIORITIES.includes(priority) ? priority : "medium";
};

model.tags = function tags(value) {
  const out = [];
  if (!Array.isArray(value)) {
    return out;
  }
  for (const item of value) {
    if (typeof item !== "string") {
      continue;
    }
    const text = trim(item);
    if (text !== "") {
      out.push(text);
    }
  }
  return out;
};

model.comments = function comments(value) {
  const out = [];
  if (!Array.isArray(value)) {
    return out;
  }
  for (const item of value) {
    if (item == null || typeof item !== "object" || Array.isArray(item)) {
      continue;
    }
    if (typeof item.body !== "string" || item.body === "") {
      continue;
    }
    out.push({
      id: typeof item.id === "string" ? item.id : "",
      author: typeof item.author === "string" ? item.author : "",
      body: item.body,
      created: typeof item.created === "number" ? item.created : 0,
    });
  }
  return out;
};

model.normalize = function normalize(raw, custom) {
  if (raw == null || typeof raw !== "object" || Array.isArray(raw)) {
    return null;
  }
  if (typeof raw.title !== "string") {
    return null;
  }
  const title = trim(raw.title);
  if (title === "") {
    return null;
  }
  const created = typeof raw.created === "number" ? raw.created : 0;
  const updated = typeof raw.updated === "number" ? raw.updated : created;
  let id;
  if (typeof raw.id === "string" && raw.id !== "") {
    id = raw.id;
  } else if (typeof raw.id === "number") {
    id = String(raw.id);
  } else {
    id = String(created);
  }
  return {
    id: id,
    title: title,
    description: typeof raw.description === "string" ? raw.description : "",
    status: model.validStatus(raw.status, custom),
    priority: model.validPriority(raw.priority),
    owner: typeof raw.owner === "string" ? raw.owner : "",
    tags: model.tags(raw.tags),
    comments: model.comments(raw.comments),
    created: created,
    updated: updated,
  };
};

model.parse = function parse(raw) {
  if (raw == null || raw === "") {
    return { tasks: [], statuses: [], error: null };
  }
  const [doc, err] = json.decode(raw);
  if (doc == null || typeof doc !== "object") {
    return { tasks: [], statuses: [], error: err || "Board file is not valid JSON" };
  }
  let list = doc.tasks;
  if (!Array.isArray(list)) {
    if (Array.isArray(doc)) {
      list = doc;
    } else {
      return { tasks: [], statuses: [], error: "Board file has no tasks array" };
    }
  }
  const statuses = model.customStatuses(doc.statuses);
  const out = [];
  for (const item of list) {
    const task = model.normalize(item, statuses);
    if (task != null) {
      out.push(task);
    }
  }
  return { tasks: out, statuses: statuses, error: null };
};

model.dump = function dump(tasks, statuses) {
  return json.encode({ version: 2, statuses: model.customStatuses(statuses), tasks: tasks });
};

model.find = function find(tasks, id) {
  if (id == null || id === "") {
    return null;
  }
  for (const task of tasks) {
    if (task.id === id) {
      return task;
    }
  }
  return null;
};

model.create = function create(id, fields, now, custom) {
  return {
    id: id,
    title: trim(fields.title || ""),
    description: fields.description || "",
    status: model.validStatus(fields.status, custom),
    priority: model.validPriority(fields.priority),
    owner: fields.owner || "",
    tags: model.tags(fields.tags),
    comments: model.comments(fields.comments),
    created: now,
    updated: now,
  };
};

model.remove = function remove(tasks, id) {
  return tasks.filter((task) => task.id !== id);
};

model.nextId = function nextId(tasks) {
  let highest = 0;
  for (const task of tasks) {
    const id = task && task.id;
    if (typeof id === "string" && /^\d+$/.test(id)) {
      const n = parseInt(id, 10) || 0;
      if (n > highest) {
        highest = n;
      }
    }
  }
  let start = highest + 1;
  if (start < 10000) {
    start = 10000;
  }
  for (let offset = 0; offset < 90000; offset++) {
    let n = start + offset;
    if (n > 99999) {
      n = 10000 + ((n - 10000) % 90000);
    }
    const candidate = String(n).padStart(5, "0");
    if (model.find(tasks, candidate) == null) {
      return candidate;
    }
  }
  return "00000";
};

model.byStatus = function byStatus(tasks, status) {
  const out = tasks.filter((task) => task.status === status);
  out.sort((a, b) => (b.updated || 0) - (a.updated || 0));
  return out;
};

module.exports = model;
