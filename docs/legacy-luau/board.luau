--!strict
-- Board state and CRUD. One state per workspace directory; every state resolves the project root
-- first, so worktrees of one repository read and write the same .rune/tasks.json.

local file = require("./file")
local model = require("./model")

local board = {}

export type Env = {
    Workspace: WorkspaceService,
    Process: ProcessService,
    App: AppService,
    System: SystemService,
    I18n: I18nService,
    Toast: ToastService,
    changed: ScriptSignal<()>,
}

export type State = {
    directory: string,
    root: string?,
    tasks: { any },
    statuses: { string },
    collapsed: { [string]: boolean },
    status: string,
    error: string?,
    saveError: string?,
    pending: boolean,
    saving: boolean,
    revision: number,
}

local states: { [string]: State } = {}
local roots: { [string]: string } = {}

local function fresh(directory: string): State
    return {
        directory = directory,
        tasks = {},
        statuses = {},
        collapsed = {},
        status = "idle",
        pending = false,
        saving = false,
        revision = 0,
    }
end

function board.path(st: State): string
    return file.path(st.root or st.directory)
end

function board.load(env: Env, st: State)
    st.status = "loading"
    local root = roots[st.directory]
    if root == nil then
        root = file.projectRoot(env.Process, st.directory)
        roots[st.directory] = root
    end
    st.root = root

    local text, err = file.read(env.Workspace, file.path(root))
    if text == nil then
        if file.missing(err) then
            st.tasks = {}
            st.statuses = {}
            st.error = nil
            st.status = "ready"
        else
            st.status = "error"
            st.error = env.I18n:T("error.read", { message = err or "" })
        end
    else
        local tasks, statuses, parseError = model.parse(text)
        if parseError ~= nil then
            st.tasks = {}
            st.statuses = {}
            st.status = "error"
            st.error = env.I18n:T("error.parse", { message = parseError })
        else
            st.tasks = tasks
            st.statuses = statuses
            st.error = nil
            st.status = "ready"
        end
    end
    st.revision += 1
    env.changed:Fire()
end

function board.refresh(env: Env, st: State, silent: boolean)
    if st.pending then
        return
    end
    st.pending = true
    if not silent then
        st.status = "loading"
        st.revision += 1
        env.changed:Fire()
    end
    task.spawn(function()
        board.load(env, st)
        st.pending = false
        st.revision += 1
        env.changed:Fire()
    end)
end

-- The state for a panel render. A first read starts in the background because renders cannot yield.
function board.state(env: Env, directory: string): State
    local st = states[directory]
    if st == nil then
        st = fresh(directory)
        states[directory] = st
    end
    if st.status == "idle" then
        -- Renders cannot yield, so start the read as a task and let the signal redraw when it lands.
        st.status = "loading"
        st.pending = true
        task.spawn(function()
            board.load(env, st)
            st.pending = false
            st.revision += 1
            env.changed:Fire()
        end)
    end
    return st
end

-- The state for a tool or handler, loading it now and waiting for a read already under way.
function board.ensure(env: Env, directory: string): State
    local st = states[directory]
    if st == nil then
        st = fresh(directory)
        states[directory] = st
    end
    while st.pending do
        task.wait(0.05)
    end
    if st.status == "idle" then
        board.load(env, st)
    end
    return st
end

function board.save(env: Env, st: State): (boolean, string?)
    st.saving = true
    st.revision += 1
    env.changed:Fire()

    local ok, err = file.write(env.Process, env.App, board.path(st), model.dump(st.tasks, st.statuses))

    st.saving = false
    st.saveError = if ok then nil else (err or env.I18n:T("error.write"))
    st.revision += 1
    env.changed:Fire()
    return ok, err
end

function board.add(env: Env, st: State, fields: any): (any?, string?)
    local title = file.trim(fields.title or "")
    if title == "" then
        return nil, env.I18n:T("error.title")
    end
    local task = model.create(model.nextId(st.tasks), {
        title = title,
        description = fields.description or "",
        status = fields.status,
        priority = fields.priority,
        owner = file.trim(fields.owner or ""),
        tags = fields.tags,
    }, env.System:Now(), st.statuses)

    table.insert(st.tasks, task)
    st.revision += 1
    env.changed:Fire()
    local ok, err = board.save(env, st)
    if not ok then
        st.tasks = model.remove(st.tasks, task.id)
        st.revision += 1
        env.changed:Fire()
        return nil, err
    end
    return task, nil
end

function board.update(env: Env, st: State, id: string, fields: any): (any?, string?)
    local task = model.find(st.tasks, id)
    if task == nil then
        return nil, env.I18n:T("error.notFound")
    end
    if fields.title ~= nil then
        local title = file.trim(fields.title)
        if title == "" then
            return nil, env.I18n:T("error.title")
        end
        task.title = title
    end
    if fields.description ~= nil then
        task.description = fields.description
    end
    if fields.status ~= nil then
        task.status = model.validStatus(fields.status, st.statuses)
    end
    if fields.priority ~= nil then
        task.priority = model.validPriority(fields.priority)
    end
    if fields.owner ~= nil then
        task.owner = file.trim(fields.owner)
    end
    if fields.tags ~= nil then
        task.tags = model.tags(fields.tags)
    end
    if fields.comments ~= nil then
        task.comments = model.comments(fields.comments)
    end
    task.updated = env.System:Now()

    st.revision += 1
    env.changed:Fire()
    local ok, err = board.save(env, st)
    if not ok then
        return task, err
    end
    return task, nil
end

function board.remove(env: Env, st: State, id: string): (boolean, string?)
    local task = model.find(st.tasks, id)
    if task == nil then
        return false, env.I18n:T("error.notFound")
    end
    st.tasks = model.remove(st.tasks, id)
    st.revision += 1
    env.changed:Fire()
    local ok, err = board.save(env, st)
    if not ok then
        return false, err
    end
    return true, nil
end

function board.toggleColumn(env: Env, st: State, status: string)
    st.collapsed[status] = not st.collapsed[status]
    st.revision += 1
    env.changed:Fire()
end

function board.addStatus(env: Env, st: State, raw: string): (boolean, string?)
    local name = file.trim(raw)
    if name == "" then
        return false, env.I18n:T("error.status")
    end
    for _, status in ipairs(model.STATUSES) do
        if status == name then
            return false, env.I18n:T("error.statusExists")
        end
    end
    for _, status in ipairs(st.statuses) do
        if status == name then
            return false, env.I18n:T("error.statusExists")
        end
    end
    local previous = st.statuses
    local added: { string } = {}
    for _, status in ipairs(previous) do
        table.insert(added, status)
    end
    table.insert(added, name)
    st.statuses = added
    st.revision += 1
    env.changed:Fire()
    local ok, err = board.save(env, st)
    if not ok then
        st.statuses = previous
        st.revision += 1
        env.changed:Fire()
    end
    return ok, err
end

function board.removeStatus(env: Env, st: State, name: string): (boolean, string?)
    local kept: { string } = {}
    local found = false
    for _, status in ipairs(st.statuses) do
        if status == name then
            found = true
        else
            table.insert(kept, status)
        end
    end
    if not found then
        return false, env.I18n:T("error.notFound")
    end
    local previousStatuses = st.statuses
    local previousTasks = st.tasks
    local moved: { any } = {}
    for _, task in ipairs(st.tasks) do
        if task.status == name then
            local copy: any = {}
            for k, v in pairs(task) do
                copy[k] = v
            end
            copy.status = "backlog"
            table.insert(moved, copy)
        else
            table.insert(moved, task)
        end
    end
    st.statuses = kept
    st.tasks = moved
    st.revision += 1
    env.changed:Fire()
    local ok, err = board.save(env, st)
    if not ok then
        st.statuses = previousStatuses
        st.tasks = previousTasks
        st.revision += 1
        env.changed:Fire()
    end
    return ok, err
end

function board.reload(env: Env)
    for _, st in pairs(states) do
        if st.status ~= "idle" and not st.pending then
            board.refresh(env, st, true)
        end
    end
end

return board
