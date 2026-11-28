-- Plain-Lua tests for runonce.lua (no awesome needed).
-- Run from the config dir:  lua tests/test_runonce.lua

package.path = "./?.lua;" .. package.path
local T = require("tests.helper")
T.install_stubs()

local runonce = require("runonce")
local test, eq = T.test, T.eq

-- Fresh temp state path per test.
local function tmp() return os.tmpname() end

-- Build a runner with a recording fake spawn. `fail` = set of cmds that fail.
local function make(path, sid, fail)
    local calls, notes = {}, {}
    local r = runonce.new {
        state_path = path,
        session_id = sid,
        spawn = function(cmd)
            calls[#calls + 1] = cmd
            if fail and fail[cmd] then return "boom" end
            return 123
        end,
        notify = function(title, text) notes[#notes + 1] = { title, text } end,
    }
    return r, calls, notes
end

local function read(path)
    local f = assert(io.open(path))
    local s = f:read("*a")
    f:close()
    return s
end

test("first run spawns the command and records it", function()
    local p = tmp()
    local r, calls = make(p, "1:100")
    r.run("foo")
    eq(#calls, 1)
    eq(calls[1], "foo")
    eq(read(p), "1:100\nfoo\n")
    os.remove(p)
end)

test("same session (awesome.restart) does not respawn", function()
    local p = tmp()
    local r1 = make(p, "1:100")
    r1.run("foo")
    local r2, calls = make(p, "1:100") -- simulates reloading rc.lua
    r2.run("foo")
    eq(#calls, 0)
    os.remove(p)
end)

test("same session runs only newly added commands", function()
    local p = tmp()
    local r1 = make(p, "1:100")
    r1.run("foo")
    local r2, calls = make(p, "1:100")
    r2.run("foo")
    r2.run("bar")
    eq(#calls, 1)
    eq(calls[1], "bar")
    os.remove(p)
end)

test("new session (different id) respawns everything", function()
    local p = tmp()
    local r1 = make(p, "1:100")
    r1.run("foo")
    local r2, calls = make(p, "2:200")
    r2.run("foo")
    eq(#calls, 1)
    eq(read(p), "2:200\nfoo\n", "stale entries must be dropped")
    os.remove(p)
end)

test("same pid but different starttime counts as new session", function()
    local p = tmp()
    local r1 = make(p, "1:100")
    r1.run("foo")
    local r2, calls = make(p, "1:999") -- PID reused after reboot
    r2.run("foo")
    eq(#calls, 1)
    os.remove(p)
end)

test("failed spawn is not recorded, notifies, and retries next time", function()
    local p = tmp()
    local r1, calls1, notes1 = make(p, "1:100", { foo = true })
    r1.run("foo")
    eq(#calls1, 1)
    eq(#notes1, 1)
    eq(notes1[1][1], "runonce failed")
    eq(read(p), "1:100\n", "failure must not be recorded")
    local r2, calls2 = make(p, "1:100")
    r2.run("foo")
    eq(#calls2, 1, "should retry")
    os.remove(p)
end)

test("a failure of one command does not block others", function()
    local p = tmp()
    local r, calls = make(p, "1:100", { foo = true })
    r.run("foo")
    r.run("bar")
    eq(#calls, 2)
    eq(read(p), "1:100\nbar\n")
    os.remove(p)
end)

test("running the same command twice in one load spawns once", function()
    local p = tmp()
    local r, calls = make(p, "1:100")
    r.run("foo")
    r.run("foo")
    eq(#calls, 1)
    os.remove(p)
end)

test("commands with spaces, quotes and env assignments round-trip", function()
    local p = tmp()
    local cmd = [[XDG_CONFIG_HOME=$HOME/.config/x nm-applet --opt "a b"]]
    local r1 = make(p, "1:100")
    r1.run(cmd)
    local r2, calls = make(p, "1:100")
    r2.run(cmd)
    eq(#calls, 0)
    os.remove(p)
end)

test("missing state file is created", function()
    local p = tmp()
    os.remove(p)
    make(p, "1:100")
    eq(read(p), "1:100\n")
    os.remove(p)
end)

test("empty/garbage state file is treated as new session", function()
    local p = tmp()
    local f = io.open(p, "w"); f:write("garbage\nfoo\n"); f:close()
    local r, calls = make(p, "1:100")
    r.run("foo")
    eq(#calls, 1)
    os.remove(p)
end)

test("default session id looks like <pid>:<starttime>", function()
    local p = tmp()
    -- No session_id injected: uses the real /proc/self/stat of this process.
    runonce.new { state_path = p, spawn = function() return 1 end }
    local sid = read(p):match("^(.-)\n")
    assert(sid:match("^%d+:%d+$"), "bad session id: " .. tostring(sid))
    os.remove(p)
end)

test("default session id is stable within a process", function()
    local p = tmp()
    local r1 = runonce.new { state_path = p, spawn = function() return 1 end }
    r1.run("foo")
    local calls = 0
    local r2 = runonce.new { state_path = p, spawn = function() calls = calls + 1; return 1 end }
    r2.run("foo")
    eq(calls, 0)
    os.remove(p)
end)

T.done()
