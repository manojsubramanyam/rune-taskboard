--!strict
-- The board panel and its two dialogs. Looks follow the app's semantic tokens so light and dark
-- themes need no separate styling.

local ui = require("@opencode/ui")
local board = require("./board")
local model = require("./model")
local file = require("./file")

local view = {}

export type DialogState = {
    taskId: string?,
    directory: string?,
    status: string,
    priority: string,
    confirmDelete: boolean,
    error: string?,
    busy: boolean,
}

export type NewState = {
    directory: string?,
    status: string,
    priority: string,
    error: string?,
    busy: boolean,
}

export type Env = {
    I18n: I18nService,
    System: SystemService,
    changed: ScriptSignal<()>,
    search: Editor,
    statusName: Editor,
    commentText: Editor,
    statusState: any,
    taskTitle: Editor,
    taskDescription: Editor,
    taskOwner: Editor,
    taskTags: Editor,
    newTitle: Editor,
    newDescription: Editor,
    newOwner: Editor,
    newTags: Editor,
    dialog: DialogState,
    newTask: NewState,
    openTask: (id: string, directory: string) -> (),
    openNew: (directory: string, status: string) -> (),
    closeDialog: () -> (),
    copyTask: () -> (),
    toggleColumn: (directory: string, status: string) -> (),
    addStatus: () -> (),
    removeStatus: (status: string) -> (),
    addComment: () -> (),
    openStatuses: (directory: string) -> (),
    refresh: (directory: string) -> (),
    saveTask: () -> (),
    deleteTask: () -> (),
    createTask: () -> (),
}

local STATUS_COLOR: { [string]: Color } = {
    backlog = "text-weaker",
    in_progress = "accent",
    review = "status-warning",
    done = "status-success",
}

local PRIORITY_COLOR: { [string]: Color } = {
    low = "text-weaker",
    medium = "status-info",
    high = "status-danger",
}

local function basename(path: string): string
    local clean = string.gsub(path, "[/\\]+$", "")
    return string.match(clean, "([^/\\]+)$") or clean
end

local function matches(task: any, query: string): boolean
    if query == "" then
        return true
    end
    local haystack = string.lower(table.concat({
        task.title or "",
        task.description or "",
        task.owner or "",
        table.concat(task.tags or {}, " "),
        model.validStatus(task.status, nil),
    }, "\n"))
    return string.find(haystack, string.lower(query), 1, true) ~= nil
end

local function dot(color: Color): any
    return ui.box({ w = 8, h = 8, radius = 4, fill = color, shrink = false })
end

local function tagChip(text: string): any
    return ui.box({ px = 6, py = 2, radius = 4, fill = "surface-2" }, {
        ui.text(text, { size = 10, color = "text-weak", noWrap = true }),
    })
end

local function labeled(env: Env, label: string, field: any): any
    return ui.col({ w = "full", gap = 4 }, {
        ui.text(label, { size = 11, color = "text-weak" }),
        field,
    })
end

local function statusOptions(env: Env, custom: any): { UiSelectOption }
    local out: { UiSelectOption } = {}
    for _, status in ipairs(model.allStatuses(custom)) do
        table.insert(out, { value = status, label = env.I18n:T("status." .. status) })
    end
    return out
end

local function priorityOptions(env: Env): { UiSelectOption }
    local out: { UiSelectOption } = {}
    for _, priority in ipairs(model.PRIORITIES) do
        table.insert(out, { value = priority, label = env.I18n:T("priority." .. priority) })
    end
    return out
end

local function card(env: Env, view: View, st: any, task: any): any
    local children: { any } = {}

    local meta: { any } = {
        dot(PRIORITY_COLOR[task.priority] or "text-weaker"),
        ui.text(env.I18n:T("priority." .. task.priority), { size = 10, color = "text-weak" }),
        ui.spacer(),
    }
    if task.updated and task.updated > 0 then
        table.insert(meta, ui.text(env.I18n:Date(task.updated, "monthDay"), { size = 10, color = "text-weaker", noWrap = true }))
    end
    table.insert(children, ui.row({ w = "full", gap = 6, align = "center" }, meta))

    table.insert(children, ui.text(task.title, {
        size = 13,
        weight = "medium",
        lineHeight = 18,
        color = "text-strong",
        wrap = true,
    }))

    if type(task.description) == "string" and task.description ~= "" then
        table.insert(children, ui.text(task.description, {
            size = 12,
            lineHeight = 16,
            color = "text-weak",
            wrap = true,
            selectable = true,
        }))
    end

    if type(task.tags) == "table" and #task.tags > 0 then
        local tags: { any } = {}
        for i = 1, math.min(#task.tags, 3) do
            table.insert(tags, tagChip(task.tags[i]))
        end
        table.insert(children, ui.row({ w = "full", gap = 4, wrap = true }, tags))
    end

    if type(task.owner) == "string" and task.owner ~= "" then
        local letter = string.upper(string.sub(task.owner, 1, 1))
        table.insert(children, ui.row({ w = "full", gap = 6, align = "center", mt = 2 }, {
            ui.box({ w = 20, h = 20, radius = 10, fill = "surface-3", center = true, help = task.owner }, {
                ui.text(letter, { size = 10, weight = "semibold", color = "text-base" }),
            }),
            ui.text(task.owner, { size = 11, color = "text-weak", truncate = true, shrink = true, minW = 0 }),
        }))
    end

    return ui.col({
        key = "task:" .. task.id,
        w = "full",
        pad = 10,
        gap = 6,
        fill = "surface-1",
        border = "border-weak",
        radius = 8,
        hover = "surface-hover",
        cursor = "pointer",
        onPress = view:Handler(function()
            env.openTask(task.id, st.directory)
        end),
    }, children)
end

local function column(env: Env, view: View, st: any, status: string, query: string, wide: boolean, collapsed: boolean): any
    local all = model.byStatus(st.tasks, status)
    local shown: { any } = {}
    for _, task in ipairs(all) do
        if matches(task, query) then
            table.insert(shown, task)
        end
    end

    local cards: { any } = {}
    if collapsed then
        table.insert(cards, ui.box({ w = "full", h = 32, center = true }, {
            ui.text(env.I18n:T("column.collapsed"), { size = 11, color = "text-weaker" }),
        }))
    else
        for _, task in ipairs(shown) do
            table.insert(cards, card(env, view, st, task))
        end
        if #shown == 0 then
            table.insert(cards, ui.box({ w = "full", h = 56, center = true, radius = 8, border = "border-weak" }, {
                ui.text(env.I18n:T("column.empty"), { size = 11, color = "text-weaker" }),
            }))
        end
    end

    local headerRow = ui.row({ w = "full", gap = 6, align = "center" }, {
        dot(STATUS_COLOR[status] or "text-weaker"),
        ui.text(env.I18n:T("status." .. status), { size = 12, weight = "semibold", color = "text-strong" }),
        ui.box({ px = 6, py = 1, radius = 8, fill = "surface-2" }, {
            ui.text(tostring(#all), { size = 10, color = "text-weak", tabular = true }),
        }),
        ui.spacer(),
        ui.iconButton({
            key = "collapse:" .. status,
            icon = if collapsed then "chevron-right" else "chevron-down",
            variant = "ghost",
            size = "small",
            label = env.I18n:T(if collapsed then "action.expand" else "action.collapse"),
            help = env.I18n:T(if collapsed then "action.expand" else "action.collapse"),
            onPress = view:Handler(function()
                env.toggleColumn(st.directory, status)
            end),
        }),
        ui.iconButton({
            key = "add:" .. status,
            icon = "plus",
            variant = "ghost",
            size = "small",
            label = env.I18n:T("column.add"),
            help = env.I18n:T("column.add"),
            onPress = view:Handler(function()
                env.openNew(st.directory, status)
            end),
        }),
    })

    return ui.col({
        key = "column:" .. status,
        gap = 8,
        pad = 8,
        w = if wide then 240 else "full",
        grow = if wide then 1 else 0,
        minW = if wide then 220 else nil,
        h = if wide then "full" else nil,
        shrink = if wide then false else nil,
        fill = "bg-weak",
        border = "border-weak",
        radius = 10,
    }, {
        headerRow,
        ui.col({
            w = "full",
            gap = 8,
            grow = if wide then 1 else 0,
            minH = if wide then 0 else nil,
            scrollY = wide,
        }, cards),
    })
end

local function body(env: Env, view: View, st: any, props: PanelProps, query: string, wide: boolean): any
    if st.error ~= nil then
        return ui.col({ w = "full", grow = 1, center = true, gap = 10, px = 24 }, {
            ui.text(env.I18n:T("error.title"), { size = 13, weight = "semibold", color = "text-strong" }),
            ui.text(st.error, { size = 12, color = "text-weak", wrap = true, textAlign = "center" }),
            ui.button({
                text = env.I18n:T("action.retry"),
                variant = "primary",
                size = "small",
                onPress = view:Handler(function()
                    env.refresh(st.directory)
                end),
            }),
        })
    end

    local nodes: { any } = {}
    if st.saveError ~= nil then
        table.insert(nodes, ui.row({
            w = "full",
            mx = 12,
            mt = 12,
            px = 10,
            py = 8,
            gap = 8,
            align = "center",
            fill = "status-danger-bg",
            border = "border-weak",
            radius = 6,
        }, {
            ui.text(st.saveError, { size = 11, color = "status-danger", wrap = true, grow = 1 }),
        }))
    end

    local columns: { any } = {}
    for _, status in ipairs(model.allStatuses(st.statuses)) do
        table.insert(columns, column(env, view, st, status, query, wide, st.collapsed[status] == true))
    end

    if wide then
        table.insert(nodes, ui.row({
            w = "full",
            grow = 1,
            minH = 0,
            gap = 12,
            px = 12,
            pb = 12,
            scrollX = true,
            align = "stretch",
        }, columns))
    else
        table.insert(nodes, ui.col({
            w = "full",
            grow = 1,
            minH = 0,
            gap = 12,
            px = 12,
            pb = 12,
            scrollY = true,
        }, columns))
    end

    return ui.col({ w = "full", grow = 1, minH = 0 }, nodes)
end

local function header(env: Env, view: View, st: any, props: PanelProps): any
    local actions: { any } = {}

    table.insert(actions, ui.button({
        text = env.I18n:T("action.statuses"),
        variant = "ghost",
        size = "small",
        onPress = view:Handler(function()
            env.openStatuses(st.directory)
        end),
    }))
    if props.width >= 560 then
        table.insert(actions, ui.field({
            key = "taskboard-search",
            editor = env.search,
            variant = "filter",
            w = if props.width < 760 then 130 else 180,
            placeholder = env.I18n:T("panel.search"),
        }))
    end
    if props.width >= 460 then
        table.insert(actions, ui.button({
            text = env.I18n:T("action.refresh"),
            variant = "ghost",
            size = "small",
            onPress = view:Handler(function()
                env.refresh(st.directory)
            end),
        }))
    end
    table.insert(actions, ui.button({
        text = env.I18n:T("action.new"),
        variant = "primary",
        size = "small",
        icon = "plus",
        onPress = view:Handler(function()
            env.openNew(st.directory, "backlog")
        end),
    }))

    local children: { any } = {
        ui.icon("circle-check", { size = 16, color = "text-interactive" }),
        ui.col({ gap = 0, shrink = true, minW = 0 }, {
            ui.text(env.I18n:T("panel.title"), { size = 13, weight = "semibold", color = "text-strong" }),
            ui.text(basename(st.root or st.directory), { size = 10, color = "text-weaker", truncate = true }),
        }),
        ui.spacer(),
    }
    for _, action in ipairs(actions) do
        table.insert(children, action)
    end

    return ui.frame({ w = "full", direction = "col", border = "border-weak", borderSides = { 0, 0, 1, 0 } }, {
        ui.row({ w = "full", h = 52, px = 12, gap = 8, align = "center" }, children),
    })
end

function view.renderBoard(env: Env, view: View, props: PanelProps): any
    local st = board.state(env, props.directory)
    local query = file.trim(env.search:Text())
    local wide = props.width >= 720
    local collapseKey: { string } = {}
    for _, status in ipairs(model.allStatuses(st.statuses)) do
        table.insert(collapseKey, status .. "=" .. (if st.collapsed[status] then "1" else "0"))
    end
    local locale = env.I18n:Locale().id
    local look = locale .. ":" .. env.I18n:Direction()

    local headerNode = view:Memo("taskboard-header", table.concat({
        props.directory,
        tostring(props.width),
        tostring(env.search:Version()),
        look,
    }, "|"), function()
        return header(env, view, st, props)
    end)

    local bodyNode = view:Memo("taskboard-body", table.concat({
        st.directory,
        tostring(st.revision),
        st.status,
        st.error or "",
        st.saveError or "",
        tostring(st.saving),
        query,
        tostring(props.width),
        tostring(wide),
        look,
    }, "|"), function()
        if st.status == "idle" or st.status == "loading" then
            return ui.col({ w = "full", grow = 1, center = true, gap = 8 }, {
                ui.loader({}),
                ui.text(env.I18n:T("board.loading"), { size = 11, color = "text-weak" }),
            })
        end
        return body(env, view, st, props, query, wide)
    end)

    return ui.col({ w = "full", h = "full", fill = "bg-base" }, { headerNode, bodyNode })
end

local function taskFooter(env: Env, view: View, st: any): any
    local d = env.dialog
    local buttons: { any } = {}

    if d.confirmDelete then
        table.insert(buttons, ui.text(env.I18n:T("dialog.confirmDelete"), {
            size = 12,
            color = "status-danger",
            wrap = true,
            grow = 1,
        }))
        table.insert(buttons, ui.button({
            text = env.I18n:T("action.cancel"),
            variant = "ghost",
            size = "small",
            onPress = view:Handler(function()
                d.confirmDelete = false
                env.changed:Fire()
            end),
        }))
        table.insert(buttons, ui.button({
            text = env.I18n:T("action.delete"),
            variant = "danger",
            size = "small",
            loading = d.busy,
            disabled = d.busy,
            onPress = view:Handler(function()
                env.deleteTask()
            end),
        }))
    else
        table.insert(buttons, ui.button({
            text = env.I18n:T("action.copyTask"),
            variant = "outline",
            size = "small",
            icon = "copy",
            help = env.I18n:T("action.copyTask"),
            onPress = view:Handler(function()
                env.copyTask()
            end),
        }))
        table.insert(buttons, ui.button({
            text = env.I18n:T("action.delete"),
            variant = "danger",
            size = "small",
            onPress = view:Handler(function()
                d.confirmDelete = true
                d.error = nil
                env.changed:Fire()
            end),
        }))
        table.insert(buttons, ui.spacer())
        table.insert(buttons, ui.button({
            text = env.I18n:T("action.cancel"),
            variant = "ghost",
            size = "small",
            onPress = view:Handler(function()
                env.closeDialog()
            end),
        }))
        table.insert(buttons, ui.button({
            text = env.I18n:T("action.save"),
            variant = "primary",
            size = "small",
            loading = d.busy,
            disabled = d.busy,
            onPress = view:Handler(function()
                env.saveTask()
            end),
        }))
    end

    return ui.row({ w = "full", gap = 8, align = "center", pt = 4 }, buttons)
end

function view.renderTaskDialog(env: Env, view: View): any
    local d = env.dialog
    local directory = d.directory
    if directory == nil or d.taskId == nil then
        return ui.col({ w = "full", gap = 8 }, { ui.text(env.I18n:T("dialog.gone"), { size = 12, color = "text-weak" }) })
    end

    local st = board.state(env, directory)
    local task = model.find(st.tasks, d.taskId)
    if task == nil then
        if st.status == "loading" or st.status == "idle" then
            return ui.col({ w = "full", h = 120, center = true, gap = 8 }, { ui.loader({}) })
        end
        return ui.col({ w = "full", gap = 12 }, {
            ui.text(env.I18n:T("dialog.gone"), { size = 13, weight = "semibold", color = "text-strong" }),
            ui.text(env.I18n:T("dialog.goneHint"), { size = 12, color = "text-weak", wrap = true }),
            ui.button({
                text = env.I18n:T("action.close"),
                variant = "outline",
                size = "small",
                onPress = view:Handler(function()
                    env.closeDialog()
                end),
            }),
        })
    end

    local created = if task.created > 0 then env.I18n:Date(task.created, "monthDayYear") else "-"
    local updated = if task.updated > 0 then env.I18n:Date(task.updated, "monthDayYear") else "-"
    local meta = table.concat({
        env.I18n:T("meta.created", { date = created }),
        env.I18n:T("meta.updated", { date = updated }),
        env.I18n:T("meta.id", { id = task.id }),
    }, "  /  ")

    local children: { any } = {
        labeled(env, env.I18n:T("field.title"), ui.field({
            key = "task-title",
            editor = env.taskTitle,
            w = "full",
            size = "normal",
            invalid = d.error == env.I18n:T("error.title"),
            onSubmit = view:Handler(function()
                env.saveTask()
            end),
        })),
        labeled(env, env.I18n:T("field.description"), ui.field({
            key = "task-description",
            editor = env.taskDescription,
            w = "full",
            minH = 120,
            multiline = true,
            placeholder = env.I18n:T("field.descriptionPlaceholder"),
        })),
        ui.row({ w = "full", gap = 12, align = "start" }, {
            ui.col({ gap = 4, grow = 1 }, {
                ui.text(env.I18n:T("field.status"), { size = 11, color = "text-weak" }),
                ui.select({
                    key = "task-status",
                    w = "full",
                    value = d.status,
                    options = statusOptions(env, st.statuses),
                    onChange = view:Handler(function(event)
                        d.status = event.value or "backlog"
                        env.changed:Fire()
                    end),
                }),
            }),
            ui.col({ gap = 4, grow = 1 }, {
                ui.text(env.I18n:T("field.priority"), { size = 11, color = "text-weak" }),
                ui.select({
                    key = "task-priority",
                    w = "full",
                    value = d.priority,
                    options = priorityOptions(env),
                    onChange = view:Handler(function(event)
                        d.priority = event.value or "medium"
                        env.changed:Fire()
                    end),
                }),
            }),
        }),
        ui.row({ w = "full", gap = 12, align = "start" }, {
            ui.col({ gap = 4, grow = 1 }, {
                ui.text(env.I18n:T("field.owner"), { size = 11, color = "text-weak" }),
                ui.field({
                    key = "task-owner",
                    editor = env.taskOwner,
                    w = "full",
                    placeholder = env.I18n:T("field.ownerPlaceholder"),
                }),
            }),
            ui.col({ gap = 4, grow = 1 }, {
                ui.text(env.I18n:T("field.tags"), { size = 11, color = "text-weak" }),
                ui.field({
                    key = "task-tags",
                    editor = env.taskTags,
                    w = "full",
                    placeholder = env.I18n:T("field.tagsPlaceholder"),
                }),
            }),
        }),
        ui.text(meta, { size = 10, color = "text-weaker", wrap = true }),
    }

    local comments = model.comments(task.comments)
    if #comments > 0 then
        table.insert(children, ui.text(env.I18n:T("field.comments", { count = tostring(#comments) }), {
            size = 11,
            weight = "semibold",
            color = "text-weak",
        }))
        for _, comment in ipairs(comments) do
            local author = if comment.author ~= "" then comment.author else env.I18n:T("comment.you")
            local when = if comment.created > 0 then env.I18n:Date(comment.created, "monthDayYear") else ""
            table.insert(children, ui.col({ w = "full", gap = 4, pad = 10, fill = "surface-1", border = "border-weak", radius = 8 }, {
                ui.text(author .. (if when ~= "" then "  /  " .. when else ""), { size = 10, color = "text-weaker" }),
                ui.text(comment.body, { size = 12, lineHeight = 17, color = "text-base", wrap = true, selectable = true }),
            }))
        end
    end
    table.insert(children, labeled(env, env.I18n:T("field.addComment"), ui.field({
        key = "comment-text",
        editor = env.commentText,
        w = "full",
        minH = 64,
        multiline = true,
        placeholder = env.I18n:T("field.commentPlaceholder"),
        onSubmit = view:Handler(function()
            env.addComment()
        end),
    })))
    table.insert(children, ui.button({
        text = env.I18n:T("action.addComment"),
        variant = "outline",
        size = "small",
        onPress = view:Handler(function()
            env.addComment()
        end),
    }))

    if d.error ~= nil then
        table.insert(children, ui.text(d.error, { size = 11, color = "status-danger", wrap = true }))
    end
    table.insert(children, taskFooter(env, view, st))

    return ui.col({ w = "full", gap = 12, px = 20, py = 16 }, children)
end

local function newFooter(env: Env, view: View): any
    local n = env.newTask
    return ui.row({ w = "full", gap = 8, align = "center", pt = 4 }, {
        ui.spacer(),
        ui.button({
            text = env.I18n:T("action.cancel"),
            variant = "ghost",
            size = "small",
            onPress = view:Handler(function()
                env.closeDialog()
            end),
        }),
        ui.button({
            text = env.I18n:T("action.create"),
            variant = "primary",
            size = "small",
            loading = n.busy,
            disabled = n.busy,
            onPress = view:Handler(function()
                env.createTask()
            end),
        }),
    })
end

function view.renderNewDialog(env: Env, view: View): any
    local n = env.newTask
    if n.directory == nil then
        return ui.col({ w = "full", gap = 8 }, { ui.text(env.I18n:T("dialog.gone"), { size = 12, color = "text-weak" }) })
    end
    local st = board.state(env, n.directory)

    local children: { any } = {
        labeled(env, env.I18n:T("field.title"), ui.field({
            key = "new-title",
            editor = env.newTitle,
            w = "full",
            invalid = n.error == env.I18n:T("error.title"),
            placeholder = env.I18n:T("field.titlePlaceholder"),
            onSubmit = view:Handler(function()
                env.createTask()
            end),
        })),
        labeled(env, env.I18n:T("field.description"), ui.field({
            key = "new-description",
            editor = env.newDescription,
            w = "full",
            minH = 96,
            multiline = true,
            placeholder = env.I18n:T("field.descriptionPlaceholder"),
        })),
        ui.row({ w = "full", gap = 12, align = "start" }, {
            ui.col({ gap = 4, grow = 1 }, {
                ui.text(env.I18n:T("field.status"), { size = 11, color = "text-weak" }),
                ui.select({
                    key = "new-status",
                    w = "full",
                    value = n.status,
                    options = statusOptions(env, st.statuses),
                    onChange = view:Handler(function(event)
                        n.status = event.value or "backlog"
                        env.changed:Fire()
                    end),
                }),
            }),
            ui.col({ gap = 4, grow = 1 }, {
                ui.text(env.I18n:T("field.priority"), { size = 11, color = "text-weak" }),
                ui.select({
                    key = "new-priority",
                    w = "full",
                    value = n.priority,
                    options = priorityOptions(env),
                    onChange = view:Handler(function(event)
                        n.priority = event.value or "medium"
                        env.changed:Fire()
                    end),
                }),
            }),
        }),
        ui.row({ w = "full", gap = 12, align = "start" }, {
            ui.col({ gap = 4, grow = 1 }, {
                ui.text(env.I18n:T("field.owner"), { size = 11, color = "text-weak" }),
                ui.field({
                    key = "new-owner",
                    editor = env.newOwner,
                    w = "full",
                    placeholder = env.I18n:T("field.ownerPlaceholder"),
                }),
            }),
            ui.col({ gap = 4, grow = 1 }, {
                ui.text(env.I18n:T("field.tags"), { size = 11, color = "text-weak" }),
                ui.field({
                    key = "new-tags",
                    editor = env.newTags,
                    w = "full",
                    placeholder = env.I18n:T("field.tagsPlaceholder"),
                }),
            }),
        }),
    }

    if n.error ~= nil then
        table.insert(children, ui.text(n.error, { size = 11, color = "status-danger", wrap = true }))
    end
    table.insert(children, newFooter(env, view))

    return ui.col({ w = "full", gap = 12, px = 20, py = 16 }, children)
end

function view.renderStatusesDialog(env: Env, view: View): any
    local s = env.statusState
    if s.directory == nil then
        return ui.col({ w = "full", gap = 8 }, { ui.text(env.I18n:T("dialog.gone"), { size = 12, color = "text-weak" }) })
    end
    local st = board.state(env, s.directory)
    local nodes: { any } = {
        ui.text(env.I18n:T("dialog.statusesHint"), { size = 11, color = "text-weak", wrap = true }),
    }
    for _, status in ipairs(model.STATUSES) do
        table.insert(nodes, ui.row({ w = "full", gap = 8, align = "center", py = 4 }, {
            dot(STATUS_COLOR[status] or "text-weaker"),
            ui.text(env.I18n:T("status." .. status), { size = 12, color = "text-base", grow = 1 }),
            ui.text(env.I18n:T("status.default"), { size = 10, color = "text-weaker" }),
        }))
    end
    for _, status in ipairs(st.statuses) do
        table.insert(nodes, ui.row({ w = "full", gap = 8, align = "center", py = 4 }, {
            dot("text-interactive"),
            ui.text(status, { size = 12, color = "text-base", grow = 1, wrap = true }),
            ui.button({
                text = env.I18n:T("action.remove"),
                variant = "ghost",
                size = "small",
                onPress = view:Handler(function()
                    env.removeStatus(status)
                end),
            }),
        }))
    end
    table.insert(nodes, labeled(env, env.I18n:T("field.statusName"), ui.field({
        key = "status-name",
        editor = env.statusName,
        w = "full",
        placeholder = env.I18n:T("field.statusPlaceholder"),
        onSubmit = view:Handler(function()
            env.addStatus()
        end),
    })))
    if s.error ~= nil then
        table.insert(nodes, ui.text(s.error, { size = 11, color = "status-danger", wrap = true }))
    end
    table.insert(nodes, ui.row({ w = "full", gap = 8, align = "center", pt = 4 }, {
        ui.spacer(),
        ui.button({
            text = env.I18n:T("action.close"),
            variant = "outline",
            size = "small",
            onPress = view:Handler(function()
                env.closeDialog()
            end),
        }),
        ui.button({
            text = env.I18n:T("action.addStatus"),
            variant = "primary",
            size = "small",
            onPress = view:Handler(function()
                env.addStatus()
            end),
        }),
    }))
    return ui.col({ w = "full", gap = 12, px = 20, py = 16 }, nodes)
end

return view
