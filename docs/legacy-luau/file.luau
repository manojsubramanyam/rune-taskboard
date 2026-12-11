--!strict
-- Paths and file access for the board. Reads go through Workspace:ReadFileAsync; contract 1.13
-- has no Workspace write method, so writes go through a short-lived helper process.

local file = {}

function file.trim(text: string): string
    return (string.gsub(text, "^%s*(.-)%s*$", "%1"))
end

function file.slashes(path: string): string
    return (string.gsub(path, "\\", "/"))
end

function file.isAbsolute(path: string): boolean
    return string.match(path, "^[A-Za-z]:/") ~= nil or string.sub(path, 1, 1) == "/"
end

function file.join(root: string, relative: string): string
    local last = string.sub(root, -1)
    if last == "/" or last == "\\" then
        return root .. relative
    end
    return root .. "/" .. relative
end

function file.path(root: string): string
    return file.join(root, ".rune/tasks.json")
end

-- The project root a workspace belongs to. A linked worktree's .git is a file; its common
-- directory points back at the main repository, so every worktree on a project shares one board.
function file.projectRoot(process: ProcessService, directory: string): string
    local result = process:RunAsync({
        program = "git",
        args = { "-C", directory, "rev-parse", "--git-common-dir" },
        timeout = 5,
    })
    if result ~= nil and result.ok then
        local common = file.slashes(file.trim(result.stdout))
        if common ~= "" and common ~= ".git" then
            if not file.isAbsolute(common) then
                common = file.join(file.slashes(directory), common)
            end
            local root = string.match(common, "^(.*)/%.git/*$")
            if root ~= nil and root ~= "" then
                return root
            end
        end
    end
    return directory
end

function file.missing(err: string?): boolean
    if err == nil then
        return false
    end
    local lower = string.lower(err)
    return string.find(lower, "no such file", 1, true) ~= nil
        or string.find(lower, "cannot find", 1, true) ~= nil
        or string.find(lower, "could not find", 1, true) ~= nil
        or string.find(lower, "os error 2", 1, true) ~= nil
end

function file.read(workspace: WorkspaceService, path: string): (string?, string?)
    local result = workspace:ReadFileAsync(path)
    if type(result) ~= "table" then
        return nil, "No answer from the workspace"
    end
    if type(result.text) == "string" then
        return result.text, nil
    end
    return nil, result.error or ("Could not read " .. path)
end

function file.write(process: ProcessService, app: AppService, path: string, text: string): (boolean, string?)
    local spec: ProcessSpec
    if app.Platform == "windows" then
        spec = {
            program = "powershell.exe",
            args = {
                "-NoProfile",
                "-NonInteractive",
                "-Command",
                "$p=$env:TASKBOARD_FILE; $d=[IO.Path]::GetDirectoryName($p); [IO.Directory]::CreateDirectory($d) | Out-Null; $t=[IO.StreamReader]::new([Console]::OpenStandardInput(),[Text.Encoding]::UTF8).ReadToEnd(); [IO.File]::WriteAllText($p,$t,([System.Text.UTF8Encoding]::new($false)))",
            },
            env = { TASKBOARD_FILE = path },
            stdin = text,
            timeout = 20,
        }
    else
        spec = {
            program = "/bin/sh",
            args = { "-c", 'mkdir -p "$(dirname "$1")" && cat > "$1"', "sh", path },
            stdin = text,
            timeout = 20,
        }
    end

    local result = process:RunAsync(spec)
    if result ~= nil and result.ok then
        return true, nil
    end
    local reason = if result ~= nil then (result.error or result.stderr) else nil
    if reason == nil or reason == "" then
        reason = "Could not write " .. path
    end
    return false, reason
end

return file
