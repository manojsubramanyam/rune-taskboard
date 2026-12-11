// Paths and file access for the board. Reads and writes go through the Workspace service,
// confined to the active workspace; the project root comes from git so worktrees share a board.

const file = {};

file.trim = function trim(text) {
  return String(text == null ? "" : text).replace(/^\s+|\s+$/g, "");
};

file.slashes = function slashes(path) {
  return String(path == null ? "" : path).replace(/\\/g, "/");
};

file.isAbsolute = function isAbsolute(path) {
  return /^[A-Za-z]:\//.test(path) || path.startsWith("/");
};

file.join = function join(root, relative) {
  if (root.endsWith("/") || root.endsWith("\\")) {
    return root + relative;
  }
  return root + "/" + relative;
};

file.path = function path(root) {
  return file.join(root, ".rune/tasks.json");
};

file.dirname = function dirname(path) {
  const normalized = file.slashes(path);
  const index = normalized.lastIndexOf("/");
  return index > 0 ? normalized.slice(0, index) : normalized;
};

// The project root a workspace belongs to. A linked worktree's .git is a file; its common
// directory points back at the main repository, so every worktree on a project shares one board.
file.projectRoot = async function projectRoot(processService, directory) {
  const result = await processService.RunAsync({
    program: "git",
    args: ["-C", directory, "rev-parse", "--git-common-dir"],
    timeout: 5,
  });
  if (result != null && result.ok) {
    let common = file.slashes(file.trim(result.stdout));
    if (common !== "" && common !== ".git") {
      if (!file.isAbsolute(common)) {
        common = file.join(file.slashes(directory), common);
      }
      const match = common.match(/^(.*)\/\.git\/*$/);
      if (match != null && match[1] !== "") {
        return match[1];
      }
    }
  }
  return directory;
};

file.missing = function missing(err) {
  if (err == null) {
    return false;
  }
  const lower = String(err).toLowerCase();
  return (
    lower.includes("no such file") ||
    lower.includes("cannot find") ||
    lower.includes("could not find") ||
    lower.includes("os error 2")
  );
};

file.read = async function read(workspace, path) {
  try {
    const result = await workspace.ReadFileAsync(path);
    if (result == null || typeof result !== "object") {
      return { text: null, error: "No answer from the workspace" };
    }
    if (typeof result.text === "string") {
      return { text: result.text, error: null };
    }
    return { text: null, error: result.error || "Could not read " + path };
  } catch (e) {
    return { text: null, error: e && e.message ? e.message : String(e) };
  }
};

file.write = async function write(workspace, path, text) {
  try {
    if (typeof workspace.CreateDirAsync === "function") {
      await workspace.CreateDirAsync(file.dirname(path), { recursive: true });
    }
  } catch (e) {
    // The write below reports the real error.
  }
  try {
    const result = await workspace.WriteFileAsync(path, text);
    if (result != null && result.ok) {
      return { ok: true, error: null };
    }
    return { ok: false, error: (result && result.error) || "Could not write " + path };
  } catch (e) {
    return { ok: false, error: e && e.message ? e.message : String(e) };
  }
};

module.exports = file;
