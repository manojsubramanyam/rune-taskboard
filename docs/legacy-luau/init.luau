--!strict
-- Task board: a project-level board kept in .rune/tasks.json, with a Rune panel, two dialogs,
-- palette commands, and MCP tools the agent can use.

local plugin = require("@opencode/plugin")
local board = require("@self/board")
local model = require("@self/model")
local file = require("@self/file")
local view = require("@self/ui")

local PANEL = "board"

return plugin.defineWindow(function(ctx)
    local I18n = ctx:GetService("I18n")
    local Workspace = ctx:GetService("Workspace")
    local Process = ctx:GetService("Process")
    local App = ctx:GetService("App")
    local System = ctx:GetService("System")
    local Toast = ctx:GetService("Toast")
    local Sessions = ctx:GetService("Sessions")
    local Layout = ctx:GetService("Layout")
    local Dialog = ctx:GetService("Dialog")

    local changed = ctx:CreateSignal()

    local dialog: view.DialogState = {
        status = "backlog",
        priority = "medium",
        confirmDelete = false,
        busy = false,
    }
    local statusState: any = {
        directory = nil,
        error = nil,
    }
    local newTask: view.NewState = {
        status = "backlog",
        priority = "medium",
        busy = false,
    }

    local env: any = {
        Workspace = Workspace,
        Process = Process,
        App = App,
        System = System,
        I18n = I18n,
        Toast = Toast,
        changed = changed,
        search = ctx:CreateEditor(""),
        statusName = ctx:CreateEditor(""),
        commentText = ctx:CreateEditor(""),
        statusState = statusState,
        taskTitle = ctx:CreateEditor(""),
        taskDescription = ctx:CreateEditor(""),
        taskOwner = ctx:CreateEditor(""),
        taskTags = ctx:CreateEditor(""),
        newTitle = ctx:CreateEditor(""),
        newDescription = ctx:CreateEditor(""),
        newOwner = ctx:CreateEditor(""),
        newTags = ctx:CreateEditor(""),
        dialog = dialog,
        newTask = newTask,
    }

    local function splitTags(raw: string): { string }
        local out: { string } = {}
        local seen: { [string]: boolean } = {}
        for part in string.gmatch(raw .. ",", "([^,]*),") do
            local text = file.trim(part)
            if text ~= "" and not seen[text] then
                seen[text] = true
                table.insert(out, text)
            end
        end
        return out
    end

    local function joinTags(tags: { string }?): string
        if tags == nil then
            return ""
        end
        return table.concat(tags, ", ")
    end

    local function resetTaskDialog()
        dialog.taskId = nil
        dialog.directory = nil
        dialog.confirmDelete = false
        dialog.error = nil
        dialog.busy = false
    end

    local function resetNewDialog()
        newTask.directory = nil
        newTask.error = nil
        newTask.busy = false
    end

    local function closeDialog()
        Dialog:Close()
        resetTaskDialog()
        resetNewDialog()
        changed:Fire()
    end

    local function openTask(id: string, directory: string)
        local st = board.state(env, directory)
        local task = model.find(st.tasks, id)
        if task == nil then
            return
        end
        dialog.taskId = id
        dialog.directory = directory
        dialog.status = task.status
        dialog.priority = task.priority
        dialog.confirmDelete = false
        dialog.error = nil
        dialog.busy = false
        env.taskTitle:SetText(task.title)
        env.taskDescription:SetText(task.description or "")
        env.taskOwner:SetText(task.owner or "")
        env.taskTags:SetText(joinTags(task.tags))
        env.commentText:SetText("")
        statusState.error = nil
        Dialog:Open("task")
        changed:Fire()
    end

    local function openNew(directory: string, status: string)
        newTask.directory = directory
        newTask.status = model.validStatus(status, board.state(env, directory).statuses)
        newTask.priority = "medium"
        newTask.error = nil
        newTask.busy = false
        env.newTitle:SetText("")
        env.newDescription:SetText("")
        env.newOwner:SetText("")
        env.newTags:SetText("")
        Dialog:Open("new-task")
        changed:Fire()
        task.delay(0.05, function()
            env.newTitle:Focus()
        end)
    end

    local function refresh(directory: string)
        board.refresh(env, board.state(env, directory), false)
    end

    local function saveTask()
        if dialog.directory == nil or dialog.taskId == nil or dialog.busy then
            return
        end
        local title = file.trim(env.taskTitle:Text())
        if title == "" then
            dialog.error = I18n:T("error.title")
            changed:Fire()
            return
        end

        dialog.busy = true
        dialog.error = nil
        changed:Fire()

        local st = board.ensure(env, dialog.directory)
        local task, err = board.update(env, st, dialog.taskId, {
            title = title,
            description = env.taskDescription:Text(),
            status = dialog.status,
            priority = dialog.priority,
            owner = env.taskOwner:Text(),
            tags = splitTags(env.taskTags:Text()),
        })

        dialog.busy = false
        if task == nil or err ~= nil then
            dialog.error = err or I18n:T("error.save")
            Toast:Error(I18n:T("toast.saveFailed"), dialog.error)
        else
            Toast:Success(I18n:T("toast.updated"), title)
            closeDialog()
            return
        end
        changed:Fire()
    end

    local function deleteTask()
        if dialog.directory == nil or dialog.taskId == nil or dialog.busy then
            return
        end

        dialog.busy = true
        dialog.error = nil
        changed:Fire()

        local st = board.ensure(env, dialog.directory)
        local ok, err = board.remove(env, st, dialog.taskId)

        dialog.busy = false
        if not ok then
            dialog.error = err or I18n:T("error.delete")
            Toast:Error(I18n:T("toast.deleteFailed"), dialog.error)
            changed:Fire()
            return
        end

        Toast:Success(I18n:T("toast.deleted"))
        closeDialog()
    end

    local function createTask()
        if newTask.directory == nil or newTask.busy then
            return
        end
        local title = file.trim(env.newTitle:Text())
        if title == "" then
            newTask.error = I18n:T("error.title")
            changed:Fire()
            return
        end

        newTask.busy = true
        newTask.error = nil
        changed:Fire()

        local st = board.ensure(env, newTask.directory)
        if st.status == "error" then
            newTask.busy = false
            newTask.error = st.error or I18n:T("error.read", { message = "" })
            changed:Fire()
            return
        end

        local task, err = board.add(env, st, {
            title = title,
            description = env.newDescription:Text(),
            status = newTask.status,
            priority = newTask.priority,
            owner = env.newOwner:Text(),
            tags = splitTags(env.newTags:Text()),
        })

        newTask.busy = false
        if task == nil or err ~= nil then
            newTask.error = err or I18n:T("error.save")
            Toast:Error(I18n:T("toast.createFailed"), newTask.error)
            changed:Fire()
            return
        end

        Toast:Success(I18n:T("toast.created"), title)
        closeDialog()
    end

local function addComment()
        if dialog.directory == nil or dialog.taskId == nil then
            return
        end
        local body = file.trim(env.commentText:Text())
        if body == "" then
            dialog.error = I18n:T("error.comment")
            changed:Fire()
            return
        end
        local st = board.ensure(env, dialog.directory)
        local task = model.find(st.tasks, dialog.taskId)
        if task == nil then
            return
        end
        local comments = model.comments(task.comments)
        local now = env.System:Now()
        table.insert(comments, {
            id = model.nextId(st.tasks) .. "-" .. tostring(now),
            author = file.trim(env.taskOwner:Text()) ~= "" and file.trim(env.taskOwner:Text()) or I18n:T("comment.you"),
            body = body,
            created = now,
        })
        local _, err = board.update(env, st, dialog.taskId, { comments = comments })
        if err ~= nil then
            dialog.error = err
            Toast:Error(I18n:T("toast.commentFailed"), err)
            changed:Fire()
            return
        end
        env.commentText:SetText("")
        dialog.error = nil
        Toast:Success(I18n:T("toast.commentAdded"))
        changed:Fire()
    end

    local function openStatuses(directory: string)
        statusState.directory = directory
        statusState.error = nil
        env.statusName:SetText("")
        Dialog:Open("statuses")
        changed:Fire()
    end

    local function addStatus()
        if statusState.directory == nil then
            return
        end
        local st = board.ensure(env, statusState.directory)
        local ok, err = board.addStatus(env, st, env.statusName:Text())
        if not ok then
            statusState.error = err
            changed:Fire()
            return
        end
        env.statusName:SetText("")
        statusState.error = nil
        Toast:Success(I18n:T("toast.statusAdded"))
        changed:Fire()
    end

    local function removeStatus(status: string)
        if statusState.directory == nil then
            return
        end
        local st = board.ensure(env, statusState.directory)
        local ok, err = board.removeStatus(env, st, status)
        if not ok then
            statusState.error = err
            changed:Fire()
            return
        end
        statusState.error = nil
        Toast:Success(I18n:T("toast.statusRemoved"), status)
        changed:Fire()
    end

    local function toggleColumn(directory: string, status: string)
        local st = board.state(env, directory)
        board.toggleColumn(env, st, status)
    end

    local function copyTask()
        if dialog.directory == nil or dialog.taskId == nil then
            return
        end
        local st = board.ensure(env, dialog.directory)
        local task = model.find(st.tasks, dialog.taskId)
        local title = file.trim(env.taskTitle:Text())
        if title == "" and task ~= nil then
            title = task.title
        end
        local lines: { string } = { title }
        local description = env.taskDescription:Text()
        if description ~= "" then
            table.insert(lines, "")
            table.insert(lines, description)
        end
        table.insert(lines, "")
        table.insert(lines, I18n:T("field.status") .. ": " .. I18n:T("status." .. dialog.status))
        table.insert(lines, I18n:T("field.priority") .. ": " .. I18n:T("priority." .. dialog.priority))
        local owner = file.trim(env.taskOwner:Text())
        if owner ~= "" then
            table.insert(lines, I18n:T("field.owner") .. ": " .. owner)
        end
        local tags = splitTags(env.taskTags:Text())
        if #tags > 0 then
            table.insert(lines, I18n:T("field.tags") .. ": " .. table.concat(tags, ", "))
        end
        if task ~= nil and task.created > 0 then
            table.insert(lines, I18n:T("meta.created", { date = I18n:Date(task.created, "monthDayYear") }))
        end
        if task ~= nil and task.updated > 0 then
            table.insert(lines, I18n:T("meta.updated", { date = I18n:Date(task.updated, "monthDayYear") }))
        end
        local comments = if task ~= nil then model.comments(task.comments) else {}
        if #comments > 0 then
            table.insert(lines, "")
            table.insert(lines, I18n:T("field.comments", { count = tostring(#comments) }))
            for _, comment in ipairs(comments) do
                local author = if comment.author ~= "" then comment.author else I18n:T("comment.you")
                local when = if comment.created > 0 then I18n:Date(comment.created, "monthDayYear") else ""
                table.insert(lines, author .. (if when ~= "" then "  /  " .. when else "") .. ": " .. comment.body)
            end
        end
        table.insert(lines, I18n:T("meta.id", { id = dialog.taskId }))
        System:CopyText(table.concat(lines, "\n"))
        Toast:Success(I18n:T("toast.copied"), title)
    end

    env.openTask = openTask
    env.openNew = openNew
    env.closeDialog = closeDialog
    env.copyTask = copyTask
    env.addComment = addComment
    env.openStatuses = openStatuses
    env.addStatus = addStatus
    env.removeStatus = removeStatus
    env.toggleColumn = toggleColumn
    env.refresh = refresh
    env.saveTask = saveTask
    env.deleteTask = deleteTask
    env.createTask = createTask

    ctx:AddPanel({
        id = PANEL,
        title = I18n:T("panel.title"),
        description = I18n:T("panel.description"),
        icon = "circle-check",
        order = 60,
        width = 560,
        mobile = { title = I18n:T("panel.title"), order = 60, kind = "tab", icon = "circle-check" },
        render = function(v, props)
            return view.renderBoard(env, v, props)
        end,
    })

    ctx:AddDialog({
        id = "task",
        title = I18n:T("dialog.task"),
        size = "tall",
        render = function(v)
            return view.renderTaskDialog(env, v)
        end,
        onDismiss = function()
            resetTaskDialog()
            changed:Fire()
        end,
    })

    ctx:AddDialog({
        id = "new-task",
        title = I18n:T("dialog.newTask"),
        size = "normal",
        render = function(v)
            return view.renderNewDialog(env, v)
        end,
        onDismiss = function()
            resetNewDialog()
            changed:Fire()
        end,
    })

    ctx:AddDialog({
        id = "statuses",
        title = I18n:T("dialog.statuses"),
        size = "normal",
        render = function(v)
            return view.renderStatusesDialog(env, v)
        end,
        onDismiss = function()
            statusState.directory = nil
            statusState.error = nil
            changed:Fire()
        end,
    })

    ctx:AddCommand({
        id = "open",
        title = I18n:T("command.open"),
        description = I18n:T("command.openDescription"),
        group = I18n:T("command.group"),
        bind = "mod+alt+t",
        requiresSession = true,
        run = function()
            Layout:TogglePanel(PANEL)
        end,
    })

    ctx:AddCommand({
        id = "new-task",
        title = I18n:T("command.new"),
        description = I18n:T("command.newDescription"),
        group = I18n:T("command.group"),
        requiresSession = true,
        run = function()
            local session = Sessions:Routed()
            if session == nil then
                return
            end
            Layout:OpenPanel(PANEL, { sessionId = session.id })
            openNew(session.directory, "backlog")
        end,
    })

    local STATUS_SCHEMA = {
        type = "string",
        enum = model.STATUSES,
        description = "backlog, in_progress, review or done",
    }
    local PRIORITY_SCHEMA = {
        type = "string",
        enum = model.PRIORITIES,
        description = "low, medium or high",
    }
    local TAGS_SCHEMA = {
        type = "array",
        items = { type = "string" },
        description = "Short labels, without commas.",
    }

    local function toolState(context: McpCallContext): any
        local st = board.ensure(env, context.directory)
        if st.status == "error" then
            error(st.error or I18n:T("error.read", { message = "" }), 0)
        end
        return st
    end

    local function taskResult(st: any, task: any): any
        return { ok = true, task = task, path = board.path(st) }
    end

    local function requireId(args: any): string
        if type(args.id) ~= "string" or args.id == "" then
            error("id is required", 0)
        end
        return args.id
    end

    ctx:AddMcpTool({
        name = "list_tasks",
        description = "List the tasks on this project's task board, optionally filtered by status.",
        inputSchema = {
            type = "object",
            properties = { status = STATUS_SCHEMA },
            additionalProperties = false,
        },
        call = function(args, context)
            local st = toolState(context)
            local out: { any } = {}
            for _, task in ipairs(st.tasks) do
                if args.status == nil or task.status == args.status then
                    table.insert(out, task)
                end
            end
            return { project = st.root, path = board.path(st), statuses = model.allStatuses(st.statuses), count = #out, tasks = out }
        end,
    })

    ctx:AddMcpTool({
        name = "get_task",
        description = "Read one task from this project's task board by id.",
        inputSchema = {
            type = "object",
            properties = { id = { type = "string" } },
            required = { "id" },
            additionalProperties = false,
        },
        call = function(args, context)
            local st = toolState(context)
            local task = model.find(st.tasks, requireId(args))
            if task == nil then
                error("Task not found", 0)
            end
            return taskResult(st, task)
        end,
    })

    ctx:AddMcpTool({
        name = "add_task",
        description = "Add a task with a title and description to this project's task board.",
        inputSchema = {
            type = "object",
            properties = {
                title = { type = "string", description = "Short task title." },
                description = { type = "string", description = "What the task needs." },
                status = STATUS_SCHEMA,
                priority = PRIORITY_SCHEMA,
                owner = { type = "string" },
                tags = TAGS_SCHEMA,
            },
            required = { "title" },
            additionalProperties = false,
        },
        call = function(args, context)
            local st = toolState(context)
            local task, err = board.add(env, st, {
                title = args.title,
                description = args.description,
                status = args.status,
                priority = args.priority,
                owner = args.owner,
                tags = args.tags,
            })
            if task == nil then
                error(err or "Could not add the task", 0)
            end
            return taskResult(st, task)
        end,
    })

    ctx:AddMcpTool({
        name = "update_task",
        description = "Change a task's title, description, status, priority, owner or tags.",
        inputSchema = {
            type = "object",
            properties = {
                id = { type = "string" },
                title = { type = "string" },
                description = { type = "string" },
                status = STATUS_SCHEMA,
                priority = PRIORITY_SCHEMA,
                owner = { type = "string" },
                tags = TAGS_SCHEMA,
            },
            required = { "id" },
            additionalProperties = false,
        },
        call = function(args, context)
            local st = toolState(context)
            local id = requireId(args)
            local fields: any = {}
            if args.title ~= nil then fields.title = args.title end
            if args.description ~= nil then fields.description = args.description end
            if args.status ~= nil then fields.status = args.status end
            if args.priority ~= nil then fields.priority = args.priority end
            if args.owner ~= nil then fields.owner = args.owner end
            if args.tags ~= nil then fields.tags = args.tags end

            local task, err = board.update(env, st, id, fields)
            if task == nil then
                error(err or "Task not found", 0)
            end
            if err ~= nil then
                return { ok = false, error = err, task = task, path = board.path(st) }
            end
            return taskResult(st, task)
        end,
    })

    ctx:AddMcpTool({
        name = "move_task",
        description = "Move a task to another column: backlog, in_progress, review or done.",
        inputSchema = {
            type = "object",
            properties = { id = { type = "string" }, status = STATUS_SCHEMA },
            required = { "id", "status" },
            additionalProperties = false,
        },
        call = function(args, context)
            local st = toolState(context)
            local task, err = board.update(env, st, requireId(args), { status = args.status })
            if task == nil then
                error(err or "Task not found", 0)
            end
            if err ~= nil then
                return { ok = false, error = err, task = task, path = board.path(st) }
            end
            return taskResult(st, task)
        end,
    })

    ctx:AddMcpTool({
        name = "add_comment",
        description = "Add a comment to a task on this project's board.",
        inputSchema = {
            type = "object",
            properties = {
                id = { type = "string" },
                body = { type = "string" },
                author = { type = "string" },
            },
            required = { "id", "body" },
            additionalProperties = false,
        },
        call = function(args, context)
            local st = toolState(context)
            local id = requireId(args)
            local task = model.find(st.tasks, id)
            if task == nil then
                error("Task not found", 0)
            end
            if type(args.body) ~= "string" or file.trim(args.body) == "" then
                error("body is required", 0)
            end
            local comments = model.comments(task.comments)
            local now = env.System:Now()
            table.insert(comments, {
                id = model.nextId(st.tasks) .. "-" .. tostring(now),
                author = args.author or "agent",
                body = args.body,
                created = now,
            })
            local updated, err = board.update(env, st, id, { comments = comments })
            if updated == nil then
                error(err or "Could not add the comment", 0)
            end
            return taskResult(st, updated)
        end,
    })

    ctx:AddMcpTool({
        name = "delete_task",
        description = "Delete a task from this project's task board.",
        inputSchema = {
            type = "object",
            properties = { id = { type = "string" } },
            required = { "id" },
            additionalProperties = false,
        },
        call = function(args, context)
            local st = toolState(context)
            local id = requireId(args)
            local ok, err = board.remove(env, st, id)
            if not ok then
                error(err or "Could not delete the task", 0)
            end
            return { ok = true, id = id, path = board.path(st) }
        end,
    })

    if Workspace.FileChanged ~= nil then
        local timer: thread? = nil
        Workspace.FileChanged:Connect(function(path: string)
            local changedPath = file.slashes(path)
            local suffix = "/.rune/tasks.json"
            if changedPath == ".rune/tasks.json" or string.sub(changedPath, -#suffix) == suffix then
                if timer ~= nil then
                    task.cancel(timer)
                end
                timer = task.delay(0.25, function()
                    timer = nil
                    board.reload(env)
                end)
            end
        end)
    end
end)
