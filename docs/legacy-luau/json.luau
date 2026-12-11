--!strict
-- Minimal JSON reader/writer for .rune/tasks.json. Contract 1.13 has no JSON service, and the
-- board file is the only place the plugin needs it.

local json = {}

local ESCAPE: { [number]: string } = {
    [34] = '\\"',
    [92] = "\\\\",
    [8] = "\\b",
    [12] = "\\f",
    [10] = "\\n",
    [13] = "\\r",
    [9] = "\\t",
}

local function quote(text: string): string
    local out: { string } = { '"' }
    for i = 1, #text do
        local byte = string.byte(text, i)
        local escaped = ESCAPE[byte]
        if escaped ~= nil then
            table.insert(out, escaped)
        elseif byte < 32 then
            table.insert(out, string.format("\\u%04x", byte))
        else
            table.insert(out, string.sub(text, i, i))
        end
    end
    table.insert(out, '"')
    return table.concat(out)
end

local function isArray(value: { [any]: any }): boolean
    local count = 0
    for key in pairs(value) do
        if type(key) ~= "number" or key < 1 or key % 1 ~= 0 then
            return false
        end
        count += 1
    end
    return count == 0 or count == #value
end

local encodeValue: (any, number) -> string

encodeValue = function(value: any, depth: number): string
    if value == nil then
        return "null"
    end
    local ty = type(value)
    if ty == "boolean" then
        return if value then "true" else "false"
    end
    if ty == "number" then
        if value ~= value or value == math.huge or value == -math.huge then
            return "null"
        end
        if value == math.floor(value) and math.abs(value) < 1e15 then
            return string.format("%.0f", value)
        end
        return string.format("%.15g", value)
    end
    if ty == "string" then
        return quote(value)
    end
    if ty ~= "table" then
        return "null"
    end

    local pad = string.rep("  ", depth)
    local childPad = string.rep("  ", depth + 1)
    if isArray(value) then
        if #value == 0 then
            return "[]"
        end
        local parts: { string } = {}
        for i = 1, #value do
            table.insert(parts, childPad .. encodeValue(value[i], depth + 1))
        end
        return "[\n" .. table.concat(parts, ",\n") .. "\n" .. pad .. "]"
    end

    local keys: { any } = {}
    for key in pairs(value) do
        table.insert(keys, key)
    end
    table.sort(keys, function(a: any, b: any): boolean
        return tostring(a) < tostring(b)
    end)
    local parts: { string } = {}
    for _, key in ipairs(keys) do
        table.insert(parts, childPad .. quote(tostring(key)) .. ": " .. encodeValue(value[key], depth + 1))
    end
    return "{\n" .. table.concat(parts, ",\n") .. "\n" .. pad .. "}"
end

function json.encode(value: any): string
    return encodeValue(value, 0)
end

type Parser = {
    text: string,
    index: number,
}

local function skipSpace(p: Parser)
    while p.index <= #p.text do
        local byte = string.byte(p.text, p.index)
        if byte == 32 or byte == 9 or byte == 10 or byte == 13 then
            p.index += 1
        else
            return
        end
    end
end

local UNESCAPE: { [string]: string } = {
    ['"'] = '"',
    ["\\"] = "\\",
    ["/"] = "/",
    b = "\b",
    f = "\f",
    n = "\n",
    r = "\r",
    t = "\t",
}

local function parseString(p: Parser): string
    p.index += 1
    local parts: { string } = {}
    local start = p.index
    while p.index <= #p.text do
        local byte = string.byte(p.text, p.index)
        if byte == 34 then
            table.insert(parts, string.sub(p.text, start, p.index - 1))
            p.index += 1
            return table.concat(parts)
        elseif byte == 92 then
            table.insert(parts, string.sub(p.text, start, p.index - 1))
            local code = string.sub(p.text, p.index + 1, p.index + 1)
            if code == "u" then
                local value = tonumber(string.sub(p.text, p.index + 2, p.index + 5), 16)
                if value == nil then
                    error("invalid unicode escape", 0)
                end
                p.index += 6
                if value >= 0xD800 and value <= 0xDBFF and string.sub(p.text, p.index, p.index + 1) == "\\u" then
                    local low = tonumber(string.sub(p.text, p.index + 2, p.index + 5), 16)
                    if low ~= nil and low >= 0xDC00 and low <= 0xDFFF then
                        value = 0x10000 + (value - 0xD800) * 0x400 + (low - 0xDC00)
                        p.index += 6
                    end
                end
                table.insert(parts, utf8.char(value))
            else
                local unescaped = UNESCAPE[code]
                if unescaped == nil then
                    error("invalid escape", 0)
                end
                table.insert(parts, unescaped)
                p.index += 2
            end
            start = p.index
        else
            p.index += 1
        end
    end
    error("unterminated string", 0)
end

local function parseNumber(p: Parser): number
    local rest = string.sub(p.text, p.index, math.min(#p.text, p.index + 63))
    local numberText = string.match(rest, "^-?%d+%.?%d*[eE]?[-+]?%d*")
    if numberText == nil or numberText == "" then
        error("invalid number", 0)
    end
    p.index += #numberText
    local value = tonumber(numberText)
    if value == nil then
        error("invalid number", 0)
    end
    return value
end

local parseValue: (Parser) -> any

parseValue = function(p: Parser): any
    skipSpace(p)
    local byte = string.byte(p.text, p.index)
    if byte == 34 then
        return parseString(p)
    end
    if byte == 123 then
        p.index += 1
        local object: { [string]: any } = {}
        skipSpace(p)
        if string.byte(p.text, p.index) == 125 then
            p.index += 1
            return object
        end
        while true do
            skipSpace(p)
            local key = parseString(p)
            skipSpace(p)
            if string.byte(p.text, p.index) ~= 58 then
                error("expected ':'", 0)
            end
            p.index += 1
            object[key] = parseValue(p)
            skipSpace(p)
            local nextByte = string.byte(p.text, p.index)
            if nextByte == 44 then
                p.index += 1
            elseif nextByte == 125 then
                p.index += 1
                break
            else
                error("expected ',' or '}'", 0)
            end
        end
        return object
    end
    if byte == 91 then
        p.index += 1
        local array: { any } = {}
        skipSpace(p)
        if string.byte(p.text, p.index) == 93 then
            p.index += 1
            return array
        end
        while true do
            table.insert(array, parseValue(p))
            skipSpace(p)
            local nextByte = string.byte(p.text, p.index)
            if nextByte == 44 then
                p.index += 1
            elseif nextByte == 93 then
                p.index += 1
                break
            else
                error("expected ',' or ']'", 0)
            end
        end
        return array
    end
    local rest = string.sub(p.text, p.index, math.min(#p.text, p.index + 4))
    if string.sub(rest, 1, 4) == "true" then
        p.index += 4
        return true
    end
    if string.sub(rest, 1, 5) == "false" then
        p.index += 5
        return false
    end
    if string.sub(rest, 1, 4) == "null" then
        p.index += 4
        return nil
    end
    return parseNumber(p)
end

function json.decode(text: string): (any, string?)
    if type(text) ~= "string" then
        return nil, "not a string"
    end
    if string.sub(text, 1, 3) == "\239\187\191" then
        text = string.sub(text, 4)
    end
    local p: Parser = { text = text, index = 1 }
    local ok, value = pcall(parseValue, p)
    if not ok then
        return nil, tostring(value)
    end
    skipSpace(p)
    if p.index <= #text then
        return nil, "trailing characters"
    end
    return value, nil
end

return json
