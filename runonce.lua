-- runonce: start autostart commands once per login session, not on every
-- `awesome.restart()`.
--
-- How it knows: awesome.restart() is an execv(), so awesome keeps its PID and
-- start time across restarts. That pid:starttime pair is the "session id".
-- A state file in the cache dir stores the session id on line 1 and one line
-- per command already launched. Same session id -> skip commands listed in
-- the file; different id (new login / reboot) -> start from scratch.
--
-- Unlike awful.spawn.once this works for headless daemons, tray apps and shell
-- syntax, because it doesn't depend on a client window or startup-notification.

local awful = require("awful")
local gears = require("gears")
local naughty = require("naughty.core")

local M = {}

-- Unique id of the running awesome process: "<pid>:<starttime>".
-- Read from /proc/self/stat (no `pgrep`, so no subprocess and no ambiguity
-- about which awesome is meant). starttime guards against PID reuse.
local function proc_session_id()
    local f = assert(io.open("/proc/self/stat"))
    local s = f:read("*a")
    f:close()
    local pid = s:match("^(%d+)")
    -- Skip "pid (comm) "; the rest starts at field #3. starttime is field #22,
    -- i.e. the 20th, so skip 19 fields first. %b() copes with spaces in comm.
    local start = s:match("^%d+ %b() " .. ("%S+ "):rep(19) .. "(%S+)")
    return pid .. ":" .. start
end

-- Create a runner. All options are optional and exist so tests can inject
-- fakes; defaults are what rc.lua uses.
--   state_path : file holding session id + already-launched commands
--   session_id : the current session id (string)
--   spawn      : function(cmd) -> pid | error string (awful.spawn convention)
--   notify     : function(title, text) called when a spawn fails
function M.new(opts)
    opts = opts or {}
    local path = opts.state_path or (gears.filesystem.get_cache_dir() .. "runonce.state")
    local sid = opts.session_id or proc_session_id()
    local spawn = opts.spawn or awful.spawn.with_shell
    local notify = opts.notify or function(title, text)
        naughty.notify { title = title, text = text }
    end

    -- Commands already launched in this session (set: cmd -> true).
    local done = {}
    local self = {}

    -- Load state. Only trust the command list if it belongs to this session.
    local f = io.open(path)
    if f then
        if f:read("*l") == sid then
            for line in f:lines() do done[line] = true end
        end
        f:close()
    end
    if not next(done) then
        -- No usable state (first run, new session, or empty list): rewrite the
        -- file with just our session id so stale entries can't leak through.
        local w = assert(io.open(path, "w"))
        w:write(sid, "\n")
        w:close()
    end

    -- Remember cmd as launched, in memory and on disk (append-only).
    local function mark(cmd)
        done[cmd] = true
        local w = io.open(path, "a")
        if w then
            w:write(cmd, "\n")
            w:close()
        end
    end

    -- Run cmd unless it was already launched in this session.
    function self.run(cmd)
        if done[cmd] then return end
        local res = spawn(cmd)
        if type(res) == "string" then
            -- awful.spawn returns an error string on failure. Don't mark it,
            -- so the next awesome.restart() retries.
            notify("runonce failed", cmd .. "\n" .. res)
            return
        end
        mark(cmd)
    end

    return self
end

-- Default instance for rc.lua: `require("runonce").run(cmd)`.
local default = M.new()
M.run = default.run

return M
