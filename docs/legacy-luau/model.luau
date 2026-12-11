--!strict
local json = require("./json")

local model = {}

model.STATUSES = { "backlog", "in_progress", "review", "done" }
model.PRIORITIES = { "low", "medium", "high" }

function model.customStatuses(value: any): { string }
    local out: { string } = {}
    local seen: { [string]: boolean } = {}
    for _, s in ipairs(model.STATUSES) do
        seen[s] = true
    end
    if type(value) == "table" then
        for _, item in ipairs(value) do
            if type(item) == "string" then
                local text = string.gsub(item, "^%s*(.-)%s*$", "%1")
                if text ~= "" and not seen[text] then
                    seen[text] = true
                    table.insert(out, text)
                end
            end
        end
    end
    return out
end

function model.allStatuses(custom: any): { string }
    local out: { string } = {}
    local seen: { [string]: boolean } = {}
    for _, s in ipairs(model.STATUSES) do
        seen[s] = true
        table.insert(out, s)
    end
    for _, s in ipairs(model.customStatuses(custom)) do
        if not seen[s] then
            seen[s] = true
            table.insert(out, s)
        end
    end
    return out
end

function model.validStatus(status: any, custom: any): string
    for _, s in ipairs(model.allStatuses(custom)) do
        if s == status then
            return s
        end
    end
    return "backlog"
end

function model.validPriority(priority: any): string
    if priority == "low" or priority == "medium" or priority == "high" then
        return priority
    end
    return "medium"
end

local function trim(text: string): string
    return (string.gsub(text, "^%s*(.-)%s*$", "%1"))
end

function model.tags(value: any): { string }
    local out: { string } = {}
    if type(value) ~= "table" then
        return out
    end
    for _, item in ipairs(value) do
        if type(item) == "string" then
            local text = trim(item)
            if text ~= "" then
                table.insert(out, text)
            end
        end
    end
    return out
end

function model.comments(value: any): { any }
    local out: { any } = {}
    if type(value) ~= "table" then
        return out
    end
    for _, item in ipairs(value) do
        if type(item) == "table" and type(item.body) == "string" and item.body ~= "" then
            table.insert(out, {
                id = if type(item.id) == "string" then item.id else "",
                author = if type(item.author) == "string" then item.author else "",
                body = item.body,
                created = if type(item.created) == "number" then item.created else 0,
            })
        end
    end
    return out
end

function model.normalize(raw: any, custom: any): any?
    if type(raw) ~= "table" then
        return nil
    end
    if type(raw.title) ~= "string" then
        return nil
    end
    local title = trim(raw.title)
    if title == "" then
        return nil
    end
    local created = if type(raw.created) == "number" then raw.created else 0
    local updated = if type(raw.updated) == "number" then raw.updated else created
    local id = if type(raw.id) == "string" and raw.id ~= "" then raw.id else tostring(created)
    return {
        id = id,
        title = title,
        description = if type(raw.description) == "string" then raw.description else "",
        status = model.validStatus(raw.status, custom),
        priority = model.validPriority(raw.priority),
        owner = if type(raw.owner) == "string" then raw.owner else "",
        tags = model.tags(raw.tags),
        comments = model.comments(raw.comments),
        created = created,
        updated = updated,
    }
end

function model.parse(raw: string?): ({ any }, { string }, string?)
    if raw == nil or raw == "" then
        return {}, {}, nil
    end
    local doc, err = json.decode(raw)
    if type(doc) ~= "table" then
        return {}, {}, err or "Board file is not valid JSON"
    end
    local list = doc.tasks
    if type(list) ~= "table" then
        if #doc > 0 then
            list = doc
        else
            return {}, {}, "Board file has no tasks array"
        end
    end
    local statuses = model.customStatuses(doc.statuses)
    local out: { any } = {}
    for _, item in ipairs(list) do
        local task = model.normalize(item, statuses)
        if task ~= nil then
            table.insert(out, task)
        end
    end
    return out, statuses, nil
end

function model.dump(tasks: { any }, statuses: any): string
    return json.encode({ version = 2, statuses = model.customStatuses(statuses), tasks = tasks })
end

function model.find(tasks: { any }, id: string?): any?
    if id == nil or id == "" then
        return nil
    end
    for _, task in ipairs(tasks) do
        if task.id == id then
            return task
        end
    end
    return nil
end

function model.create(id: string, fields: any, now: number, custom: any): any
    return {
        id = id,
        title = trim(fields.title or ""),
        description = fields.description or "",
        status = model.validStatus(fields.status, custom),
        priority = model.validPriority(fields.priority),
        owner = fields.owner or "",
        tags = model.tags(fields.tags),
        comments = model.comments(fields.comments),
        created = now,
        updated = now,
    }
end

function model.remove(tasks: { any }, id: string): { any }
    local out: { any } = {}
    for _, task in ipairs(tasks) do
        if task.id ~= id then
            table.insert(out, task)
        end
    end
    return out
end

function model.nextId(tasks: { any }): string
    local highest = 0
    for _, task in ipairs(tasks) do
        local id = task.id
        if type(id) == "string" and string.match(id, "^%d+$") then
            local n = tonumber(id) or 0
            if n > highest then
                highest = n
            end
        end
    end
    local start = highest + 1
    if start < 10000 then
        start = 10000
    end
    for offset = 0, 89999 do
        local n = start + offset
        if n > 99999 then
            n = 10000 + ((n - 10000) % 90000)
        end
        local candidate = string.format("%05d", n)
        if model.find(tasks, candidate) == nil then
            return candidate
        end
    end
    return "00000"
end

function model.byStatus(tasks: { any }, status: string): { any }
    local out: { any } = {}
    for _, task in ipairs(tasks) do
        if task.status == status then
            table.insert(out, task)
        end
    end
    table.sort(out, function(a: any, b: any): boolean
        return (a.updated or 0) > (b.updated or 0)
    end)
    return out
end

return model
