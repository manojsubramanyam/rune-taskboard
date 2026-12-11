// The board panel and its dialogs. Looks follow the app's semantic tokens so light and dark
// themes need no separate styling.

const ui = require("@opencode/ui");
const board = require("./board");
const model = require("./model");
const file = require("./file");

const view = {};

const STATUS_COLOR = {
  backlog: "text-weaker",
  in_progress: "accent",
  review: "status-warning",
  done: "status-success",
};

const PRIORITY_COLOR = {
  low: "text-weaker",
  medium: "status-info",
  high: "status-danger",
};

function basename(path) {
  const clean = String(path).replace(/[\/\\]+$/, "");
  const match = clean.match(/([^\/\\]+)$/);
  return match ? match[1] : clean;
}

function matches(task, query) {
  if (query === "") {
    return true;
  }
  const haystack = [
    task.title || "",
    task.description || "",
    task.owner || "",
    (task.tags || []).join(" "),
    model.validStatus(task.status, null),
  ].join("\n").toLowerCase();
  return haystack.includes(query.toLowerCase());
}

function dot(color) {
  return ui.box({ w: 8, h: 8, radius: 4, fill: color, shrink: false });
}

function tagChip(text) {
  return ui.box({ px: 6, py: 2, radius: 4, fill: "surface-2" }, [
    ui.text(text, { size: 10, color: "text-weak", noWrap: true }),
  ]);
}

function labeled(env, label, field) {
  return ui.col({ w: "full", gap: 4 }, [
    ui.text(label, { size: 11, color: "text-weak" }),
    field,
  ]);
}

function statusOptions(env, custom) {
  return model.allStatuses(custom).map((status) => ({
    value: status,
    label: env.I18n.T("status." + status),
  }));
}

function priorityOptions(env) {
  return model.PRIORITIES.map((priority) => ({
    value: priority,
    label: env.I18n.T("priority." + priority),
  }));
}

function card(env, v, st, task) {
  const children = [];

  const meta = [
    dot(PRIORITY_COLOR[task.priority] || "text-weaker"),
    ui.text(env.I18n.T("priority." + task.priority), { size: 10, color: "text-weak" }),
    ui.spacer(),
  ];
  if (task.updated && task.updated > 0) {
    meta.push(ui.text(env.I18n.Date(task.updated, "monthDay"), { size: 10, color: "text-weaker", noWrap: true }));
  }
  children.push(ui.row({ w: "full", gap: 6, align: "center" }, meta));

  children.push(ui.text(task.title, {
    size: 13,
    weight: "medium",
    lineHeight: 18,
    color: "text-strong",
    wrap: true,
  }));

  if (typeof task.description === "string" && task.description !== "") {
    children.push(ui.text(task.description, {
      size: 12,
      lineHeight: 16,
      color: "text-weak",
      wrap: true,
      selectable: true,
    }));
  }

  if (Array.isArray(task.tags) && task.tags.length > 0) {
    const tags = [];
    for (let i = 0; i < Math.min(task.tags.length, 3); i++) {
      tags.push(tagChip(task.tags[i]));
    }
    children.push(ui.row({ w: "full", gap: 4, wrap: true }, tags));
  }

  if (typeof task.owner === "string" && task.owner !== "") {
    const letter = task.owner.slice(0, 1).toUpperCase();
    children.push(ui.row({ w: "full", gap: 6, align: "center", mt: 2 }, [
      ui.box({ w: 20, h: 20, radius: 10, fill: "surface-3", center: true, help: task.owner }, [
        ui.text(letter, { size: 10, weight: "semibold", color: "text-base" }),
      ]),
      ui.text(task.owner, { size: 11, color: "text-weak", truncate: true, shrink: true, minW: 0 }),
    ]));
  }

  return ui.col({
    key: "task:" + task.id,
    w: "full",
    pad: 10,
    gap: 6,
    fill: "surface-1",
    border: "border-weak",
    radius: 8,
    hover: "surface-hover",
    cursor: "pointer",
    onPress: v.Handler(() => {
      env.openTask(task.id, st.directory);
    }),
  }, children);
}

function column(env, v, st, status, query, wide, collapsed) {
  const all = model.byStatus(st.tasks, status);
  const shown = all.filter((task) => matches(task, query));

  const cards = [];
  if (collapsed) {
    cards.push(ui.box({ w: "full", h: 32, center: true }, [
      ui.text(env.I18n.T("column.collapsed"), { size: 11, color: "text-weaker" }),
    ]));
  } else {
    for (const task of shown) {
      cards.push(card(env, v, st, task));
    }
    if (shown.length === 0) {
      cards.push(ui.box({ w: "full", h: 56, center: true, radius: 8, border: "border-weak" }, [
        ui.text(env.I18n.T("column.empty"), { size: 11, color: "text-weaker" }),
      ]));
    }
  }

  const headerRow = ui.row({ w: "full", gap: 6, align: "center" }, [
    dot(STATUS_COLOR[status] || "text-weaker"),
    ui.text(env.I18n.T("status." + status), { size: 12, weight: "semibold", color: "text-strong" }),
    ui.box({ px: 6, py: 1, radius: 8, fill: "surface-2" }, [
      ui.text(String(all.length), { size: 10, color: "text-weak", tabular: true }),
    ]),
    ui.spacer(),
    ui.iconButton({
      key: "collapse:" + status,
      icon: collapsed ? "chevron-right" : "chevron-down",
      variant: "ghost",
      size: "small",
      label: env.I18n.T(collapsed ? "action.expand" : "action.collapse"),
      help: env.I18n.T(collapsed ? "action.expand" : "action.collapse"),
      onPress: v.Handler(() => {
        env.toggleColumn(st.directory, status);
      }),
    }),
    ui.iconButton({
      key: "add:" + status,
      icon: "plus",
      variant: "ghost",
      size: "small",
      label: env.I18n.T("column.add"),
      help: env.I18n.T("column.add"),
      onPress: v.Handler(() => {
        env.openNew(st.directory, status);
      }),
    }),
  ]);

  return ui.col({
    key: "column:" + status,
    gap: 8,
    pad: 8,
    w: wide ? 240 : "full",
    grow: wide ? 1 : 0,
    minW: wide ? 220 : undefined,
    h: wide ? "full" : undefined,
    shrink: wide ? false : undefined,
    fill: "bg-weak",
    border: "border-weak",
    radius: 10,
  }, [
    headerRow,
    ui.col({
      w: "full",
      gap: 8,
      grow: wide ? 1 : 0,
      minH: wide ? 0 : undefined,
      scrollY: wide,
    }, cards),
  ]);
}

function body(env, v, st, props, query, wide) {
  if (st.error != null) {
    return ui.col({ w: "full", grow: 1, center: true, gap: 10, px: 24 }, [
      ui.text(env.I18n.T("error.title"), { size: 13, weight: "semibold", color: "text-strong" }),
      ui.text(st.error, { size: 12, color: "text-weak", wrap: true, textAlign: "center" }),
      ui.button({
        text: env.I18n.T("action.retry"),
        variant: "primary",
        size: "small",
        onPress: v.Handler(() => {
          env.refresh(st.directory);
        }),
      }),
    ]);
  }

  const nodes = [];
  if (st.saveError != null) {
    nodes.push(ui.row({
      w: "full",
      mx: 12,
      mt: 12,
      px: 10,
      py: 8,
      gap: 8,
      align: "center",
      fill: "status-danger-bg",
      border: "border-weak",
      radius: 6,
    }, [
      ui.text(st.saveError, { size: 11, color: "status-danger", wrap: true, grow: 1 }),
    ]));
  }

  const columns = model.allStatuses(st.statuses).map((status) =>
    column(env, v, st, status, query, wide, st.collapsed[status] === true)
  );

  if (wide) {
    nodes.push(ui.row({
      w: "full",
      grow: 1,
      minH: 0,
      gap: 12,
      px: 12,
      pb: 12,
      scrollX: true,
      align: "stretch",
    }, columns));
  } else {
    nodes.push(ui.col({
      w: "full",
      grow: 1,
      minH: 0,
      gap: 12,
      px: 12,
      pb: 12,
      scrollY: true,
    }, columns));
  }

  return ui.col({ w: "full", grow: 1, minH: 0 }, nodes);
}

function header(env, v, st, props) {
  const actions = [];

  actions.push(ui.button({
    text: env.I18n.T("action.statuses"),
    variant: "ghost",
    size: "small",
    onPress: v.Handler(() => {
      env.openStatuses(st.directory);
    }),
  }));
  if (props.width >= 560) {
    actions.push(ui.field({
      key: "taskboard-search",
      editor: env.search,
      variant: "filter",
      w: props.width < 760 ? 130 : 180,
      placeholder: env.I18n.T("panel.search"),
    }));
  }
  if (props.width >= 460) {
    actions.push(ui.button({
      text: env.I18n.T("action.refresh"),
      variant: "ghost",
      size: "small",
      onPress: v.Handler(() => {
        env.refresh(st.directory);
      }),
    }));
  }
  actions.push(ui.button({
    text: env.I18n.T("action.new"),
    variant: "primary",
    size: "small",
    icon: "plus",
    onPress: v.Handler(() => {
      env.openNew(st.directory, "backlog");
    }),
  }));

  const children = [
    ui.icon("circle-check", { size: 16, color: "text-interactive" }),
    ui.col({ gap: 0, shrink: true, minW: 0 }, [
      ui.text(env.I18n.T("panel.title"), { size: 13, weight: "semibold", color: "text-strong" }),
      ui.text(basename(st.root || st.directory), { size: 10, color: "text-weaker", truncate: true }),
    ]),
    ui.spacer(),
  ].concat(actions);

  return ui.frame({ w: "full", direction: "col", border: "border-weak", borderSides: [0, 0, 1, 0] }, [
    ui.row({ w: "full", h: 52, px: 12, gap: 8, align: "center" }, children),
  ]);
}

view.renderBoard = function renderBoard(env, v, props) {
  const st = board.state(env, props.directory);
  const query = file.trim(env.search.Text());
  const wide = props.width >= 720;
  const collapseKey = model.allStatuses(st.statuses)
    .map((status) => status + "=" + (st.collapsed[status] ? "1" : "0"))
    .join(",");
  const look = env.I18n.Locale().id + ":" + env.I18n.Direction();

  const headerNode = v.Memo("taskboard-header", [
    props.directory,
    st.root || "",
    String(props.width),
    String(env.search.Version()),
    look,
  ].join("|"), () => header(env, v, st, props));

  const bodyNode = v.Memo("taskboard-body", [
    st.directory,
    String(st.revision),
    st.status,
    st.error || "",
    st.saveError || "",
    String(st.saving),
    query,
    String(props.width),
    String(wide),
    collapseKey,
    look,
  ].join("|"), () => {
    if (st.status === "idle" || st.status === "loading") {
      return ui.col({ w: "full", grow: 1, center: true, gap: 8 }, [
        ui.loader({}),
        ui.text(env.I18n.T("board.loading"), { size: 11, color: "text-weak" }),
      ]);
    }
    return body(env, v, st, props, query, wide);
  });

  return ui.col({ w: "full", h: "full", fill: "bg-base" }, [headerNode, bodyNode]);
};

function taskFooter(env, v, st) {
  const d = env.dialog;
  const buttons = [];

  if (d.confirmDelete) {
    buttons.push(ui.text(env.I18n.T("dialog.confirmDelete"), {
      size: 12,
      color: "status-danger",
      wrap: true,
      grow: 1,
    }));
    buttons.push(ui.button({
      text: env.I18n.T("action.cancel"),
      variant: "ghost",
      size: "small",
      onPress: v.Handler(() => {
        d.confirmDelete = false;
        env.changed.Fire();
      }),
    }));
    buttons.push(ui.button({
      text: env.I18n.T("action.delete"),
      variant: "danger",
      size: "small",
      loading: d.busy,
      disabled: d.busy,
      onPress: v.Handler(async () => {
        await env.deleteTask();
      }),
    }));
  } else {
    buttons.push(ui.button({
      text: env.I18n.T("action.copyTask"),
      variant: "outline",
      size: "small",
      icon: "copy",
      help: env.I18n.T("action.copyTask"),
      onPress: v.Handler(async () => {
        await env.copyTask();
      }),
    }));
    buttons.push(ui.button({
      text: env.I18n.T("action.delete"),
      variant: "danger",
      size: "small",
      onPress: v.Handler(() => {
        d.confirmDelete = true;
        d.error = null;
        env.changed.Fire();
      }),
    }));
    buttons.push(ui.spacer());
    buttons.push(ui.button({
      text: env.I18n.T("action.cancel"),
      variant: "ghost",
      size: "small",
      onPress: v.Handler(() => {
        env.closeDialog();
      }),
    }));
    buttons.push(ui.button({
      text: env.I18n.T("action.save"),
      variant: "primary",
      size: "small",
      loading: d.busy,
      disabled: d.busy,
      onPress: v.Handler(async () => {
        await env.saveTask();
      }),
    }));
  }

  return ui.row({ w: "full", gap: 8, align: "center", pt: 4 }, buttons);
}

view.renderTaskDialog = function renderTaskDialog(env, v) {
  const d = env.dialog;
  const directory = d.directory;
  if (directory == null || d.taskId == null) {
    return ui.col({ w: "full", gap: 8 }, [
      ui.text(env.I18n.T("dialog.gone"), { size: 12, color: "text-weak" }),
    ]);
  }

  const st = board.state(env, directory);
  const task = model.find(st.tasks, d.taskId);
  if (task == null) {
    if (st.status === "loading" || st.status === "idle") {
      return ui.col({ w: "full", h: 120, center: true, gap: 8 }, [ui.loader({})]);
    }
    return ui.col({ w: "full", gap: 12 }, [
      ui.text(env.I18n.T("dialog.gone"), { size: 13, weight: "semibold", color: "text-strong" }),
      ui.text(env.I18n.T("dialog.goneHint"), { size: 12, color: "text-weak", wrap: true }),
      ui.button({
        text: env.I18n.T("action.close"),
        variant: "outline",
        size: "small",
        onPress: v.Handler(() => {
          env.closeDialog();
        }),
      }),
    ]);
  }

  const created = task.created > 0 ? env.I18n.Date(task.created, "monthDayYear") : "-";
  const updated = task.updated > 0 ? env.I18n.Date(task.updated, "monthDayYear") : "-";
  const meta = [
    env.I18n.T("meta.created", { date: created }),
    env.I18n.T("meta.updated", { date: updated }),
    env.I18n.T("meta.id", { id: task.id }),
  ].join("  /  ");

  const children = [
    labeled(env, env.I18n.T("field.title"), ui.field({
      key: "task-title",
      editor: env.taskTitle,
      w: "full",
      size: "normal",
      invalid: d.error === env.I18n.T("error.title"),
      onSubmit: v.Handler(async () => {
        await env.saveTask();
      }),
    })),
    labeled(env, env.I18n.T("field.description"), ui.field({
      key: "task-description",
      editor: env.taskDescription,
      w: "full",
      minH: 120,
      multiline: true,
      placeholder: env.I18n.T("field.descriptionPlaceholder"),
    })),
    ui.row({ w: "full", gap: 12, align: "start" }, [
      ui.col({ gap: 4, grow: 1 }, [
        ui.text(env.I18n.T("field.status"), { size: 11, color: "text-weak" }),
        ui.select({
          key: "task-status",
          w: "full",
          value: d.status,
          options: statusOptions(env, st.statuses),
          onChange: v.Handler((event) => {
            d.status = event.value || "backlog";
            env.changed.Fire();
          }),
        }),
      ]),
      ui.col({ gap: 4, grow: 1 }, [
        ui.text(env.I18n.T("field.priority"), { size: 11, color: "text-weak" }),
        ui.select({
          key: "task-priority",
          w: "full",
          value: d.priority,
          options: priorityOptions(env),
          onChange: v.Handler((event) => {
            d.priority = event.value || "medium";
            env.changed.Fire();
          }),
        }),
      ]),
    ]),
    ui.row({ w: "full", gap: 12, align: "start" }, [
      ui.col({ gap: 4, grow: 1 }, [
        ui.text(env.I18n.T("field.owner"), { size: 11, color: "text-weak" }),
        ui.field({
          key: "task-owner",
          editor: env.taskOwner,
          w: "full",
          placeholder: env.I18n.T("field.ownerPlaceholder"),
        }),
      ]),
      ui.col({ gap: 4, grow: 1 }, [
        ui.text(env.I18n.T("field.tags"), { size: 11, color: "text-weak" }),
        ui.field({
          key: "task-tags",
          editor: env.taskTags,
          w: "full",
          placeholder: env.I18n.T("field.tagsPlaceholder"),
        }),
      ]),
    ]),
    ui.text(meta, { size: 10, color: "text-weaker", wrap: true }),
  ];

  const comments = model.comments(task.comments);
  if (comments.length > 0) {
    children.push(ui.text(env.I18n.T("field.comments", { count: comments.length }), {
      size: 11,
      weight: "semibold",
      color: "text-weak",
    }));
    for (const comment of comments) {
      const author = comment.author !== "" ? comment.author : env.I18n.T("comment.you");
      const when = comment.created > 0 ? env.I18n.Date(comment.created, "monthDayYear") : "";
      children.push(ui.col({ w: "full", gap: 4, pad: 10, fill: "surface-1", border: "border-weak", radius: 8 }, [
        ui.text(author + (when !== "" ? "  /  " + when : ""), { size: 10, color: "text-weaker" }),
        ui.text(comment.body, { size: 12, lineHeight: 17, color: "text-base", wrap: true, selectable: true }),
      ]));
    }
  }
  children.push(labeled(env, env.I18n.T("field.addComment"), ui.field({
    key: "comment-text",
    editor: env.commentText,
    w: "full",
    minH: 64,
    multiline: true,
    placeholder: env.I18n.T("field.commentPlaceholder"),
    onSubmit: v.Handler(async () => {
      await env.addComment();
    }),
  })));
  children.push(ui.button({
    text: env.I18n.T("action.addComment"),
    variant: "outline",
    size: "small",
    onPress: v.Handler(async () => {
      await env.addComment();
    }),
  }));

  if (d.error != null) {
    children.push(ui.text(d.error, { size: 11, color: "status-danger", wrap: true }));
  }
  children.push(taskFooter(env, v, st));

  return ui.col({ w: "full", gap: 12, px: 20, py: 16 }, children);
};

function newFooter(env, v) {
  const n = env.newTask;
  return ui.row({ w: "full", gap: 8, align: "center", pt: 4 }, [
    ui.spacer(),
    ui.button({
      text: env.I18n.T("action.cancel"),
      variant: "ghost",
      size: "small",
      onPress: v.Handler(() => {
        env.closeDialog();
      }),
    }),
    ui.button({
      text: env.I18n.T("action.create"),
      variant: "primary",
      size: "small",
      loading: n.busy,
      disabled: n.busy,
      onPress: v.Handler(async () => {
        await env.createTask();
      }),
    }),
  ]);
}

view.renderNewDialog = function renderNewDialog(env, v) {
  const n = env.newTask;
  if (n.directory == null) {
    return ui.col({ w: "full", gap: 8 }, [
      ui.text(env.I18n.T("dialog.gone"), { size: 12, color: "text-weak" }),
    ]);
  }
  const st = board.state(env, n.directory);

  const children = [
    labeled(env, env.I18n.T("field.title"), ui.field({
      key: "new-title",
      editor: env.newTitle,
      w: "full",
      invalid: n.error === env.I18n.T("error.title"),
      placeholder: env.I18n.T("field.titlePlaceholder"),
      onSubmit: v.Handler(async () => {
        await env.createTask();
      }),
    })),
    labeled(env, env.I18n.T("field.description"), ui.field({
      key: "new-description",
      editor: env.newDescription,
      w: "full",
      minH: 96,
      multiline: true,
      placeholder: env.I18n.T("field.descriptionPlaceholder"),
    })),
    ui.row({ w: "full", gap: 12, align: "start" }, [
      ui.col({ gap: 4, grow: 1 }, [
        ui.text(env.I18n.T("field.status"), { size: 11, color: "text-weak" }),
        ui.select({
          key: "new-status",
          w: "full",
          value: n.status,
          options: statusOptions(env, st.statuses),
          onChange: v.Handler((event) => {
            n.status = event.value || "backlog";
            env.changed.Fire();
          }),
        }),
      ]),
      ui.col({ gap: 4, grow: 1 }, [
        ui.text(env.I18n.T("field.priority"), { size: 11, color: "text-weak" }),
        ui.select({
          key: "new-priority",
          w: "full",
          value: n.priority,
          options: priorityOptions(env),
          onChange: v.Handler((event) => {
            n.priority = event.value || "medium";
            env.changed.Fire();
          }),
        }),
      ]),
    ]),
    ui.row({ w: "full", gap: 12, align: "start" }, [
      ui.col({ gap: 4, grow: 1 }, [
        ui.text(env.I18n.T("field.owner"), { size: 11, color: "text-weak" }),
        ui.field({
          key: "new-owner",
          editor: env.newOwner,
          w: "full",
          placeholder: env.I18n.T("field.ownerPlaceholder"),
        }),
      ]),
      ui.col({ gap: 4, grow: 1 }, [
        ui.text(env.I18n.T("field.tags"), { size: 11, color: "text-weak" }),
        ui.field({
          key: "new-tags",
          editor: env.newTags,
          w: "full",
          placeholder: env.I18n.T("field.tagsPlaceholder"),
        }),
      ]),
    ]),
  ];

  if (n.error != null) {
    children.push(ui.text(n.error, { size: 11, color: "status-danger", wrap: true }));
  }
  children.push(newFooter(env, v));

  return ui.col({ w: "full", gap: 12, px: 20, py: 16 }, children);
};

view.renderStatusesDialog = function renderStatusesDialog(env, v) {
  const s = env.statusState;
  if (s.directory == null) {
    return ui.col({ w: "full", gap: 8 }, [
      ui.text(env.I18n.T("dialog.gone"), { size: 12, color: "text-weak" }),
    ]);
  }
  const st = board.state(env, s.directory);
  const nodes = [
    ui.text(env.I18n.T("dialog.statusesHint"), { size: 11, color: "text-weak", wrap: true }),
  ];
  for (const status of model.STATUSES) {
    nodes.push(ui.row({ w: "full", gap: 8, align: "center", py: 4 }, [
      dot(STATUS_COLOR[status] || "text-weaker"),
      ui.text(env.I18n.T("status." + status), { size: 12, color: "text-base", grow: 1 }),
      ui.text(env.I18n.T("status.default"), { size: 10, color: "text-weaker" }),
    ]));
  }
  for (const status of st.statuses) {
    nodes.push(ui.row({ w: "full", gap: 8, align: "center", py: 4 }, [
      dot("text-interactive"),
      ui.text(status, { size: 12, color: "text-base", grow: 1, wrap: true }),
      ui.button({
        text: env.I18n.T("action.remove"),
        variant: "ghost",
        size: "small",
        onPress: v.Handler(async () => {
          await env.removeStatus(status);
        }),
      }),
    ]));
  }
  nodes.push(labeled(env, env.I18n.T("field.statusName"), ui.field({
    key: "status-name",
    editor: env.statusName,
    w: "full",
    placeholder: env.I18n.T("field.statusPlaceholder"),
    onSubmit: v.Handler(async () => {
      await env.addStatus();
    }),
  })));
  if (s.error != null) {
    nodes.push(ui.text(s.error, { size: 11, color: "status-danger", wrap: true }));
  }
  nodes.push(ui.row({ w: "full", gap: 8, align: "center", pt: 4 }, [
    ui.spacer(),
    ui.button({
      text: env.I18n.T("action.close"),
      variant: "outline",
      size: "small",
      onPress: v.Handler(() => {
        env.closeDialog();
      }),
    }),
    ui.button({
      text: env.I18n.T("action.addStatus"),
      variant: "primary",
      size: "small",
      onPress: v.Handler(async () => {
        await env.addStatus();
      }),
    }),
  ]));
  return ui.col({ w: "full", gap: 12, px: 20, py: 16 }, nodes);
};

module.exports = view;
